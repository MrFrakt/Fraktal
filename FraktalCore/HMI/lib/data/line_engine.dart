/// Local, deterministic plant. One scan produces both the HMI and scene state.
library;

import '../domain/types.dart';
import 'automatic_line.dart';
import 'line_mes.dart';
import 'line_station.dart';
import 'line_transport.dart';
import 'sim_sequence.dart';

const lineTick = Duration(milliseconds: 250);
const _unload = 'Conveyor.LiftOut.Entry';
const _meter = 'Conveyor.Meter';

class LineStop {
  final String path;
  final String role;
  final SimChain chain;
  String? uid;
  String lastUid = '';
  DemoJob? job;
  int dwell = 0;
  bool released = false;
  int good = 0, nok = 0;
  List<MeasRecord> records = const [];
  final timing = PositionTiming();
  Verdict verdict = Verdict.none;
  String get wp => path.substring(0, path.length - 5);
  bool get dock => AutomaticLine.readerStops.contains(path);
  String get action => chain.currentStep?.name.split('.').last ?? '';
  int get index => ((chain.currentStep?.stepNo ?? 10) ~/ 100);
  double get progress => chain.currentStep == null
      ? 0
      : (chain.currentElapsed.inMilliseconds /
              chain.currentStep!.nominal.inMilliseconds)
          .clamp(0, 1)
          .toDouble();

  LineStop(this.path, this.role, this.chain);
}

class _Travel {
  final CarrierTransfer grant;
  final int duration;
  int ticks = 0;
  _Travel(this.grant, this.duration);
}

class LineEngine {
  static final route = AutomaticLine.slots;
  static const carriers = [
    'C07',
    'C08',
    'C09',
    'C10',
    'C11',
    'C12',
    'C13',
    'C14'
  ];
  final DateTime epoch;
  int tick = 0;
  String model;
  String? requestedModel;
  DateTime get now => epoch.add(lineTick * tick);
  final LineTransport transport;
  late final LineMes mes = LineMes(transport, clock: () => now, capacity: 256);
  final stops = <String, LineStop>{};
  late final stations = {
    for (final root in AutomaticLine.roots)
      if (AutomaticLine.positionsOf(root.path).isNotEmpty)
        root.path: LineStation([
          for (final wp in AutomaticLine.positionsOf(root.path))
            stops['${wp.path}.Dock']!.chain
        ])
  };
  final _moving = <_Travel>[];
  final _made = <String, Set<String>>{};
  final _rejected = <String>{};

  final completed = <String, int>{};
  final rejects = <String, int>{};
  final _returning = <String, int>{};
  final _frozen = <String>{};
  bool armed = false, rejectNext = false, missRead = false;
  String? fault, robot;
  bool jammed = false;
  int _jamTicks = 0;
  bool loseAck = false;
  int _retryAt = 0;
  int _confirmedUntil = 0;
  bool get blocked => requestedModel != null;
  bool get healthy => fault == null;
  final Map<String, int> _readerWait = {};
  int get workInProgress => _made.length;
  final _details = <String, List<MeasRecord>>{};
  List<MeasRecord> results(String serial) =>
      List.unmodifiable(_details[serial] ?? const <MeasRecord>[]);

  LineEngine({required this.epoch, this.model = 'A3', int count = 8})
      : transport = LineTransport({
          for (var i = 0; i < count; i++)
            route[(route.length - i) % route.length]:
                i < carriers.length ? carriers[i] : 'C${i + 7}'
        }) {
    if (!AutomaticLine.recipes.containsKey(model))
      throw ArgumentError.value(model);
    for (final path in route) {
      final wp =
          path.endsWith('.Dock') ? path.substring(0, path.length - 5) : '';
      final role = wp.isEmpty
          ? path.split('.').last
          : AutomaticLine.positions
              .firstWhere((n) => n.path == wp)
              .typeKey
              .split('.')
              .last;
      final defs = <SimStepDef>[];
      void add(int n, String name, int scans, String target) {
        final key = target.isEmpty ? path : '$wp.$target';
        defs.add(SimStepDef(n, 'project.line.$name',
            awaitsPath: key,
            awaitingLabel: key,
            expected: lineTick * (scans + 5),
            nominal: lineTick * scans));
      }

      switch (role) {
        case 'electricalPosition':
          add(10, 'contact', 4, 'Electrical.Contactor');
          add(20, 'test', 39, 'Electrical.Tester');
          add(30, 'retract', 4, 'Electrical.Contactor');
        case 'visionPosition':
          add(10, 'expose', 4, 'Inspection.Camera');
          add(20, 'inspect', 4, 'Inspection.Camera');
        case 'lidPosition':
          add(10, 'feed', 4, 'LidAssembly.Bowl');
          add(20, 'grip', 4, 'LidAssembly.Gripper');
          add(30, 'slide', 5, 'LidAssembly.Slide');
          add(40, 'seat', 4, 'LidAssembly.Z');
          add(50, 'withdraw', 5, 'LidAssembly.Slide');
        case 'fasteningPosition':
          for (var i = 1; i <= 4; i++) {
            add(i * 100, 'position', 4, 'Fasten.AxisX');
            add(i * 100 + 10, 'supply', 2, 'Fasten.Feed');
            add(i * 100 + 20, 'lower', 2, 'Fasten.Z');
            add(i * 100 + 30, 'torque', 3, 'Fasten.Spindle');
            add(i * 100 + 40, 'raise', 2, 'Fasten.Z');
          }
          add(500, 'park', 4, 'Fasten.AxisY');
        case 'leakPosition':
          add(10, 'load', 11, 'Chamber');
          add(20, 'close', 4, 'Chamber.Door');
          add(30, 'clamp', 4, 'Chamber.Clamp');
          add(40, 'fill', 12, 'Chamber.LeakTester');
          add(50, 'stabilize', 20, 'Chamber.LeakTester');
          add(60, 'measure', 62, 'Chamber.LeakTester');
          add(70, 'vent', 6, 'Chamber.LeakTester');
          add(80, 'unclamp', 4, 'Chamber.Clamp');
          add(90, 'open', 4, 'Chamber.Door');
          add(100, 'return', 11, 'Chamber');
        default:
          add(10, 'transfer', 4, '');
      }
      stops[path] = LineStop(
          path,
          role,
          SimChain(
              steps: defs,
              repeats: false,
              duration: (s, _) => s.nominal,
              nextStep: (s, _) => s.stepNo == 340 && model == 'A3' ? 500 : null,
              holds: (s) =>
                  s.stepNo == 30 &&
                  role == 'leakPosition' &&
                  jammed &&
                  faultTarget == path,
              onComplete: (s, _, __) {
                if (role == 'leakPosition' &&
                    (s.stepNo == 10 || s.stepNo == 100)) robot = null;
              }));
      final uid = transport.occupant(path);
      if (uid != null) _arrive(path, uid);
    }
  }

  String? faultTarget;
  void clearObstruction() {
    armed = false;
    jammed = false;
    _jamTicks = 0;
  }

  bool reset() {
    if (jammed || fault == null) return false;
    final chain = stops[faultTarget]!.chain;
    chain.clearErrors();
    chain.restartStep();
    fault = null;
    faultTarget = null;
    return true;
  }

  void _arrive(String path, String uid) {
    final s = stops[path]!;
    s.uid = uid;
    s.lastUid = uid;
    s.verdict = Verdict.none;
    s.records = const [];
    s.job = mes.activeJob(uid);
    s.released = false;
    s.dwell = 0;
    s.chain.park();
  }

  bool _enabled(String p) =>
      !_frozen.any((key) => p == key || p.startsWith('$key.'));
  bool _canEnter(String path) =>
      transport.available(path) &&
      _enabled(path) &&
      (_returning[path] ?? 0) == 0 &&
      !(path.startsWith('Station1000.') && fault != null);
  bool _processing(String path) =>
      _enabled(path) && !(path.startsWith('Station1000.') && fault != null);

  void scan({Iterable<String> stopped = const []}) {
    tick++;
    _frozen
      ..clear()
      ..addAll(stopped);
    if (tick >= _retryAt && mes.online && mes.pendingCount > 0) {
      if (loseAck && _retryAt == 0) {
        loseAck = false;
        mes.deliver(loseAcknowledgement: true);
        _retryAt = tick + 12;
      } else {
        if (_retryAt > 0) _confirmedUntil = tick + 12;
        _retryAt = 0;
        for (var i = 0; i < 3; i++) {
          if (!mes.deliver()) break;
        }
      }
    }
    if (requestedModel != null &&
        _made.isEmpty &&
        mes.pendingCount == 0 &&
        mes.online) {
      model = requestedModel!;
      requestedModel = null;
    }
    if (_enabled('Conveyor')) {
      for (final lift in _returning.keys.toList()) {
        if (_returning[lift]! > 0) _returning[lift] = _returning[lift]! - 1;
      }
      for (final trip in _moving.toList()) {
        final g = trip.grant;
        if (!_processing(g.to) || !_processing(g.from)) continue;
        if (++trip.ticks < trip.duration) continue;
        final reads = stops[g.to]!.dock;
        if (reads && missRead) {
          missRead = false;
          _readerWait[g.to] = tick + 10;
        }
        if ((_readerWait[g.to] ?? 0) > tick) continue;
        _readerWait.remove(g.to);
        if (transport.confirmArrival(g, readUid: reads ? g.uid : null)) {
          _arrive(g.to, g.uid);
          _moving.remove(trip);
        }
      }
    }
    for (final station in stations.entries) {
      if (_processing('${station.key}.')) station.value.advance(lineTick);
    }
    for (final p in route.reversed) {
      final s = stops[p]!;
      if (s.uid == null || !_processing(p)) continue;
      s.dwell++;
      if (!s.released) _work(s);
    }
    if (!_enabled('Conveyor')) return;
    final grants = <CarrierTransfer>[];
    for (var i = 0; i < route.length; i++) {
      final p = route[i], s = stops[p]!, to = route[(i + 1) % route.length];
      if (!s.released || s.uid == null || !_processing(p) || !_canEnter(to))
        continue;
      final transfer = transport.reserve(p);
      if (transfer != null) grants.add(transfer);
    }
    for (final g in grants) {
      if (!transport.confirmExit(g)) continue;
      final s = stops[g.from]!;
      s.uid = null;
      s.job = null;
      s.released = false;
      s.dwell = 0;
      if (g.from == 'Conveyor.LiftIn' || g.from == 'Conveyor.LiftOut')
        _returning[g.from] = 12;
      _moving.add(_Travel(
          g,
          g.from == 'Conveyor.ReturnDrive' || g.to == 'Conveyor.ReturnDrive'
              ? 14
              : 5));
    }
  }

  bool exiting(String path) => _moving.any((t) => t.grant.from == path);
  bool readPending(String path) => _readerWait.containsKey(path);
  void _work(LineStop s) {
    final uid = s.uid!, p = s.path;
    if (!s.dock) {
      if (p == _meter) {
        if (s.dwell < 4) return;
        if (requestedModel == null && s.job == null) {
          final job = mes.load(
              order: model == 'A3' ? 'DEMO-08' : 'DEMO-09',
              model: model,
              revision: 'R2',
              lot: 'LOT-01');
          if (job == null) return;
          _made[uid] = {};
          s.job = job;
          _details[job.serial] = [];
        }
      } else if (p == _unload) {
        if (s.dwell < 5) return;
        if (s.job != null) {
          if (!mes.unload(s.job!)) return;
          _count('Conveyor', _rejected.remove(uid));
          _made.remove(uid);
          s.job = null;
          if (_details.length > 80) _details.remove(_details.keys.first);
        }
      } else if (p == 'Conveyor.LiftIn' || p == 'Conveyor.LiftOut') {
        if (s.dwell < 10) return;
      } else if (s.dwell < 3) return;
      s.released = true;
      return;
    }
    if (s.dwell < 2) return;
    final job = s.job;
    if (job == null ||
        _rejected.contains(uid) ||
        _made[uid]!.contains(s.role)) {
      s.released = true;
      return;
    }
    if (!s.chain.running && !s.chain.finished) {
      if (s.role == 'electricalPosition' || s.role == 'leakPosition') {
        final next = route[route.indexOf(p) + 1];
        if (stops[next]!.role == s.role && _canEnter(next)) {
          s.released = true;
          return;
        }
      }
      if (!mes.begin(job, s.wp)) return;
      s.records = [];
      s.verdict = Verdict.none;
      s.chain.restart(clearChart: true);
    }
    if (s.chain.running) {
      if (s.action == 'load' || s.action == 'return') {
        if (robot != null && robot != p) return;
        robot = p;
      }
      if (s.action == 'clamp' && armed && !jammed) {
        faultTarget = p;
        jammed = true;
        armed = false;
      }
      if (s.action == 'clamp' &&
          jammed &&
          faultTarget == p &&
          ++_jamTicks >= 16) {
        fault = '${s.wp}.Chamber.Clamp';
        s.chain.raiseError(30, fault!);
        return;
      }
      if (!s.chain.advance(lineTick)) return;
      s.timing.add(s.chain.lastCycleTime);
      final bad = s.role == 'visionPosition' && rejectNext;
      if (bad) rejectNext = false;
      s.verdict = bad ? Verdict.nok : Verdict.ok;
      s.records = _measure(s, bad);
    }
    final failed = s.verdict == Verdict.nok;
    if (!mes.finish(job, s.wp, s.verdict,
        reason: failed ? 2023 : 0, records: s.records)) return;
    _details[job.serial]!.addAll(s.records);
    if (failed) {
      _rejected.add(uid);
      s.nok++;
    } else {
      s.good++;
    }
    _made[uid]!.add(s.role);
    if (failed ||
        const ['lidPosition', 'fasteningPosition', 'leakPosition']
            .contains(s.role)) {
      final root = p.split('.').first;
      _count(root, failed);
      stations[root]!.completed();
    }
    s.released = true;
  }

  void _count(String root, bool bad) {
    (bad ? rejects : completed).update(root, (n) => n + 1, ifAbsent: () => 1);
  }

  List<MeasRecord> _measure(LineStop s, bool bad) {
    final delta = (s.good % 5 - 2) * 0.01;
    return switch (s.role) {
      'electricalPosition' => [
          MeasRecord('Resistance', 12.1 + delta, 11, 13, 12, 'Ω', true)
        ],
      'visionPosition' => [
          MeasRecord('Score', bad ? 61 : 98, 90, 100, 100, '%', !bad)
        ],
      'lidPosition' => [const MeasRecord('Lid seated', 1, 1, 1, 1, '', true)],
      'fasteningPosition' => [
          for (var i = 1; i <= AutomaticLine.recipes[model]!.length; i++) ...[
            MeasRecord(
                'Torque $i', 1.2 + delta + i * 0.01, 1, 1.5, 1.2, 'Nm', true),
            MeasRecord('Angle $i', 87.0 + i, 80, 100, 90, '°', true)
          ]
        ],
      _ => [MeasRecord('Pressure drop', 0.6 + delta, 0, 1, 0.5, 'mbar', true)]
    };
  }

  double deck(String path) {
    final s = stops[path]!;
    final f = s.uid != null
        ? (s.dwell / 10).clamp(0, 1).toDouble()
        : ((_returning[path] ?? 0) / 8).clamp(0, 1).toDouble();
    return path == 'Conveyor.LiftIn' ? f : 1 - f;
  }

  /// Self-contained scene snapshot. Slot indices reference the manifest.
  Map<String, Object?> frame({bool trace = true}) {
    final cars = <String, List<Object?>>{};
    void place(String uid, String source, String dest, double u) {
      final job = mes.activeJob(uid);
      final done = _made[uid] ?? const <String>{};
      final s = stops[source]!;
      final screws = done.contains('fasteningPosition')
          ? AutomaticLine.recipes[job!.model]!.length
          : s.role == 'fasteningPosition' && s.chain.running
              ? (s.index - 1 + (s.action == 'raise' ? 1 : 0))
                  .clamp(0, AutomaticLine.recipes[model]!.length)
              : 0;
      cars[uid] = [
        route.indexOf(source),
        route.indexOf(dest),
        u,
        job?.serial ?? '',
        done.contains('lidPosition'),
        screws,
        _rejected.contains(uid)
      ];
    }

    for (final s in stops.values) {
      if (s.uid != null) place(s.uid!, s.path, s.path, 0);
    }
    for (final trip in _moving) {
      final g = trip.grant;
      place(g.uid, g.from, g.to,
          (trip.ticks / trip.duration).clamp(0, 1).toDouble());
    }
    return {
      'v': 1,
      'tick': tick,
      'model': model,
      'next': requestedModel,
      'cars': cars,
      'lifts': [deck('Conveyor.LiftIn'), deck('Conveyor.LiftOut')],
      'ops': {
        for (final s in stops.values)
          if (s.dock && (s.uid != null || readPending(s.path)))
            route.indexOf(s.path).toString(): [
              s.action,
              s.progress,
              s.index,
              s.released,
              readPending(s.path)
            ]
      },
      'robot': robot == null ? null : route.indexOf(robot!),
      'fault': fault,
      'jam': jammed,
      'armed': armed,
      'miss': _readerWait.isNotEmpty || missRead,
      'reject': rejectNext,
      'offline': !mes.online,
      'ack': _retryAt > 0
          ? 'retry'
          : loseAck
              ? 'armed'
              : tick < _confirmedUntil
                  ? 'confirmed'
                  : '',
      'pending': mes.pendingCount,
      'ok': completed['Conveyor'] ?? 0,
      'nok': rejects['Conveyor'] ?? 0,
      if (trace) ...{
        'events': [
          for (final tx in mes.history.reversed.take(192))
            if (tx.event.kind == HostEventKind.processed)
              [
                tx.job.serial,
                tx.job.carrier,
                tx.event.stationPath,
                tx.event.verdict.name,
                tx.event.reasonCode,
                tx.job.order,
                tx.job.lot,
                tx.job.revision,
                [
                  for (final r in tx.records)
                    [r.name, r.value.toStringAsFixed(2), r.unit, r.inTol]
                ],
                tx.event.stamp!.toIso8601String()
              ]
        ],
        'out': [
          for (final u in mes.unloaded.reversed.take(8))
            [u.job.serial, u.job.carrier, u.verdict.name]
        ],
      }
    };
  }
}
