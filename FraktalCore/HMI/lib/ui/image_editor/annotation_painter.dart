/// Draws an [AnnotationLayer] onto a canvas of any size: the editor's live
/// view and the flattened JPEG use this one function, so what the
/// technician drew is what peers and exports show.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../../content/photo_annotations.dart';

void paintAnnotations(Canvas canvas, Size size, AnnotationLayer layer) {
  for (final shape in layer.shapes) {
    paintAnnotationShape(canvas, size, shape);
  }
}

/// Font size of a text label drawn at [size].
double _fontSize(Size size, AnnotationShape shape) =>
    math.max(8.0, AnnotationLimits.textSize * math.max(size.width, size.height)) *
    shape.scale;

TextPainter _labelPainter(Size size, AnnotationShape shape) => TextPainter(
      text: TextSpan(
        text: shape.text,
        style: TextStyle(
          color: Color(shape.color.argb),
          fontSize: _fontSize(size, shape),
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 4,
    )..layout(
        maxWidth: math.max(1.0, size.width * (1 - shape.points[0].x)));

/// The shape's unturned bounds in pixels of a canvas of [size]: the box a
/// turn is made about, and the box the editor selects, moves and resizes.
Rect annotationBounds(Size size, AnnotationShape shape) {
  if (shape.kind == AnnotationKind.text) {
    final painter = _labelPainter(size, shape);
    final pad = _fontSize(size, shape) * 0.25;
    final o = Offset(shape.points[0].x * size.width, shape.points[0].y * size.height);
    final r = Rect.fromLTWH(o.dx - pad, o.dy - pad, painter.width + pad * 2,
        painter.height + pad * 2);
    painter.dispose();
    return r;
  }
  var left = double.infinity, top = double.infinity;
  var right = -double.infinity, bottom = -double.infinity;
  for (final p in shape.points) {
    left = math.min(left, p.x * size.width);
    right = math.max(right, p.x * size.width);
    top = math.min(top, p.y * size.height);
    bottom = math.max(bottom, p.y * size.height);
  }
  return Rect.fromLTRB(left, top, right, bottom);
}

void paintAnnotationShape(Canvas canvas, Size size, AnnotationShape shape) {
  if (shape.rotation != 0) {
    final c = annotationBounds(size, shape).center;
    canvas
      ..save()
      ..translate(c.dx, c.dy)
      ..rotate(shape.rotation)
      ..translate(-c.dx, -c.dy);
    _paintShape(canvas, size, shape);
    canvas.restore();
  } else {
    _paintShape(canvas, size, shape);
  }
}

void _paintShape(Canvas canvas, Size size, AnnotationShape shape) {
  final longSide = math.max(size.width, size.height);
  final colour = Color(shape.color.argb);
  final stroke = Paint()
    ..color = colour
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1.0, shape.width.fraction * longSide)
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;
  Offset at(AnnotationPoint p) => Offset(p.x * size.width, p.y * size.height);

  switch (shape.kind) {
    case AnnotationKind.pen:
      if (shape.points.length == 1) {
        canvas.drawCircle(at(shape.points.first), stroke.strokeWidth / 2,
            Paint()..color = colour);
        return;
      }
      final path = Path()..moveTo(at(shape.points.first).dx, at(shape.points.first).dy);
      for (final p in shape.points.skip(1)) {
        final o = at(p);
        path.lineTo(o.dx, o.dy);
      }
      canvas.drawPath(path, stroke);
    case AnnotationKind.arrow:
      final tail = at(shape.points[0]);
      final head = at(shape.points[1]);
      canvas.drawLine(tail, head, stroke);
      final angle = math.atan2(head.dy - tail.dy, head.dx - tail.dx);
      final barb = math.max(stroke.strokeWidth * 4, longSide * 0.025);
      for (final side in const [-1, 1]) {
        final a = angle + math.pi + side * math.pi / 7;
        canvas.drawLine(
            head, head + Offset(math.cos(a), math.sin(a)) * barb, stroke);
      }
    case AnnotationKind.rectangle:
      canvas.drawRect(
          Rect.fromPoints(at(shape.points[0]), at(shape.points[1])), stroke);
    case AnnotationKind.ellipse:
      canvas.drawOval(
          Rect.fromPoints(at(shape.points[0]), at(shape.points[1])), stroke);
    case AnnotationKind.text:
      final fontSize = _fontSize(size, shape);
      final painter = _labelPainter(size, shape);
      final origin = at(shape.points[0]);
      final pad = fontSize * 0.25;
      // A label always sits on a background that contrasts with its own
      // colour, so it reads over any part of the photo.
      final background = Paint()
        ..color = shape.color.isLight
            ? const Color(0xB3000000)
            : const Color(0xCCFFFFFF);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(origin.dx - pad, origin.dy - pad,
              painter.width + pad * 2, painter.height + pad * 2),
          Radius.circular(pad),
        ),
        background,
      );
      painter.paint(canvas, origin);
      painter.dispose();
  }
}

/// Renders [base] with [layer] on top at the base's own size.
Future<ui.Image> renderAnnotated(ui.Image base, AnnotationLayer layer) async {
  final recorder = ui.PictureRecorder();
  final size = Size(base.width.toDouble(), base.height.toDouble());
  final canvas = Canvas(recorder, Offset.zero & size);
  canvas.drawImage(base, Offset.zero, Paint()..filterQuality = FilterQuality.none);
  paintAnnotations(canvas, size, layer);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(base.width, base.height);
  } finally {
    picture.dispose();
  }
}
