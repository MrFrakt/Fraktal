/// Picking, moving, resizing and turning drawn items in the photo editor
/// (HMI cluster spec §6.5). Pure geometry over [annotationBounds], so the box
/// an item is picked by is the box it is painted and turned about.
///
/// Positions are pixels of the displayed image ([size]); results are written
/// back as fractions. Every result stays a valid shape: a move or resize
/// stops at the picture's edge instead of squashing the item against it.
library;

import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../content/photo_annotations.dart';
import 'annotation_painter.dart';

/// Distance of the turn handle above an item's box, in pixels.
const double kRotateHandleGap = 36;

/// Touch radius of a handle, in pixels.
const double kHandleRadius = 22;

/// [p] turned by [angle] radians (clockwise on screen) about [c].
Offset rotateAround(Offset p, Offset c, double angle) {
  final d = p - c;
  final cos = math.cos(angle), sin = math.sin(angle);
  return c + Offset(d.dx * cos - d.dy * sin, d.dx * sin + d.dy * cos);
}

/// Where the handles of [shape] sit on screen.
class AnnotationHandles {
  AnnotationHandles._(this.bounds, this.rotation, this.corners, this.resize,
      this.rotate);

  factory AnnotationHandles.of(Size size, AnnotationShape shape) {
    final b = annotationBounds(size, shape).inflate(6);
    final c = b.center;
    Offset turn(Offset p) => rotateAround(p, c, shape.rotation);
    return AnnotationHandles._(
      b,
      shape.rotation,
      [b.topLeft, b.topRight, b.bottomRight, b.bottomLeft].map(turn).toList(),
      turn(b.bottomRight),
      turn(Offset(c.dx, b.top - kRotateHandleGap)),
    );
  }

  /// The unturned box, slightly larger than the item.
  final Rect bounds;
  final double rotation;

  /// The box's corners as drawn, clockwise from the top left.
  final List<Offset> corners;
  final Offset resize;
  final Offset rotate;

  Offset get center => bounds.center;

  /// Whether [p] (screen) lies inside the turned box, with [slop] pixels of
  /// tolerance.
  bool contains(Offset p, {double slop = 0}) => bounds
      .inflate(slop)
      .contains(rotateAround(p, center, -rotation));
}

/// The topmost item of [layer] under [p], if any.
int? hitTestAnnotation(AnnotationLayer layer, Size size, Offset p) {
  for (var i = layer.shapes.length - 1; i >= 0; i--) {
    final shape = layer.shapes[i];
    final slop = math.max(12.0,
        shape.width.fraction * math.max(size.width, size.height));
    if (AnnotationHandles.of(size, shape).contains(p, slop: slop)) return i;
  }
  return null;
}

(double, double, double, double) _extent(AnnotationShape shape) {
  var minX = 1.0, minY = 1.0, maxX = 0.0, maxY = 0.0;
  for (final p in shape.points) {
    minX = math.min(minX, p.x);
    maxX = math.max(maxX, p.x);
    minY = math.min(minY, p.y);
    maxY = math.max(maxY, p.y);
  }
  return (minX, minY, maxX, maxY);
}

/// [shape] moved by [delta] pixels, stopping at the picture's edge.
AnnotationShape moveAnnotation(
    AnnotationShape shape, Size size, Offset delta) {
  final (minX, minY, maxX, maxY) = _extent(shape);
  final dx = (delta.dx / size.width).clamp(-minX, 1 - maxX).toDouble();
  final dy = (delta.dy / size.height).clamp(-minY, 1 - maxY).toDouble();
  return shape.copyWith(points: [
    for (final p in shape.points) AnnotationPoint(p.x + dx, p.y + dy)
  ]);
}

/// [shape] scaled by [factor] about the centre of its box. A label changes
/// its text size; anything else its points, stopping at the picture's edge.
AnnotationShape resizeAnnotation(
    AnnotationShape shape, Size size, double factor) {
  final c = annotationBounds(size, shape).center;
  final cx = c.dx / size.width, cy = c.dy / size.height;
  if (shape.kind == AnnotationKind.text) {
    final scale = (shape.scale * factor)
        .clamp(AnnotationLimits.minTextScale, AnnotationLimits.maxTextScale)
        .toDouble();
    final f = scale / shape.scale;
    final a = shape.points.first;
    return shape.copyWith(scale: scale, points: [
      AnnotationPoint((cx + (a.x - cx) * f).clamp(0.0, 1.0).toDouble(),
          (cy + (a.y - cy) * f).clamp(0.0, 1.0).toDouble()),
    ]);
  }
  var f = factor.isFinite ? math.max(0.05, factor) : 1.0;
  for (final p in shape.points) {
    for (final (d, center) in [(p.x - cx, cx), (p.y - cy, cy)]) {
      if (d > 1e-9) f = math.min(f, (1 - center) / d);
      if (d < -1e-9) f = math.min(f, -center / d);
    }
  }
  return shape.copyWith(points: [
    for (final p in shape.points)
      AnnotationPoint((cx + (p.x - cx) * f).clamp(0.0, 1.0).toDouble(),
          (cy + (p.y - cy) * f).clamp(0.0, 1.0).toDouble()),
  ]);
}

/// [shape] turned to [angle] radians, snapped to the nearest quarter turn
/// within 5 degrees so an item is easily put back straight.
AnnotationShape rotateAnnotation(AnnotationShape shape, double angle) {
  var a = math.atan2(math.sin(angle), math.cos(angle));
  const snap = 5 * math.pi / 180;
  for (final q in const [-math.pi, -math.pi / 2, 0.0, math.pi / 2, math.pi]) {
    if ((a - q).abs() < snap) a = q == -math.pi ? math.pi : q;
  }
  return shape.copyWith(rotation: a);
}
