/// Full-screen, touch-first photo editor (HMI cluster spec §6.5): pen with
/// a palette and three widths, arrow, rectangle, ellipse, text label, crop,
/// rotate, blur and pixelate brushes, undo, redo, cancel and save. The select
/// tool picks a drawn item to drag, resize (corner handle), turn (top
/// handle), recolour or delete.
///
/// The screen only edits a description of the change; the pixels are
/// changed once, when the photo is saved ([saveEditedPhoto]). The preview of
/// the destructive steps is computed from a reduced copy of the capture.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart'
    show Uint8List, compute, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import '../../content/photo_annotations.dart';
import '../../content/photo_encode.dart';
import '../../content/photo_pixels.dart';
import '../../content/photo_redaction.dart';
import '../../localization/localized_text.dart';
import '../app_theme.dart' show foregroundOn;
import '../touch_text_field.dart';
import 'annotation_painter.dart';
import 'annotation_transform.dart';
import 'photo_edit_save.dart';
import 'photo_editor_controller.dart';

/// Long side of the preview the destructive steps are drawn on.
const int _previewLongSide = 1280;

/// Opens the editor over [source] (a decoded capture) and returns the saved
/// result, or null when the technician cancels. For an already saved photo
/// pass its stored base as [existingBase] and its [layer]: the redaction is
/// then locked and only the drawing is edited.
Future<EditedPhoto?> openPhotoEditor(
  BuildContext context, {
  img.Image? source,
  EncodedPhoto? existingBase,
  AnnotationLayer? layer,
}) {
  return Navigator.of(context).push<EditedPhoto>(MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => PhotoEditorScreen(
      source: source,
      existingBase: existingBase,
      layer: layer,
    ),
  ));
}

class PhotoEditorScreen extends StatefulWidget {
  const PhotoEditorScreen({
    super.key,
    this.source,
    this.existingBase,
    this.layer,
    @visibleForTesting this.previewRenderer,
  }) : assert((source == null) != (existingBase == null));

  final img.Image? source;
  final EncodedPhoto? existingBase;
  final AnnotationLayer? layer;
  final Future<Uint8List> Function(img.Image, List<RasterOp>)? previewRenderer;

  @override
  State<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

img.Image _previewOf(img.Image source) {
  source = opaqueRgbCopy(source);
  final (w, h) =
      fitLongSide(source.width, source.height, _previewLongSide);
  return w == source.width && h == source.height
      ? source
      : img.copyResize(source,
          width: w, height: h, interpolation: img.Interpolation.average);
}

Uint8List _previewRgba((img.Image, List<RasterOp>) args) {
  final out = applyRasterOps(args.$1, args.$2);
  return Uint8List.fromList(out
      .convert(numChannels: 4, alpha: 255)
      .getBytes(order: img.ChannelOrder.rgba));
}

(int, int) _sizeAfter(int w, int h, List<RasterOp> ops) {
  var width = w, height = h;
  for (final op in ops) {
    switch (op) {
      case CropOp():
        final x = (op.left * width).round();
        final y = (op.top * height).round();
        final cw = math.max(1, (op.right * width).round() - x);
        final ch = math.max(1, (op.bottom * height).round() - y);
        width = cw;
        height = ch;
      case RotateOp():
        final t = width;
        width = height;
        height = t;
      case RedactOp():
        break;
    }
  }
  return (width, height);
}

class _PhotoEditorScreenState extends State<PhotoEditorScreen> {
  late final PhotoEditorController _controller = PhotoEditorController(
    layer: widget.layer,
    redactionLocked: widget.existingBase != null,
  );

  img.Image? _previewSource;
  ui.Image? _preview;
  List<RasterOp>? _previewOps;
  List<RasterOp>? _requestedOps;
  int _previewGeneration = 0;
  bool _saving = false;
  String? _error;
  String? _loadError;

  // In-progress gesture.
  List<AnnotationPoint> _drag = [];
  CropOp? _pendingCrop;
  // The tool a pan started with, null when no pan is in progress. A tool
  // switched mid-gesture, or a pointer the platform cancels, drops the
  // gesture instead of committing it under the wrong tool.
  PhotoEditorTool? _gestureTool;
  bool _panCancelled = false;
  // The crop that was pending when this pan started: a dropped gesture
  // (or a tap, which reaches the pan recognizer as a zero-length pan)
  // leaves it as it was.
  CropOp? _cropBeforeGesture;

  // In-progress select-tool gesture: the item as it was, and as it is now.
  _Grab? _grab;
  Offset _grabStart = Offset.zero;
  AnnotationShape? _grabOrigin;
  AnnotationShape? _editing;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_changed);
    unawaited(_loadPreview());
  }

  @override
  void dispose() {
    _controller.removeListener(_changed);
    _controller.dispose();
    _preview?.dispose();
    super.dispose();
  }

  void _changed() {
    // A pending crop is in the coordinates of the pixels it was drawn on and
    // belongs to the crop tool: any edit, undo, redo, rotate or tool change
    // invalidates it.
    _pendingCrop = null;
    final ops = _controller.rasterOps;
    if (!identical(_requestedOps, ops)) {
      if (identical(_previewOps, ops)) {
        // Undo returned to the pixels already on screen while a newer render
        // was in flight. Invalidate that render instead of skipping the change.
        _previewGeneration++;
        _requestedOps = ops;
      } else {
        unawaited(_renderPreview());
      }
    }
    setState(() {});
  }

  Future<void> _loadPreview() async {
    final source = widget.source;
    try {
      final preview = source != null
          ? await compute(_previewOf, source)
          : await compute(
              decodePhotoForEditingSync, widget.existingBase!.jpeg);
      if (!mounted) return;
      _previewSource = preview;
    } on Object catch (error) {
      _failPreview(error);
      return;
    }
    await _renderPreview();
  }

  /// A failed render leaves no picture on screen: the stale one would not
  /// show the edit the operator just made, and Save would ship pixels they
  /// never saw. The canvas shows the error instead and Save is disabled
  /// until an undo (or any further edit) renders again.
  void _failPreview(Object error) {
    if (!mounted) return;
    setState(() {
      _preview?.dispose();
      _preview = null;
      _previewOps = null;
      _requestedOps = null;
      _loadError = error is PhotoEncodeError ? error.message : '$error';
    });
  }

  Future<void> _renderPreview() async {
    final source = _previewSource;
    if (source == null) return;
    final ops = _controller.rasterOps;
    _requestedOps = ops;
    final generation = ++_previewGeneration;
    final render = widget.previewRenderer;
    final ui.Image image;
    try {
      final rgba = render == null
          ? await compute(_previewRgba, (source, ops))
          : await render(source, ops);
      final (w, h) = _sizeAfter(source.width, source.height, ops);
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(
          rgba, w, h, ui.PixelFormat.rgba8888, completer.complete);
      image = await completer.future;
    } on Object catch (error) {
      if (generation == _previewGeneration) _failPreview(error);
      return;
    }
    if (!mounted || generation != _previewGeneration) {
      image.dispose();
      return;
    }
    setState(() {
      _preview?.dispose();
      _preview = image;
      _previewOps = ops;
      _loadError = null;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await saveEditedPhoto(
        source: widget.source,
        existingBase: widget.existingBase,
        rasterOps: _controller.rasterOps,
        layer: _controller.layer,
      );
      if (mounted) Navigator.of(context).pop(result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is PhotoEncodeError ? error.message : '$error';
      });
    }
  }

  Future<void> _cancel() async {
    if (_controller.dirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const LText('std.photo.discardTitle'),
          content: const LText(
              'std.photo.discardHelp'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const LText('std.photo.keepEditing')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const LText('std.common.discard')),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  Future<void> _addText(AnnotationPoint at) async {
    final controller = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LText('std.photo.textLabel'),
        content: SizedBox(
          width: 420,
          child: TouchTextField(
            controller: controller,
            autofocus: true,
            maxLength: AnnotationLimits.maxTextLength,
            maxLines: 3,
            onSubmitted: (v) => Navigator.pop(context, v),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const LText('std.common.cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const LText('std.common.add')),
        ],
      ),
    );
    controller.dispose();
    // The dialog awaited: the editor may have been closed, or a save begun.
    if (!mounted || _saving) return;
    if (text == null || text.trim().isEmpty) return;
    _controller.addShape(AnnotationShape(
      kind: AnnotationKind.text,
      color: _controller.color,
      points: [at],
      text: text.trim(),
    ));
  }

  // --- gestures, in fractions of the displayed image -----------------------

  AnnotationPoint _toImage(Offset local, Rect imageRect) => AnnotationPoint(
        ((local.dx - imageRect.left) / imageRect.width).clamp(0.0, 1.0),
        ((local.dy - imageRect.top) / imageRect.height).clamp(0.0, 1.0),
      );

  void _onSelectTap(Offset local, Rect rect) {
    _controller.selectShape(hitTestAnnotation(
        _controller.layer, rect.size, local - rect.topLeft));
  }

  void _onSelectStart(Offset local, Rect rect) {
    final c = _controller;
    final p = local - rect.topLeft;
    var shape = c.selectedShape;
    _grab = null;
    if (shape != null) {
      final h = AnnotationHandles.of(rect.size, shape);
      if ((p - h.rotate).distance <= kHandleRadius) {
        _grab = _Grab.rotate;
      } else if ((p - h.resize).distance <= kHandleRadius) {
        _grab = _Grab.resize;
      } else if (h.contains(p, slop: 8)) {
        _grab = _Grab.move;
      }
    }
    if (_grab == null) {
      final hit = hitTestAnnotation(c.layer, rect.size, p);
      c.selectShape(hit);
      shape = c.selectedShape;
      if (shape == null) return;
      _grab = _Grab.move;
    }
    _grabStart = p;
    _grabOrigin = shape;
    _editing = shape;
    setState(() {});
  }

  void _onSelectUpdate(Offset local, Rect rect) {
    final origin = _grabOrigin;
    if (origin == null) return;
    final p = local - rect.topLeft;
    final center = annotationBounds(rect.size, origin).center;
    _editing = switch (_grab!) {
      _Grab.move => moveAnnotation(origin, rect.size, p - _grabStart),
      _Grab.resize => resizeAnnotation(origin, rect.size,
          (p - center).distance / math.max(1.0, (_grabStart - center).distance)),
      _Grab.rotate => rotateAnnotation(
          origin,
          origin.rotation +
              (p - center).direction -
              (_grabStart - center).direction),
    };
    setState(() {});
  }

  void _onSelectEnd() {
    final edited = _editing;
    final index = _controller.selected;
    final changed = edited != null && !identical(edited, _grabOrigin);
    _grab = null;
    _grabOrigin = null;
    _editing = null;
    if (changed && index != null) {
      _controller.replaceShape(index, edited);
    } else {
      setState(() {});
    }
  }

  void _onPanStart(Offset local, Rect rect) {
    _gestureTool = _controller.tool;
    _panCancelled = false;
    if (_controller.tool == PhotoEditorTool.select) {
      return _onSelectStart(local, rect);
    }
    _cropBeforeGesture = _pendingCrop;
    _drag = [_toImage(local, rect)];
    setState(() {});
  }

  void _onPanUpdate(Offset local, Rect rect) {
    if (_gestureTool != _controller.tool) return _dropGesture();
    if (_controller.tool == PhotoEditorTool.select) {
      return _onSelectUpdate(local, rect);
    }
    final p = _toImage(local, rect);
    final tool = _controller.tool;
    if (tool == PhotoEditorTool.pen ||
        tool == PhotoEditorTool.blur ||
        tool == PhotoEditorTool.pixelate) {
      if (_drag.length < AnnotationLimits.maxPointsPerStroke) _drag.add(p);
    } else {
      _drag = [_drag.first, p];
    }
    if (tool == PhotoEditorTool.crop && _drag.length == 2) {
      final a = _drag[0], b = _drag[1];
      _pendingCrop = CropOp(math.min(a.x, b.x), math.min(a.y, b.y),
          math.max(a.x, b.x), math.max(a.y, b.y));
    }
    setState(() {});
  }

  /// The recognizer lost the arena before a pan started (a tap, say): no
  /// stroke exists yet, and a crop already drawn stays pending.
  void _onPanCancel() {
    if (_gestureTool != null) _dropGesture();
  }

  /// A cancelled or invalidated gesture commits nothing: the in-progress
  /// stroke, crop rectangle and grab are dropped.
  void _dropGesture() {
    final cropping = _gestureTool == PhotoEditorTool.crop;
    _gestureTool = null;
    _panCancelled = false;
    _drag = [];
    // A tool change has already invalidated the crop (see _changed).
    if (cropping) {
      _pendingCrop =
          _controller.tool == PhotoEditorTool.crop ? _cropBeforeGesture : null;
    }
    _grab = null;
    _grabOrigin = null;
    _editing = null;
    if (mounted) setState(() {});
  }

  void _onPanEnd() {
    // Once a pan has started, Flutter routes a platform pointer cancel to
    // onPanEnd, not onPanCancel; the Listener records it.
    if (_panCancelled || _gestureTool != _controller.tool) {
      return _dropGesture();
    }
    _gestureTool = null;
    if (_controller.tool == PhotoEditorTool.select) return _onSelectEnd();
    final points = _drag;
    _drag = [];
    switch (_controller.tool) {
      case PhotoEditorTool.pen:
        _controller.addShape(AnnotationShape(
            kind: AnnotationKind.pen,
            color: _controller.color,
            width: _controller.width,
            points: points));
      case PhotoEditorTool.arrow:
      case PhotoEditorTool.rectangle:
      case PhotoEditorTool.ellipse:
        if (points.length == 2 && points[0] != points[1]) {
          _controller.addShape(AnnotationShape(
            kind: switch (_controller.tool) {
              PhotoEditorTool.arrow => AnnotationKind.arrow,
              PhotoEditorTool.rectangle => AnnotationKind.rectangle,
              _ => AnnotationKind.ellipse,
            },
            color: _controller.color,
            width: _controller.width,
            points: points,
          ));
        }
      case PhotoEditorTool.blur:
      case PhotoEditorTool.pixelate:
        _controller.addRedaction(RedactOp(
          _controller.tool == PhotoEditorTool.blur
              ? RedactionKind.blur
              : RedactionKind.pixelate,
          points,
          _controller.brushRadius,
        ));
      case PhotoEditorTool.select:
      case PhotoEditorTool.crop:
      case PhotoEditorTool.text:
        break;
    }
    setState(() {});
  }

  // --- layout ---------------------------------------------------------------

  static IconData _icon(PhotoEditorTool t) => switch (t) {
        PhotoEditorTool.select => Icons.open_with,
        PhotoEditorTool.pen => Icons.edit,
        PhotoEditorTool.arrow => Icons.arrow_outward,
        PhotoEditorTool.rectangle => Icons.crop_square,
        PhotoEditorTool.ellipse => Icons.circle_outlined,
        PhotoEditorTool.text => Icons.title,
        PhotoEditorTool.crop => Icons.crop,
        PhotoEditorTool.blur => Icons.blur_on,
        PhotoEditorTool.pixelate => Icons.grid_on,
      };

  static String _label(PhotoEditorTool t) => switch (t) {
        PhotoEditorTool.select => 'std.photo.select',
        PhotoEditorTool.pen => 'std.photo.pen',
        PhotoEditorTool.arrow => 'std.photo.arrow',
        PhotoEditorTool.rectangle => 'std.module.shape.rectangle',
        PhotoEditorTool.ellipse => 'std.module.shape.ellipse',
        PhotoEditorTool.text => 'std.photo.text',
        PhotoEditorTool.crop => 'std.photo.crop',
        PhotoEditorTool.blur => 'std.photo.blur',
        PhotoEditorTool.pixelate => 'std.photo.pixelate',
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final c = _controller;
    final vector = c.tool != PhotoEditorTool.crop &&
        c.tool != PhotoEditorTool.blur &&
        c.tool != PhotoEditorTool.pixelate;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          key: const Key('photoEditor.cancel'),
          tooltip: context.tr('std.common.cancel'),
          icon: const Icon(Icons.close),
          onPressed: _saving ? null : _cancel,
        ),
        title: LText(c.redactionLocked ? 'std.notes.editDrawing' : 'std.photo.edit'),
        actions: [
          IconButton(
            key: const Key('photoEditor.undo'),
            tooltip: context.tr('std.common.undo'),
            icon: const Icon(Icons.undo),
            onPressed: c.canUndo && !_saving ? c.undo : null,
          ),
          IconButton(
            key: const Key('photoEditor.redo'),
            tooltip: context.tr('std.common.redo'),
            icon: const Icon(Icons.redo),
            onPressed: c.canRedo && !_saving ? c.redo : null,
          ),
          if (!c.redactionLocked)
            IconButton(
              key: const Key('photoEditor.rotate'),
              tooltip: context.tr('std.photo.rotate'),
              icon: const Icon(Icons.rotate_90_degrees_cw),
              onPressed: _saving ? null : c.rotateClockwise,
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: FilledButton.icon(
              key: const Key('photoEditor.save'),
              onPressed: _saving || _preview == null ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.check),
              label: const LText('std.common.save'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          if (!c.redactionLocked)
            Material(
              color: scheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(children: [
                  Icon(Icons.privacy_tip_outlined,
                      color: foregroundOn(context, scheme.secondaryContainer)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LText(
                      'std.photo.redactHelp',
                      style: TextStyle(
                          color:
                              foregroundOn(context, scheme.secondaryContainer)),
                    ),
                  ),
                ]),
              ),
            ),
          if (_error != null)
            Material(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(children: [
                  Icon(Icons.error_outline,
                      color: foregroundOn(context, scheme.errorContainer)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      context.tr('std.photo.saveFailed',
                          {'reason': _error}),
                      style: TextStyle(
                          color: foregroundOn(context, scheme.errorContainer)),
                    ),
                  ),
                ]),
              ),
            ),
          Expanded(child: _canvas(context)),
          if (c.tool == PhotoEditorTool.crop && _pendingCrop != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: FilledButton.icon(
                key: const Key('photoEditor.applyCrop'),
                onPressed: _pendingCrop!.isValid && !_saving
                    ? () {
                        final crop = _pendingCrop!;
                        _pendingCrop = null;
                        c.crop(crop);
                      }
                    : null,
                icon: const Icon(Icons.crop),
                label: const LText('std.photo.applyCrop'),
              ),
            ),
          _optionsBar(context, vector),
          _toolBar(context),
        ],
      ),
    );
  }

  Widget _canvas(BuildContext context) {
    final preview = _preview;
    final loadError = _loadError;
    if (preview == null && loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            context.tr('std.photo.openFailed',
                {'reason': loadError}),
            key: const Key('photoEditor.loadError'),
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    if (preview == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(builder: (context, constraints) {
      final box = Size(constraints.maxWidth, constraints.maxHeight);
      final fitted = applyBoxFit(BoxFit.contain,
          Size(preview.width.toDouble(), preview.height.toDouble()), box);
      final rect = Alignment.center.inscribe(fitted.destination, Offset.zero & box);
      return Listener(
        onPointerCancel: (_) {
          if (_gestureTool != null) _panCancelled = true;
        },
        child: GestureDetector(
        key: const Key('photoEditor.canvas'),
        behavior: HitTestBehavior.opaque,
        onTapUp: _saving
            ? null
            : switch (_controller.tool) {
          PhotoEditorTool.text => (d) =>
              _addText(_toImage(d.localPosition, rect)),
          PhotoEditorTool.select => (d) => _onSelectTap(d.localPosition, rect),
          _ => null,
        },
        onPanStart: _saving ? null : (d) => _onPanStart(d.localPosition, rect),
        onPanUpdate: _saving ? null : (d) => _onPanUpdate(d.localPosition, rect),
        onPanEnd: _saving ? null : (_) => _onPanEnd(),
        onPanCancel: _saving ? null : _onPanCancel,
        child: Stack(children: [
          Positioned.fromRect(
            rect: rect,
            child: RawImage(image: preview, fit: BoxFit.fill),
          ),
          Positioned.fromRect(
            rect: rect,
            child: CustomPaint(
              painter: _OverlayPainter(
                layer: _editing != null && _controller.selected != null
                    ? _controller.layer
                        .replacing(_controller.selected!, _editing!)
                    : _controller.layer,
                selected: _controller.tool == PhotoEditorTool.select
                    ? (_editing ?? _controller.selectedShape)
                    : null,
                drag: _drag,
                tool: _controller.tool,
                color: _controller.color,
                width: _controller.width,
                brushRadius: _controller.brushRadius,
                crop: _pendingCrop,
                highlight: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ]),
      ),
      );
    });
  }

  Widget _optionsBar(BuildContext context, bool vector) {
    final c = _controller;
    if (!vector) {
      if (c.tool == PhotoEditorTool.crop) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(children: [
          const LText('std.photo.brushSize'),
          Expanded(
            child: Slider(
              key: const Key('photoEditor.brushSize'),
              min: RedactOp.minRadius,
              max: 0.12,
              value: c.brushRadius,
              onChanged:
                  _saving ? null : (v) => setState(() => c.brushRadius = v),
            ),
          ),
        ]),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(children: [
        for (final colour in AnnotationColor.values)
          Padding(
            padding: const EdgeInsets.all(4),
            child: Tooltip(
              message: context.tr('std.photo.color.${colour.name}'),
              child: InkResponse(
                key: Key('photoEditor.color.${colour.name}'),
                onTap: _saving ? null : () => c.selectColor(colour),
                radius: 28,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Color(colour.argb),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c.color == colour
                          ? scheme.primary
                          : scheme.outline,
                      width: c.color == colour ? 4 : 1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        const SizedBox(width: 16),
        if (c.tool == PhotoEditorTool.select && c.selectedShape == null)
          LText('std.photo.tapItem',
              style: TextStyle(color: scheme.onSurface)),
        if (c.tool == PhotoEditorTool.select && c.selectedShape != null) ...[
          IconButton.filledTonal(
            key: const Key('photoEditor.deleteSelected'),
            tooltip: context.tr('std.common.delete'),
            icon: const Icon(Icons.delete_outline),
            onPressed: _saving ? null : c.deleteSelected,
          ),
          const SizedBox(width: 16),
        ],
        if (c.tool != PhotoEditorTool.text &&
            !(c.tool == PhotoEditorTool.select &&
                (c.selectedShape == null ||
                    c.selectedShape!.kind == AnnotationKind.text)))
          SegmentedButton<AnnotationWidth>(
            key: const Key('photoEditor.width'),
            segments: [
              for (final w in AnnotationWidth.values)
                ButtonSegment(
                  value: w,
                  icon: Container(
                    width: 24,
                    height: 4.0 + w.index * 4,
                    color: scheme.onSurface,
                  ),
                  tooltip: context.tr('std.photo.width.${w.name}'),
                ),
            ],
            selected: {c.width},
            showSelectedIcon: false,
            onSelectionChanged:
                _saving ? null : (s) => c.selectWidth(s.first),
          ),
      ]),
    );
  }

  Widget _toolBar(BuildContext context) {
    final c = _controller;
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(8),
          child: Row(children: [
            for (final t in c.availableTools)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _ToolButton(
                  key: Key('photoEditor.tool.${t.name}'),
                  icon: _icon(t),
                  label: context.tr(_label(t)),
                  selected: c.tool == t,
                  onPressed: _saving ? null : () => c.selectTool(t),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = selected
        ? foregroundOn(context, scheme.primaryContainer)
        : scheme.onSurface;
    return Material(
      color: selected ? scheme.primaryContainer : Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 72, minHeight: 64),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: fg),
              const SizedBox(height: 4),
              Text(label, style: TextStyle(color: fg, fontSize: 13)),
            ]),
          ),
        ),
      ),
    );
  }
}

enum _Grab { move, resize, rotate }

class _OverlayPainter extends CustomPainter {
  _OverlayPainter({
    required this.layer,
    required this.selected,
    required this.drag,
    required this.tool,
    required this.color,
    required this.width,
    required this.brushRadius,
    required this.crop,
    required this.highlight,
  });

  final AnnotationLayer layer;
  final AnnotationShape? selected;
  final List<AnnotationPoint> drag;
  final PhotoEditorTool tool;
  final AnnotationColor color;
  final AnnotationWidth width;
  final double brushRadius;
  final CropOp? crop;
  final Color highlight;

  @override
  void paint(Canvas canvas, Size size) {
    paintAnnotations(canvas, size, layer);
    if (drag.isNotEmpty) {
      switch (tool) {
        case PhotoEditorTool.pen:
          paintAnnotationShape(
              canvas,
              size,
              AnnotationShape(
                  kind: AnnotationKind.pen,
                  color: color,
                  width: width,
                  points: drag));
        case PhotoEditorTool.arrow:
        case PhotoEditorTool.rectangle:
        case PhotoEditorTool.ellipse:
          if (drag.length == 2) {
            paintAnnotationShape(
                canvas,
                size,
                AnnotationShape(
                  kind: switch (tool) {
                    PhotoEditorTool.arrow => AnnotationKind.arrow,
                    PhotoEditorTool.rectangle => AnnotationKind.rectangle,
                    _ => AnnotationKind.ellipse,
                  },
                  color: color,
                  width: width,
                  points: drag,
                ));
          }
        case PhotoEditorTool.blur:
        case PhotoEditorTool.pixelate:
          final r = brushRadius * math.max(size.width, size.height);
          final paint = Paint()..color = highlight.withValues(alpha: 0.45);
          for (final p in drag) {
            canvas.drawCircle(
                Offset(p.x * size.width, p.y * size.height), r, paint);
          }
        case PhotoEditorTool.select:
        case PhotoEditorTool.crop:
        case PhotoEditorTool.text:
          break;
      }
    }
    final pick = selected;
    if (pick != null) _paintSelection(canvas, size, pick);
    final c = crop;
    if (c != null) {
      final rect = Rect.fromLTRB(c.left * size.width, c.top * size.height,
          c.right * size.width, c.bottom * size.height);
      final shade = Paint()..color = const Color(0x99000000);
      final outside = Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRect(rect);
      canvas.drawPath(outside, shade);
      canvas.drawRect(
          rect,
          Paint()
            ..color = highlight
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3);
    }
  }

  void _paintSelection(Canvas canvas, Size size, AnnotationShape shape) {
    final h = AnnotationHandles.of(size, shape);
    final line = Paint()
      ..color = highlight
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // A dark halo under the outline keeps it visible on a light photo.
    final halo = Paint()
      ..color = const Color(0x80000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    final box = Path()..addPolygon(h.corners, true);
    final topMid = Offset.lerp(h.corners[0], h.corners[1], 0.5)!;
    for (final paint in [halo, line]) {
      canvas
        ..drawPath(box, paint)
        ..drawLine(topMid, h.rotate, paint);
    }
    final fill = Paint()..color = highlight;
    final ring = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final handle in [h.resize, h.rotate]) {
      canvas
        ..drawCircle(handle, 10, fill)
        ..drawCircle(handle, 10, ring);
    }
  }

  @override
  bool shouldRepaint(_OverlayPainter old) => true;
}
