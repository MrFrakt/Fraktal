import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../content/module_layout.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import 'control_palette.dart';
import 'control_readout.dart';

({double minimum, double maximum})? publishedControlRange(
  PublishedTagValue? tag,
  CfgField? field,
) {
  for (final (min, max) in [
    (field?.minimum, field?.maximum),
    (tag?.minimum?.toDouble(), tag?.maximum?.toDouble()),
  ]) {
    if (min != null && max != null && max > min && (max - min).isFinite) {
      return (minimum: min, maximum: max);
    }
  }
  return null;
}

({double minimum, double maximum}) controlLevelRange(
  ModuleControlDefinition control,
  PublishedTagValue? tag,
  CfgField? field,
) =>
    (control.settings.rangeFromPlc
        ? publishedControlRange(tag, field)
        : null) ??
    (minimum: control.minimum, maximum: control.maximum);

class ModuleLevelGraphic extends StatelessWidget {
  final ModuleControlDefinition control;
  final PublishedTagValue? tag;
  final CfgField? field;
  final FraktalControlPalette palette;
  final bool overlay;

  const ModuleLevelGraphic({
    super.key,
    required this.control,
    required this.tag,
    required this.palette,
    this.field,
    this.overlay = false,
  });

  @override
  Widget build(BuildContext context) {
    final valid = controlValueUsable(tag) && tag?.value is num;
    final value = valid ? (tag!.value as num).toDouble() : null;
    final range = controlLevelRange(control, tag, field);
    final settings = control.settings;
    final gauge = settings.levelVariant == ModuleLevelVariant.gauge;
    final unit = controlUnit(context, control, field, tag);

    String caption(num n) {
      final number = formatControlValue(context, n, format: settings.format);
      return unit.isEmpty ? number : '$number $unit';
    }

    final ticks = [
      for (var i = 0; i < settings.ticks; i++)
        caption(range.minimum +
            (range.maximum - range.minimum) * (i / (settings.ticks - 1))),
    ];
    final text = value == null ? '?' : caption(tag!.value as num);
    return LayoutBuilder(builder: (context, box) {
      final vertical =
          settings.orientation == ModuleLevelOrientation.vertical ||
              (settings.orientation == ModuleLevelOrientation.auto &&
                  overlay &&
                  box.maxHeight > box.maxWidth);
      final fill = palette.surface;
      return Semantics(
        value: text,
        child: Stack(fit: StackFit.expand, children: [
          CustomPaint(
              painter: ModuleLevelPainter(
            control: control,
            palette: palette,
            range: range,
            value: value,
            vertical: vertical,
            ticks: ticks,
            direction: Directionality.of(context),
            textStyle: palette.numberStyle(fill).copyWith(
                fontSize: Theme.of(context).textTheme.labelSmall?.fontSize),
          )),
          if (gauge || settings.showValue)
            Align(
              alignment: gauge
                  ? const Alignment(0, 0.58)
                  : vertical
                      ? Alignment.center
                      : Alignment.bottomCenter,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: palette.rounding(4),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: palette.numberStyle(fill, unavailable: !valid)),
                ),
              ),
            ),
        ]),
      );
    });
  }
}

class ModuleLevelPainter extends CustomPainter {
  final ModuleControlDefinition control;
  final FraktalControlPalette palette;
  final ({double minimum, double maximum}) range;
  final double? value;
  final bool vertical;
  final List<String> ticks;
  final TextDirection direction;
  final TextStyle textStyle;

  const ModuleLevelPainter({
    required this.control,
    required this.palette,
    required this.range,
    required this.value,
    required this.vertical,
    required this.ticks,
    required this.direction,
    required this.textStyle,
  });

  static const _start = 3 * math.pi / 4;
  static const _sweep = 3 * math.pi / 2;

  double _fraction(double n) {
    final span = range.maximum - range.minimum;
    if (!span.isFinite || span <= 0) return 0;
    return (n.clamp(range.minimum, range.maximum) - range.minimum) / span;
  }

  bool _inRange(double n) =>
      n.isFinite && n >= range.minimum && n <= range.maximum;

  Iterable<ModuleStateRule> get _limits => control.rules.where((rule) =>
      rule.bindingIndex == 0 &&
      _inRange(rule.constant) &&
      (rule.compare == ModuleCompare.above ||
          rule.compare == ModuleCompare.below));

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.surface);
    if (control.settings.levelVariant == ModuleLevelVariant.gauge) {
      _gauge(canvas, size);
    } else {
      _bar(canvas, size);
    }
  }

  void _bar(Canvas canvas, Size size) {
    const verticalLabelWidth = 64.0;
    final putLabels = ticks.length >= 2 &&
        (vertical
            ? size.width >= verticalLabelWidth + 14 &&
                size.height >= ticks.length * 15
            : size.height >= 48 && size.width >= ticks.length * 30);
    final track = vertical
        ? Rect.fromLTWH(
            2,
            3,
            math.max(1, size.width - (putLabels ? verticalLabelWidth + 6 : 4)),
            math.max(1, size.height - 6))
        : Rect.fromLTWH(3, 4, math.max(1, size.width - 6),
            math.max(1, math.min(20, size.height * .32)));
    final outline = palette.outlineOn(palette.track);
    canvas.drawRect(track, Paint()..color = palette.track);
    if (value case final sample?) {
      final fraction = _fraction(sample);
      final rect = vertical
          ? Rect.fromLTRB(track.left, track.bottom - track.height * fraction,
              track.right, track.bottom)
          : Rect.fromLTWH(
              track.left, track.top, track.width * fraction, track.height);
      canvas.drawRect(
          rect,
          Paint()
            ..color = palette.tokenStroke(
                control.resolveState([sample]), palette.track));
    }
    canvas.drawRect(
        track,
        Paint()
          ..color =
              value == null ? palette.unavailableOn(palette.track) : outline
          ..style = PaintingStyle.stroke);

    Offset axis(double f) => vertical
        ? Offset(track.right, track.bottom - f * track.height)
        : Offset(track.left + f * track.width, track.bottom);
    void mark(double f, Color ink, double length, double weight) {
      final at = axis(f);
      final edge = vertical
          ? Offset(at.dx - length, at.dy)
          : Offset(at.dx, at.dy - length);
      canvas.drawLine(
          at,
          edge,
          Paint()
            ..color = ink
            ..strokeWidth = weight);
    }

    for (final rule in _limits) {
      mark(
          _fraction(rule.constant),
          palette.tokenStroke(rule.token, palette.track),
          vertical ? track.width : track.height,
          2);
    }
    final reference = control.settings.reference;
    if (reference != null && _inRange(reference)) {
      final at = axis(_fraction(reference));
      final tip = vertical ? at + const Offset(4, 0) : at + const Offset(0, 4);
      mark(_fraction(reference), palette.outlineOn(palette.track),
          vertical ? track.width : track.height, 2);
      canvas.drawCircle(
          tip, 2.5, Paint()..color = palette.outlineOn(palette.surface));
    }
    if (ticks.length < 2) return;
    for (var i = 0; i < ticks.length; i++) {
      final f = i / (ticks.length - 1);
      mark(f, outline, 4, 1);
      if (putLabels) {
        final at = axis(f);
        _text(
            canvas,
            size,
            ticks[i],
            vertical
                ? at + const Offset(verticalLabelWidth / 2 + 3, 0)
                : at + const Offset(0, 12),
            vertical ? verticalLabelWidth : size.width / ticks.length);
      }
    }
  }

  void _gauge(Canvas canvas, Size size) {
    final centre = Offset(size.width / 2, size.height / 2);
    final radius = math.max(1.0, size.shortestSide * .36);
    final arc = Rect.fromCircle(center: centre, radius: radius);
    final outline = palette.outlineOn(palette.surface);
    final band = Paint()
      ..color = value == null ? palette.unavailableOn(palette.surface) : outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4;
    canvas.drawArc(arc, _start, _sweep, false, band);
    final stops = <double>{
      0,
      1,
      for (final rule in _limits) _fraction(rule.constant)
    }.toList()
      ..sort();
    if (value != null) {
      for (var i = 1; i < stops.length; i++) {
        final from = stops[i - 1], to = stops[i];
        final middle =
            range.minimum + (range.maximum - range.minimum) * (from + to) / 2;
        final rule = _limits.where((rule) => rule.matches(middle)).firstOrNull;
        if (rule == null) continue;
        band.color = palette.tokenStroke(rule.token, palette.surface);
        canvas.drawArc(
            arc, _start + _sweep * from, _sweep * (to - from), false, band);
      }
    }

    Offset at(double f, double r) {
      final angle = _start + f * _sweep;
      return centre + Offset(math.cos(angle), math.sin(angle)) * r;
    }

    if (ticks.length >= 2) {
      for (var i = 0; i < ticks.length; i++) {
        final f = i / (ticks.length - 1);
        canvas.drawLine(
            at(f, radius - 6), at(f, radius + 4), Paint()..color = outline);
        if (size.shortestSide >= 125) {
          _text(canvas, size, ticks[i], at(f, radius + 14), 58);
        }
      }
    }
    if (control.settings.reference case final reference?
        when _inRange(reference)) {
      canvas.drawCircle(
          at(_fraction(reference), radius), 3, Paint()..color = outline);
    }
    if (value case final sample?) {
      final needle = Paint()
        ..color =
            palette.tokenStroke(control.resolveState([sample]), palette.surface)
        ..strokeWidth = 2.5;
      canvas.drawLine(centre, at(_fraction(sample), radius * .88), needle);
      canvas.drawCircle(centre, 3, needle);
    }
  }

  void _text(
      Canvas canvas, Size bounds, String label, Offset at, double width) {
    final painter = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: direction,
        maxLines: 1,
        ellipsis: '…')
      ..layout(maxWidth: width);
    painter.paint(
        canvas,
        Offset(
          (at.dx - painter.width / 2)
              .clamp(0.0, math.max(0.0, bounds.width - painter.width)),
          (at.dy - painter.height / 2)
              .clamp(0.0, math.max(0.0, bounds.height - painter.height)),
        ));
    painter.dispose();
  }

  @override
  bool shouldRepaint(covariant ModuleLevelPainter old) =>
      old.control != control ||
      old.value != value ||
      old.range != range ||
      old.vertical != vertical ||
      old.palette.colors != palette.colors ||
      old.palette.viewClass != palette.viewClass ||
      old.textStyle != textStyle ||
      old.direction != direction ||
      !listEquals(old.ticks, ticks);
}

class ModuleShapePainter extends CustomPainter {
  final ModuleShape shape;
  final ModuleControlSettings settings;
  final Color stroke;
  final bool available;

  const ModuleShapePainter({
    required this.shape,
    required this.settings,
    required this.stroke,
    required this.available,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2) return;
    final box = (Offset.zero & size).deflate(1);
    final edge = Paint()
      ..color = stroke
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    if (shape == ModuleShape.line) {
      final (a, b) = switch (settings.lineDirection) {
        ModuleLineDirection.horizontal => (box.centerLeft, box.centerRight),
        ModuleLineDirection.vertical => (box.topCenter, box.bottomCenter),
        ModuleLineDirection.diagonalDown => (box.topLeft, box.bottomRight),
        ModuleLineDirection.diagonalUp => (box.bottomLeft, box.topRight),
      };
      canvas.drawLine(a, b, edge);
      final len = math.min(10.0, size.shortestSide * .25);
      void arrow(Offset tip, Offset tail) {
        final d = tip - tail;
        final angle = math.atan2(d.dy, d.dx);
        for (final a in [-.55, .55]) {
          canvas.drawLine(
              tip,
              tip - Offset(math.cos(angle + a), math.sin(angle + a)) * len,
              edge);
        }
      }

      if (settings.arrowheads == ModuleArrowheads.start ||
          settings.arrowheads == ModuleArrowheads.both) arrow(a, b);
      if (settings.arrowheads == ModuleArrowheads.end ||
          settings.arrowheads == ModuleArrowheads.both) arrow(b, a);
      return;
    }

    final path = Path();
    if (shape == ModuleShape.ellipse) {
      path.addOval(box);
    } else {
      final points = switch (settings.pointing) {
        ModulePointing.up => [box.topCenter, box.bottomRight, box.bottomLeft],
        ModulePointing.right => [box.centerRight, box.bottomLeft, box.topLeft],
        ModulePointing.down => [box.bottomCenter, box.topLeft, box.topRight],
        ModulePointing.left => [box.centerLeft, box.topRight, box.bottomRight],
      };
      path.addPolygon(points, true);
    }
    if (available)
      canvas.drawPath(path, Paint()..color = stroke.withValues(alpha: .32));
    canvas.drawPath(path, edge);
  }

  @override
  bool shouldRepaint(covariant ModuleShapePainter old) =>
      old.shape != shape ||
      old.settings != settings ||
      old.stroke != stroke ||
      old.available != available;
}
