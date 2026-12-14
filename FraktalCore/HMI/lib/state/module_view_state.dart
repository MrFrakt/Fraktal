library;

import 'package:flutter/foundation.dart' show listEquals;

import '../content/module_layout.dart';
import '../domain/module_node.dart';

/// HMI presentation choices and bounded, volatile display samples.
class ModuleViewState {
  String? selectedTabId;
  int navigationRevision = 0;
  final _hiddenByView = <Object, Object>{};

  /// One typed selection per chart/history view, shared across its remounts.
  Set<T> hiddenFor<T>(Object view) =>
      _hiddenByView.putIfAbsent(view, () => <T>{}) as Set<T>;
}

typedef ModuleTrendKey = (String module, String tab, String control);

class ModuleTrendPoint {
  final DateTime receivedAt;
  final DateTime? sourceAt;
  final PublishedTagQuality? quality;
  final double? value;

  const ModuleTrendPoint(this.receivedAt,
      {this.sourceAt, this.quality, this.value});
}

/// One synchronized display history for a chart. Keys within it are bindings.
class ModuleTrendBuffer {
  final String controlId;
  final int periodMs;
  final int historyPoints;
  final List<String> bindings;
  final _samples = <String, List<ModuleTrendPoint>>{};
  final _paused = <String>{};
  DateTime? _lastSample;

  ModuleTrendBuffer(ModuleControlDefinition control)
      : controlId = control.id,
        periodMs = control.samplePeriodMs,
        historyPoints = control.historyPoints,
        bindings = control.linkedBindings;

  bool matches(ModuleControlDefinition control) =>
      control.kind == ModuleControlKind.chart &&
      control.id == controlId &&
      control.samplePeriodMs == periodMs &&
      control.historyPoints == historyPoints &&
      listEquals(control.linkedBindings, bindings);

  List<ModuleTrendPoint> points(String binding) =>
      _samples[binding] ?? const [];

  void pause() => _paused.addAll(bindings);

  void hide(String binding) => _paused.add(binding);

  void drop(String binding) {
    _samples.remove(binding);
    _paused.remove(binding);
  }

  void sample(DateTime now, Set<String> hidden,
      PublishedTagValue? Function(String) read) {
    _paused.addAll(hidden);
    var elapsed = _lastSample == null ? null : now.difference(_lastSample!);
    // The wall clock went back (NTP, an operator set the time): every later
    // sample would read as "too soon" until the clock caught up, freezing
    // the chart, and older points would sit after newer ones. Start the
    // trend again from now (M22).
    if (elapsed != null && elapsed.isNegative) {
      _samples.clear();
      _lastSample = null;
      elapsed = null;
    }
    final period = Duration(milliseconds: periodMs);
    if (elapsed != null && elapsed < period) return;
    final shown = bindings.where((binding) => !hidden.contains(binding));
    if (shown.isEmpty) return;
    for (final binding in shown) {
      final samples = _samples.putIfAbsent(binding, () => []);
      if (_paused.remove(binding) &&
          samples.isNotEmpty &&
          now.difference(samples.last.receivedAt) > period) {
        _append(samples, ModuleTrendPoint(samples.last.receivedAt.add(period)));
      }
      final tag = read(binding);
      final value = tag?.value;
      _append(
          samples,
          ModuleTrendPoint(
            now,
            sourceAt: tag?.sourceTimestamp,
            quality: tag?.quality,
            value: tag?.usable == true && value is num && value.isFinite
                ? value.toDouble()
                : null,
          ));
    }
    _lastSample = now;
  }

  void _append(List<ModuleTrendPoint> samples, ModuleTrendPoint point) {
    if (point.value == null &&
        samples.lastOrNull?.value == null &&
        samples.isNotEmpty) return;
    samples.add(point);
    if (samples.length > historyPoints) samples.removeAt(0);
  }
}

/// Session-wide LRU shared by the module views. Accessing a displayed chart
/// refreshes its recency. Peeking at a hidden chart has no effect on eviction.
class ModuleTrendCache {
  static const capacity = 32;
  final _charts = <ModuleTrendKey, ModuleTrendBuffer>{};

  int get length => _charts.length;

  ModuleTrendBuffer? peek(ModuleTrendKey key) => _charts[key];

  ModuleTrendBuffer use(ModuleTrendKey key, ModuleControlDefinition control) {
    final old = _charts.remove(key);
    final buffer =
        old != null && old.matches(control) ? old : ModuleTrendBuffer(control);
    _charts[key] = buffer;
    if (_charts.length > capacity) _charts.remove(_charts.keys.first);
    return buffer;
  }

  void pauseAll() {
    for (final buffer in _charts.values) {
      buffer.pause();
    }
  }

  void removeWhere(bool Function(String, String, ModuleTrendBuffer) test) =>
      _charts.removeWhere((key, buffer) => test(key.$1, key.$2, buffer));

  void clear() => _charts.clear();
}
