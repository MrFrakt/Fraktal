import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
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
    const wp = 'Station800.WP1';
    const cyl = 'Station800.WP1.Electrical.Contactor';
    expect(await repo.setMode(wp, UnitMode.manual), true);
    expect(await repo.manualCommand('Station800', cyl, 2), false);
    expect(await repo.manualCommand(wp, cyl, 2), true);
    await repo.setMode(wp, UnitMode.auto);
    expect(await repo.start(wp), true);
    repo.scenario('jam');
    await tester.pump(const Duration(seconds: 80));
    expect(repo.line.fault, isNotNull);
    expect(await repo.operatorReset('Station1000'), false);
    repo.scenario('clear');
    expect(await repo.operatorReset('Station1000'), true);
    final after = repo.forest().first;
    await tester.pump();
    expect((await after).last.state, ExecState.ready);
    expect(await repo.start('Station1000'), true);
    expect(await repo.setModel('Conveyor', 'B4'), true);
    await tester.pump(const Duration(seconds: 300));
    expect(repo.line.model, 'B4');
    repo.dispose();
  });
}
