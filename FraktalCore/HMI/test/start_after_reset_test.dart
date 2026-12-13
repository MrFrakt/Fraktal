library;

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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/fieldbus.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/mode_bar.dart';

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
    _forest.close();
    _bus.close();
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

void main() {
  testWidgets('the amber Not released button only inspects', (tester) async {
    final repository =
        await _pump(tester, _cell(blocking: true, level: AccessLevel.operator));
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pumpAndSettle();

    expect(repository.starts, isEmpty,
        reason: 'inspecting a block must never start the machine');
    expect(repository.releaseQueries, 1);
    await _teardown(tester, repository);
  });

  testWidgets('a cleared block turns the button into Start', (tester) async {
    final repository =
        await _pump(tester, _cell(blocking: true, level: AccessLevel.operator));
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
}
