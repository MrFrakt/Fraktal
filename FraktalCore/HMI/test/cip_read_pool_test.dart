import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_opcua_client/src/cip_read_pool.dart';
import 'package:fraktal_opcua_client/src/cip_read_plan.dart';
import 'package:fraktal_opcua_client/src/cip_read_coherence.dart';
import 'package:fraktal_opcua_client/src/cip_transport.dart';
import 'package:fraktal_opcua_client/src/cip_template.dart';
import 'package:fraktal_opcua_client/src/cip_publication.dart';

import 'cip_read_plan_test.dart' as peer;
import 'cip_publication_test.dart' as golden;
import 'cip_transport_test.dart' as network;

class _Wire implements CipReadTransport {
  bool closed = false;
  int calls = 0, closes = 0, aborts = 0;
  @override
  Future<CipReply> request(int service, Uint8List path,
      [Uint8List? data]) async {
    if (closed) throw StateError('closed');
    calls++;
    return CipReply(0, [], Uint8List(0));
  }

  @override
  void abort() {
    closed = true;
    aborts++;
  }

  @override
  Future<void> close() async {
    closed = true;
    closes++;
  }
}

class _Activity {
  final Map<String, int> revisions = {};
  int? fixedRevision;
  int active = 0, maximum = 0;
}

// One controller communication engine, shared by every TCP connection. Wire
// costs advance a deterministic clock; no wall-clock sleeps or PLC writes.
class _ControllerQueue {
  int now = 0;
  Future<void> tail = Future<void>.value();
  Future<CipReply> schedule(bool body, Future<CipReply> Function() readBody) {
    final result = Completer<CipReply>();
    tail = tail.then((_) async {
      await Future<void>.delayed(Duration.zero);
      now += body ? 4000 : 1000;
      try {
        if (body) {
          result.complete(await readBody());
        } else {
          result.complete(CipReply(
              0,
              [],
              Uint8List.fromList([
                0xc4,
                0,
                ...(ByteData(4)..setInt32(0, (now ~/ 10000) * 2, Endian.little))
                    .buffer
                    .asUint8List()
              ])));
        }
      } on Object catch (error, stack) {
        // A queued request on an aborted connection fails, as a destroyed
        // socket's does, instead of escaping the queue unhandled.
        result.completeError(error, stack);
      }
    });
    return result.future;
  }
}

class _QueuedCapture extends peer.CaptureWire {
  final _ControllerQueue controller;
  _QueuedCapture(super.capture, this.controller);
  @override
  Future<CipReply> request(int service, Uint8List encoded, [Uint8List? data]) =>
      controller.schedule(raw.containsKey(path(encoded).first.$1),
          () => super.request(service, encoded, data));
}

// Independent channels complete equal-latency requests together. Virtual time
// advances only after all continuations at the previous instant have run.
class _IndependentController {
  int now = 0;
  bool scheduled = false;
  final events = <(int, void Function())>[];
  Future<CipReply> request(bool body, Future<CipReply> Function() readBody) {
    final result = Completer<CipReply>();
    events.add((
      now + 2000,
      () {
        if (body) {
          readBody().then(result.complete, onError: result.completeError);
        } else {
          result.complete(CipReply(
              0,
              [],
              Uint8List.fromList([
                0xc4,
                0,
                ...(ByteData(4)..setInt32(0, (now ~/ 10000) * 2, Endian.little))
                    .buffer
                    .asUint8List()
              ])));
        }
      }
    ));
    if (!scheduled) {
      scheduled = true;
      Timer.run(flush);
    }
    return result.future;
  }

  void flush() {
    scheduled = false;
    events.sort((a, b) => a.$1.compareTo(b.$1));
    now = events.first.$1;
    final due = events.where((e) => e.$1 == now).toList();
    events.removeWhere((e) => e.$1 == now);
    for (final event in due) event.$2();
    if (events.isNotEmpty && !scheduled) {
      scheduled = true;
      Timer.run(flush);
    }
  }
}

class _IndependentCapture extends peer.CaptureWire {
  final _IndependentController controller;
  _IndependentCapture(super.capture, this.controller);
  @override
  Future<CipReply> request(int service, Uint8List encoded, [Uint8List? data]) =>
      controller.request(raw.containsKey(path(encoded).first.$1),
          () => super.request(service, encoded, data));
}

// A controller that serializes its connections and slows sharply under
// concurrent ones, as Logix Echo did (review Wave 6): one connection reads a
// row well inside the guard's window; a request made while another is
// outstanding costs 600 ms, so parallel rows time out. An aborted
// connection's queued request fails, as a destroyed socket's does.
class _ContendedController {
  int now = 0, outstanding = 0;
  Future<void> tail = Future<void>.value();
  Future<CipReply> schedule(_ContendedCapture wire, bool body,
      Future<CipReply> Function() readBody) {
    final result = Completer<CipReply>();
    if (++outstanding > 1) now += 600000;
    tail = tail.then((_) async {
      await Future<void>.delayed(Duration.zero);
      now += body ? 4000 : 1000;
      try {
        if (wire.closed) throw StateError('aborted');
        result.complete(body
            ? await readBody()
            : CipReply(
                0,
                [],
                Uint8List.fromList([
                  0xc4,
                  0,
                  ...(ByteData(4)
                        ..setInt32(0, (now ~/ 10000) * 2, Endian.little))
                      .buffer
                      .asUint8List()
                ])));
      } on Object catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        outstanding--;
      }
    });
    return result.future;
  }
}

class _ContendedCapture extends peer.CaptureWire {
  final _ContendedController controller;
  _ContendedCapture(super.capture, this.controller);
  @override
  Future<CipReply> request(int service, Uint8List encoded, [Uint8List? data]) =>
      controller.schedule(this, raw.containsKey(path(encoded).first.$1),
          () => super.request(service, encoded, data));
}

// A serializing controller whose publication restarts (a download, a
// Program->Run) at its first concurrent request: only a parallel trial sees it.
class _RestartingController extends _ControllerQueue {
  int outstanding = 0;
  bool restarted = false;
  @override
  Future<CipReply> schedule(bool body, Future<CipReply> Function() readBody) {
    if (++outstanding > 1) restarted = true;
    final reply = restarted && !body
        ? Future.value(CipReply(0, [], Uint8List.fromList([0xc4, 0, 2, 0, 0, 0])))
        : super.schedule(body, readBody);
    return reply.whenComplete(() => outstanding--);
  }
}

// Connections whose publication turns invalid ([onParallel]) at the first
// request that starts while another is in flight: only a parallel trial
// reads it.
class _OverflowingCapture extends _Capture {
  final void Function() onParallel;
  _OverflowingCapture(super.capture, super.activity, this.onParallel);
  @override
  Future<CipReply> request(int service, Uint8List encoded, [Uint8List? data]) {
    if (activity.active > 0) onParallel();
    return super.request(service, encoded, data);
  }
}

class _RestartingCapture extends peer.CaptureWire {
  final _RestartingController controller;
  _RestartingCapture(super.capture, this.controller);
  @override
  Future<CipReply> request(int service, Uint8List encoded, [Uint8List? data]) =>
      controller.schedule(raw.containsKey(path(encoded).first.$1),
          () => super.request(service, encoded, data));
}

class _RecordingWire extends _Wire {
  final List<Uint8List> received;
  _RecordingWire(this.received);
  @override
  Future<CipReply> request(int service, Uint8List path, [Uint8List? data]) {
    received.add(Uint8List.fromList(data!));
    return super.request(service, path, data);
  }
}

class _Capture extends peer.CaptureWire {
  final _Activity activity;
  int active = 0, maximum = 0;
  bool refuseBody = false;
  _Capture(super.capture, this.activity);
  @override
  Future<CipReply> request(int service, Uint8List encoded,
      [Uint8List? data]) async {
    active++;
    activity.active++;
    if (active > maximum) maximum = active;
    if (activity.active > activity.maximum) activity.maximum = activity.active;
    try {
      await Future<void>.delayed(Duration.zero);
      if (refuseBody && raw.containsKey(path(encoded).first.$1)) {
        throw StateError('injected row failure');
      }
      final root = path(encoded).first.$1;
      if (!raw.containsKey(root)) {
        final tick =
            activity.revisions.update(root, (n) => n + 1, ifAbsent: () => 0);
        final token = activity.fixedRevision ??
            (frozen
                ? 2
                : torn
                    ? 2 + 2 * tick
                    // Stable epochs for the golden replay; torn/frozen cases
                    // independently exercise refusal without mixed payload.
                    : 2 + 2 * (tick ~/ 64));
        return CipReply(
            0,
            [],
            Uint8List.fromList([
              0xc4,
              0,
              ...(ByteData(4)..setInt32(0, token, Endian.little))
                  .buffer
                  .asUint8List()
            ]));
      }
      return await super.request(service, encoded, data);
    } finally {
      active--;
      activity.active--;
    }
  }
}

// Keep eight independent, genuinely decoded scalar rows from the capture.
// There are no collection/count barriers in this scheduler counterexample.
CipPublication _independentRows(Map capture) {
  final publication = golden.publication(capture);
  final byParent = <String, List<String>>{};
  for (final field in publication.fields.values) {
    if (field.commandOnly ||
        field.member.isArray ||
        field.member.isStructure ||
        field.path.contains('[*]')) continue;
    final parent = field.path.substring(0, field.path.lastIndexOf('/'));
    byParent.putIfAbsent(parent, () => []).add(field.path);
  }
  final row = byParent.entries.firstWhere((entry) => entry.value.length >= 8);
  final selected = row.value.take(8).toSet();
  final source = publication.records.firstWhere((record) =>
      !record.fragment &&
      (row.key == record.target || row.key.startsWith('${record.target}/')));
  publication.records
    ..clear()
    ..add(CipPublishedRecord(source.source, row.key, source.handle));
  publication.fields.removeWhere((path, _) => !selected.contains(path));
  return publication;
}

class _HeldGroups implements CipGroupedReadTransport {
  final CipReadPool pool;
  final first = Completer<void>(),
      threeFinished = Completer<void>(),
      failureObserved = Completer<void>();
  final bool failThird;
  final int? groupLimit;
  int started = 0, active = 0, maximum = 0, finished = 0;
  bool firstStillHeld = true;
  _HeldGroups(this.pool, {this.failThird = false, this.groupLimit});
  @override
  int get groupConcurrency => groupLimit ?? pool.groupConcurrency;
  @override
  Future<T> withGroup<T>(Future<T> Function(CipReadTransport) work) =>
      pool.withGroup((transport) async {
        final id = started++;
        active++;
        if (active > maximum) maximum = active;
        try {
          if (id == 0) {
            await first.future;
            firstStillHeld = false;
          }
          if (id == 2 && failThird) {
            failureObserved.complete();
            throw StateError('injected group failure');
          }
          return await work(transport);
        } finally {
          active--;
          if (id != 0 && ++finished == 3 && !threeFinished.isCompleted)
            threeFinished.complete();
        }
      });
  @override
  Future<CipReply> request(int service, Uint8List path, [Uint8List? data]) =>
      pool.request(service, path, data);
  @override
  void abort() => pool.abort();
  @override
  Future<void> close() => pool.close();
}

void main() {
  Future<void> expireIdle(network.Peer peer, CipReadPool pool) async {
    final original = await Future.wait(List.generate(
        4, (_) => pool.withGroup((wire) async => wire as CipSocketTransport)));
    for (final socket in peer.connections) {
      socket.destroy();
    }
    final clock = Stopwatch()..start();
    while (original.any((wire) => !wire.closedWhileIdle)) {
      if (clock.elapsed > const Duration(seconds: 2)) {
        fail('Idle peer close was not observed');
      }
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  test(
      'idle-closed pool connections renew before work with the original serial',
      () async {
    final peer = await network.Peer.open();
    final pool =
        await CipReadPool.connect(host: '127.0.0.1', port: peer.server.port);
    try {
      expect(peer.connections.length, 4);
      await expireIdle(peer, pool);
      for (var i = 0; i < 8; i++) {
        final reply = await pool.request(0x0e, cipObjectPath(1, 1, 6));
        reply.requireSuccess();
      }
      expect(peer.connections.length, 8);
    } finally {
      await pool.close();
      await peer.close();
    }
  });

  test('idle renewal refuses a changed controller before invoking row work',
      () async {
    final peer = await network.Peer.open();
    final pool =
        await CipReadPool.connect(host: '127.0.0.1', port: peer.server.port);
    try {
      await expireIdle(peer, pool);
      peer.identitySerial = 1;
      var invoked = false;
      await expectLater(pool.withGroup((wire) async {
        invoked = true;
      }), throwsA(isA<Exception>()));
      expect(invoked, false);
      expect(peer.connections.length, 5);
    } finally {
      await pool.close();
      await peer.close();
    }
  });

  test('a peer close inside a leased row is never retried', () async {
    final peer = await network.Peer.open();
    final pool =
        await CipReadPool.connect(host: '127.0.0.1', port: peer.server.port);
    try {
      await expectLater(pool.withGroup((wire) async {
        await wire.request(0x0e, cipObjectPath(1, 1, 6));
        for (final socket in peer.connections) {
          socket.destroy();
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await wire.request(0x0e, cipObjectPath(1, 1, 6));
      }), throwsA(isA<Exception>()));
      expect(peer.connections.length, 4);
    } finally {
      await pool.close();
      await peer.close();
    }
  });

  test('a transport that failed inside a lease is replaced before reuse (L13)',
      () async {
    final peer = await network.Peer.open();
    final pool =
        await CipReadPool.connect(host: '127.0.0.1', port: peer.server.port);
    try {
      await expectLater(pool.withGroup((wire) async {
        await wire.request(0x0e, cipObjectPath(1, 1, 6));
        // A terminal failure that is not an idle peer close.
        wire.abort();
        throw StateError('row failed');
      }), throwsA(isA<StateError>()));
      expect(peer.connections.length, 4);
      // Every slot is leased at once, so the failed transport is handed out
      // again; it must arrive renewed rather than fail this row too.
      final replies = await Future.wait(List.generate(
          4, (_) => pool.request(0x0e, cipObjectPath(1, 1, 6))));
      for (final reply in replies) {
        reply.requireSuccess();
      }
      expect(peer.connections.length, 5);
    } finally {
      await pool.close();
      await peer.close();
    }
  });

  test('queued read packets retain their validated bytes after caller mutation',
      () async {
    final received = <Uint8List>[];
    final body = Uint8List.fromList([1, 0, 0, 0, 0, 0]);
    final packet = cipEncodeReadBatch(
        [CipBatchRead(cipSymbolPath('Value'), body, 6)], 4000)!;
    final before = Uint8List.fromList(packet);
    // Observe the queued argument without introducing another network owner.
    final recording = _RecordingWire(received);
    final queuedPool = CipReadPool.fromConnected([recording]);
    final release = Completer<void>();
    final occupied = queuedPool.withGroup((_) => release.future);
    final request = queuedPool.request(0x0a, cipObjectPath(2, 1), packet);
    packet.fillRange(0, packet.length, 0);
    release.complete();
    await occupied;
    await request;
    expect(received.single, before);
    await queuedPool.close();
  });
  test('invalid group concurrency refuses before starting any row', () async {
    final capture = golden.fixtures().last['capture'] as Map;
    for (final limit in [0, 5]) {
      final pool = CipReadPool.fromConnected([_Capture(capture, _Activity())]);
      final wire = _HeldGroups(pool, groupLimit: limit);
      final plan = CipReadPlan(_independentRows(capture), wire);
      await expectLater(plan.acquire(), throwsFormatException);
      expect(wire.started, 0);
      await wire.close();
    }
  });

  test('a completed row refills its slot before a slow sibling finishes',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final pool = CipReadPool.fromConnected(
        List.generate(4, (_) => _Capture(capture, activity)));
    final wire = _HeldGroups(pool);
    final plan = CipReadPlan(_independentRows(capture), wire,
        clockUs: () => 0, guard: CipReadCoherenceGuard(clockUs: () => 0));
    final acquisition = plan.acquire();
    try {
      await wire.threeFinished.future;
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(wire.firstStillHeld, true);
      expect(wire.started, greaterThan(4));
      expect(wire.maximum, 4);
    } finally {
      wire.first.complete();
      await acquisition;
      await wire.close();
    }
    expect(wire.active, 0);
    expect(wire.started, 8);
  });

  test('a group failure drains its started sibling before acquisition refuses',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final pool = CipReadPool.fromConnected(
        List.generate(4, (_) => _Capture(capture, activity)));
    final wire = _HeldGroups(pool, failThird: true);
    final plan = CipReadPlan(_independentRows(capture), wire,
        clockUs: () => 0, guard: CipReadCoherenceGuard(clockUs: () => 0));
    var completed = false;
    final acquisition = plan
        .acquire()
        .then<Object?>((_) => null, onError: (Object error) => error)
        .whenComplete(() => completed = true);
    await wire.failureObserved.future;
    expect(completed, false);
    wire.first.complete();
    expect(await acquisition, isA<StateError>());
    expect(wire.active, 0);
    expect(wire.started, lessThanOrEqualTo(4));
    await wire.close();
  });

  test('a guarded group owns its connection through all requests', () async {
    final wires = List.generate(4, (_) => _Wire());
    final pool = CipReadPool.fromConnected(wires);
    final held = <CipReadTransport>{};
    final release = Completer<void>();
    var entered = 0, maximum = 0;
    final jobs = List.generate(
        6,
        (_) => pool.withGroup((wire) async {
              expect(held.add(wire), true);
              entered++;
              if (held.length > maximum) maximum = held.length;
              await release.future;
              for (var i = 0; i < 3; i++) {
                await wire.request(0x52, cipSymbolPath('Value'));
              }
              held.remove(wire);
            }));
    await Future<void>.delayed(Duration.zero);
    expect(entered, 4);
    expect(maximum, 4);
    release.complete();
    await Future.wait(jobs);
    expect(entered, 6);
    expect(wires.fold<int>(0, (n, wire) => n + wire.calls), 18);
    await pool.close();
    expect(wires.every((wire) => wire.closes == 1), true);
  });

  test('close refuses queued and in-flight results without replay', () async {
    final wire = _Wire(), release = Completer<void>();
    final pool = CipReadPool.fromConnected([wire]);
    final first = pool.withGroup((_) async {
      await release.future;
      return 1;
    });
    final second = pool.withGroup((_) async => 2);
    final checks = [
      expectLater(first, throwsA(isA<Exception>())),
      expectLater(second, throwsA(isA<Exception>()))
    ];
    await pool.close();
    release.complete();
    await Future.wait(checks);
    expect(wire.calls, 0);
    expect(wire.closes, 1);
  });

  test('writes and connection services are refused before borrowing a socket',
      () async {
    final wire = _Wire();
    final checked = CipReadPool.fromConnected([wire]);
    for (final service in [0x4d, 0x53, 0x54, 0x5b, 0x4e]) {
      await expectLater(checked.request(service, cipSymbolPath('Value')),
          throwsFormatException);
    }
    expect(wire.calls, 0);
    await checked.close();
  });

  test('all connections pin the first serial and partial opens are closed',
      () async {
    for (final mismatch in [false, true]) {
      final peers = <network.Peer>[];
      for (var i = 0; i < 4; i++) {
        peers.add(await network.Peer.open());
      }
      if (mismatch) peers[1].identitySerial++;
      final bridge = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final sockets = <Socket>[];
      var connections = 0;
      bridge.listen((local) async {
        final index = connections++;
        sockets.add(local);
        final remote =
            await Socket.connect('127.0.0.1', peers[index].server.port);
        sockets.add(remote);
        local.listen(remote.add,
            onDone: remote.destroy, onError: (Object _) => remote.destroy());
        remote.listen(local.add,
            onDone: local.destroy, onError: (Object _) => local.destroy());
      });
      try {
        final future =
            CipReadPool.connect(host: '127.0.0.1', port: bridge.port);
        if (mismatch) {
          await expectLater(future, throwsA(isA<Exception>()));
          expect(connections, 2);
          expect(peers.first.services.last, 0x4e);
        } else {
          final pool = await future;
          expect(pool.groupConcurrency, 4);
          expect(connections, 4);
          await pool.close();
          expect(peers.every((peer) => peer.services.last == 0x4e), true);
        }
      } finally {
        for (final socket in sockets) {
          socket.destroy();
        }
        await bridge.close();
        for (final peer in peers) {
          await peer.close();
        }
      }
    }
  });

  test('controller serialization can invalidate overlapping proof windows',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    Future<Map<String, Object?>> acquire(int concurrency) async {
      final controller = _ControllerQueue();
      final pool = CipReadPool.fromConnected(
          List.generate(4, (_) => _QueuedCapture(capture, controller)));
      addTearDown(pool.close);
      final pub = _independentRows(capture);
      final plan = CipReadPlan(pub, pool,
          groupConcurrencyLimit: concurrency,
          clockUs: () => controller.now,
          guard: CipReadCoherenceGuard(
              maxAttempts: 20, clockUs: () => controller.now));
      expect(await plan.proveProgress(), true);
      await plan.acquire();
      return plan.snapshot();
    }

    final serial = await acquire(1), parallel = await acquire(4);
    expect((serial['values'] as Map).length, 8);
    expect((parallel['values'] as Map).length, lessThan(8));
    for (final sample in (parallel['dataValues'] as Map).values.cast<Map>()) {
      if (sample['status'] != 0) expect(sample.containsKey('value'), false);
    }
  });

  test(
      'startup qualification selects observed throughput without publishing trial data',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    for (final independent in [false, true]) {
      final serial = _ControllerQueue(), parallel = _IndependentController();
      final wires = <CipReadTransport>[
        for (var i = 0; i < 4; i++)
          independent
              ? _IndependentCapture(capture, parallel)
              : _QueuedCapture(capture, serial)
      ];
      final pool = CipReadPool.fromConnected(wires);
      addTearDown(pool.close);
      int clock() => independent ? parallel.now : serial.now;
      final plan = CipReadPlan(_independentRows(capture), pool,
          clockUs: clock,
          guard: CipReadCoherenceGuard(maxAttempts: 20, clockUs: clock));
      final trials = await plan.qualifyConcurrency();
      expect(trials.map((r) => r['concurrentGroups']), [1, 4]);
      expect(plan.groupConcurrency, independent ? 4 : 1);
      expect(plan.snapshot()['values'], isEmpty,
          reason: 'startup values retain no consumer freshness');
      expect(plan.guard.maxAttempts, 20);
      expect(await plan.proveProgress(), true);
      await plan.acquire();
      expect((plan.snapshot()['values'] as Map).length, 8);
    }
  });

  test('an explicit serial limit prevents parallel qualification work',
      () async {
    final capture = golden.fixtures().last['capture'] as Map,
        controller = _ControllerQueue();
    final pool = CipReadPool.fromConnected(
        List.generate(4, (_) => _QueuedCapture(capture, controller)));
    addTearDown(pool.close);
    final plan = CipReadPlan(_independentRows(capture), pool,
        groupConcurrencyLimit: 1,
        clockUs: () => controller.now,
        guard: CipReadCoherenceGuard(
            maxAttempts: 20, clockUs: () => controller.now));
    expect(await plan.qualifyConcurrency(), isEmpty);
    expect(plan.groupConcurrency, 1);
    expect(controller.now, 0);
  });

  test(
      'a controller whose parallel rows time out keeps the session on one '
      'connection (review Wave 6)', () async {
    // The parallel trial's failed row aborted the whole pool, and the
    // session with it, though one connection had just proved the schedule.
    final capture = golden.fixtures().last['capture'] as Map,
        controller = _ContendedController();
    final wires =
        List.generate(4, (_) => _ContendedCapture(capture, controller));
    final opened = <_ContendedCapture>[];
    final pool = CipReadPool.reopening(wires, () async {
      final replacement = _ContendedCapture(capture, controller);
      opened.add(replacement);
      return replacement;
    });
    addTearDown(pool.close);
    final plan = CipReadPlan(_independentRows(capture), pool,
        clockUs: () => controller.now,
        guard: CipReadCoherenceGuard(
            maxAttempts: 20, clockUs: () => controller.now));
    final trials = await plan.qualifyConcurrency();
    expect(trials.map((r) => r['concurrentGroups']), [1, 4]);
    expect(trials.first['coherentValues'], 8);
    expect(trials.last['failed'], isA<String>());
    expect(plan.groupConcurrency, 1);
    expect(pool.groupConcurrency, 1);
    // One connection is kept, a survivor or its replacement; every other is
    // closed, so none contends with the session's own requests.
    expect([...wires, ...opened].where((w) => !w.closed).length, 1);
    expect(plan.snapshot()['values'], isEmpty);
    expect(await plan.proveProgress(), true);
    await plan.acquire();
    expect((plan.snapshot()['values'] as Map).length, 8);
  });

  test(
      'a serializing controller keeps one connection after qualification '
      '(review Wave 6)', () async {
    // Parallel rows read no faster; the three idle connections stayed open
    // and contended with the session's requests (LOGIN past 5 s on Echo).
    final capture = golden.fixtures().last['capture'] as Map,
        controller = _ControllerQueue();
    final wires = List.generate(4, (_) => _QueuedCapture(capture, controller));
    final pool = CipReadPool.fromConnected(wires);
    addTearDown(pool.close);
    final plan = CipReadPlan(_independentRows(capture), pool,
        clockUs: () => controller.now,
        guard: CipReadCoherenceGuard(
            maxAttempts: 20, clockUs: () => controller.now));
    await plan.qualifyConcurrency();
    expect(plan.groupConcurrency, 1);
    expect(pool.groupConcurrency, 1);
    expect(wires.where((w) => w.closed).length, 3);
  });

  test('independent connections are all kept after qualification', () async {
    // Pin: a controller whose connections read in parallel keeps all four.
    final capture = golden.fixtures().last['capture'] as Map,
        controller = _IndependentController();
    final wires =
        List.generate(4, (_) => _IndependentCapture(capture, controller));
    final pool = CipReadPool.fromConnected(wires);
    addTearDown(pool.close);
    final plan = CipReadPlan(_independentRows(capture), pool,
        clockUs: () => controller.now,
        guard: CipReadCoherenceGuard(
            maxAttempts: 20, clockUs: () => controller.now));
    await plan.qualifyConcurrency();
    expect(pool.groupConcurrency, 4);
    expect(wires.where((w) => w.closed), isEmpty);
  });

  test(
      'a connection whose trial row failed is never kept '
      '(review Wave 6 follow-up)', () async {
    // The row's lease ended, and the pool took the connection back, before
    // the trial was aborted: it was not recorded, and the pool could keep it
    // and close the healthy ones.
    final wires = List.generate(4, (_) => _Wire());
    final pool = CipReadPool.fromConnected(wires);
    addTearDown(pool.close);
    final trial = pool.trial();
    await expectLater(
        trial.withGroup<void>((_) async => throw StateError('broken frame')),
        throwsStateError);
    trial.abort();
    await trial.settle();
    expect(trial.aborted, {wires.first});
    expect(wires.first.aborts, 1);
    expect(await pool.retainConnections(1, failed: trial.aborted), isTrue);
    expect([...wires.where((w) => !w.closed)], [wires[1]]);
  });

  test(
      'a publication that restarts during the parallel trial fails discovery '
      '(review Wave 6 follow-up)', () async {
    // The trial caught every error, so a restart (or a changed count or
    // identity) fell back to one connection instead of rediscovering.
    final capture = golden.fixtures().last['capture'] as Map,
        controller = _RestartingController();
    final wires =
        List.generate(4, (_) => _RestartingCapture(capture, controller));
    final pool = CipReadPool.fromConnected(wires);
    addTearDown(pool.close);
    final plan = CipReadPlan(_independentRows(capture), pool,
        clockUs: () => controller.now,
        guard: CipReadCoherenceGuard(
            maxAttempts: 20, clockUs: () => controller.now));
    await expectLater(
        plan.qualifyConcurrency(),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('restarted'))));
    expect(controller.restarted, isTrue);
    // Review 2026-12-04 T2.3: only the trial's own connections were aborted;
    // the pool kept the rest open on a publication that had changed.
    expect(wires.every((wire) => wire.closed), isTrue);
  });

  test(
      'a count beyond its extent in the parallel trial fails discovery '
      '(review 2026-12-04 T2.3)', () async {
    // The count check threw a plain FormatException, which the trial records
    // as a failed row: the session fell back to one connection and read on.
    final fixture = golden.fixtures().last, capture = fixture['capture'] as Map;
    final publication = golden.publication(capture);
    final expected = (fixture['expected'] as Map)['values'] as Map;
    final counted = {
      for (final field in publication.fields.values)
        if (field.annotation['countPath'] is String)
          field.annotation['countPath'] as String
    };
    final path = counted.firstWhere((path) =>
        !path.contains('[') &&
        expected[path] is int &&
        publication.fields[path]!.member.atomic == 0xc4);
    final source = publication.fields[path]!.sources.single;
    final offset = source.chain.fold<int>(0, (n, m) => n + m.offset);
    final activity = _Activity();
    var overflowed = false;
    late final List<_OverflowingCapture> wires;
    void overflow() {
      if (overflowed) return;
      overflowed = true;
      for (final wire in wires) {
        ByteData.sublistView(wire.raw[source.record.source]!)
            .setInt32(offset, 0x7fffffff, Endian.little);
      }
    }

    wires = List.generate(
        4, (_) => _OverflowingCapture(capture, activity, overflow));
    final pool = CipReadPool.fromConnected(wires);
    addTearDown(pool.close);
    var clock = 0;
    final plan = CipReadPlan(publication, pool,
        clockUs: () => clock++,
        guard: CipReadCoherenceGuard(clockUs: () => clock++));
    await expectLater(
        plan.qualifyConcurrency(),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('exceeds'))));
    expect(overflowed, isTrue,
        reason: 'one connection read the publication as it was');
    expect(wires.every((wire) => wire.closed), isTrue);
  });

  test(
      'a counter out of range in the parallel trial fails discovery '
      '(review M-1, coherence-revision-invalid)', () async {
    // The coherence guard reports a counter outside 0..2147483646 as a bad
    // sample, coherence-revision-invalid, which the plan threw as a failed
    // row: the trial fell back to fewer connections and read on.
    final capture = golden.fixtures().last['capture'] as Map;
    final publication = golden.publication(capture);
    final activity = _Activity();
    var invalid = false;
    void corrupt() {
      if (invalid) return;
      invalid = true;
      activity.fixedRevision = 0x7fffffff;
    }

    final wires =
        List.generate(4, (_) => _OverflowingCapture(capture, activity, corrupt));
    final pool = CipReadPool.fromConnected(wires);
    addTearDown(pool.close);
    var clock = 0;
    final plan = CipReadPlan(publication, pool,
        clockUs: () => clock++,
        guard: CipReadCoherenceGuard(clockUs: () => clock++));
    await expectLater(
        plan.qualifyConcurrency(),
        throwsA(isA<FormatException>().having((e) => e.message, 'message',
            contains('Invalid publisher counter'))));
    expect(invalid, isTrue,
        reason: 'one connection read the publication as it was');
    expect(wires.every((wire) => wire.closed), isTrue);
  });

  test(
      'an explicit limit below the pool keeps only the connections it reads on '
      '(review Wave 6 follow-up)', () async {
    final capture = golden.fixtures().last['capture'] as Map;
    for (final limit in [1, 2]) {
      final controller = _IndependentController();
      final wires =
          List.generate(4, (_) => _IndependentCapture(capture, controller));
      final pool = CipReadPool.fromConnected(wires);
      addTearDown(pool.close);
      final plan = CipReadPlan(_independentRows(capture), pool,
          groupConcurrencyLimit: limit,
          clockUs: () => controller.now,
          guard: CipReadCoherenceGuard(
              maxAttempts: 20, clockUs: () => controller.now));
      await plan.qualifyConcurrency();
      expect(plan.groupConcurrency, limit, reason: 'limit $limit');
      expect(pool.groupConcurrency, limit, reason: 'limit $limit');
      expect(wires.where((w) => w.closed).length, 4 - limit,
          reason: 'limit $limit');
      expect(await plan.proveProgress(), true);
      await plan.acquire();
      expect((plan.snapshot()['values'] as Map).length, 8);
    }
  });

  test('startup qualification measures only the applied fast profile',
      () async {
    final capture = golden.fixtures().last['capture'] as Map,
        controller = _IndependentController();
    final pool = CipReadPool.fromConnected(
        List.generate(4, (_) => _IndependentCapture(capture, controller)));
    addTearDown(pool.close);
    final pub = _independentRows(capture), paths = pub.fields.keys.toList();
    final plan = CipReadPlan(pub, pool,
        clockUs: () => controller.now,
        guard: CipReadCoherenceGuard(
            maxAttempts: 20, clockUs: () => controller.now))
      ..excludedPaths = paths.take(4).toSet()
      ..slowPaths = paths.skip(4).take(2).toSet();
    final trials = await plan.qualifyConcurrency();
    expect(trials.map((r) => r['coherentValues']), [2, 2]);
    expect(plan.snapshot()['values'], isEmpty);
  });

  test('parallel row reads preserve all golden values/types and socket bounds',
      () async {
    final fixture = golden.fixtures().last, capture = fixture['capture'] as Map;
    final activity = _Activity();
    final wires = List.generate(4, (_) => _Capture(capture, activity));
    final pool = CipReadPool.fromConnected(wires);
    var clock = 0;
    final plan = CipReadPlan(golden.publication(capture), pool,
        clockUs: () => clock++,
        guard: CipReadCoherenceGuard(clockUs: () => clock++));
    await plan.acquire();
    await plan.acquire();
    final result = plan.snapshot(), expected = fixture['expected'] as Map;
    expect(result['values'], expected['values']);
    expect(result['types'], expected['types']);
    expect(activity.maximum, 4);
    expect(wires.every((wire) => wire.maximum == 1), true);
    await pool.close();
  });

  test('targeted groups share bounded leases without reading unrelated rows',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final wires = List.generate(4, (_) => _Capture(capture, activity));
    final pool = CipReadPool.fromConnected(wires);
    final publication = _independentRows(capture);
    final plan = CipReadPlan(publication, pool,
        clockUs: () => 0, guard: CipReadCoherenceGuard(clockUs: () => 0));
    final paths = publication.fields.keys.take(7).toSet();
    expect(await plan.proveProgress(), true);
    for (var i = 0; i < 8; i++) {
      await plan.acquire(paths: paths);
    }
    expect(activity.maximum, 4);
    expect(wires.every((wire) => wire.maximum == 1), true);
    expect((plan.snapshot()['values'] as Map).keys.toSet(), paths);
    await pool.close();
  });

  test('torn parallel rows cannot retain their earlier Good payload', () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final wires = List.generate(4, (_) => _Capture(capture, activity));
    final pool = CipReadPool.fromConnected(wires);
    final plan = CipReadPlan(golden.publication(capture), pool,
        clockUs: () => 0,
        guard: CipReadCoherenceGuard(maxAttempts: 2, clockUs: () => 0));
    await plan.acquire();
    await plan.acquire();
    expect(plan.snapshot()['values'], isNotEmpty);
    for (final wire in wires) {
      wire.torn = true;
    }
    await plan.acquire();
    expect(plan.snapshot()['values'], isEmpty);
    await pool.close();
  });

  test('a restarted source counter forces rediscovery on every connection',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final wires = List.generate(4, (_) => _Capture(capture, activity));
    final pool = CipReadPool.fromConnected(wires);
    final publication = golden.publication(capture);
    var clock = 0;
    final plan = CipReadPlan(publication, pool,
        clockUs: () => clock++,
        guard: CipReadCoherenceGuard(clockUs: () => clock++));
    await plan.acquire();
    await plan.acquire();
    activity.fixedRevision = 2;
    await expectLater(
        plan.acquire(paths: {'${publication.roots.first}/Status'}),
        throwsFormatException);
    expect(wires.every((wire) => wire.closed), true);
  });

  test('different counts within one revision abort all connections', () async {
    final fixture = golden.fixtures().last, capture = fixture['capture'] as Map;
    final publication = golden.publication(capture);
    final expected = (fixture['expected'] as Map)['values'] as Map;
    final counts = {
      for (final field in publication.fields.values)
        if (field.annotation['countPath'] is String)
          field.annotation['countPath'] as String
    };
    final path = counts.firstWhere((path) =>
        !path.contains('[') &&
        expected[path] is int &&
        (expected[path] as int) > 0 &&
        publication.fields[path]!.member.atomic == 0xc4);
    final source = publication.fields[path]!.sources.single;
    final offset = source.chain.fold<int>(0, (n, m) => n + m.offset);
    expect(CipTemplateDecoder.atomicByteSize(source.member.atomic), 4);
    final activity = _Activity();
    final wires =
        List.generate(4, (_) => _Capture(capture, activity)..frozen = true);
    for (var i = 0; i < wires.length; i++) {
      ByteData.sublistView(wires[i].raw[source.record.source]!)
          .setInt32(offset, i, Endian.little);
    }
    final pool = CipReadPool.fromConnected(wires);
    final plan = CipReadPlan(publication, pool,
        clockUs: () => 0, guard: CipReadCoherenceGuard(clockUs: () => 0));
    await plan.acquire(paths: {path});
    await expectLater(plan.acquire(paths: {path}), throwsFormatException);
    expect(wires.every((wire) => wire.closed), true);
  });

  test('a frozen publisher cannot acquire Good data through parallel sockets',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final wires =
        List.generate(4, (_) => _Capture(capture, activity)..frozen = true);
    final pool = CipReadPool.fromConnected(wires);
    final plan = CipReadPlan(golden.publication(capture), pool,
        clockUs: () => 0, guard: CipReadCoherenceGuard(clockUs: () => 0));
    await plan.acquire();
    await plan.acquire();
    expect(plan.snapshot()['values'], isEmpty);
    await pool.close();
  });

  test('one failed row aborts the whole pool before a snapshot is accepted',
      () async {
    final capture = golden.fixtures().last['capture'] as Map;
    final activity = _Activity();
    final wires = List.generate(4, (_) => _Capture(capture, activity));
    wires.first.refuseBody = true;
    final pool = CipReadPool.fromConnected(wires);
    final plan = CipReadPlan(golden.publication(capture), pool,
        clockUs: () => 0, guard: CipReadCoherenceGuard(clockUs: () => 0));
    await expectLater(plan.acquire(), throwsA(isA<Exception>()));
    expect(wires.every((wire) => wire.closed), true);
  });
}
