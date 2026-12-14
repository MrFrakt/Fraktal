import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/photo_annotations.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/content/photo_pixels.dart';
import 'package:fraktal_hmi/content/photo_redaction.dart';
import 'package:image/image.dart' as img;

/// A noisy camera-like picture carrying the metadata a phone writes.
Uint8List cameraJpeg(int width, int height, {int orientation = 1}) {
  final image = img.Image(width: width, height: height);
  var seed = 7;
  for (final p in image) {
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    p
      ..r = (p.x * 3 + (seed & 0x3f)) & 0xff
      ..g = (p.y * 5 + ((seed >> 6) & 0x3f)) & 0xff
      ..b = (seed >> 12) & 0xff;
  }
  image.exif.imageIfd
    ..orientation = orientation
    ..make = 'PhoneMaker'
    ..model = 'SerialModel-123';
  image.exif.gpsIfd['GPSLatitudeRef'] = img.IfdValueAscii('N');
  return img.encodeJpg(image, quality: 95);
}

Map<String, (img.Image, List<(int, int, int)>)> alphaFixtures() {
  final rgba = img.Image(width: 3, height: 1, numChannels: 4);
  rgba
    ..setPixelRgba(0, 0, 255, 0, 0, 0)
    ..setPixelRgba(1, 0, 0, 255, 0, 128)
    ..setPixelRgba(2, 0, 10, 20, 30, 255);

  final palette = img.PaletteUint8(3, 4)
    ..setRgba(0, 255, 0, 0, 0)
    ..setRgba(1, 0, 255, 0, 128)
    ..setRgba(2, 10, 20, 30, 255);
  final indexed = img.Image(width: 3, height: 1, palette: palette);
  for (var x = 0; x < 3; x++) {
    indexed.getPixel(x, 0).index = x;
  }

  final grayAlpha = img.Image(width: 3, height: 1, numChannels: 2);
  grayAlpha.getPixel(0, 0)
    ..r = 0
    ..a = 0;
  grayAlpha.getPixel(1, 0)
    ..r = 0
    ..a = 128;
  grayAlpha.getPixel(2, 0)
    ..r = 80
    ..a = 255;

  return {
    'RGBA': (rgba, const [(255, 255, 255), (127, 255, 127), (10, 20, 30)]),
    'palette':
        (indexed, const [(255, 255, 255), (127, 255, 127), (10, 20, 30)]),
    'grayscale alpha':
        (grayAlpha, const [(255, 255, 255), (127, 127, 127), (80, 80, 80)]),
  };
}

void expectRgb(img.Image image, int x, (int, int, int) expected) {
  final p = image.getPixel(x, 0);
  expect((p.r.toInt(), p.g.toInt(), p.b.toInt()), expected);
}

/// Whether a JPEG stream carries an APP1 (EXIF/XMP) segment.
bool hasApp1(Uint8List jpeg) {
  var i = 2; // after SOI
  while (i + 4 <= jpeg.length && jpeg[i] == 0xff) {
    final marker = jpeg[i + 1];
    if (marker == 0xda) return false; // start of scan: headers are over
    if (marker == 0xe1) return true;
    i += 2 + ((jpeg[i + 2] << 8) | jpeg[i + 3]);
  }
  return false;
}

void main() {
  test('the fixture really carries EXIF, so the next check means something',
      () {
    expect(hasApp1(cameraJpeg(64, 32)), isTrue);
  });

  test('output carries no EXIF and keeps a small inline thumbnail', () {
    final photo = encodePhotoSync(cameraJpeg(640, 480));
    expect(hasApp1(photo.jpeg), isFalse);
    expect(hasApp1(photo.thumbnail), isFalse);
    expect(img.decodeJpg(photo.jpeg)!.exif.isEmpty, isTrue);
    expect(photo.quality, PhotoEncoding.qualityLadder.first);
    expect((photo.width, photo.height), (640, 480));
    final thumb = img.decodeJpg(photo.thumbnail)!;
    expect(thumb.width, PhotoEncoding.thumbnailLongSide);
    expect(photo.thumbnail.length,
        lessThanOrEqualTo(MediaLimits.maxThumbnailBytes));
  });

  test('camera orientation is applied, then the tag is gone', () {
    final photo = encodePhotoSync(cameraJpeg(80, 40, orientation: 6));
    expect((photo.width, photo.height), (40, 80));
  });

  test('the long side is scaled down to the limit', () {
    final photo = encodePhotoSync(cameraJpeg(2400, 600));
    expect((photo.width, photo.height),
        (MediaLimits.maxPhotoLongSide, MediaLimits.maxPhotoLongSide ~/ 4));
  });

  test('quality steps down the ladder until the size fits, else refuses', () {
    final source = cameraJpeg(800, 600);
    final best = encodePhotoSync(source);
    final stepped = encodePhotoSync(source, maxBytes: best.jpeg.length - 1);
    expect(stepped.quality, lessThan(best.quality));
    expect(stepped.jpeg.length, lessThan(best.jpeg.length));
    expect(() => encodePhotoSync(source, maxBytes: 1000),
        throwsA(isA<PhotoEncodeError>()));
  });

  test('a non-image is refused', () {
    expect(() => encodePhotoSync(Uint8List.fromList(List.filled(64, 1))),
        throwsA(isA<PhotoEncodeError>()));
  });

  test('alpha and palette pixels become opaque RGB before every operation', () {
    for (final entry in alphaFixtures().entries) {
      final (source, expected) = entry.value;
      for (final image in [
        opaqueRgbCopy(source),
        decodePhotoForEditingSync(img.encodePng(source)),
      ]) {
        expect(image.format, img.Format.uint8, reason: entry.key);
        expect(image.numChannels, 3, reason: entry.key);
        expect(image.hasPalette, isFalse, reason: entry.key);
        for (var x = 0; x < expected.length; x++) {
          expectRgb(image, x, expected[x]);
        }
      }
      final redacted = applyRasterOps(source, [
        RedactOp(RedactionKind.pixelate,
            [const AnnotationPoint(0.5, 0.5)], 0.2),
      ]);
      expect(redacted.format, img.Format.uint8, reason: entry.key);
      expect(redacted.numChannels, 3, reason: entry.key);
      expect(redacted.hasPalette, isFalse, reason: entry.key);

      // encodeImageLadder is also a public entry point for already-decoded
      // images, so it must not rely on the decode path normalizing first.
      final best = encodeImageLadder(source);
      final jpeg = img.decodeJpg(best.jpeg)!;
      expect(jpeg.numChannels, 3, reason: entry.key);
      // The hidden colours were composited away (C7): the JPEG matches one
      // encoded from the expected opaque pixels, built independently here.
      final opaque = img.Image(width: expected.length, height: 1);
      for (var x = 0; x < expected.length; x++) {
        final (r, g, b) = expected[x];
        opaque.setPixelRgb(x, 0, r, g, b);
      }
      final reference = img.decodeJpg(encodeImageLadder(opaque).jpeg)!;
      for (var x = 0; x < expected.length; x++) {
        final got = jpeg.getPixel(x, 0);
        final want = reference.getPixel(x, 0);
        expect((got.r, got.g, got.b), (want.r, want.g, want.b),
            reason: '${entry.key} pixel $x');
      }
      final maxBytes = best.jpeg.length - 1;
      final retried = encodeImageLadder(source, maxBytes: maxBytes);
      final expectedRetry =
          encodeImageLadder(opaqueRgbCopy(source), maxBytes: maxBytes);
      expect(retried.quality, lessThan(best.quality), reason: entry.key);
      expect(retried.jpeg, expectedRetry.jpeg, reason: entry.key);
    }
  });

  test('a tiny spoofed JPEG is rejected before DCT allocation', () {
    final source = Uint8List.fromList([
      0xff, 0xd8, // SOI
      0xff, 0xc0, 0x00, 0x11, // SOF0, 17-byte segment
      0x08, 0xff, 0xff, 0xff, 0xff, // precision, height, width
      0x03, 0x01, 0x11, 0x00, 0x02, 0x11, 0x00, 0x03, 0x11, 0x00,
    ]);
    expect(source.length, lessThan(100));
    expect(
        () => encodePhotoSync(source),
        throwsA(isA<PhotoEncodeError>().having(
            (e) => e.message, 'message', 'image too large to decode')));
  });

  test('a spoofed PNG IHDR is rejected before decoder invocation', () {
    final source = _png([
      _chunk('IHDR', [0, 0, 0xff, 0xff, 0, 0, 0xff, 0xff, 8, 6, 0, 0, 0]),
      _chunk('IEND', const []),
    ]);
    expect(source.length, lessThan(100));
    expect(
        () => encodePhotoSync(source),
        throwsA(isA<PhotoEncodeError>().having(
            (e) => e.message, 'message', 'image too large to decode')));
  });

  test('a second PNG IHDR cannot hide a huge image behind a 1x1 one', () {
    final source = _png([
      _chunk('IHDR', [0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0]),
      _chunk('IHDR', [0, 0, 0xff, 0xff, 0, 0, 0xff, 0xff, 8, 6, 0, 0, 0]),
      _chunk('IEND', const []),
    ]);
    expect(source.length, lessThan(100));
    expect(() => encodePhotoSync(source), throwsA(isA<PhotoEncodeError>()));
  });

  test('a truncated, animated or misplaced PNG chunk is refused', () {
    final ihdr = _chunk('IHDR', [0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0]);
    for (final chunks in [
      [ihdr], // no IEND
      [_chunk('gAMA', [0, 1, 0x86, 0xa0]), ihdr, _chunk('IEND', const [])],
      [ihdr, _chunk('acTL', List.filled(8, 0)), _chunk('IEND', const [])],
      [ihdr, _chunk('gAMA', [0, 1, 0x86, 0xa0, 0]), _chunk('IEND', const [])],
    ]) {
      expect(() => encodePhotoSync(_png(chunks)),
          throwsA(isA<PhotoEncodeError>()));
    }
    final truncated = _png([ihdr, _chunk('IEND', const [])]);
    expect(
        () => encodePhotoSync(
            Uint8List.sublistView(truncated, 0, truncated.length - 3)),
        throwsA(isA<PhotoEncodeError>()));
  });

  test('a JPEG decoy frame behind an unknown marker is refused', () {
    // 0xcc is not consumed as a plain block by the decoder, so the two
    // parsers could disagree about which SOF0 comes first.
    final source = Uint8List.fromList([
      0xff, 0xd8,
      0xff, 0xcc, 0x00, 0x04, 0x00, 0x00,
      0xff, 0xc0, 0x00, 0x0b, 0x08, 0x00, 0x01, 0x00, 0x01, 0x01,
      0x01, 0x11, 0x00,
      0xff, 0xd9,
    ]);
    expect(() => encodePhotoSync(source), throwsA(isA<PhotoEncodeError>()));
  });

  test('a JPEG standalone marker before the frame is refused', () {
    final source = Uint8List.fromList([
      0xff, 0xd8,
      0xff, 0xd0,
      0xff, 0xc0, 0x00, 0x0b, 0x08, 0x00, 0x01, 0x00, 0x01, 0x01,
      0x01, 0x11, 0x00,
      0xff, 0xd9,
    ]);
    expect(() => encodePhotoSync(source), throwsA(isA<PhotoEncodeError>()));
  });

  test('a JPEG frame with too many or oversampled components is refused', () {
    Uint8List frame(int components, int sampling) => Uint8List.fromList([
          0xff, 0xd8,
          0xff, 0xc0, (8 + 3 * components) >> 8, (8 + 3 * components) & 0xff,
          0x08,
          0x1b, 0x9f, 0x1b, 0x9f, // 7071 x 7071, under the pixel limit
          components,
          for (var i = 0; i < components; i++) ...[i + 1, sampling, 0],
          0xff, 0xd9,
        ]);
    expect(() => encodePhotoSync(frame(255, 0x11)),
        throwsA(isA<PhotoEncodeError>().having(
            (e) => e.message, 'message', 'unsupported image header')));
    expect(() => encodePhotoSync(frame(3, 0xf1)),
        throwsA(isA<PhotoEncodeError>().having(
            (e) => e.message, 'message', 'unsupported image header')));
    expect(() => encodePhotoSync(frame(3, 0x00)),
        throwsA(isA<PhotoEncodeError>().having(
            (e) => e.message, 'message', 'unsupported image header')));
  });

  test('real camera and screenshot files still pass the header walk', () {
    expect(encodePhotoSync(cameraJpeg(64, 48)).width, 64);
    final png = img.encodePng(img.Image(width: 40, height: 30));
    expect(encodePhotoSync(png).width, 40);
  });

  test('the async path runs off the UI isolate and gives the same result',
      () async {
    final source = cameraJpeg(320, 200);
    final photo = await encodePhoto(source);
    expect(photo.jpeg, encodePhotoSync(source).jpeg);
  });
}

/// A PNG stream from [chunks]. The header walk does not check CRCs, and
/// every fixture here must be refused before the decoder would.
Uint8List _png(List<List<int>> chunks) => Uint8List.fromList([
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
      for (final chunk in chunks) ...chunk,
    ]);

List<int> _chunk(String type, List<int> data) => [
      (data.length >> 24) & 0xff,
      (data.length >> 16) & 0xff,
      (data.length >> 8) & 0xff,
      data.length & 0xff,
      ...type.codeUnits,
      ...data,
      0, 0, 0, 0, // CRC
    ];
