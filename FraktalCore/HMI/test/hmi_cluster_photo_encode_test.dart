import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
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

  test('the async path runs off the UI isolate and gives the same result',
      () async {
    final source = cameraJpeg(320, 200);
    final photo = await encodePhoto(source);
    expect(photo.jpeg, encodePhotoSync(source).jpeg);
  });
}
