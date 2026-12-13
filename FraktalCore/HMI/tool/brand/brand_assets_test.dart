// Renders the HMI's app icons for every platform and the Fraktal wallpapers
// from the brand's own artwork (lib/ui/fraktal_logo.dart, which is the
// website brand package's logo.svg): one source, nothing hand-drawn per size.
//
//   flutter test tool/brand/brand_assets_test.dart
//
// Icons are written into the platform folders (android, ios, linux, web,
// windows)
// and committed. Wallpapers go to build/brand/wallpapers, or to the folder
// named by FRAKTAL_BRAND_WALLPAPERS; they are a deliverable, not a source.
// Not part of the normal suite (it lives under tool/).
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/ui/fraktal_logo.dart';
import 'package:image/image.dart' as img;

// Brand tokens (packages/brand/tokens.css).
const navy = Color(0xFF10232F);
const navyDeep = Color(0xFF0A1720);
const teal = Color(0xFF65DED2);
const markLight = Color(0xFF7EEBDF);
const markDeep = Color(0xFF4DBDB3);
const wordmarkOnNavy = Color(0xFFEAF4F6);

/// The mark's six cells on a 12-unit pitch in a 32-unit box.
const cells = [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (0, 2)];

/// Paints the mark into [box] (square) with the brand's lit gradient.
void paintMark(Canvas canvas, Rect box, {Color? flat}) {
  final unit = box.width / 32;
  final paint = Paint()
    ..shader = flat == null
        ? const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [markLight, markDeep],
          ).createShader(box)
        : null
    ..color = flat ?? const Color(0xFFFFFFFF);
  for (final (column, row) in cells) {
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromLTWH(box.left + column * 12 * unit,
                box.top + row * 12 * unit, 8 * unit, 8 * unit),
            Radius.circular(1.25 * unit)),
        paint);
  }
}

enum Shape { square, rounded, transparent }

/// An app icon of [px] pixels: the mark, [markShare] of the side, on navy.
void paintIcon(Canvas canvas, double px,
    {Shape shape = Shape.rounded, double markShare = 0.56}) {
  final full = Rect.fromLTWH(0, 0, px, px);
  if (shape != Shape.transparent) {
    final bg = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [navy, navyDeep],
      ).createShader(full);
    if (shape == Shape.square) {
      canvas.drawRect(full, bg);
    } else {
      canvas.drawRRect(
          RRect.fromRectAndRadius(full, Radius.circular(px * 0.22)), bg);
    }
  }
  final side = px * markShare;
  paintMark(canvas, Rect.fromCenter(center: full.center, width: side, height: side));
}

/// The wallpaper: navy, a faint recursive mark (each cell is itself the
/// mark), a soft teal glow and the logo.
void paintWallpaper(Canvas canvas, Size size) {
  final full = Offset.zero & size;
  canvas.drawRect(
      full,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [navy, navyDeep],
        ).createShader(full));

  final short = size.shortestSide;
  // The fractal: three levels in the lower right corner, running off the
  // edge, clear of the logo, so it reads as texture rather than a second logo.
  final fractalSide = short * 0.62;
  final origin = Offset(size.width - fractalSide * 0.85,
      size.height - fractalSide * 0.85);
  void fractal(Rect box, int level) {
    final unit = box.width / 32;
    for (final (column, row) in cells) {
      final cell = Rect.fromLTWH(box.left + column * 12 * unit,
          box.top + row * 12 * unit, 8 * unit, 8 * unit);
      if (level == 0) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(cell, Radius.circular(1.25 * unit)),
            Paint()..color = teal.withValues(alpha: 0.075));
      } else {
        // The cell's own outline stays as a faint frame around its children.
        canvas.drawRRect(
            RRect.fromRectAndRadius(cell, Radius.circular(1.25 * unit)),
            Paint()
              ..color = teal.withValues(alpha: 0.05 + 0.02 * (2 - level))
              ..style = PaintingStyle.stroke
              ..strokeWidth = math.max(1.0, short / 900));
        fractal(cell, level - 1);
      }
    }
  }

  fractal(Rect.fromLTWH(origin.dx, origin.dy, fractalSide, fractalSide), 2);

  // The logo, above and left of the fractal, with a soft glow behind the mark.
  final logoWidth = math.min(size.width * 0.46, short * 0.78);
  final logoHeight =
      logoWidth * FraktalLogo.artworkSize.height / FraktalLogo.artworkSize.width;
  final landscape = size.width > size.height;
  final logoBox = Rect.fromCenter(
      center: Offset(size.width * (landscape ? 0.42 : 0.5),
          size.height * (landscape ? 0.40 : 0.38)),
      width: logoWidth,
      height: logoHeight);
  canvas.drawCircle(
      logoBox.centerLeft + Offset(logoHeight / 2, 0),
      logoHeight * 3.2,
      Paint()
        ..shader = RadialGradient(colors: [
          teal.withValues(alpha: 0.16),
          teal.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(
            center: logoBox.centerLeft + Offset(logoHeight / 2, 0),
            radius: logoHeight * 3.2)));
  canvas.save();
  canvas.translate(logoBox.left, logoBox.top);
  const FraktalLogoPainter(wordmark: wordmarkOnNavy)
      .paint(canvas, Size(logoWidth, logoHeight));
  canvas.restore();
}

Future<img.Image> render(int width, int height,
    void Function(Canvas canvas, Size size) paint) async {
  final recorder = ui.PictureRecorder();
  final size = Size(width.toDouble(), height.toDouble());
  paint(Canvas(recorder, Offset.zero & size), size);
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  final bytes = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  image.dispose();
  return img.Image.fromBytes(
      width: width,
      height: height,
      bytes: bytes!.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba);
}

Future<img.Image> icon(int px,
        {Shape shape = Shape.rounded, double markShare = 0.56}) =>
    render(px, px,
        (c, s) => paintIcon(c, s.width, shape: shape, markShare: markShare));

void writePng(String path, img.Image image, {bool opaque = false}) {
  File(path)
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(
        opaque ? image.convert(numChannels: 3) : image,
        level: 9));
}

void main() {
  test('app icons for every platform', () async {
    // Android: legacy launcher icons, and the adaptive icon's foreground
    // (108 dp layer, mark inside the 66 dp safe zone; the background is the
    // ic_launcher_background colour resource).
    const densities = {
      'mdpi': 1.0,
      'hdpi': 1.5,
      'xhdpi': 2.0,
      'xxhdpi': 3.0,
      'xxxhdpi': 4.0,
    };
    for (final MapEntry(key: d, value: f) in densities.entries) {
      writePng('android/app/src/main/res/mipmap-$d/ic_launcher.png',
          await icon((48 * f).round()));
      writePng('android/app/src/main/res/mipmap-$d/ic_launcher_foreground.png',
          await icon((108 * f).round(),
              shape: Shape.transparent, markShare: 0.40));
    }

    // iOS: full-bleed squares without alpha; the system applies its mask.
    const ios = {
      'Icon-App-20x20@1x.png': 20,
      'Icon-App-20x20@2x.png': 40,
      'Icon-App-20x20@3x.png': 60,
      'Icon-App-29x29@1x.png': 29,
      'Icon-App-29x29@2x.png': 58,
      'Icon-App-29x29@3x.png': 87,
      'Icon-App-40x40@1x.png': 40,
      'Icon-App-40x40@2x.png': 80,
      'Icon-App-40x40@3x.png': 120,
      'Icon-App-60x60@2x.png': 120,
      'Icon-App-60x60@3x.png': 180,
      'Icon-App-76x76@1x.png': 76,
      'Icon-App-76x76@2x.png': 152,
      'Icon-App-83.5x83.5@2x.png': 167,
      'Icon-App-1024x1024@1x.png': 1024,
    };
    for (final MapEntry(key: name, value: px) in ios.entries) {
      writePng('ios/Runner/Assets.xcassets/AppIcon.appiconset/$name',
          await icon(px, shape: Shape.square),
          opaque: true);
    }

    // Web: rounded icons, maskable full-bleed ones (mark inside the 80 %
    // safe circle), and the favicon.
    writePng('web/icons/Icon-192.png', await icon(192));
    writePng('web/icons/Icon-512.png', await icon(512));
    writePng('web/icons/Icon-maskable-192.png',
        await icon(192, shape: Shape.square, markShare: 0.46));
    writePng('web/icons/Icon-maskable-512.png',
        await icon(512, shape: Shape.square, markShare: 0.46));
    writePng('web/favicon.png', await icon(32, markShare: 0.66));

    // Linux: the window icon the GTK runner loads from the bundle's data.
    writePng('linux/runner/resources/app_icon.png', await icon(256));

    // Windows: one .ico with every size the shell asks for.
    final ico = [
      for (final px in const [16, 24, 32, 48, 64, 128, 256])
        await icon(px, markShare: px <= 32 ? 0.66 : 0.56)
    ];
    File('windows/runner/resources/app_icon.ico')
        .writeAsBytesSync(img.IcoEncoder().encodeImages(ico));
  });

  test('wallpapers', () async {
    final out = Platform.environment['FRAKTAL_BRAND_WALLPAPERS'] ??
        'build/brand/wallpapers';
    const sizes = [
      (2560, 1600), // 16:10 tablets
      (1920, 1200), // 16:10 panels and tablets
      (1280, 800), //  10" industrial panels
      (1920, 1080), // 16:9 panels and monitors
      (3840, 2160), // 4K monitors
      (1600, 2560), // tablets held upright
      (1080, 1920), // 9:16 upright panels
    ];
    for (final (w, h) in sizes) {
      writePng('$out/fraktal-wallpaper-${w}x$h.png',
          await render(w, h, paintWallpaper),
          opaque: true);
    }
  });
}
