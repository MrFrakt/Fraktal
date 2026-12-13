import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/module_layout.dart';
import 'package:fraktal_hmi/data/plc_repository.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/custom_module_tabs.dart';

class _ActionRepository extends SimRepository
    implements PlcRepositoryWritePolicy {
  @override
  bool readOnly = false;
  final held = <(String, String, int, bool)>[];
  int oneShots = 0;

  @override
  Stream<List<ModuleNode>> forest() => const Stream.empty();

  @override
  Stream<LinkState> linkState() => const Stream.empty();

  @override
  Future<bool> manualHeld(
    String unitPath,
    String targetPath,
    int value,
    bool active,
  ) async {
    held.add((unitPath, targetPath, value, active));
    return true;
  }

  @override
  Future<bool> manualCommand(
    String unitPath,
    String targetPath,
    int value,
  ) async {
    oneShots++;
    return true;
  }
}

void main() {
  const target = ModuleNode(
    path: 'CellA.Axis',
    name: 'Axis',
    type: ModuleType.controlModule,
    commands: [CommandInfo(12, 'Jog', style: CommandStyle.held)],
    publishedValues: {'OutImm/Permit': false},
  );
  const roots = [
    ModuleNode(
      path: 'CellA',
      name: 'CellA',
      type: ModuleType.unit,
      modeActive: UnitMode.manual,
      children: [target],
    ),
    ModuleNode(path: 'CellB', name: 'CellB', type: ModuleType.unit),
  ];
  const jog = ModuleControlDefinition(
    id: 'jog',
    kind: ModuleControlKind.button,
    label: 'Jog',
    action: ModuleActionKind.manualCommand,
    actionValue: 12,
    confirmation: ModuleActionConfirmation.confirm,
  );

  late AppState app;
  late _ActionRepository repo;

  setUp(() {
    repo = _ActionRepository();
    app = AppState(repo);
  });
  tearDown(() => app.dispose());

  Future<void> mount(
    WidgetTester tester,
    ModuleControlDefinition control,
  ) async {
    await tester.pump();
    app.forest = roots;
    app.link = LinkState.live;
    app.select(target.path);
    await tester.pumpWidget(
      LocalizationScope(
        controller: app.localization,
        child: MaterialApp(
          home: Scaffold(
            body: CustomModuleTabView(
              app: app,
              node: target,
              tab: ModuleTabDefinition(
                id: 'axis',
                title: 'Axis',
                kind: ModuleTabKind.custom,
                controls: [control],
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('catalog style selects held path with refresh and all releases', (
    tester,
  ) async {
    await mount(tester, jog);
    final button = find.byType(FilledButton);
    final press = await tester.startGesture(tester.getCenter(button));
    await tester.pump(const Duration(milliseconds: 310));
    expect(repo.held.map((entry) => entry.$4), [true, true]);
    await press.up();
    await tester.pump();
    expect(repo.held.last, ('CellA', 'CellA.Axis', 12, false));
    expect(app.releasePanelVisible, isFalse);

    final cancel = await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await cancel.cancel();
    await tester.pump();
    expect(repo.held.map((entry) => entry.$4), [
      true,
      true,
      false,
      true,
      false,
    ]);

    await tester.startGesture(tester.getCenter(button));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(repo.held.last, ('CellA', 'CellA.Axis', 12, false));
    final requestCount = repo.held.length;
    await tester.pump(const Duration(milliseconds: 310));
    expect(repo.held.length, requestCount);
    expect(repo.oneShots, 0);
  });

  testWidgets('a false layout condition explains without a command', (
    tester,
  ) async {
    await mount(
      tester,
      const ModuleControlDefinition(
        id: 'blocked',
        kind: ModuleControlKind.button,
        label: 'Jog',
        action: ModuleActionKind.manualCommand,
        actionValue: 12,
        enabledWhen: ModuleCondition(binding: 'OutImm/Permit'),
      ),
    );
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(
      app.releaseReport?.reasons.single.description,
      'std.module.custom.conditionBlocked',
    );
    expect(repo.held, isEmpty);
    expect(repo.oneShots, 0);
  });

  testWidgets('read-only explains and sends no held request', (tester) async {
    repo.readOnly = true;
    await mount(tester, jog);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(
      app.releaseReport?.reasons.single.description,
      'std.module.custom.readOnly',
    );
    expect(repo.held, isEmpty);
  });
}
