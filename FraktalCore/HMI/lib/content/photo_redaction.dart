/// The destructive half of the image editor (HMI cluster spec §6.5): crop,
/// clockwise quarter turns, and the blur and pixelate brushes. They are
/// applied to the pixels when a photo is saved; the result is the base image
/// that is stored, and nothing else of the capture is kept.
///
/// Both brushes replace every pixel they touch by a value computed from a
/// whole block of pixels, so the detail under them cannot be recovered from
/// the saved file: pixelate writes each block's mean, blur writes a smoothed
/// field of block means. Neither is a reversible convolution of the
/// original pixels.
///
/// Pure Dart over `package:image`, so it runs off the UI isolate and in
/// plain unit tests.
library;

import 'dart:math' as math;

import 'package:image/image.dart' as img;

import 'photo_annotations.dart' show AnnotationLimits, AnnotationPoint;
import 'photo_pixels.dart';

enum RedactionKind { blur, pixelate }

/// One destructive step, in the coordinates of the image as it was when the
/// step was taken (fractions 0..1).
sealed class RasterOp {
  const RasterOp();
}

class CropOp extends RasterOp {
  const CropOp(this.left, this.top, this.right, this.bottom);
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// A crop smaller than this fraction of a side is refused by the editor.
  static const double minFraction = 0.05;

  bool get isValid =>
      left >= 0 &&
      top >= 0 &&
      right <= 1 &&
      bottom <= 1 &&
      right - left >= minFraction &&
      bottom - top >= minFraction;
}

class RotateOp extends RasterOp {
  const RotateOp();
}

/// A brush stroke: every pixel within [radius] (a fraction of the long
/// side) of the polyline through [points] is redacted.
class RedactOp extends RasterOp {
  RedactOp(this.kind, List<AnnotationPoint> points, this.radius)
      : points = List.unmodifiable(points);
  final RedactionKind kind;
  final List<AnnotationPoint> points;
  final double radius;

  static const double minRadius = 0.01;
  static const double maxRadius = 0.2;

  /// A finite radius and at most [AnnotationLimits.maxPointsPerStroke]
  /// points, each a finite fraction 0..1. Anything else is refused: a NaN
  /// slips through `clamp`, and a huge coordinate makes the stroke walk
  /// effectively unbounded.
  bool get isValid =>
      radius.isFinite &&
      radius > 0 &&
      points.isNotEmpty &&
      points.length <= AnnotationLimits.maxPointsPerStroke &&
      points.every((p) => _unit(p.x) && _unit(p.y));

  static bool _unit(double v) => v.isFinite && v >= 0 && v <= 1;
}

abstract final class RedactionTuning {
  /// Block side as a fraction of the long side, with a floor in pixels, for
  /// the pixelate brush. At 1920 px that is a 48 px block: a face becomes a
  /// handful of tiles.
  static const double pixelateBlockFraction = 1 / 40;
  static const int pixelateMinBlock = 12;

  /// The blur brush averages over larger blocks and then smooths between
  /// them, so it reads as a blur and keeps no more detail than pixelate.
  static const double blurBlockFraction = 1 / 30;
  static const int blurMinBlock = 16;
}

/// Applies [ops] in order and returns the result; [source] is not modified.
img.Image applyRasterOps(img.Image source, List<RasterOp> ops) {
  var image = opaqueRgbCopy(source);
  for (final op in ops) {
    switch (op) {
      case CropOp():
        if (!op.isValid) throw ArgumentError('crop out of bounds');
        final x = (op.left * image.width).round();
        final y = (op.top * image.height).round();
        final w = math.max(1, (op.right * image.width).round() - x);
        final h = math.max(1, (op.bottom * image.height).round() - y);
        image = img.copyCrop(image, x: x, y: y, width: w, height: h);
      case RotateOp():
        image = img.copyRotate(image, angle: 90);
      case RedactOp():
        // Fail closed: a redaction that cannot be applied must not produce a
        // picture that silently lacks it.
        if (!op.isValid) throw ArgumentError('redaction out of bounds');
        _redact(image, op);
    }
  }
  return image;
}

void _redact(img.Image image, RedactOp op) {
  if (op.points.isEmpty) return;
  final longSide = math.max(image.width, image.height);
  final radius = op.radius.clamp(RedactOp.minRadius, RedactOp.maxRadius) *
      longSide;
  final block = op.kind == RedactionKind.pixelate
      ? math.max(RedactionTuning.pixelateMinBlock,
          (longSide * RedactionTuning.pixelateBlockFraction).round())
      : math.max(RedactionTuning.blurMinBlock,
          (longSide * RedactionTuning.blurBlockFraction).round());
  final cols = (image.width + block - 1) ~/ block;
  final rows = (image.height + block - 1) ~/ block;

  // Which blocks the brush touches: a block is redacted whole, so a stroke
  // never leaves a sharp sliver of a face at its edge.
  final touched = List<bool>.filled(cols * rows, false);
  final pts = [
    for (final p in op.points) (p.x * image.width, p.y * image.height)
  ];
  void mark(double cx, double cy) {
    final c0 = ((cx - radius) / block).floor().clamp(0, cols - 1);
    final c1 = ((cx + radius) / block).floor().clamp(0, cols - 1);
    final r0 = ((cy - radius) / block).floor().clamp(0, rows - 1);
    final r1 = ((cy + radius) / block).floor().clamp(0, rows - 1);
    for (var r = r0; r <= r1; r++) {
      for (var c = c0; c <= c1; c++) {
        // Nearest point of the block to the brush centre.
        final nx = cx.clamp(c * block.toDouble(), (c + 1) * block.toDouble());
        final ny = cy.clamp(r * block.toDouble(), (r + 1) * block.toDouble());
        final dx = nx - cx;
        final dy = ny - cy;
        if (dx * dx + dy * dy <= radius * radius) touched[r * cols + c] = true;
      }
    }
  }

  mark(pts.first.$1, pts.first.$2);
  for (var i = 1; i < pts.length; i++) {
    final (x0, y0) = pts[i - 1];
    final (x1, y1) = pts[i];
    final length = math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
    final steps = math.max(1, (length / (block / 2)).ceil());
    for (var s = 1; s <= steps; s++) {
      final t = s / steps;
      mark(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t);
    }
  }

  // Block means of the touched blocks (and their neighbours, for the blur).
  final means = List<(double, double, double)?>.filled(cols * rows, null);
  (double, double, double) meanOf(int c, int r) {
    final i = r * cols + c;
    final known = means[i];
    if (known != null) return known;
    var sr = 0.0, sg = 0.0, sb = 0.0;
    var n = 0;
    final x1 = math.min(image.width, (c + 1) * block);
    final y1 = math.min(image.height, (r + 1) * block);
    for (var y = r * block; y < y1; y++) {
      for (var x = c * block; x < x1; x++) {
        final p = image.getPixel(x, y);
        sr += p.r;
        sg += p.g;
        sb += p.b;
        n++;
      }
    }
    final m = (sr / n, sg / n, sb / n);
    means[i] = m;
    return m;
  }

  // Compute every mean before writing, so a written block never feeds a
  // neighbour's mean.
  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      if (!touched[r * cols + c]) continue;
      if (op.kind == RedactionKind.blur) {
        for (var dr = -1; dr <= 1; dr++) {
          for (var dc = -1; dc <= 1; dc++) {
            final rr = r + dr;
            final cc = c + dc;
            if (rr >= 0 && rr < rows && cc >= 0 && cc < cols) meanOf(cc, rr);
          }
        }
      } else {
        meanOf(c, r);
      }
    }
  }

  for (var r = 0; r < rows; r++) {
    for (var c = 0; c < cols; c++) {
      if (!touched[r * cols + c]) continue;
      final x1 = math.min(image.width, (c + 1) * block);
      final y1 = math.min(image.height, (r + 1) * block);
      for (var y = r * block; y < y1; y++) {
        for (var x = c * block; x < x1; x++) {
          final (vr, vg, vb) = op.kind == RedactionKind.pixelate
              ? means[r * cols + c]!
              : _smoothed(means, cols, rows, block, x, y);
          image.setPixelRgb(x, y, vr.round(), vg.round(), vb.round());
        }
      }
    }
  }
}

/// Bilinear interpolation between the means of the neighbouring blocks'
/// centres: a smooth field that depends only on block means.
(double, double, double) _smoothed(List<(double, double, double)?> means,
    int cols, int rows, int block, int x, int y) {
  final fx = (x + 0.5) / block - 0.5;
  final fy = (y + 0.5) / block - 0.5;
  final c0 = fx.floor().clamp(0, cols - 1);
  final r0 = fy.floor().clamp(0, rows - 1);
  final c1 = math.min(cols - 1, c0 + 1);
  final r1 = math.min(rows - 1, r0 + 1);
  final tx = (fx - c0).clamp(0.0, 1.0);
  final ty = (fy - r0).clamp(0.0, 1.0);
  final home = means[r0 * cols + c0]!;
  (double, double, double) at(int c, int r) => means[r * cols + c] ?? home;
  final a = at(c0, r0), b = at(c1, r0), c = at(c0, r1), d = at(c1, r1);
  double lerp(double p, double q, double t) => p + (q - p) * t;
  return (
    lerp(lerp(a.$1, b.$1, tx), lerp(c.$1, d.$1, tx), ty),
    lerp(lerp(a.$2, b.$2, tx), lerp(c.$2, d.$2, tx), ty),
    lerp(lerp(a.$3, b.$3, tx), lerp(c.$3, d.$3, tx), ty),
  );
}
