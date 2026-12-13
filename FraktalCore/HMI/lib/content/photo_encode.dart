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
  // Explicit allow-list: a camera writes JPEG, a screenshot PNG. The other
  // formats findDecoderForData would try (TIFF, PSD, EXR...) carry 32-bit
  // headers and code paths a photo never needs.
  final jpeg = img.JpegDecoder();
  if (source.length >= 4 && jpeg.isValidFile(source)) return jpeg;
  final png = img.PngDecoder();
  if (source.length >= 8 && png.isValidFile(source)) return png;
  throw const PhotoEncodeError('not a JPEG or PNG image');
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
  final info = decoder.startDecode(source);
  // Fail closed: no header, a non-positive side, or a side or area over the
  // limit.
  if (info == null) throw const PhotoEncodeError('no image header');
  final w = info.width;
  final h = info.height;
  if (w <= 0 || h <= 0) throw const PhotoEncodeError('empty image');
  if (w > PhotoEncoding.maxSourceSide ||
      h > PhotoEncoding.maxSourceSide ||
      w > PhotoEncoding.maxSourcePixels ~/ h) {
    throw const PhotoEncodeError('image too large to decode');
  }
  final decoded = decoder.decode(source, frame: 0);
  if (decoded == null) throw const PhotoEncodeError('image could not be decoded');

  var image = img.bakeOrientation(decoded);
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
