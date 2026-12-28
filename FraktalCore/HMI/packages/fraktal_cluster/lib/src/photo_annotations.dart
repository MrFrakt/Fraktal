/// The editable annotation layer of a field-note photo (HMI cluster spec
/// §6.5): pen strokes, arrows, rectangles, ellipses and text labels, kept as
/// a JSON list over the redacted base image so re-opening a photo edits the
/// drawing, never the redaction.
///
/// Every coordinate is a fraction of the base image (0..1, x of its width, y
/// of its height), so one layer is correct at any display size. Widths and
/// text sizes are fractions of the base image's long side.
///
/// A shape may carry a turn ([AnnotationShape.rotation], radians, clockwise,
/// about the centre of its unturned bounds, measured in pixels) and a label a
/// size factor ([AnnotationShape.scale]). Both are optional members: a shape
/// that was never turned or resized is written exactly as before.
///
/// What the writer produces is exactly what the reader accepts: the same
/// bounds apply on both paths, and the reader drops a malformed layer whole
/// rather than drawing half of it.
library;

import 'dart:convert';
import 'dart:math' as math;

/// A palette of annotation colours. A name, not a literal colour, is stored,
/// so a layer cannot carry an arbitrary value and the palette can be tuned
/// without rewriting notes.
enum AnnotationColor {
  red(0xFFE53935),
  orange(0xFFFB8C00),
  yellow(0xFFFFD600),
  green(0xFF43A047),
  blue(0xFF1E88E5),
  white(0xFFFFFFFF),
  black(0xFF000000);

  const AnnotationColor(this.argb);
  final int argb;

  /// Whether a label in this colour needs a dark background to be read.
  bool get isLight =>
      this == AnnotationColor.yellow || this == AnnotationColor.white;

  static AnnotationColor? byName(Object? name) {
    for (final c in values) {
      if (c.name == name) return c;
    }
    return null;
  }
}

/// The three pen widths of spec §6.5, as a fraction of the long side.
enum AnnotationWidth {
  thin(0.004),
  medium(0.008),
  thick(0.016);

  const AnnotationWidth(this.fraction);
  final double fraction;

  static AnnotationWidth? byName(Object? name) {
    for (final w in values) {
      if (w.name == name) return w;
    }
    return null;
  }
}

/// A point on the base image, both coordinates in 0..1.
class AnnotationPoint {
  const AnnotationPoint(this.x, this.y);
  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      other is AnnotationPoint && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => '($x, $y)';
}

abstract final class AnnotationLimits {
  static const int maxShapes = 500;
  static const int maxPointsPerStroke = 2000;
  static const int maxTextLength = 200;

  /// The whole encoded layer; it travels inside a note revision.
  static const int maxEncodedLength = 256 * 1024;

  /// Text height as a fraction of the long side.
  static const double textSize = 0.035;

  /// Size factor range of a text label.
  static const double minTextScale = 0.3;
  static const double maxTextScale = 6;
}

enum AnnotationKind { pen, arrow, rectangle, ellipse, text }

/// One drawn item.
class AnnotationShape {
  AnnotationShape({
    required this.kind,
    required this.color,
    this.width = AnnotationWidth.medium,
    required List<AnnotationPoint> points,
    this.text = '',
    this.rotation = 0,
    this.scale = 1,
  }) : points = List.unmodifiable(points);

  final AnnotationKind kind;
  final AnnotationColor color;
  final AnnotationWidth width;

  /// pen: the stroke; arrow: tail then head; rectangle and ellipse: two
  /// opposite corners; text: the label's top-left corner.
  final List<AnnotationPoint> points;
  final String text;

  /// Clockwise turn in radians, -pi..pi, about the centre of the shape's
  /// unturned bounds.
  final double rotation;

  /// Size factor of a text label; 1 for every other kind.
  final double scale;

  bool get isValid {
    if (points.isEmpty) return false;
    if (!rotation.isFinite || rotation.abs() > math.pi + 1e-6) return false;
    if (!scale.isFinite) return false;
    if (kind == AnnotationKind.text
        ? scale < AnnotationLimits.minTextScale ||
            scale > AnnotationLimits.maxTextScale
        : scale != 1) {
      return false;
    }
    for (final p in points) {
      if (!_unit(p.x) || !_unit(p.y)) return false;
    }
    switch (kind) {
      case AnnotationKind.pen:
        return points.length <= AnnotationLimits.maxPointsPerStroke &&
            text.isEmpty;
      case AnnotationKind.arrow:
      case AnnotationKind.rectangle:
      case AnnotationKind.ellipse:
        return points.length == 2 && text.isEmpty;
      case AnnotationKind.text:
        return points.length == 1 &&
            text.trim().isNotEmpty &&
            text.length <= AnnotationLimits.maxTextLength;
    }
  }

  static bool _unit(double v) => v.isFinite && v >= 0 && v <= 1;

  /// The same shape with every point moved by [map]; points that land
  /// outside the image are clamped to its edge. A point [map] sends to a
  /// non-finite coordinate stays non-finite (`clamp` keeps NaN), so the
  /// result is [isValid] false and [AnnotationLayer.mapPoints] drops it.
  AnnotationShape mapPoints(AnnotationPoint Function(AnnotationPoint) map) =>
      copyWith(points: [
          for (final p in points)
            () {
              final q = map(p);
              return AnnotationPoint(_edge(q.x), _edge(q.y));
            }()
        ]);

  static double _edge(double v) =>
      v.isFinite ? v.clamp(0.0, 1.0).toDouble() : double.nan;

  AnnotationShape copyWith({
    AnnotationColor? color,
    AnnotationWidth? width,
    List<AnnotationPoint>? points,
    double? rotation,
    double? scale,
  }) =>
      AnnotationShape(
        kind: kind,
        color: color ?? this.color,
        width: width ?? this.width,
        points: points ?? this.points,
        text: text,
        rotation: rotation ?? this.rotation,
        scale: scale ?? this.scale,
      );

  /// Coordinates are written at four decimals: 0.1 px on a 1920 px side,
  /// and a stroke of 2000 points stays a few tens of kilobytes.
  static double _round(double v) => (v * 10000).roundToDouble() / 10000;

  Map<String, Object?> toJson() => {
        'kind': kind.name,
        'color': color.name,
        if (kind != AnnotationKind.text) 'width': width.name,
        'points': [
          for (final p in points) ...[_round(p.x), _round(p.y)]
        ],
        if (text.isNotEmpty) 'text': text,
        if (rotation != 0) 'rotation': _round(rotation),
        if (scale != 1) 'scale': _round(scale),
      };

  static AnnotationShape? fromJson(Object? value) {
    if (value is! Map) return null;
    AnnotationKind? kind;
    for (final k in AnnotationKind.values) {
      if (k.name == value['kind']) kind = k;
    }
    final color = AnnotationColor.byName(value['color']);
    final width = value['width'] == null
        ? AnnotationWidth.medium
        : AnnotationWidth.byName(value['width']);
    final raw = value['points'];
    final text = value['text'] ?? '';
    final rotation = value['rotation'] ?? 0;
    final scale = value['scale'] ?? 1;
    if (kind == null ||
        color == null ||
        width == null ||
        raw is! List ||
        raw.isEmpty ||
        raw.length.isOdd ||
        raw.length > AnnotationLimits.maxPointsPerStroke * 2 ||
        text is! String ||
        rotation is! num ||
        scale is! num) {
      return null;
    }
    final points = <AnnotationPoint>[];
    for (var i = 0; i < raw.length; i += 2) {
      final x = raw[i];
      final y = raw[i + 1];
      if (x is! num || y is! num) return null;
      points.add(AnnotationPoint(x.toDouble(), y.toDouble()));
    }
    final shape = AnnotationShape(
        kind: kind,
        color: color,
        width: width,
        points: points,
        text: text,
        rotation: rotation.toDouble(),
        scale: scale.toDouble());
    return shape.isValid ? shape : null;
  }
}

/// The whole layer: shapes in drawing order.
class AnnotationLayer {
  AnnotationLayer([List<AnnotationShape> shapes = const []])
      : shapes = List.unmodifiable(shapes);

  static const int schemaVersion = 1;
  static final AnnotationLayer empty = AnnotationLayer();

  final List<AnnotationShape> shapes;

  bool get isEmpty => shapes.isEmpty;

  /// Within every bound the reader applies, the encoded size included: a
  /// note whose drawing passed here is never written only to be dropped by
  /// [fromJson] on the next start.
  bool get isValid =>
      shapes.length <= AnnotationLimits.maxShapes &&
      shapes.every((s) => s.isValid) &&
      jsonEncode(toJson()).length <= AnnotationLimits.maxEncodedLength;

  AnnotationLayer adding(AnnotationShape shape) =>
      AnnotationLayer([...shapes, shape]);

  /// The same layer with the shape at [index] replaced.
  AnnotationLayer replacing(int index, AnnotationShape shape) =>
      AnnotationLayer([...shapes]..[index] = shape);

  /// The same layer without the shape at [index].
  AnnotationLayer removing(int index) =>
      AnnotationLayer([...shapes]..removeAt(index));

  AnnotationLayer mapPoints(AnnotationPoint Function(AnnotationPoint) map) =>
      AnnotationLayer([
        for (final s in shapes)
          if (s.mapPoints(map) case final moved when moved.isValid) moved,
      ]);

  Map<String, Object?> toJson() => {
        'schemaVersion': schemaVersion,
        'shapes': [for (final s in shapes) s.toJson()],
      };

  /// The stored form. Throws [ArgumentError] for a layer the reader would
  /// refuse, so nothing is saved that cannot be read back.
  String encode() {
    if (!isValid) throw ArgumentError('annotation layer out of bounds');
    final text = jsonEncode(toJson());
    if (text.length > AnnotationLimits.maxEncodedLength) {
      throw ArgumentError('annotation layer over '
          '${AnnotationLimits.maxEncodedLength} characters');
    }
    return text;
  }

  /// Null for anything malformed: a layer is read whole or not at all.
  static AnnotationLayer? decode(String text) {
    if (text.length > AnnotationLimits.maxEncodedLength) return null;
    final Object? value;
    try {
      value = jsonDecode(text);
    } on FormatException {
      return null;
    }
    return fromJson(value);
  }

  /// The parsed form of [toJson]; null for anything malformed.
  static AnnotationLayer? fromJson(Object? value) {
    if (value is! Map || value['schemaVersion'] != schemaVersion) return null;
    final raw = value['shapes'];
    if (raw is! List || raw.length > AnnotationLimits.maxShapes) return null;
    final shapes = <AnnotationShape>[];
    for (final item in raw) {
      final shape = AnnotationShape.fromJson(item);
      if (shape == null) return null;
      shapes.add(shape);
    }
    final layer = AnnotationLayer(shapes);
    // The same bound [encode] applies, so a layer read from a note can
    // always be saved back with it.
    if (jsonEncode(layer.toJson()).length > AnnotationLimits.maxEncodedLength) {
      return null;
    }
    return layer;
  }
}

/// Maps a point of the image before a crop to the cropped image; [left],
/// [top], [right], [bottom] are the crop rectangle as fractions.
AnnotationPoint cropPoint(AnnotationPoint p, double left, double top,
        double right, double bottom) =>
    AnnotationPoint((p.x - left) / math.max(1e-9, right - left),
        (p.y - top) / math.max(1e-9, bottom - top));

/// Maps a point of the image before a clockwise quarter turn to the turned
/// image.
AnnotationPoint rotatePointClockwise(AnnotationPoint p) =>
    AnnotationPoint(1 - p.y, p.x);
