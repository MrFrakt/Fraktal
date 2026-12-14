/// The one path a photo takes before it is stored (HMI cluster spec §6.4,
/// P0a §2): decode, apply the camera's orientation, scale down to the long
/// side limit, drop every metadata block, and encode JPEG at the highest
/// quality of a fixed ladder that fits the size limit.
///
/// Metadata is dropped on purpose: a phone or tablet camera writes GPS
/// position, device serials and capture time into EXIF, and the `image`
/// encoder copies an image's EXIF into its output unless it is cleared.
///
/// The input is untrusted (a file picked on the panel, or bytes from a
/// peer), so it is bounded before anything is decoded: only JPEG and PNG are
/// accepted, the raw size and the declared dimensions are checked first,
/// and any failure inside the decoder surfaces as [PhotoEncodeError].
library;

import 'dart:math' show max;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

import 'media_store_base.dart';
import 'photo_pixels.dart';

/// A photo ready for the media store, with its inline list thumbnail.
class EncodedPhoto {
  const EncodedPhoto({
    required this.jpeg,
    required this.width,
    required this.height,
    required this.quality,
    required this.thumbnail,
  });

  final Uint8List jpeg;
  final int width;
  final int height;

  /// The ladder step that fitted, for diagnostics.
  final int quality;
  final Uint8List thumbnail;
}

/// The source could not be read as a photo, or no ladder step fits.
class PhotoEncodeError implements Exception {
  const PhotoEncodeError(this.message);
  final String message;
  @override
  String toString() => 'PhotoEncodeError($message)';
}

abstract final class PhotoEncoding {
  static const List<int> qualityLadder = [85, 75, 65, 55];
  static const int thumbnailLongSide = 256;
  static const int thumbnailQuality = 60;

  /// Chroma subsampling of every encode; see the P0a review for the measured
  /// size difference between 4:2:0 and 4:4:4.
  static const img.JpegChroma chroma = img.JpegChroma.yuv420;

  /// Raw input larger than this is refused before it is copied anywhere.
  static const int maxSourceBytes = 50 * 1024 * 1024;

  /// Declared dimensions are checked against these before decoding, side by
  /// side and by division (a product of two hostile header values can
  /// wrap). 50 Mpx is about 200 MB of RGBA.
  static const int maxSourceSide = 20000;
  static const int maxSourcePixels = 50 * 1000 * 1000;
}

/// Encodes [source] off the UI isolate. Throws [PhotoEncodeError].
Future<EncodedPhoto> encodePhoto(Uint8List source,
    {int maxBytes = MediaLimits.maxPhotoBytes,
    int maxLongSide = MediaLimits.maxPhotoLongSide}) async {
  // Checked here as well, so an oversized buffer is never copied to the
  // worker isolate.
  _checkSourceSize(source);
  return compute(_encodeEntry, (source, maxBytes, maxLongSide));
}

EncodedPhoto _encodeEntry((Uint8List, int, int) args) =>
    encodePhotoSync(args.$1, maxBytes: args.$2, maxLongSide: args.$3);

/// The synchronous body of [encodePhoto]; tests call it directly.
EncodedPhoto encodePhotoSync(Uint8List source,
    {int maxBytes = MediaLimits.maxPhotoBytes,
    int maxLongSide = MediaLimits.maxPhotoLongSide}) {
  _checkSourceSize(source);
  try {
    return _encode(source, maxBytes, maxLongSide);
  } on PhotoEncodeError {
    rethrow;
  } on Object catch (error) {
    // RangeError, ImageException, FormatException... from a malformed file:
    // a decoder failure never escapes as something the caller does not
    // expect.
    throw PhotoEncodeError('unreadable image (${error.runtimeType})');
  }
}

void _checkSourceSize(Uint8List source) {
  if (source.isEmpty) throw const PhotoEncodeError('empty input');
  if (source.length > PhotoEncoding.maxSourceBytes) {
    throw const PhotoEncodeError('input over its size limit');
  }
}

img.Decoder _decoderFor(Uint8List source) {
  // Explicit allow-list: a camera writes JPEG, a screenshot PNG. Parse the
  // dimensions ourselves: decoder.startDecode allocates backing storage for
  // some formats, so it is too late to enforce a memory bound there.
  if (source.length >= 2 && source[0] == 0xff && source[1] == 0xd8) {
    final (w, h) = _jpegDimensions(source);
    _checkDimensions(w, h);
    return img.JpegDecoder();
  }
  if (_hasPngSignature(source)) {
    final (w, h) = _pngDimensions(source);
    _checkDimensions(w, h);
    return img.PngDecoder();
  }
  throw const PhotoEncodeError('not a JPEG or PNG image');
}

int _u16(Uint8List source, int offset) =>
    (source[offset] << 8) | source[offset + 1];

int _u32(Uint8List source, int offset) =>
    (source[offset] << 24) |
    (source[offset + 1] << 16) |
    (source[offset + 2] << 8) |
    source[offset + 3];

/// Walks the JPEG the way package:image 4.9.1 does (`JpegData._nextMarker`,
/// then a length-prefixed block for every marker) and returns the first
/// frame's dimensions.
///
/// Before the frame, only markers both of the decoder's traversals
/// (`readInfo` and `_read`) consume as a plain length-prefixed block are
/// accepted. Anything else - a standalone marker, an unknown marker that
/// `_read` rewinds over - lets the two parsers disagree about where the
/// frame is, so it is refused rather than guessed at. The decoder itself
/// throws on a second frame before allocating it, so only this first one
/// needs bounding.
(int, int) _jpegDimensions(Uint8List source) {
  var offset = 0;
  // Mirrors _nextMarker: skip to an 0xff, skip fill bytes, ignore 0x00.
  int? nextMarker() {
    while (true) {
      while (offset < source.length && source[offset] != 0xff) {
        offset++;
      }
      if (offset >= source.length) return null;
      while (offset < source.length && source[offset] == 0xff) {
        offset++;
      }
      if (offset >= source.length) return null;
      final marker = source[offset++];
      if (marker != 0x00) return marker;
    }
  }

  if (nextMarker() != 0xd8) throw const PhotoEncodeError('no image header');
  while (true) {
    final marker = nextMarker();
    if (marker == null || !_jpegPreFrameMarker(marker)) {
      throw const PhotoEncodeError('no image header');
    }
    if (offset + 2 > source.length) {
      throw const PhotoEncodeError('no image header');
    }
    final length = _u16(source, offset);
    if (length < 2 || offset + length > source.length) {
      throw const PhotoEncodeError('no image header');
    }
    if (marker >= 0xc0 && marker <= 0xc2) {
      _checkJpegFrame(source, offset, length);
      return (_u16(source, offset + 5), _u16(source, offset + 3));
    }
    offset += length;
  }
}

/// APPn, COM, DQT, DHT, DRI and the three decodable SOF markers.
bool _jpegPreFrameMarker(int marker) =>
    (marker >= 0xe0 && marker <= 0xef) ||
    marker == 0xfe ||
    marker == 0xdb ||
    marker == 0xc4 ||
    marker == 0xdd ||
    (marker >= 0xc0 && marker <= 0xc2);

/// The frame header bounds what `JpegFrame.prepare` allocates: one to four
/// components, each sampled 1..4 in both directions, and exactly the bytes
/// those components declare.
void _checkJpegFrame(Uint8List source, int offset, int length) {
  if (length < 8) throw const PhotoEncodeError('no image header');
  final components = source[offset + 7];
  if (components < 1 || components > 4 || length != 8 + 3 * components) {
    throw const PhotoEncodeError('unsupported image header');
  }
  for (var i = 0; i < components; i++) {
    final sampling = source[offset + 8 + 3 * i + 1];
    final h = sampling >> 4;
    final v = sampling & 0x0f;
    if (h < 1 || h > 4 || v < 1 || v > 4) {
      throw const PhotoEncodeError('unsupported image header');
    }
  }
}

bool _hasPngSignature(Uint8List source) {
  const signature = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (source.length < signature.length) return false;
  for (var i = 0; i < signature.length; i++) {
    if (source[i] != signature[i]) return false;
  }
  return true;
}

/// Walks every PNG chunk up to IEND, as `PngDecoder.startDecode` does, and
/// returns the one IHDR's dimensions.
///
/// The decoder overwrites its dimensions on every IHDR it meets and reads
/// some chunks without honouring their declared length, so a check of the
/// first chunk alone can be shown a decoy. Here IHDR must come first and
/// only once, every chunk must lie wholly inside the file, the chunks the
/// decoder reads at a fixed size must have that size, and animated PNG -
/// whose frames carry dimensions of their own - is refused.
(int, int) _pngDimensions(Uint8List source) {
  var offset = 8; // after the signature
  int? width, height, colorType;
  while (true) {
    if (offset + 12 > source.length) {
      throw const PhotoEncodeError('no image header');
    }
    final length = _u32(source, offset);
    final type = String.fromCharCodes(source, offset + 4, offset + 8);
    final data = offset + 8;
    if (length > source.length - data - 4 || (offset == 8) != (type == 'IHDR')) {
      throw const PhotoEncodeError('no image header');
    }
    switch (type) {
      case 'IHDR':
        if (length != 13) {
          throw const PhotoEncodeError('no image header');
        }
        width = _u32(source, data);
        height = _u32(source, data + 4);
        colorType = source[data + 9];
      case 'acTL' || 'fcTL' || 'fdAT':
        throw const PhotoEncodeError('animated PNG is not supported');
      case 'gAMA' || 'cICP':
        if (length != 4) throw const PhotoEncodeError('no image header');
      case 'bKGD':
        final expected = switch (colorType) {
          3 => 1,
          0 || 4 => 2,
          2 || 6 => 6,
          _ => -1,
        };
        if (length != expected) throw const PhotoEncodeError('no image header');
      case 'iCCP':
        // The decoder reads the profile name up to its terminator, wherever
        // that is, then the compression byte.
        var name = 0;
        while (name < length && source[data + name] != 0) {
          name++;
        }
        if (name + 2 > length) throw const PhotoEncodeError('no image header');
    }
    offset = data + length + 4;
    if (type == 'IEND') break;
  }
  if (width == null || height == null) {
    throw const PhotoEncodeError('no image header');
  }
  return (width, height);
}

void _checkDimensions(int w, int h) {
  // Fail closed: a non-positive side, or a side or area over the limit.
  if (w <= 0 || h <= 0) throw const PhotoEncodeError('empty image');
  if (w > PhotoEncoding.maxSourceSide ||
      h > PhotoEncoding.maxSourceSide ||
      w > PhotoEncoding.maxSourcePixels ~/ h) {
    throw const PhotoEncodeError('image too large to decode');
  }
}

EncodedPhoto _encode(Uint8List source, int maxBytes, int maxLongSide) =>
    encodeImageLadder(_decodeBounded(source, maxLongSide), maxBytes: maxBytes);

/// Decodes [source] exactly as [encodePhoto] does (allow-listed format,
/// bounded header, orientation applied, long side fitted, metadata
/// dropped) and returns the pixels, for the image editor (spec §6.5).
/// Throws [PhotoEncodeError].
img.Image decodePhotoForEditingSync(Uint8List source,
    {int maxLongSide = MediaLimits.maxPhotoLongSide}) {
  _checkSourceSize(source);
  try {
    return _decodeBounded(source, maxLongSide);
  } on PhotoEncodeError {
    rethrow;
  } on Object catch (error) {
    throw PhotoEncodeError('unreadable image (${error.runtimeType})');
  }
}

img.Image _decodeBounded(Uint8List source, int maxLongSide) {
  final decoder = _decoderFor(source);
  final decoded = decoder.decode(source, frame: 0);
  if (decoded == null) throw const PhotoEncodeError('image could not be decoded');

  var image = img.bakeOrientation(decoded);
  image = opaqueRgbCopy(image);
  image = _fitLongSide(image, maxLongSide);
  _strip(image);
  return image;
}

/// Encodes already-decoded pixels with the quality ladder and the
/// thumbnail. Metadata is dropped here too, so pixels that came from
/// anywhere leave without EXIF. Throws [PhotoEncodeError].
EncodedPhoto encodeImageLadder(img.Image image,
    {int maxBytes = MediaLimits.maxPhotoBytes,
    int maxLongSide = MediaLimits.maxPhotoLongSide}) {
  image = opaqueRgbCopy(image);
  image = _fitLongSide(image, maxLongSide);
  _strip(image);
  for (final quality in PhotoEncoding.qualityLadder) {
    final jpeg =
        img.encodeJpg(image, quality: quality, chroma: PhotoEncoding.chroma);
    if (jpeg.length <= maxBytes) {
      final thumb = _fitLongSide(image, PhotoEncoding.thumbnailLongSide);
      _strip(thumb);
      final thumbnail = img.encodeJpg(thumb,
          quality: PhotoEncoding.thumbnailQuality, chroma: PhotoEncoding.chroma);
      if (thumbnail.length > MediaLimits.maxThumbnailBytes) {
        throw const PhotoEncodeError('thumbnail over its limit');
      }
      return EncodedPhoto(
        jpeg: jpeg,
        width: image.width,
        height: image.height,
        quality: quality,
        thumbnail: thumbnail,
      );
    }
  }
  throw PhotoEncodeError('no quality step fits $maxBytes bytes');
}

/// The size a [width]×[height] picture scales to so its long side is at most
/// [longSide]. Both sides are computed and kept at least 1 px, so a 5000×1
/// strip stays a valid picture instead of rounding to zero rows.
(int, int) fitLongSide(int width, int height, int longSide) {
  if (width <= longSide && height <= longSide) return (width, height);
  if (width >= height) {
    return (longSide, max(1, (height * longSide / width).round()));
  }
  return (max(1, (width * longSide / height).round()), longSide);
}

img.Image _fitLongSide(img.Image image, int longSide) {
  final (w, h) = fitLongSide(image.width, image.height, longSide);
  if (w == image.width && h == image.height) return image;
  return img.copyResize(image,
      width: w, height: h, interpolation: img.Interpolation.average);
}

void _strip(img.Image image) {
  image.exif = img.ExifData();
  image.iccProfile = null;
  image.textData = null;
}
