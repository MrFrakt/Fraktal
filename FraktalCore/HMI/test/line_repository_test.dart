import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';

void main() {
  testWidgets('line snapshots, command scope, alarm and explicit restart',
      (tester) async {
    final repo = LineRepository();
    addTearDown(repo.dispose);
    final roots = repo.forest().first;
    await tester.pump();
    final nodes = await roots;
    expect(nodes.length, 4);
    expect(nodes[1].hostEvents, isNotEmpty);
    const station = 'Station800', wp = 'Station800.WP1';
    const cyl = 'Station800.WP1.Electrical.Contactor';
    // Mode, start and stop belong to the station, never to a work position.
    expect(await repo.setMode(wp, UnitMode.manual), false);
    expect(await repo.start(wp), false);
    expect(await repo.stop(wp), false);
    expect(await repo.operatorReset(wp), false);
    expect(await repo.setMode(station, UnitMode.manual), true);
    expect(await repo.manualCommand(wp, cyl, 2), false);
    expect(await repo.manualCommand(station, cyl, 2), true);
    await repo.setMode(station, UnitMode.auto);
    expect(await repo.start(station), true);
    repo.scenario('jam');
    await tester.pump(const Duration(seconds: 80));
    expect(repo.line.fault, isNotNull);
    expect(await repo.operatorReset('Station1000'), false);
    repo.scenario('clear');
    expect(await repo.operatorReset('Station1000'), true);
    final after = repo.forest().first;
    await tester.pump();
    final stopped = (await after).last;
    expect(stopped.state, ExecState.ready);
    expect(stopped.sequenceSteps.any((s) => s.errorActive), isFalse);
    expect(await repo.start('Station1000'), true);
    expect(await repo.setModel('Conveyor', 'B4'), true);
    await tester.pump(const Duration(seconds: 300));
    expect(repo.line.model, 'B4');
    repo.dispose();
  });

  testWidgets('the station runs the sequence, with one leg per position',
      (tester) async {
    final repo = LineRepository();
    addTearDown(repo.dispose);
    Future<ModuleNode> station(String path) async {
      final next = repo.forest().first;
      await tester.pump();
      return (await next).singleWhere((n) => n.path == path);
    }

    await tester.pump(const Duration(seconds: 200));
    for (final (path, legs) in [
      ('Station800', 4),
      ('Station900', 0),
      ('Station1000', 3)
    ]) {
      final node = await station(path);
      final rows = node.sequenceSteps;
      expect(node.sequenceViewEnabled, isTrue);
      expect(node.sequenceStepCount, rows.length);
      expect(rows.map((s) => s.stepNo).toSet().length, rows.length);
      expect(rows.map((s) => s.branch).toSet(),
          {for (var i = 0; i <= legs; i++) i});
      for (final row in rows.where((s) => s.branch > 0)) {
        expect(row.awaitsPath, startsWith('$path.WP${row.branch}.'));
        expect(row.stepNo ~/ 1000, row.branch);
      }
      expect(node.cycleHistory, isNotEmpty);
      expect(node.cycle!.cycleNo, node.goodCount + node.nokCount);
      expect(node.lastCycleTime, node.cycleHistory.last.total);
      expect(node.lastCycleTime, greaterThan(Duration.zero));
      for (final wp in node.children.where((n) => n.name.startsWith('WP'))) {
        expect(wp.type, ModuleType.equipmentModule);
        expect(wp.modeActive, isNull);
        expect(wp.supportedModes, isEmpty);
        expect(wp.step, isNull);
        expect(wp.sequenceViewEnabled, isFalse);
        expect(wp.commandTimings.single.count, greaterThan(0));
      }
    }

    repo.scenario('jam');
    await tester.pump(const Duration(seconds: 80));
    final fault = repo.line.fault!;
    final failed = (await station('Station1000'))
        .sequenceSteps
        .singleWhere((s) => s.errorActive);
    expect(failed.linkPath, fault);
    expect(fault, startsWith('Station1000.WP${failed.branch}.'));
    repo.dispose();
  });
}
