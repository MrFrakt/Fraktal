/// In-memory MES for the demo. No endpoint, account or persistent plant data.
library;

import '../domain/types.dart';
import 'automatic_line.dart';
import 'line_transport.dart';

typedef DemoJob = ({
  String order,
  String serial,
  String carrier,
  String model,
  String revision,
  String lot,
});

/// The job snapshot stays attached to the event even after carrier reuse.
typedef DemoTransaction = ({
  DemoJob job,
  HostEvent event,
  List<MeasRecord> records
});

typedef DemoDisposition = ({
  DemoJob job,
  Verdict verdict,
  int reason,
  DateTime stamp
});

class _ActivePart {
  final DemoJob job;
  int operation = 0;
  String? processingAt;
  Verdict verdict = Verdict.none;
  int reason = 0;
  _ActivePart(this.job);
}

/// Deliver the same event on retry. A simulated lost response can leave the
/// event in both the host history and the sender queue without double counting.
class LineMes {
  final LineTransport transport;
  final DateTime Function() clock;
  final int capacity;
  final _active = <String, _ActivePart>{};
  final _pending = <DemoTransaction>[];
  final _history = <DemoTransaction>[];
  final _unloaded = <DemoDisposition>[];
  final _recent = <String, List<HostEvent>>{};
  final _sequence = <String, int>{};
  final _accepted = <String, int>{};
  int _serial = 0;
  bool online = true;

  LineMes(this.transport, {required this.clock, this.capacity = 64}) {
    if (capacity < 2) throw ArgumentError.value(capacity, 'capacity');
  }

  int get pendingCount => _pending.length;
  List<DemoTransaction> get history => List.unmodifiable(_history);
  List<DemoDisposition> get unloaded => List.unmodifiable(_unloaded);
  List<HostEvent> eventsFor(String root) =>
      List.unmodifiable(_recent[root] ?? const <HostEvent>[]);
  DemoJob? activeJob(String carrier) => _active[carrier]?.job;

  DemoJob? load(
      {required String order,
      required String model,
      required String revision,
      required String lot}) {
    final uid = transport.occupant('Conveyor.Meter');
    if (!online ||
        uid == null ||
        _active.containsKey(uid) ||
        !AutomaticLine.recipes.containsKey(model) ||
        [order, revision, lot].any((v) => v.trim().isEmpty) ||
        _pending.length >= capacity) return null;
    final job = (
      order: order,
      serial: '$model-${(++_serial).toString().padLeft(5, '0')}',
      carrier: uid,
      model: model,
      revision: revision,
      lot: lot
    );
    _active[uid] = _ActivePart(job);
    return job;
  }

  // The two electrical WPs are alternatives, as are the three leak WPs.
  static const _route = [
    'electricalPosition',
    'visionPosition',
    'lidPosition',
    'fasteningPosition',
    'leakPosition'
  ];

  bool begin(DemoJob job, String wp) {
    final part = _active[job.carrier];
    if (part == null ||
        part.job != job ||
        part.verdict != Verdict.none ||
        part.reason != 0 ||
        part.processingAt != null ||
        _pending.length + 2 > capacity ||
        transport.occupant('$wp.Dock') != job.carrier ||
        !AutomaticLine.positions.any((node) =>
            node.path == wp &&
            node.typeKey == 'project.moduleType.${_route[part.operation]}'))
      return false;
    part.processingAt = wp;
    _emit(job, wp, HostEventKind.partReceived);
    _emit(job, wp, HostEventKind.processingStarted);
    return true;
  }

  /// Commit the local result before announcing it. An interrupted operation
  /// emits only the abort outcome. A failed result carries its first cause.
  bool finish(DemoJob job, String wp, Verdict verdict,
      {int reason = 0,
      List<MeasRecord> records = const [],
      bool aborted = false}) {
    final part = _active[job.carrier];
    final needed = verdict == Verdict.nok ? 2 : 1;
    if (part == null ||
        part.job != job ||
        part.processingAt != wp ||
        transport.occupant('$wp.Dock') != job.carrier ||
        _pending.length + needed > capacity ||
        aborted != (verdict == Verdict.none) ||
        (verdict == Verdict.ok
            ? reason != 0 || records.any((r) => !r.inTol)
            : reason <= 0)) {
      return false;
    }
    part.processingAt = null;
    part.reason = reason;
    part.operation++;
    if (aborted || verdict != Verdict.ok || part.operation == _route.length) {
      part.verdict = verdict;
    }
    final snapshot = List<MeasRecord>.unmodifiable(records);
    _emit(job, wp,
        aborted ? HostEventKind.processingAborted : HostEventKind.processed,
        verdict: verdict, reason: reason, records: snapshot);
    if (verdict == Verdict.nok) {
      _emit(job, wp, HostEventKind.nok, verdict: verdict, reason: reason);
    }
    return true;
  }

  /// Only confirmed unload retires a serial. An abort stays incomplete.
  bool unload(DemoJob job) {
    final part = _active[job.carrier];
    if (part == null ||
        part.job != job ||
        part.processingAt != null ||
        (part.verdict == Verdict.none && part.reason == 0) ||
        transport.occupant('Conveyor.LiftOut.Entry') != job.carrier)
      return false;
    if (_unloaded.length == capacity) _unloaded.removeAt(0);
    _unloaded.add((
      job: job,
      verdict: part.verdict,
      reason: part.reason,
      stamp: clock().toUtc()
    ));
    _active.remove(job.carrier);
    return true;
  }

  void _emit(
    DemoJob job,
    String wp,
    HostEventKind kind, {
    Verdict verdict = Verdict.none,
    int reason = 0,
    List<MeasRecord> records = const [],
  }) {
    final root = wp.split('.').first;
    final event = HostEvent(
      sequence: _sequence.update(root, (n) => n + 1, ifAbsent: () => 1),
      kind: kind,
      stationPath: wp,
      partUid: job.serial,
      subject:
          '${job.carrier} · ${job.order} · ${job.lot} · ${job.model} ${job.revision}',
      value: records
          .map((r) => '${r.name} ${r.value.toStringAsFixed(2)} ${r.unit}')
          .join(' · '),
      stamp: clock().toUtc(),
      timeSynchronized: true,
      verdict: verdict,
      reasonCode: reason,
    );
    final ring = _recent.putIfAbsent(root, () => []);
    if (ring.length == capacity) ring.removeAt(0);
    ring.add(event);
    _pending.add((job: job, event: event, records: records));
  }

  /// One FIFO delivery per call. Sequence numbers are scoped to their root.
  bool deliver({bool loseAcknowledgement = false}) {
    if (!online || _pending.isEmpty) return false;
    final next = _pending.first;
    final root = next.event.stationPath.split('.').first;
    if (next.event.sequence > (_accepted[root] ?? 0)) {
      _accepted[root] = next.event.sequence;
      if (_history.length == capacity) _history.removeAt(0);
      _history.add(next);
    }
    if (loseAcknowledgement) return false;
    _pending.removeAt(0);
    return true;
  }
}
