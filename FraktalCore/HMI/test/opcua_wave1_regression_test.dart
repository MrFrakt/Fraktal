import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/opcua_repository.dart';
import 'package:fraktal_hmi/data/opcua_session_client.dart';
import 'package:fraktal_hmi/domain/types.dart';

const _base = 'PLC1/MAIN/Press';

Future<void> _waitFor(bool Function() condition) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('condition not met');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  test('a degraded-link hold release still attempts the mailbox commit',
      () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(milliseconds: 20));
    addTearDown(repository.dispose);
    await repository.setHoldRun('Press', true);
    client.blockSnapshots = true;
    await repository
        .linkState()
        .firstWhere((state) => state == LinkState.down)
        .timeout(const Duration(seconds: 2));

    await repository.setHoldRun('Press', false);
    expect(client.releaseAttempts, 1);
    expect(client.writes['$_base/HmiRequest/BoolValue'], isFalse);
    client.snapshotRelease.complete();
  });

  test('a missed hold release is retried when the link returns LIVE', () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(milliseconds: 20));
    addTearDown(repository.dispose);
    await repository.setHoldRun('Press', true);
    client.blockSnapshots = true;
    await repository
        .linkState()
        .firstWhere((state) => state == LinkState.down)
        .timeout(const Duration(seconds: 2));
    client.failNextRelease = true;
    await repository.setHoldRun('Press', false);
    expect(client.releaseAttempts, 1);

    client.snapshotRelease.complete();
    await _waitFor(() => client.releaseAttempts >= 2);
    expect(client.lastReleaseAccepted, isTrue);
  });

  test('disposal sends the active hold release before closing the client',
      () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(days: 1));
    await repository.setHoldRun('Press', true);
    repository.dispose();
    await client.closed.future.timeout(const Duration(seconds: 3));

    expect(client.releaseAttempts, 1);
    expect(client.falseReleaseBeforeClose, isTrue);
    expect(client.writes['$_base/HmiRequest/BoolValue'], isFalse);
  });

  test('a degraded-link release is confirmed again once the link is LIVE',
      () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(milliseconds: 20));
    addTearDown(repository.dispose);
    await repository.setHoldRun('Press', true);
    client.blockSnapshots = true;
    await repository
        .linkState()
        .firstWhere((state) => state == LinkState.down)
        .timeout(const Duration(seconds: 2));
    // The commit is written, but no acknowledgement can be read while down.
    await repository.setHoldRun('Press', false);
    expect(client.releaseAttempts, 1);

    client.snapshotRelease.complete();
    await _waitFor(() => client.releaseAttempts >= 2);
  });

  test('a stale release acknowledgement cannot clear a newer owed release',
      () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(days: 1));
    await repository.setHoldRun('Press', true);
    // Release #1 commits, but its acknowledgement is held back.
    client.frozenAck = client.sequence;
    final release1 = repository.setHoldRun('Press', false);
    await _waitFor(() => client.releaseAttempts == 1);
    // Press #2 and release #3 queue behind it; #3 is lost on the wire.
    final press2 = repository.setHoldRun('Press', true);
    final release3 = repository.setHoldRun('Press', false);
    client.failNextRelease = true;
    client.frozenAck = null;
    await Future.wait([release1, press2, release3]);
    expect(client.releaseAttempts, 2);
    expect(client.lastReleaseAccepted, isFalse);

    // Press #2 may have latched, so a release is still owed and disposal
    // sends it. Release #1's late acknowledgement must not have cleared it.
    repository.dispose();
    await client.closed.future.timeout(const Duration(seconds: 3));
    expect(client.releaseAttempts, 3);
    expect(client.falseReleaseBeforeClose, isTrue);
  });

  test('disposal releases a hold even behind a slow in-flight request',
      () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(days: 1));
    await repository.setHoldRun('Press', true);
    // A mode request commits, then its acknowledgement read stalls on the
    // transport.
    client.stallReads = Completer<void>();
    unawaited(repository.setMode('Press', UnitMode.manual));
    await _waitFor(() => client.events.length >= 2);

    final started = DateTime.now();
    repository.dispose();
    await client.closed.future.timeout(const Duration(seconds: 3));
    expect(client.falseReleaseBeforeClose, isTrue);
    expect(DateTime.now().difference(started),
        lessThan(const Duration(milliseconds: 1500)));
  });

  test('a non-finite topology parent index does not break module I/O view',
      () async {
    final client = _Wave1Client()
      ..extra = {'PLC1/MAIN/Topology/Nodes[1]/ParentIdx': double.nan};
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(days: 1));
    addTearDown(repository.dispose);

    expect(() => repository.setModuleIoViewActive('Press'), returnsNormally);
  });

  test('a parameter-set export is not capped at 32 records', () async {
    final client = _Wave1Client()..documentLines = 64;
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(days: 1));
    addTearDown(repository.dispose);

    final document = await repository
        .exportConfigSet('Press', 'large')
        .timeout(const Duration(seconds: 10));
    expect(document?.split('\n'), hasLength(65));
  });

  test('set listing reads zero-based answers without an interleaved request',
      () async {
    final client = _Wave1Client();
    final repository = await OpcUaRepository.connectWithClient(client,
        refreshInterval: const Duration(days: 1));
    addTearDown(repository.dispose);

    final listing = repository.listConfigSets('Press');
    final mode = repository.setMode('Press', UnitMode.manual);
    final sets = await listing.timeout(const Duration(seconds: 2));
    expect(await mode, isTrue);
    expect(sets?.map((set) => set.name), ['commissioning', 'production']);
    expect(sets?.map((set) => set.recordCount), [1, 2]);
    final answer = client.events.indexOf('read-set-answer');
    final commits = [
      for (var i = 0; i < client.events.length; i++)
        if (client.events[i].startsWith('commit:')) i,
    ];
    expect(commits, hasLength(2));
    expect(answer, greaterThan(commits.first));
    expect(answer, lessThan(commits.last));
    expect(
        client.readPaths.any((paths) =>
            paths.contains('$_base/ConfigSets/ConfigSets[0]/SetName')),
        isTrue);
  });
}

class _Wave1Client implements OpcUaSessionClient, OpcUaBulkReadClient {
  int sequence = 0;
  int pendingKind = 0;
  int pendingInt = 0;
  bool pendingBool = false;
  int? frozenAck;
  Completer<void>? stallReads;
  int documentLines = 0;
  Map<String, Object?> extra = const {};
  bool blockSnapshots = false;
  bool failNextRelease = false;
  bool falseReleaseBeforeClose = false;
  bool lastReleaseAccepted = false;
  int snapshotCalls = 0;
  int releaseAttempts = 0;
  final snapshotRelease = Completer<void>();
  final closed = Completer<void>();
  final writes = <String, Object>{};
  final events = <String>[];
  final readPaths = <List<String>>[];

  Map<String, Object?> get values => {
        '$_base/Status/Name': 'Press',
        '$_base/Status/ModuleType': ModuleType.unit.index,
        '$_base/Status/State': ExecState.ready.index,
        '$_base/ModeActivePublished': UnitMode.auto.index,
        '$_base/SupportedModesPublished': [true, true, true, true],
        '$_base/HmiRequest/Sequence': sequence,
        '$_base/HmiResponse/AckSequence': frozenAck ?? sequence,
        '$_base/HmiResponse/Accepted': (frozenAck ?? sequence) != 0,
        '$_base/ConfigSetDocument': 'line$pendingInt',
        '$_base/ConfigSetDocumentLines': documentLines,
        ...extra,
        '$_base/HmiResponse/Diagnostic': '',
        '$_base/ConfigSetCount': 2,
        '$_base/ConfigSets/ConfigSets[0]/SetName': 'commissioning',
        '$_base/ConfigSets/ConfigSets[0]/RootIdentity': 'Press',
        '$_base/ConfigSets/ConfigSets[0]/Kind': CfgKind.stationCfg.index,
        '$_base/ConfigSets/ConfigSets[0]/RecordCount': 1,
        '$_base/ConfigSets/ConfigSets[0]/ConfigRev': 10,
        '$_base/ConfigSets/ConfigSets[1]/SetName': 'production',
        '$_base/ConfigSets/ConfigSets[1]/RootIdentity': 'Press',
        '$_base/ConfigSets/ConfigSets[1]/Kind': CfgKind.stationCfg.index,
        '$_base/ConfigSets/ConfigSets[1]/RecordCount': 2,
        '$_base/ConfigSets/ConfigSets[1]/ConfigRev': 11,
      };

  @override
  Future<Map<String, Object?>> snapshot() async {
    snapshotCalls++;
    if (blockSnapshots && snapshotCalls > 1) await snapshotRelease.future;
    final current = values;
    return {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'truncated': false,
      'nodeCount': current.length,
      'paths': current.keys.toList(),
      'values': current,
      'freshnessBudget': const {
        'schemaVersion': 1,
        'pollPeriodMs': 20,
        'fastGoodMs': 100,
        'fastExpiryMs': 200,
        'slowPeriodMs': 50,
        'slowGoodMs': 100,
        'slowExpiryMs': 200,
      },
      'sampleAgeMs': 0,
      'dataValues': {
        for (final entry in current.entries)
          entry.key: {
            'value': entry.value,
            'status': 0,
            'tier': 'fast',
            'ageMs': 0,
          },
      },
    };
  }

  @override
  Future<Map<String, Object?>> readValues(List<String> paths) async {
    readPaths.add(List.of(paths));
    final stall = stallReads;
    if (stall != null) await stall.future;
    if (paths.any((path) => path.contains('/ConfigSets/'))) {
      events.add('read-set-answer');
    }
    final current = values;
    return {for (final path in paths) path: current[path]};
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) async {
    writes[path] = value;
    if (path.endsWith('/HmiRequest/Kind')) pendingKind = (value as num).toInt();
    if (path.endsWith('/HmiRequest/BoolValue')) pendingBool = value == true;
    if (path.endsWith('/HmiRequest/IntValue')) {
      pendingInt = (value as num).toInt();
    }
    if (path.endsWith('/HmiRequest/Sequence')) {
      events.add('commit:$pendingKind');
      if (!pendingBool) {
        releaseAttempts++;
        if (failNextRelease) {
          failNextRelease = false;
          lastReleaseAccepted = false;
          return false;
        }
      }
      sequence = (value as num).toInt();
      lastReleaseAccepted = !pendingBool;
    }
    return true;
  }

  @override
  Future<void> close() async {
    falseReleaseBeforeClose = releaseAttempts > 0 && !pendingBool;
    if (!closed.isCompleted) closed.complete();
  }
}
