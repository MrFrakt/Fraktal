@Tags(['live'])
library;

// Opt-in commissioning gate for the official simulated TwinCAT starter.
// FRAKTAL_STARTER_LIVE=1 and FRAKTAL_ADS_ENDPOINT must name an isolated runtime.
// Set FRAKTAL_STARTER_SIM_ENDPOINT to the isolated ADS endpoint to exercise
// the simulation-only Hold input while observing it through direct ADS or the
// gateway. StarterTests covers the remaining fault, reset and abort scenarios.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/external_repository_factory_native.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_opcua_client/fraktal_opcua_client.dart'
    show AdsSessionClient, OpcUaWriteType;

void main() {
  final endpoint = Platform.environment['FRAKTAL_ADS_ENDPOINT'];
  final profile = Platform.environment['FRAKTAL_STARTER_PROFILE'] ?? 'starter';
  if (!{'starter', 'first-change'}.contains(profile)) {
    throw ArgumentError.value(profile, 'FRAKTAL_STARTER_PROFILE');
  }
  final firstChange = profile == 'first-change';
  final simEndpoint = Platform.environment['FRAKTAL_STARTER_SIM_ENDPOINT'];
  test('official starter: discovery, manual, HOME, AUTO and graceful stop',
      () async {
    final repo = await createExternalRepository(ConnectionSettings(
      transport: ConnectionTransport.gateway,
      endpoint: endpoint!,
    ));
    addTearDown(repo.dispose);
    var forest = <ModuleNode>[];
    final subscription = repo.forest().listen((nodes) => forest = nodes);
    addTearDown(subscription.cancel);

    Future<void> until(bool Function() ready, String description,
        {Duration timeout = const Duration(seconds: 20)}) async {
      final timer = Stopwatch()..start();
      while (!ready()) {
        if (timer.elapsed > timeout) {
          fail('Timed out: $description; '
              'forest=${forest.map((n) => '${n.name}:${n.state}').toList()}');
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }

    Iterable<ModuleNode> walk(ModuleNode node) sync* {
      yield node;
      for (final child in node.children) {
        yield* walk(child);
      }
    }

    await until(() => forest.length == 1 && forest.single.nameplate != null,
        'starter manifest');
    ModuleNode cell() => forest.single;
    ModuleNode pusher() => cell().children.single;
    final initial = cell();
    // Verify the dedicated synthetic starter identity before issuing commands.
    expect(initial.name, 'Cell');
    expect(initial.nameplate!.serial, 'SN-0001');
    expect(initial.nameplate!.swVersion,
        firstChange ? 'first-change-tc3-v0.2.0' : 'starter-tc3-v0.2.2');
    final modules = walk(initial).toList();
    expect(modules.map((n) => n.name),
        ['Cell', 'Pusher', 'Cylinder', if (firstChange) 'PartPresent']);
    expect(modules.map((n) => n.type), [
      ModuleType.unit,
      ModuleType.equipmentModule,
      ModuleType.controlModule,
      if (firstChange) ModuleType.controlModule,
    ]);
    expect(modules.every((n) => n.state == ExecState.ready), isTrue);
    expect(initial.modeActive, UnitMode.manual);
    expect(initial.modelCode, 'DEFAULT');
    expect(initial.availableModels, ['DEFAULT']);
    expect(initial.supportedModes,
        containsAll([UnitMode.manual, UnitMode.home, UnitMode.auto]));
    expect(initial.activeEvents.any((e) =>
        e.reasonCode == 2030 &&
        e.severity == Severity.low), isTrue);
    expect(pusher().commands.map((c) => c.value), [1, 2]);
    final path = initial.path;
    final pusherPath = pusher().path;
    repo.setModuleDetailActive(path, true);
    addTearDown(() => repo.setModuleDetailActive(path, false));
    if (firstChange) {
      ModuleNode input() => pusher().children.singleWhere((n) => n.name == 'PartPresent');
      final inputPath = input().path;
      repo.setModuleDetailActive(inputPath, true);
      addTearDown(() => repo.setModuleDetailActive(inputPath, false));
      await until(() => input().valueAt('OutImm/Value') == true &&
          input().valueAt('OutImm/Quality') == true, 'new passive input value and quality');
    }

    repo.setModuleDetailActive(pusherPath, true);
    addTearDown(() => repo.setModuleDetailActive(pusherPath, false));
    await until(
      () => pusher().config.any((field) => field.writeKey == 'pusher.dwell'),
      'Pusher Dwell configuration field',
    );
    final dwell =
        pusher().config.singleWhere((field) => field.writeKey == 'pusher.dwell');
    expect(dwell.modelScoped, isTrue);
    final previousDwell = dwell.value;
    final changedDwell = previousDwell == '400' ? '450' : '400';
    expect(await repo.writeConfig(pusherPath, dwell, changedDwell), isTrue);
    try {
      await until(
        () => pusher().config.any((field) =>
            field.writeKey == dwell.writeKey && field.value == changedDwell),
        'Dwell config readback',
      );
      expect(await repo.writeConfig(pusherPath, dwell, '10001'), isFalse);
    } finally {
      expect(await repo.writeConfig(pusherPath, dwell, previousDwell), isTrue);
    }

    if (simEndpoint == null) {
      expect(await repo.manualCommand(path, pusherPath, 1), isTrue);
      await until(() => pusher().state == ExecState.busy, 'manual PUSH Busy');
    } else {
      final simUri = Uri.parse(simEndpoint);
      final hmiUri = Uri.parse(endpoint);
      expect(simUri.scheme, 'ads');
      if (hmiUri.scheme == 'ads') {
        expect(simUri, hmiUri, reason: 'inject Hold on the observed simulator');
      } else {
        expect(hmiUri.host, '127.0.0.1',
            reason: 'the Hold test uses a local gateway for the simulator');
      }
      final sim = await AdsSessionClient.connect(
        amsNetId: simUri.host,
        amsPort: simUri.hasPort ? simUri.port : 851,
      );
      addTearDown(sim.close);
      const hold = 'PLC1/MAIN/SimHoldCylinder';
      const extend = 'PLC1/MAIN/Hal/ExtendOut';
      const serial = 'PLC1/MAIN/Cell/Nameplate/SerialNumber';
      const version = 'PLC1/MAIN/Cell/Nameplate/SoftwareVersion';
      final witness = await sim.readValues([hold, serial, version]);
      expect(witness[serial], initial.nameplate!.serial);
      expect(witness[version], initial.nameplate!.swVersion);
      expect(witness[hold], isFalse);
      expect(await repo.manualCommand(path, pusherPath, 1), isTrue);
      final stroke = Stopwatch()..start();
      while ((await sim.readValues([extend]))[extend] != true) {
        if (stroke.elapsed > const Duration(seconds: 5)) {
          fail('Simulated extend output did not start');
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      try {
        expect(await sim.write(hold, OpcUaWriteType.boolean, true), isTrue);
        // A registered reason renders as its catalogue key, so the operator
        // sees INTERLOCK_DROPPED (2003); the PLC's own description still names
        // which interlock held the stroke.
        await until(
          () => pusher().state == ExecState.busy &&
              pusher().message == 'std.reason.2003',
          'Pusher reports the cylinder Hold',
        );
        const description = 'PLC1/MAIN/Cell/Pusher/Status/Diagnostic/Description';
        expect((await sim.readValues([description]))[description],
            'std.interlock.areaSafe');
        expect((await sim.readValues([extend]))[extend], isFalse);
        expect(pusher().faultActive, isFalse);
      } finally {
        expect(await sim.write(hold, OpcUaWriteType.boolean, false), isTrue);
      }
    }
    await until(() => pusher().state == ExecState.ready, 'manual PUSH completed');
    expect(await repo.manualCommand(path, pusherPath, 2), isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 700));
    await until(() => pusher().state == ExecState.ready, 'manual RETRACT completed');
    expect(await repo.manualCommand(path, pusherPath, 99), isFalse);
    expect(await repo.setMode(path, UnitMode.home), isTrue);
    await until(() => cell().modeActive == UnitMode.home, 'HOME mode');
    expect(await repo.start(path), isTrue);
    await until(() => cell().state == ExecState.done, 'HOME completed');
    expect(await repo.setMode(path, UnitMode.auto), isTrue);
    await until(() => cell().modeActive == UnitMode.auto &&
        cell().state == ExecState.ready, 'AUTO ready');
    final before = cell().goodCount;
    expect(await repo.start(path), isTrue);
    await until(() => cell().goodCount >= before + 10, 'ten AUTO cycles',
        timeout: Duration(seconds: firstChange ? 30 : 20));
    await until(() => pusher().state == ExecState.busy, 'cycle in progress');
    expect(await repo.stop(path), isTrue);
    await until(() => !cell().running && cell().state == ExecState.ready,
        'graceful stop');
    expect(cell().faultActive, isFalse);
    expect(cell().stateFlags.any((f) =>
        f.key == 'project.starter.homed' && f.value && !f.stale), isTrue);
    await until(() => cell().sequenceSteps.length == 3, 'AUTO chart');
    expect(cell().sequenceSteps.every((s) => s.stepName.isNotEmpty), isTrue);
    // ignore: avoid_print
    print('Starter HMI PASS ($profile): ${modules.length} modules; manual commands; HOME; '
        '${cell().goodCount - before} AUTO cycles; graceful stop; named chart.');
    expect(await repo.setMode(path, UnitMode.manual), isTrue);
    await until(() => cell().modeActive == UnitMode.manual, 'final MANUAL idle');
  },
      skip: Platform.environment['FRAKTAL_STARTER_LIVE'] != '1' ||
          endpoint == null,
      timeout: const Timeout(Duration(minutes: 2)));
}
