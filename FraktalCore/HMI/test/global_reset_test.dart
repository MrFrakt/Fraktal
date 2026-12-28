// The always-visible fault clear (§8.3(b)) must reach every root Unit this HMI
// shows — and nothing beyond it. The PLC has no super-root to reset (§3.1a is a
// forest of peers), so the fan-out is the client's job and its scope is the HMI's
// assigned root set.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/scoped_plc_repository.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/fieldbus.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/main.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/global_reset_button.dart';
import 'package:fraktal_hmi/ui/mode_bar.dart';

class _RecordingRepository extends SimRepository {
  final List<String> resets = [];

  @override
  Future<bool> operatorReset(String unitPath) {
    resets.add(unitPath);
    return super.operatorReset(unitPath);
  }
}

void main() {
  test('a nested waiting alarm arms its root reset after the fault clears', () {
    const child = ModuleNode(
        path: 'Root.Cell', name: 'Cell', type: ModuleType.unit, blocking: true);
    const root = ModuleNode(
        path: 'Root', name: 'Root', type: ModuleType.unit, children: [child]);
    expect(root.faultActive, isFalse);
    expect(root.blocking, isFalse);
    expect(rootNeedsReset(root), isTrue);
  });
  testWidgets('one press resets every root shown on this HMI', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = _RecordingRepository();
    final app = AppState(repo);
    await tester.pumpWidget(FraktalHmiApp(app: app));
    await tester.pump(const Duration(seconds: 2));

    final visible = app.visibleRoots.map((root) => root.path).toList();
    expect(visible.length, greaterThan(1),
        reason:
            'the sim publishes a multi-root forest, so fan-out is testable');

    await tester.tap(find.byKey(const Key('global-reset')));
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.resets, visible,
        reason: 'every visible root gets its own gated OPERATOR_RESET request');
    app.dispose();
  });

  test('the fan-out cannot reach a root outside this HMI scope', () async {
    final repo = _RecordingRepository();
    final scoped = ScopedPlcRepository(
      repo,
      allowedRoots: const ['StationA'],
      configured: true,
    );
    addTearDown(scoped.dispose);

    // Belt and braces: even if a caller passed an unscoped path, the repository
    // clamps it before the request reaches the transport.
    expect(await scoped.operatorReset('ConveyorB'), isFalse);
    expect(repo.resets, isEmpty);
    expect(await scoped.operatorReset('StationA'), isTrue);
    expect(repo.resets, ['StationA']);
  });

  // The reset confirmation is a transient message: it must disappear on its own.
  // The authoritative state is the reset button's armed/idle rendering, which is
  // always on screen, so a banner that never clears is just noise covering content.
  group('Reset message', () {
    testWidgets('the reset confirmation auto-dismisses', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final app = AppState(SimRepository());
      await tester.pumpWidget(FraktalHmiApp(app: app));
      await tester.pump(const Duration(seconds: 2));

      await tester.tap(find.byKey(const Key('global-reset')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(SnackBar), findsOneWidget,
          reason: 'the outcome is reported');

      // The trap this guards: Flutter never auto-dismisses a SnackBar carrying a
      // SnackBarAction — it waits for the user — so `duration` is silently ignored
      // and the banner sits over the machine view forever. The "Why?" affordance
      // must therefore live inside `content`, not as an action.
      expect(tester.widget<SnackBar>(find.byType(SnackBar)).action, isNull,
          reason: 'an action would defeat the timeout');

      // Well past the 10 s window.
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing,
          reason: 'it must clear itself, not sit over the machine view');

      app.dispose();
    });
  });

  // The Run button after an operator reset (TIA HMI capture, 2026-12-06: "the
  // first Start press after the reset was not taken"; review plan G2.1).
  //
  // The amber "Not released" button inspects only: it opens the release report
  // and never sends Start, even when the block may already have cleared outside
  // the HMI. The stale picture after a reset is fixed where it comes from: the
  // repository samples the Unit again right after the reset is acknowledged
  // (opcua_repository_test "a Start right after an operator reset sees the
  // cleared block"). A green Start the PLC refuses still explains why, and a
  // second tap while a request is in flight sends nothing.
  group('Start after reset', () {
    testWidgets('the amber Not released button only inspects', (tester) async {
      final repository = await _pump(
          tester, _cell(blocking: true, level: AccessLevel.operator));
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pumpAndSettle();

      expect(repository.starts, isEmpty,
          reason: 'inspecting a block must never start the machine');
      expect(repository.releaseQueries, 1);
      await _teardown(tester, repository);
    });

    testWidgets('a cleared block turns the button into Start', (tester) async {
      final repository = await _pump(
          tester, _cell(blocking: true, level: AccessLevel.operator));
      repository.emit([_cell(blocking: false, level: AccessLevel.operator)]);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pumpAndSettle();

      expect(repository.starts, ['Cell']);
      expect(repository.releaseQueries, 0);
      await _teardown(tester, repository);
    });

    testWidgets('a second tap while Start is in flight sends nothing',
        (tester) async {
      final repository = await _pump(
          tester, _cell(blocking: false, level: AccessLevel.operator));
      repository.startGate = Completer<void>();
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      repository.startGate!.complete();
      await tester.pumpAndSettle();

      expect(repository.starts, ['Cell']);
      await _teardown(tester, repository);
    });

    testWidgets('a Start the PLC refuses opens the release report',
        (tester) async {
      final repository = await _pump(
          tester, _cell(blocking: false, level: AccessLevel.operator));
      repository.plcAccepts = false;
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pumpAndSettle();

      expect(repository.starts, ['Cell']);
      expect(repository.releaseQueries, 1);
      await _teardown(tester, repository);
    });

    testWidgets('without the Start permission nothing is sent', (tester) async {
      final repository =
          await _pump(tester, _cell(blocking: false, level: AccessLevel.none));
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pumpAndSettle();

      expect(repository.starts, isEmpty);
      expect(repository.releaseQueries, 1);
      await _teardown(tester, repository);
    });
  });
}

class _StartRepository extends SimRepository {
  final _forest = StreamController<List<ModuleNode>>.broadcast();
  final _bus = StreamController<List<BusNode>>.broadcast();
  late AppState app;
  final starts = <String>[];
  var releaseQueries = 0;
  var plcAccepts = true;
  Completer<void>? startGate;

  @override
  Stream<List<ModuleNode>> forest() => _forest.stream;

  @override
  Stream<List<BusNode>> fieldbus() => _bus.stream;

  @override
  Future<bool> start(String unitPath) async {
    starts.add(unitPath);
    await startGate?.future;
    return plcAccepts;
  }

  @override
  Future<ReleaseReport> releaseReportStart(String unitPath) async {
    releaseQueries++;
    return const ReleaseReport(
        false, [ReleaseReason('std.release.manualReset', ReleaseKind.other)]);
  }

  void emit(List<ModuleNode> roots) => _forest.add(roots);

  @override
  void dispose() {
    unawaited(_forest.close());
    unawaited(_bus.close());
    super.dispose();
  }
}

ModuleNode _cell({required bool blocking, required AccessLevel level}) =>
    ModuleNode(
      path: 'Cell',
      name: 'Cell',
      type: ModuleType.unit,
      modeActive: UnitMode.auto,
      access: AccessSession(level: level, required: [
        for (final action in GatedAction.values)
          action == GatedAction.startStop
              ? AccessLevel.operator
              : AccessLevel.none,
      ]),
      blocking: blocking,
    );

Future<_StartRepository> _pump(WidgetTester tester, ModuleNode cell) async {
  final repository = _StartRepository();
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
  repository.emit([cell]);
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _teardown(WidgetTester tester, _StartRepository r) async {
  // The release panel re-queries on a timer until it is closed.
  r.app.clearRelease();
  await tester.pumpWidget(const SizedBox.shrink());
  r.app.dispose();
  r.dispose();
  await tester.pumpAndSettle();
}
