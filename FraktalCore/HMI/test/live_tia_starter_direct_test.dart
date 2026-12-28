@Tags(['live'])
library;

// Opt-in walkthrough of the hand-written TIA starter (FraktalCore/PLC/Siemens/
// Starter) through the native HMI repository over the direct S7 Web API link
// (s7web://, no gateway). Commands the PLC; enable only against an isolated
// simulated CPU running the starter.
//
// FRAKTAL_TIA_STARTER_LIVE=1, FRAKTAL_TIA_DIRECT_ENDPOINT=s7web://<cpu>?pin=…,
// FRAKTAL_TIA_WEB_USER / FRAKTAL_TIA_WEB_PASSWORD (credential wrapper), optional
// FRAKTAL_TIA_DIRECT_OUTPUT for the JSON record. The native S1–S9 assertions in
// Starter/tests cover fault injection, recovery and abort; this test is the
// operator's view of the same station.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/external_repository_factory_native.dart';
import 'package:fraktal_hmi/data/plc_repository.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';

const _root = 'Cell';
const _cycles = 10;

void main() {
  final environment = Platform.environment;
  final live = environment['FRAKTAL_TIA_STARTER_LIVE'] == '1';

  test('TIA starter over s7web://: discovery, manual, HOME, AUTO, graceful stop',
      () async {
    final record = <String, Object?>{};
    final events = <Map<String, Object?>>[];
    final watch = Stopwatch()..start();
    void note(String event, [Map<String, Object?> data = const {}]) =>
        events.add({'ms': watch.elapsedMilliseconds, 'event': event, ...data});

    final PlcRepository repository = await createExternalRepository(
        ConnectionSettings(
            transport: ConnectionTransport.gateway,
            endpoint: environment['FRAKTAL_TIA_DIRECT_ENDPOINT']!));
    var forest = const <ModuleNode>[];
    final subscription = repository.forest().listen((nodes) => forest = nodes);
    ModuleNode cell() => forest.singleWhere((n) => n.path == _root);
    ModuleNode pusher() => cell().children.single;
    Iterable<ModuleNode> walk(ModuleNode node) sync* {
      yield node;
      for (final child in node.children) {
        yield* walk(child);
      }
    }

    Future<void> until(bool Function() predicate, String what,
        {Duration timeout = const Duration(seconds: 30)}) async {
      bool ok() => forest.any((n) => n.path == _root) && predicate();
      final deadline = Stopwatch()..start();
      while (!ok() && deadline.elapsed < timeout) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      note('until', {'what': what, 'ok': ok()});
      expect(ok(), isTrue,
          reason: 'deadline: $what (forest=${forest.map((n) => '${n.path}:${n.state}').toList()})');
    }

    Future<void> command(String what, Future<bool> Function() action,
        {bool accepted = true}) async {
      final result = await action();
      note('command', {'what': what, 'accepted': result});
      expect(result, accepted, reason: 'acknowledged: $what');
    }

    int cycles() => (cell().publishedValues['OutCmd/CycleCount'] as num?)?.toInt() ?? -1;

    try {
      // S1/S2 from the operator's side: the published tree, idle, with the
      // simulation notice as its only event.
      await until(() => cell().nameplate != null, 'starter discovered');
      expect(forest.length, 1, reason: 'one root');
      final modules = walk(cell()).toList();
      record['modules'] = [for (final m in modules) m.path];
      expect(modules.map((n) => n.path), ['Cell', 'Cell.Pusher', 'Cell.Pusher.Cylinder']);
      expect(modules.map((n) => n.type),
          [ModuleType.unit, ModuleType.equipmentModule, ModuleType.controlModule]);
      expect(modules.every((n) => n.state == ExecState.ready), isTrue);
      expect(cell().modeActive, UnitMode.manual);
      expect(cell().nameplate!.serial, 'SN-0001');
      expect(cell().nameplate!.swVersion, 'starter-tia-v0.2.2');
      expect(cell().modelCode, 'DEFAULT');
      expect(cell().availableModels, ['DEFAULT']);
      expect(cell().supportedModes,
          containsAll([UnitMode.manual, UnitMode.home, UnitMode.auto]));
      record['events'] = [for (final e in cell().activeEvents) '${e.reasonCode}:${e.severity.name}:${e.description}'];
      expect(cell().activeEvents.length, 1);
      expect(cell().activeEvents.single.reasonCode, 2030);
      expect(cell().activeEvents.single.severity, Severity.low);
      // The gate's own key, not the reason's: the banner names and separates gates by it.
      expect(cell().activeEvents.single.description, 'std.engineering.simulation');
      // The catalog and the configuration fields arrive with the manifest pages.
      await until(() => pusher().commands.length == 2, 'command catalog from the manifest');
      expect(pusher().commands.map((c) => c.value), [1, 2]);
      // Each module's configuration field, listed by its own field call.
      ModuleNode cylinder() => pusher().children.single;
      bool has(ModuleNode node, String key) => node.config.any((f) => f.writeKey == key);
      await until(() => has(cell(), 'timeout') && has(pusher(), 'pusher.dwell') && has(cylinder(), 'cylinder.moveTimeout'),
          'configuration fields from the manifest');
      repository.setModuleDetailActive(_root, true);
      final dwell = pusher().config.singleWhere((f) => f.writeKey == 'pusher.dwell');
      final cellTimeout = cell().config.singleWhere((f) => f.writeKey == 'timeout');
      expect(dwell.modelScoped, isTrue);
      expect(cellTimeout.modelScoped, isFalse);
      await command('set dwell to 400 ms',
          () => repository.writeConfig(pusher().path, dwell, '400'));
      await until(
          () => pusher().config.any((f) =>
              f.writeKey == 'pusher.dwell' && int.tryParse(f.value) == 400),
          'dwell readback');

      // S3/S9: manual commands through the standard manual surface.
      await command('manual PUSH', () => repository.manualCommand(_root, 'Cell.Pusher', 1));
      await until(() => pusher().state == ExecState.busy, 'PUSH busy');
      await until(() => pusher().state == ExecState.ready, 'PUSH completed',
          timeout: const Duration(seconds: 10));
      await command('manual RETRACT', () => repository.manualCommand(_root, 'Cell.Pusher', 2));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      await until(() => pusher().state == ExecState.ready, 'RETRACT completed');
      await command('manual 99', () => repository.manualCommand(_root, 'Cell.Pusher', 99),
          accepted: false);

      // S4/S5: HOME, ten AUTO cycles, Stop finishes the cycle.
      await command('HOME', () => repository.setMode(_root, UnitMode.home));
      await until(() => cell().modeActive == UnitMode.home, 'HOME mode');
      await command('Start HOME', () => repository.start(_root));
      await until(() => cell().publishedValues['OutCmd/HomeCompleted'] == true, 'HOME completed');
      await command('AUTO', () => repository.setMode(_root, UnitMode.auto));
      await until(() => cell().modeActive == UnitMode.auto && cell().state == ExecState.ready, 'AUTO ready');
      await until(() => cycles() >= 0, 'cycle counter published');
      final before = cycles();
      await command('Start AUTO', () => repository.start(_root));
      await until(() => cycles() >= before + _cycles, '$_cycles AUTO cycles',
          timeout: const Duration(seconds: 60));
      await until(() => pusher().state == ExecState.busy, 'cycle in progress');
      await command('Stop', () => repository.stop(_root));
      await until(() => !cell().running && cell().state == ExecState.ready, 'graceful stop');
      record['autoCycles'] = cycles() - before;
      await until(() => cell().goodCount == cycles(), 'GoodCount matches cycles');
      record['goodCount'] = cell().goodCount;
      expect(cell().faultActive, isFalse);
      expect(cell().stateFlags.any((f) => f.key == 'project.starter.homed' && f.value && !f.stale), isTrue);
      record['chart'] = [for (final s in cell().sequenceSteps) '${s.stepNo}:${s.stepName}'];
      expect(cell().sequenceSteps.length, greaterThanOrEqualTo(3));
      expect(cell().sequenceSteps.every((s) => s.stepName.isNotEmpty), isTrue);

      // Configuration as the HMI lists it per module.
      record['config'] = [
        for (final m in walk(cell()))
          for (final f in m.config) '${m.path}:${f.writeKey}=${f.value}'
      ];

      await command('MANUAL', () => repository.setMode(_root, UnitMode.manual));
      await until(() => cell().modeActive == UnitMode.manual, 'final MANUAL idle');
      record['result'] = 'PASS';
    } finally {
      await subscription.cancel();
      repository.dispose();
      record['events_log'] = events;
      final output = environment['FRAKTAL_TIA_DIRECT_OUTPUT'] ?? '';
      if (output.isNotEmpty) {
        File('$output/starter_direct.json')
            .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(record));
      }
    }
  },
      skip: live ? false : 'opt-in: FRAKTAL_TIA_STARTER_LIVE=1',
      timeout: const Timeout(Duration(minutes: 4)));
}
