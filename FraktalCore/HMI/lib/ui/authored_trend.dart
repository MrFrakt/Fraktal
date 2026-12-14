import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../content/module_layout.dart';
import '../domain/module_node.dart';
import '../localization/localized_text.dart';
import '../state/module_view_state.dart';
import 'app_theme.dart' show PresetChip, kFilterChipAnimationStyle;
import 'control_inspection.dart' show controlQualityText;
import 'control_palette.dart';
import 'control_readout.dart';
import 'theme_surfaces.dart';

/// Local sample history. Viewer actions never update the authored layout.
class AuthoredTrend extends StatefulWidget {
  final ModuleControlDefinition control;
  final ModuleNode node;
  final FraktalControlPalette palette;
  final ModuleTrendBuffer? buffer;
  final Map<String, PublishedTagValue?> current;
  final Set<String> hidden;
  final bool interactive;
  final ValueChanged<String> onToggle;

  const AuthoredTrend({
    super.key,
    required this.control,
    required this.node,
    required this.palette,
    required this.buffer,
    required this.current,
    required this.hidden,
    required this.interactive,
    required this.onToggle,
  });

  @override
  State<AuthoredTrend> createState() => _AuthoredTrendState();
}

class _AuthoredTrendState extends State<AuthoredTrend> {
  DateTime? _frozenEnd;
  Duration? _frozenSpan;
  DateTime? _cursor;
  double _portion = 1;

  @override
  void didUpdateWidget(covariant AuthoredTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.buffer != oldWidget.buffer ||
        widget.node.path != oldWidget.node.path) {
      _live();
      _portion = 1;
    }
  }

  void _live() {
    _frozenEnd = null;
    _frozenSpan = null;
    _cursor = null;
  }

  String _label(BuildContext context, String binding, int index) {
    final labels = widget.control.settings.seriesLabels;
    final override = index < labels.length ? labels[index] : '';
    final published = widget.node.configAt(binding)?.labelKey ?? '';
    return context.tr(override.isNotEmpty
        ? override
        : published.isNotEmpty
            ? published
            : binding.split('/').last);
  }

  String _legend(BuildContext context, String binding, int index) {
    final name = _label(context, binding, index);
    final tag = widget.current[binding];
    if (tag == null || !controlValueUsable(tag)) {
      return '$name · ${controlQualityText(context, tag)}';
    }
    final field = widget.node.configAt(binding);
    final value = formatBoundControlValue(context, widget.control, tag, field);
    final unit = controlUnit(context, widget.control, field, tag);
    return '$name · $value${unit.isEmpty ? '' : ' $unit'} · ${_quality(context, tag.quality)}';
  }

  @override
  Widget build(BuildContext context) {
    final control = widget.control;
    final bindings = control.linkedBindings;
    final fill = widget.palette.surface;
    final history = [
      for (final binding in bindings)
        widget.hidden.contains(binding) || !widget.current.containsKey(binding)
            ? const <ModuleTrendPoint>[]
            : widget.buffer?.points(binding) ?? const <ModuleTrendPoint>[],
    ];
    final all = history.expand((points) => points);
    DateTime? first, last;
    for (final point in all) {
      final time = point.receivedAt;
      if (first == null || time.isBefore(first)) first = time;
      if (last == null || time.isAfter(last)) last = time;
    }
    final period = Duration(milliseconds: control.samplePeriodMs);
    final fullSpan = last == null || last.difference(first!) < period
        ? period
        : last.difference(first);
    final span = Duration(
        microseconds:
            ((_frozenSpan ?? fullSpan).inMicroseconds * _portion).round());
    final end = _frozenEnd ?? last;
    final start = end?.subtract(span);
    final window = [
      for (final points in history)
        start == null
            ? const <ModuleTrendPoint>[]
            : [
                for (final point in points)
                  if (!point.receivedAt.isBefore(start) &&
                      !point.receivedAt.isAfter(end!))
                    point,
              ],
    ];
    final colors = [
      for (var index = 0; index < bindings.length; index++)
        widget.palette.seriesColor(index, fill),
    ];
    final axis = trendAxis(
        window
            .expand((points) => points)
            .map((point) => point.value)
            .whereType<double>(),
        control.settings.yMinimum,
        control.settings.yMaximum);
    final count =
        history.fold<int>(0, (max, points) => math.max(max, points.length));
    final canInspect = widget.interactive && last != null;
    final frozen = _frozenEnd != null;
    final cursor = _cursor == null ||
            start == null ||
            _cursor!.isBefore(start) ||
            _cursor!.isAfter(end!)
        ? null
        : _cursor;

    // With every series hidden a frozen trend has no history: the pan
    // buttons go inactive instead of dereferencing it (H29).
    final canPan = frozen && last != null && first != null && end != null;

    void pan(double fraction) {
      if (!canPan) return;
      final latest = last!;
      final earliest = first!;
      final delta =
          Duration(microseconds: (span.inMicroseconds * fraction).round());
      final candidate = end.add(delta);
      final fullWindowStart = earliest.add(span);
      final lower =
          fullWindowStart.isAfter(latest) ? earliest : fullWindowStart;
      setState(() {
        _frozenEnd = candidate.isAfter(latest)
            ? latest
            : candidate.isBefore(lower)
                ? lower
                : candidate;
      });
    }

    void moveCursor(double fraction) {
      if (!canInspect) return;
      final time = start!.add(Duration(
          microseconds: (span.inMicroseconds * fraction.clamp(0, 1)).round()));
      final point = _nearest(window.expand((points) => points), time);
      if (point != null) setState(() => _cursor = point.receivedAt);
    }

    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          LText(
              control.label.isEmpty ? 'std.module.custom.trend' : control.label,
              style: Theme.of(context).textTheme.titleMedium),
          Wrap(spacing: kInlineItemGap, runSpacing: kInlineItemGap, children: [
            for (final (index, binding) in bindings.indexed)
              PresetChip(
                  child: FilterChip(
                key: ValueKey(('trend-series', control.id, binding)),
                chipAnimationStyle: kFilterChipAnimationStyle,
                selected: !widget.hidden.contains(binding),
                onSelected:
                    widget.interactive ? (_) => widget.onToggle(binding) : null,
                avatar: SizedBox(
                    width: 16,
                    child: CustomPaint(
                      painter: _Swatch(colors[index], index),
                    )),
                label: Text(_legend(context, binding, index),
                    overflow: TextOverflow.ellipsis),
              )),
          ]),
          if (widget.interactive)
            Wrap(spacing: 4, children: [
              IconButton(
                tooltip: context.tr(frozen
                    ? 'std.module.trend.live'
                    : 'std.module.trend.freeze'),
                icon: Icon(frozen ? Icons.play_arrow : Icons.pause),
                // Unfreezing is always possible: a frozen trend whose series
                // were all hidden must still be able to go live again (H29).
                onPressed: !canInspect && !frozen
                    ? null
                    : () => setState(() {
                          if (frozen) {
                            _live();
                          } else {
                            _frozenEnd = last;
                            _frozenSpan = fullSpan;
                          }
                        }),
              ),
              if (frozen) ...[
                _pan(context, 'earlierWindow', Icons.first_page,
                    canPan ? () => pan(-1) : null),
                _pan(context, 'earlier', Icons.chevron_left,
                    canPan ? () => pan(-.25) : null),
                _pan(context, 'later', Icons.chevron_right,
                    canPan ? () => pan(.25) : null),
                _pan(context, 'laterWindow', Icons.last_page,
                    canPan ? () => pan(1) : null),
              ],
              for (final fraction in [.25, .5, 1.0])
                PresetChip(
                    child: ChoiceChip(
                  chipAnimationStyle: kFilterChipAnimationStyle,
                  label: Text('${(fraction * 100).round()}%'),
                  selected: fraction == _portion,
                  onSelected: canInspect
                      ? (_) => setState(() => _portion = fraction)
                      : null,
                )),
            ]),
          const SizedBox(height: 8),
          Text(formatControlValue(context, axis.maximum,
              format: control.settings.format)),
          SizedBox(
            height: 144,
            child: LayoutBuilder(
                builder: (context, constraints) => GestureDetector(
                      key: ValueKey(('trend-plot', control.id)),
                      behavior: HitTestBehavior.opaque,
                      // A zero-width plot has no position to read (H29).
                      onTapDown: !canInspect || !(constraints.maxWidth > 0)
                          ? null
                          : (details) => moveCursor(
                              details.localPosition.dx / constraints.maxWidth),
                      onHorizontalDragUpdate: !canInspect ||
                              !(constraints.maxWidth > 0)
                          ? null
                          : (details) => moveCursor(
                              details.localPosition.dx / constraints.maxWidth),
                      child: ColoredBox(
                        color: fill,
                        child: RepaintBoundary(
                            child: CustomPaint(
                          painter: _TrendPainter(
                              window,
                              colors,
                              widget.palette.outlineOn(fill),
                              axis,
                              start,
                              span,
                              cursor),
                          child: const SizedBox.expand(),
                        )),
                      ),
                    )),
          ),
          Text(formatControlValue(context, axis.minimum,
              format: control.settings.format)),
          if (start != null && end != null)
            _receiptAxis(context, start, end, span),
          if (canInspect)
            Slider(
              label: context.tr('std.module.trend.cursor'),
              value: cursor == null
                  ? 1
                  : cursor.difference(start!).inMicroseconds /
                      span.inMicroseconds,
              onChanged: moveCursor,
              semanticFormatterCallback: (_) => cursor == null
                  ? context.tr('std.module.trend.cursor')
                  : _time(context, cursor),
            ),
          if (cursor != null) ...[
            Row(children: [
              Expanded(child: Text(_time(context, cursor))),
              IconButton(
                  tooltip: context.tr('std.common.close'),
                  onPressed: () => setState(() => _cursor = null),
                  icon: const Icon(Icons.close)),
            ]),
            for (final (index, binding) in bindings.indexed)
              if (_nearest(window[index], cursor) case final point?)
                Text(_cursorLabel(context, binding, index, point)),
          ],
          Text('${control.samplePeriodMs} ms · $count/${control.historyPoints}',
              style: Theme.of(context).textTheme.bodySmall),
        ]),
      ),
    );
  }

  Widget _receiptAxis(
          BuildContext context, DateTime start, DateTime end, Duration span) =>
      LayoutBuilder(builder: (context, box) {
        final date = !DateUtils.isSameDay(start.toLocal(), end.toLocal());
        final milliseconds = span < const Duration(seconds: 2);
        String label(DateTime time) => formatTrendTimeTick(context, time,
            date: date, milliseconds: milliseconds);
        Widget tick(DateTime time, TextAlign align) => Expanded(
              child: Text(label(time),
                  textAlign: align,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall),
            );
        return Row(children: [
          tick(start, TextAlign.start),
          if (box.maxWidth >= (date ? 620 : 300))
            tick(start.add(Duration(microseconds: span.inMicroseconds ~/ 2)),
                TextAlign.center),
          tick(end, TextAlign.end),
        ]);
      });

  Widget _pan(BuildContext context, String label, IconData icon,
          VoidCallback? callback) =>
      IconButton(
          tooltip: context.tr('std.module.trend.$label'),
          icon: Icon(icon),
          onPressed: callback);

  String _cursorLabel(
      BuildContext context, String binding, int index, ModuleTrendPoint point) {
    final label = _label(context, binding, index);
    final numeric = point.value;
    final unit = controlUnit(context, widget.control,
        widget.node.configAt(binding), widget.current[binding]);
    final source = point.sourceAt;
    final formatted = numeric == null
        ? '?'
        : formatControlValue(context, numeric,
            format: widget.control.settings.format);
    final value =
        unit.isEmpty || numeric == null ? formatted : '$formatted $unit';
    return '$label · $value · ${_quality(context, point.quality)}'
        '${source == null ? '' : ' · ${_time(context, source)}'}';
  }
}

String _time(BuildContext context, DateTime time) =>
    formatControlValue(context, time,
        format: const ModuleControlFormat(kind: ModuleValueFormat.instant));

String _quality(BuildContext context, PublishedTagQuality? quality) =>
    context.tr(quality == null
        ? 'std.module.custom.unavailable'
        : 'std.module.custom.quality.${quality.name}');

ModuleTrendPoint? _nearest(Iterable<ModuleTrendPoint> points, DateTime time) {
  ModuleTrendPoint? best;
  var distance = double.infinity;
  for (final point in points) {
    final delta = time.difference(point.receivedAt).inMicroseconds.abs();
    if (delta >= distance) continue;
    distance = delta.toDouble();
    best = point;
  }
  return best;
}

typedef TrendAxis = ({double minimum, double maximum});

TrendAxis trendAxis(
    Iterable<double> values, double? fixedMin, double? fixedMax) {
  if (fixedMin != null && fixedMax != null)
    return (minimum: fixedMin, maximum: fixedMax);
  if (values.isEmpty) return (minimum: 0, maximum: 1);
  final minimum = values.reduce(math.min);
  final maximum = values.reduce(math.max);
  final pad = maximum == minimum ? 1.0 : (maximum * .05 - minimum * .05);
  return (
    minimum: math.max(-double.maxFinite, minimum - pad),
    maximum: math.min(double.maxFinite, maximum + pad),
  );
}

void _paintLine(Canvas canvas, Path path, Color color, int index) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = 2
    ..style = PaintingStyle.stroke;
  final dashes = FraktalControlPalette.seriesDashes[index];
  if (dashes.isEmpty) {
    canvas.drawPath(path, paint);
    return;
  }
  for (final metric in path.computeMetrics()) {
    var start = 0.0;
    var segment = 0;
    while (start < metric.length) {
      final end = math.min(start + dashes[segment], metric.length);
      if (segment.isEven)
        canvas.drawPath(metric.extractPath(start, end), paint);
      start = end;
      segment = (segment + 1) % dashes.length;
    }
  }
}

class _Swatch extends CustomPainter {
  final Color color;
  final int index;
  const _Swatch(this.color, this.index);

  @override
  void paint(Canvas canvas, Size size) => _paintLine(
      canvas,
      Path()
        ..moveTo(0, size.height / 2)
        ..lineTo(size.width, size.height / 2),
      color,
      index);

  @override
  bool shouldRepaint(covariant _Swatch old) =>
      color != old.color || index != old.index;
}

class _TrendPainter extends CustomPainter {
  final List<List<ModuleTrendPoint>> series;
  final List<Color> colors;
  final Color outline;
  final TrendAxis axis;
  final DateTime? start;
  final Duration span;
  final DateTime? cursor;
  const _TrendPainter(this.series, this.colors, this.outline, this.axis,
      this.start, this.span, this.cursor);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final grid = Paint()..color = outline;
    for (var row = 0; row <= 4; row++) {
      final y = size.height * row / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    if (start != null) {
      double xAt(DateTime time) =>
          size.width *
          time.difference(start!).inMicroseconds /
          span.inMicroseconds;
      final scale =
          math.max(1.0, math.max(axis.minimum.abs(), axis.maximum.abs()));
      final min = axis.minimum / scale;
      final max = axis.maximum / scale;
      for (final (index, points) in series.indexed) {
        final path = Path();
        final dot = Paint()..color = colors[index];
        var connected = false;
        for (final point in points) {
          final value = point.value;
          if (value == null) {
            connected = false;
            continue;
          }
          final x = xAt(point.receivedAt);
          final fraction =
              min == max ? .5 : (value / scale - min) / (max - min);
          // Keep clipped segments finite even with a tiny fixed range.
          final y = size.height * (1 - fraction.clamp(-1.0, 2.0));
          if (connected) {
            path.lineTo(x, y);
          } else {
            path.moveTo(x, y);
          }
          if (y >= 0 && y <= size.height)
            canvas.drawCircle(Offset(x, y), 1.5, dot);
          connected = true;
        }
        _paintLine(canvas, path, colors[index], index);
      }
      if (cursor case final cursor?) {
        final x = xAt(cursor);
        canvas.drawLine(
            Offset(x, 0), Offset(x, size.height), grid..strokeWidth = 2);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TrendPainter old) =>
      old.outline != outline ||
      old.start != start ||
      old.span != span ||
      old.axis != axis ||
      old.cursor != cursor ||
      !listEquals(old.colors, colors) ||
      old.series.length != series.length ||
      series.indexed.any((item) => !listEquals(old.series[item.$1], item.$2));
}
