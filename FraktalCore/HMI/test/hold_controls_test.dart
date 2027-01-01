import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/fieldbus.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/held_manual_button.dart';
import 'package:fraktal_hmi/ui/mode_bar.dart';

class _HoldRepository extends SimRepository {
  final forestController = StreamController<List<ModuleNode>>.broadcast();
  final busController = StreamController<List<BusNode>>.broadcast();
  final linkController = StreamController<LinkState>.broadcast();
  final holdRuns = <(String, bool)>[];
  final manualHolds = <(String, String, int, bool)>[];
  late AppState app;
  bool acceptManual = true;

  @override
  Stream<List<ModuleNode>> forest() => forestController.stream;

  @override
  Stream<List<BusNode>> fieldbus() => busController.stream;

  @override
  Stream<LinkState> linkState() => linkController.stream;

  @override
  Future<void> setHoldRun(String unitPath, bool held) async {
    holdRuns.add((unitPath, held));
  }

  @override
  Future<bool> manualHeld(
      String unitPath, String targetPath, int value, bool held) async {
    manualHolds.add((unitPath, targetPath, value, held));
    return held ? acceptManual : true;
  }

  void emit(List<ModuleNode> roots) => forestController.add(roots);

  @override
  void dispose() {
    unawaited(forestController.close());
    unawaited(busController.close());
    unawaited(linkController.close());
    super.dispose();
  }
}

ModuleNode _unit(String path) => ModuleNode(
      path: path,
      name: path,
      type: ModuleType.unit,
      modeActive: UnitMode.auto,
      runStyle: RunStyle.holdToRun,
      supportedRunStyles: const [RunStyle.continuous, RunStyle.holdToRun],
      access: AccessSession(
        level: AccessLevel.operator,
        required: [
          for (final action in GatedAction.values)
            action == GatedAction.startStop || action == GatedAction.modeChange
                ? AccessLevel.operator
                : AccessLevel.none,
        ],
      ),
      children: [
        ModuleNode(
          path: '$path.Ram',
          name: '$path.Ram',
          type: ModuleType.controlModule,
        ),
      ],
    );

Future<_HoldRepository> _pumpModeBar(WidgetTester tester) async {
  final repository = _HoldRepository();
  final app = repository.app = AppState(repository);
  await tester.pumpWidget(LocalizationScope(
    controller: app.localization,
    child: MaterialApp(
      home: AnimatedBuilder(
        animation: app,
        builder: (_, __) => Scaffold(body: Row(children: [ModeBar(app: app)])),
      ),
    ),
  ));
  repository.linkController.add(LinkState.live);
  repository.emit([_unit('Cell')]);
  await tester.pumpAndSettle();
  return repository;
}

Future<AppState> _pumpManualButton(
    WidgetTester tester, _HoldRepository repository) async {
  final app = AppState(repository);
  await tester.pumpWidget(LocalizationScope(
    controller: app.localization,
    child: MaterialApp(
      home: AnimatedBuilder(
        animation: app,
        builder: (_, __) => Scaffold(
          body: HeldManualButton(
            app: app,
            node: 'Cell.Ram',
            command:
                const CommandInfo(11, 'test.jog', style: CommandStyle.held),
            label: 'Jog',
            canHold: () => true,
            explain: () {},
          ),
        ),
      ),
    ),
  ));
  repository.linkController.add(LinkState.live);
  repository.emit([_unit('Cell')]);
  await tester.pumpAndSettle();
  return app;
}

Future<void> _teardown(
    WidgetTester tester, AppState app, _HoldRepository repository) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await tester.pumpWidget(const SizedBox.shrink());
  app.dispose();
  repository.dispose();
  await tester.pumpAndSettle();
}

Future<void> _openModal(WidgetTester tester, Finder contextFinder) async {
  final context = tester.element(contextFinder);
  Navigator.of(context).push(PageRouteBuilder<void>(
    pageBuilder: (_, __, ___) => const Scaffold(body: Text('modal')),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('ModeBar pins a device hold to the nested Unit', (tester) async {
    final repository = await _pumpModeBar(tester);
    final app = repository.app;
    repository.emit([
      ModuleNode(
        path: 'Cell',
        name: 'Cell',
        type: ModuleType.unit,
        modeActive: UnitMode.manual,
        children: [_unit('Cell.Position')],
      ),
    ]);
    await tester.pump();
    app.select('Cell.Position.Ram');
    await tester.pumpAndSettle();
    final gesture = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump();
    expect(repository.holdRuns.first, ('Cell.Position', true));
    app.select('Cell');
    await tester.pumpAndSettle();
    expect(repository.holdRuns.last, ('Cell.Position', false));
    await gesture.up();
    await _teardown(tester, app, repository);
  });

  testWidgets('ModeBar keeps a long hold alive and releases on pointer-up',
      (tester) async {
    final repository = await _pumpModeBar(tester);
    final app = repository.app;
    final gesture = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump(const Duration(milliseconds: 650));

    expect(repository.holdRuns.where((hold) => hold.$2).length,
        greaterThanOrEqualTo(3),
        reason: 'the Tooltip must not cancel the hold after 500 ms');
    expect(repository.holdRuns.any((hold) => !hold.$2), isFalse);
    await gesture.up();
    await tester.pump();
    expect(repository.holdRuns.last, ('Cell', false));
    await _teardown(tester, app, repository);
  });

  testWidgets('ModeBar releases the pinned Unit when selection changes',
      (tester) async {
    final repository = await _pumpModeBar(tester);
    final app = repository.app;
    final gesture = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump();
    repository.emit([_unit('Other')]);
    await tester.pump();
    await tester.pump();

    expect(repository.holdRuns.last, ('Cell', false));
    await gesture.up();
    await _teardown(tester, app, repository);
  });

  testWidgets('ModeBar releases on unmount and application pause',
      (tester) async {
    final repository = await _pumpModeBar(tester);
    final app = repository.app;
    final first = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(repository.holdRuns.last, ('Cell', false));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await first.up();
    await tester.pump();

    final second = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(repository.holdRuns.last, ('Cell', false));
    await second.up();
    app.dispose();
    repository.dispose();
    await tester.pumpAndSettle();
  });

  testWidgets('ModeBar modal deactivation releases the hold', (tester) async {
    final repository = await _pumpModeBar(tester);
    final app = repository.app;
    final gesture = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump();
    await _openModal(tester, find.byType(ModeBar));
    expect(repository.holdRuns.last, ('Cell', false));
    await gesture.up();
    await _teardown(tester, app, repository);
  });

  testWidgets(
      'HeldManualButton lifecycle release clears pointer for a new hold',
      (tester) async {
    final repository = _HoldRepository();
    final app = await _pumpManualButton(tester, repository);
    final first = await tester
        .startGesture(tester.getCenter(find.byType(HeldManualButton)));
    await tester.pump();
    expect(repository.manualHolds.last.$4, isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(repository.manualHolds.last.$4, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await first.up();
    await tester.pump();

    final second = await tester
        .startGesture(tester.getCenter(find.byType(HeldManualButton)));
    await tester.pump();
    expect(repository.manualHolds.last.$4, isTrue,
        reason: 'a forced stop must not wedge the old pointer claim');
    await second.up();
    await tester.pump();
    await _teardown(tester, app, repository);
  });

  testWidgets('a cancelled pointer releases both hold controls',
      (tester) async {
    final modeBar = await _pumpModeBar(tester);
    final run = await tester
        .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
    await tester.pump();
    expect(modeBar.holdRuns.last, ('Cell', true));
    await run.cancel();
    await tester.pump();
    expect(modeBar.holdRuns.last, ('Cell', false));
    await _teardown(tester, modeBar.app, modeBar);

    final repository = _HoldRepository();
    final app = await _pumpManualButton(tester, repository);
    final jog = await tester
        .startGesture(tester.getCenter(find.byType(HeldManualButton)));
    await tester.pump();
    expect(repository.manualHolds.last.$4, isTrue);
    await jog.cancel();
    await tester.pump();
    expect(repository.manualHolds.last.$4, isFalse);
    await _teardown(tester, app, repository);
  });

  for (final lost in [LinkState.stale, LinkState.down]) {
    testWidgets('a ${lost.name} link releases, and its return never re-presses',
        (tester) async {
      final modeBar = await _pumpModeBar(tester);
      final run = await tester
          .startGesture(tester.getCenter(find.byIcon(Icons.touch_app)));
      await tester.pump();
      expect(modeBar.holdRuns.last, ('Cell', true));
      modeBar.linkController.add(lost);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(modeBar.holdRuns.last, ('Cell', false));
      final presses = modeBar.holdRuns.where((hold) => hold.$2).length;
      modeBar.linkController.add(LinkState.live);
      await tester.pump(const Duration(milliseconds: 650));
      expect(modeBar.holdRuns.where((hold) => hold.$2).length, presses,
          reason: 'the finger is still down, but it is not a new press');
      await run.up();
      await _teardown(tester, modeBar.app, modeBar);

      final repository = _HoldRepository();
      final app = await _pumpManualButton(tester, repository);
      final jog = await tester
          .startGesture(tester.getCenter(find.byType(HeldManualButton)));
      await tester.pump();
      expect(repository.manualHolds.last.$4, isTrue);
      repository.linkController.add(lost);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      expect(repository.manualHolds.last.$4, isFalse);
      final jogs = repository.manualHolds.where((hold) => hold.$4).length;
      repository.linkController.add(LinkState.live);
      await tester.pump(const Duration(milliseconds: 650));
      expect(repository.manualHolds.where((hold) => hold.$4).length, jogs);
      await jog.up();
      await _teardown(tester, app, repository);
    });
  }

  testWidgets('HeldManualButton modal deactivation releases and recovers',
      (tester) async {
    final repository = _HoldRepository();
    final app = await _pumpManualButton(tester, repository);
    final first = await tester
        .startGesture(tester.getCenter(find.byType(HeldManualButton)));
    await tester.pump();
    await _openModal(tester, find.byType(HeldManualButton));
    expect(repository.manualHolds.last.$4, isFalse);
    await first.up();

    Navigator.of(tester.element(find.text('modal'))).pop();
    await tester.pumpAndSettle();
    final second = await tester
        .startGesture(tester.getCenter(find.byType(HeldManualButton)));
    await tester.pump();
    expect(repository.manualHolds.last.$4, isTrue);
    await second.up();
    await tester.pump();
    await _teardown(tester, app, repository);
  });
}
