/// The sequence and cycle figures of one station Unit in the line demo.
library;

import '../domain/types.dart';
import 'sim_sequence.dart';

/// One station Unit's AUTO sequence over its work-position legs.
///
/// With several positions the main line stays on one §6.12 fork step and each
/// position runs as its own leg, numbered in its own block of 1000. A station
/// with a single position needs no fork: that chain is the main line.
///
/// Carriers overlap, so a cycle of a forked station is the running time from
/// one part it counts to the next, not the time one carrier spends here.
class LineStation {
  static const _fork = SimStepDef(10, 'project.line.positions');
  static const _legBlock = 1000;

  final List<SimChain> legs;
  final List<CycleSummary> _history = [];
  Duration _elapsed = Duration.zero;
  Duration _total = Duration.zero, _worst = Duration.zero;
  Duration _last = Duration.zero;
  int _cycles = 0;

  LineStation(this.legs);

  SimChain? get _single => legs.length == 1 ? legs.single : null;
  bool get running => legs.any((leg) => leg.running);

  void advance(Duration dt) {
    if (running) _elapsed += dt;
  }

  /// The station counted a part, good or rejected.
  void completed() {
    if (_single != null) return;
    _cycles++;
    _last = _elapsed;
    _total += _last;
    if (_last > _worst) _worst = _last;
    _history.add(CycleSummary(
        cycleNo: _cycles,
        total: _last,
        workTime: _last,
        byClass: [
          for (final c in TimeClass.values)
            c == TimeClass.work ? _last : Duration.zero
        ]));
    if (_history.length > SimChain.historyDepth) _history.removeAt(0);
    _elapsed = Duration.zero;
  }

  List<SequenceStep> get rows {
    final single = _single;
    if (single != null) return single.rows;
    return [
      SequenceStep(
          stepNo: _fork.stepNo,
          stepName: _fork.name,
          timeClass: _fork.timeClass,
          visited: _cycles > 0,
          lastDuration: _last,
          active: running,
          elapsed: running ? _elapsed : Duration.zero),
      for (var i = 0; i < legs.length; i++)
        for (final row in legs[i].rows) _legRow(row, i + 1),
    ];
  }

  SequenceStep _legRow(SequenceStep row, int leg) => SequenceStep(
      stepNo: leg * _legBlock + row.stepNo,
      branch: leg,
      stepName: row.stepName,
      awaitingLabel: row.awaitingLabel,
      awaitsPath: row.awaitsPath,
      timeClass: row.timeClass,
      expected: row.expected,
      visited: row.visited,
      lastDuration: row.lastDuration,
      active: row.active,
      elapsed: row.elapsed,
      timedOut: row.timedOut,
      errorActive: row.errorActive,
      errorSourcePath: row.errorSourcePath,
      warningActive: row.warningActive,
      warningKey: row.warningKey,
      warningSourcePath: row.warningSourcePath);

  StepInfo info({required bool starved, required bool blocked}) {
    final single = _single;
    if (single != null) {
      return single.currentInfo(starved: starved, blocked: blocked);
    }
    return running
        ? StepInfo(
            stepNo: _fork.stepNo,
            stepName: _fork.name,
            timeClass: _fork.timeClass)
        : const StepInfo();
  }

  Duration get elapsed =>
      _single?.currentElapsed ?? (running ? _elapsed : Duration.zero);

  /// The stall watchdog follows the main line. A leg guards its own row.
  bool get timedOut => _single?.currentTimedOut ?? false;

  List<CycleSummary> get history =>
      _single?.history ?? List.unmodifiable(_history);

  Duration get lastCycleTime => _single?.lastCycleTime ?? _last;

  Duration get bestCycleTime {
    final rows = history;
    return rows.isEmpty
        ? Duration.zero
        : rows.map((c) => c.total).reduce((a, b) => a < b ? a : b);
  }

  CycleProfile? get lastProfile {
    final single = _single;
    if (single != null) return single.lastProfile;
    if (_cycles == 0) return null;
    return CycleProfile(
        cycleNo: _cycles,
        total: _last,
        workTime: _last,
        steps: [
          StepTiming(_fork.stepNo, _fork.name, _fork.timeClass, _last,
              _fork.expected)
        ]);
  }

  List<StepStat> get stats =>
      _single?.stats ??
      [
        if (_cycles > 0)
          StepStat(_fork.stepNo, _fork.name, _fork.timeClass,
              _total ~/ _cycles, _worst)
      ];
}

/// How long a work position takes for its job (§8.11.4(a)).
class PositionTiming {
  int _count = 0;
  Duration _last = Duration.zero, _total = Duration.zero;
  Duration _min = Duration.zero, _max = Duration.zero;

  void add(Duration took) {
    _last = took;
    _total += took;
    if (_count == 0 || took < _min) _min = took;
    if (took > _max) _max = took;
    _count++;
  }

  List<CommandTiming> get rows => _count == 0
      ? const []
      : [
          CommandTiming(1, 'project.line.process', _count, _last, _min, _max,
              _total ~/ _count)
        ];
}
