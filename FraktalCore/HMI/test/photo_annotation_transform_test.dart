// Select, move, resize and turn drawn items on a field-note photo.
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/photo_annotations.dart';
import 'package:fraktal_hmi/ui/image_editor/annotation_painter.dart';
import 'package:fraktal_hmi/ui/image_editor/annotation_transform.dart';
import 'package:fraktal_hmi/ui/image_editor/photo_editor_controller.dart';

const size = Size(800, 600);

AnnotationShape rect(double l, double t, double r, double b) => AnnotationShape(
    kind: AnnotationKind.rectangle,
    color: AnnotationColor.red,
    points: [AnnotationPoint(l, t), AnnotationPoint(r, b)]);

void main() {
  test('a turn and a label size round-trip, and are left out when unused',
      () {
    final turned = rect(0.1, 0.1, 0.3, 0.2).copyWith(rotation: 0.5);
    final label = AnnotationShape(
        kind: AnnotationKind.text,
        color: AnnotationColor.blue,
        points: const [AnnotationPoint(0.5, 0.5)],
        text: 'Leak',
        scale: 2);
    final back =
        AnnotationLayer.decode(AnnotationLayer([turned, label]).encode())!;
    expect(back.shapes[0].rotation, 0.5);
    expect(back.shapes[1].scale, 2);
    final plain = rect(0.1, 0.1, 0.3, 0.2).toJson();
    expect(plain.containsKey('rotation'), isFalse);
    expect(plain.containsKey('scale'), isFalse);
  });

  test('out-of-range turns and sizes are refused', () {
    expect(rect(0, 0, 1, 1).copyWith(rotation: 4).isValid, isFalse);
    expect(rect(0, 0, 1, 1).copyWith(scale: 2).isValid, isFalse,
        reason: 'only a label has a size factor');
    expect(
        AnnotationShape(
                kind: AnnotationKind.text,
                color: AnnotationColor.blue,
                points: const [AnnotationPoint(0.5, 0.5)],
                text: 'x',
                scale: 50)
            .isValid,
        isFalse);
  });

  test('picking finds the topmost item, also when it is turned', () {
    final layer = AnnotationLayer([
      rect(0.1, 0.1, 0.5, 0.5),
      rect(0.4, 0.4, 0.6, 0.45),
    ]);
    expect(hitTestAnnotation(layer, size, const Offset(400, 255)), 1);
    expect(hitTestAnnotation(layer, size, const Offset(150, 100)), 0);
    expect(hitTestAnnotation(layer, size, const Offset(750, 550)), isNull);
    // The thin bar turned upright covers a point above its unturned box.
    final upright = AnnotationLayer(
        [rect(0.4, 0.49, 0.6, 0.51).copyWith(rotation: math.pi / 2)]);
    expect(hitTestAnnotation(upright, size, const Offset(400, 230)), 0);
    expect(hitTestAnnotation(upright, size, const Offset(460, 300)), isNull);
  });

  test('a move stops at the picture edge without squashing the item', () {
    final moved =
        moveAnnotation(rect(0.7, 0.1, 0.9, 0.2), size, const Offset(400, 0));
    expect(moved.points[0].x, closeTo(0.8, 1e-9));
    expect(moved.points[1].x, closeTo(1.0, 1e-9));
  });

  test('a resize keeps the centre and stops at the edge', () {
    final bigger = resizeAnnotation(rect(0.4, 0.4, 0.6, 0.6), size, 2);
    expect(bigger.points[0].x, closeTo(0.3, 1e-9));
    expect(bigger.points[1].y, closeTo(0.7, 1e-9));
    final capped = resizeAnnotation(rect(0.4, 0.4, 0.6, 0.6), size, 100);
    expect(capped.points[0].x, closeTo(0, 1e-9));
    expect(capped.points[1].x, closeTo(1, 1e-9));
    expect(capped.isValid, isTrue);
  });

  test('a label resizes its text, not its anchor point count', () {
    final label = AnnotationShape(
        kind: AnnotationKind.text,
        color: AnnotationColor.blue,
        points: const [AnnotationPoint(0.4, 0.4)],
        text: 'Check bolt');
    final before = annotationBounds(size, label);
    final after = resizeAnnotation(label, size, 2);
    expect(after.scale, 2);
    expect(annotationBounds(size, after).center.dx,
        closeTo(before.center.dx, before.width * 0.1));
    expect(after.isValid, isTrue);
  });

  test('a turn snaps to a quarter turn within 5 degrees', () {
    final s = rect(0.1, 0.1, 0.2, 0.2);
    expect(rotateAnnotation(s, math.pi / 2 + 0.05).rotation, math.pi / 2);
    expect(rotateAnnotation(s, 0.3).rotation, 0.3);
    expect(rotateAnnotation(s, 2 * math.pi + 0.3).rotation, closeTo(0.3, 1e-9));
  });

  test('editing a selected item is one undoable step; delete too', () {
    final c = PhotoEditorController(
        layer: AnnotationLayer([rect(0.1, 0.1, 0.2, 0.2)]));
    c.selectTool(PhotoEditorTool.select);
    c.selectShape(0);
    c.selectColor(AnnotationColor.green);
    expect(c.layer.shapes.single.color, AnnotationColor.green);
    expect(c.replaceShape(0, c.selectedShape!.copyWith(rotation: 1)), isTrue);
    c.undo();
    expect(c.layer.shapes.single.rotation, 0);
    expect(c.selected, isNull, reason: 'undo drops the selection');
    c.selectShape(0);
    expect(c.deleteSelected(), isTrue);
    expect(c.layer.isEmpty, isTrue);
    c.undo();
    expect(c.layer.shapes, hasLength(1));
  });

  test('choosing a drawing tool drops the selection', () {
    final c = PhotoEditorController(
        layer: AnnotationLayer([rect(0.1, 0.1, 0.2, 0.2)]));
    c.selectTool(PhotoEditorTool.select);
    c.selectShape(0);
    c.selectTool(PhotoEditorTool.pen);
    expect(c.selected, isNull);
  });
}
