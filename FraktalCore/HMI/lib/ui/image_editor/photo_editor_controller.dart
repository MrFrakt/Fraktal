/// State of one image-editor session (HMI cluster spec §6.5): the
/// destructive steps taken so far, the annotation layer over their result,
/// and undo/redo over both.
///
/// A crop or a quarter turn changes the frame every later coordinate is
/// measured in, so the annotation layer is moved with it: a shape drawn
/// before a crop stays on the same part of the picture.
library;

import 'package:flutter/foundation.dart';

import '../../content/photo_annotations.dart';
import '../../content/photo_redaction.dart';

enum PhotoEditorTool { select, pen, arrow, rectangle, ellipse, text, crop, blur, pixelate }

/// One undoable state.
@immutable
class PhotoEditorSnapshot {
  const PhotoEditorSnapshot(this.rasterOps, this.layer);
  final List<RasterOp> rasterOps;
  final AnnotationLayer layer;
}

class PhotoEditorController extends ChangeNotifier {
  /// [redactionLocked] is set when an already saved photo is re-opened: its
  /// redaction is part of the stored pixels and only the drawing is edited.
  PhotoEditorController({
    AnnotationLayer? layer,
    this.redactionLocked = false,
  }) : _state = PhotoEditorSnapshot(const [], layer ?? AnnotationLayer.empty);

  final bool redactionLocked;

  /// Undo depth; the oldest step falls off.
  static const int maxUndo = 100;

  PhotoEditorSnapshot _state;
  final List<PhotoEditorSnapshot> _undo = [];
  final List<PhotoEditorSnapshot> _redo = [];

  PhotoEditorTool tool = PhotoEditorTool.pen;
  AnnotationColor color = AnnotationColor.red;
  AnnotationWidth width = AnnotationWidth.medium;

  /// Brush radius of the redaction tools, as a fraction of the long side.
  double brushRadius = 0.04;

  List<RasterOp> get rasterOps => _state.rasterOps;
  AnnotationLayer get layer => _state.layer;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Whether anything was changed since the editor opened.
  bool get dirty => _undo.isNotEmpty;

  List<PhotoEditorTool> get availableTools => [
        for (final t in PhotoEditorTool.values)
          if (!redactionLocked || !_isRaster(t)) t
      ];

  static bool _isRaster(PhotoEditorTool t) =>
      t == PhotoEditorTool.crop ||
      t == PhotoEditorTool.blur ||
      t == PhotoEditorTool.pixelate;

  /// The drawn item picked with the select tool, by index in the layer.
  int? get selected => _selected;
  int? _selected;

  AnnotationShape? get selectedShape {
    final i = _selected;
    return i == null || i >= layer.shapes.length ? null : layer.shapes[i];
  }

  void selectTool(PhotoEditorTool value) {
    if (!availableTools.contains(value)) return;
    tool = value;
    if (value != PhotoEditorTool.select) _selected = null;
    notifyListeners();
  }

  void selectShape(int? index) {
    _selected =
        index != null && index >= 0 && index < layer.shapes.length ? index : null;
    notifyListeners();
  }

  /// Picks the colour for the next shape, and recolours the selected one.
  void selectColor(AnnotationColor value) {
    color = value;
    final s = selectedShape;
    if (s != null && s.color != value) {
      replaceShape(_selected!, s.copyWith(color: value));
    } else {
      notifyListeners();
    }
  }

  /// Picks the width for the next shape, and for the selected one.
  void selectWidth(AnnotationWidth value) {
    width = value;
    final s = selectedShape;
    if (s != null && s.kind != AnnotationKind.text && s.width != value) {
      replaceShape(_selected!, s.copyWith(width: value));
    } else {
      notifyListeners();
    }
  }

  /// Replaces the shape at [index] (moved, resized, turned or recoloured) as
  /// one undoable step. An invalid result is ignored.
  bool replaceShape(int index, AnnotationShape shape) {
    if (index < 0 || index >= layer.shapes.length || !shape.isValid) {
      return false;
    }
    _push(PhotoEditorSnapshot(
        _state.rasterOps, _state.layer.replacing(index, shape)));
    return true;
  }

  bool deleteSelected() {
    final i = _selected;
    if (i == null || i >= layer.shapes.length) return false;
    _selected = null;
    _push(PhotoEditorSnapshot(_state.rasterOps, _state.layer.removing(i)));
    return true;
  }

  void _push(PhotoEditorSnapshot next) {
    _undo.add(_state);
    if (_undo.length > maxUndo) _undo.removeAt(0);
    _redo.clear();
    _state = next;
    notifyListeners();
  }

  /// Adds a drawn shape. Invalid shapes (a tap with the arrow tool, empty
  /// text) are ignored, so the layer never holds something it cannot save.
  bool addShape(AnnotationShape shape) {
    if (!shape.isValid) return false;
    if (_state.layer.shapes.length >= AnnotationLimits.maxShapes) return false;
    _push(PhotoEditorSnapshot(_state.rasterOps, _state.layer.adding(shape)));
    return true;
  }

  bool addRedaction(RedactOp op) {
    if (redactionLocked || op.points.isEmpty) return false;
    _push(PhotoEditorSnapshot([..._state.rasterOps, op], _state.layer));
    return true;
  }

  bool crop(CropOp op) {
    if (redactionLocked || !op.isValid) return false;
    _push(PhotoEditorSnapshot(
      [..._state.rasterOps, op],
      _state.layer.mapPoints(
          (p) => cropPoint(p, op.left, op.top, op.right, op.bottom)),
    ));
    return true;
  }

  bool rotateClockwise() {
    if (redactionLocked) return false;
    _push(PhotoEditorSnapshot(
      [..._state.rasterOps, const RotateOp()],
      _state.layer.mapPoints(rotatePointClockwise),
    ));
    return true;
  }

  void undo() {
    if (_undo.isEmpty) return;
    _selected = null;
    _redo.add(_state);
    _state = _undo.removeLast();
    notifyListeners();
  }

  void redo() {
    if (_redo.isEmpty) return;
    _selected = null;
    _undo.add(_state);
    _state = _redo.removeLast();
    notifyListeners();
  }
}
