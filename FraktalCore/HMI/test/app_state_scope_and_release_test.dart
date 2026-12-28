import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/release_panel.dart';

class _Repository extends SimRepository {
  final snapshots = StreamController<List<ModuleNode>>.broadcast(sync: true);
  final detail = <String>[];
  Future<ReleaseReport> Function()? next;

  @override
  Future<ReleaseReport> releaseReportStart(String unitPath) => next!();

  @override
  Stream<List<ModuleNode>> forest() => snapshots.stream;

  @override
  Stream<LinkState> linkState() => const Stream.empty();

  @override
  void setModuleDetailActive(String rootPath, bool active,
      {Set<String>? containers}) {
    detail.add('$rootPath:$active');
  }
}

ModuleNode _root(String path) =>
    ModuleNode(path: path, name: path, type: ModuleType.unit);

void main() {
  late _Repository repo;
  late AppState app;

  setUp(() {
    repo = _Repository();
    app = AppState(repo);
    repo.snapshots.add([_root('StationA'), _root('StationB')]);
  });

  tearDown(() => repo.snapshots.close());

  test('scoping re-anchors the selection on the scoped root (H11)', () {
    app.select('StationA');
    app.scopeTo('StationB');
    expect(app.selectedPath, 'StationB');
    expect(repo.detail.last, 'StationB:true');
    app.dispose();
  });

  test('a root that disappears leaves the scope (H11)', () {
    app.scopeTo('StationB');
    repo.snapshots.add([_root('StationA')]);
    expect(app.scopedRoot, isNull);
    app.dispose();
  });

  test('selecting outside the scope or from Fieldbus shows the module (M9)',
      () {
    app.scopeTo('StationA');
    app.showFieldbus = true;
    app.select('StationB');
    expect(app.showFieldbus, isFalse);
    expect(app.scopedRoot, isNull);
    expect(app.selected?.path, 'StationB');
    app.dispose();
  });

  test('a release query answering after dispose does nothing (H10)', () async {
    final answer = Completer<ReleaseReport>();
    repo.next = () => answer.future;
    final shown = app.showReleaseReportStart('StationA');
    var notified = 0;
    app.addListener(() => notified++);
    app.dispose();
    answer.complete(const ReleaseReport(true, []));
    await shown;
    expect(notified, 0);
    expect(app.releasePanelVisible, isFalse);
  });

  test('a new release query is not dropped behind one in flight (M23)',
      () async {
    final slow = Completer<ReleaseReport>();
    var second = 0;
    repo.next = () => slow.future;
    unawaited(app.showReleaseReportStart('StationA'));
    repo.next = () async {
      second++;
      return const ReleaseReport(true, []);
    };
    await app.showReleaseReportStart('StationB');
    expect(second, 1);
    expect(app.releaseReport?.released, isTrue);
    slow.complete(const ReleaseReport(false, []));
    await Future<void>.delayed(Duration.zero);
    expect(app.releaseReport?.released, isTrue);
    app.dispose();
  });

  test('the media quota is clamped to the bounds a restart applies (L10)', () {
    repo.snapshots.add([
      const ModuleNode(
          path: 'StationA',
          name: 'StationA',
          type: ModuleType.unit,
          access: AccessSession(level: AccessLevel.admin)),
    ]);
    app.select('StationA');
    expect(app.setMediaQuotaMiB(0), isTrue);
    expect(app.notes.quotaBytes,
        ConnectionSettings.minMediaQuotaMiB * 1024 * 1024);
    app.dispose();
  });

  test('a NaN bound admits nothing (L11)', () {
    const field =
        CfgField('k', CfgKind.parCfg, CfgType.number, '1', minimum: double.nan);
    expect(field.accepts('5'), isFalse);
  });

  group('Release feedback', () {
    testWidgets('release panel opens immediately and does not snapshot-loop',
        (tester) async {
      final repository = _ControlledReleaseRepository();
      final app = AppState(repository);

      await tester.pumpWidget(LocalizationScope(
        controller: app.localization,
        child: MaterialApp(
          home: AnimatedBuilder(
            animation: app,
            builder: (_, __) => Scaffold(body: ReleasePanel(app: app)),
          ),
        ),
      ));

      final query = app.showReleaseReportStart('StationA');
      await tester.pump();
      expect(find.text('Checking release conditions…'), findsOneWidget);

      repository.release.complete(const ReleaseReport(false, [
        ReleaseReason('std.release.controlPowerOff', ReleaseKind.interlock),
      ]));
      await query;
      await tester.pump();
      expect(find.text('Control power is off.'), findsOneWidget);

      // SimRepository continues publishing forest snapshots. They must not each
      // become a new PLC release mailbox transaction.
      await tester.pump(const Duration(milliseconds: 1500));
      expect(repository.releaseCalls, 1);

      app.clearRelease();
      app.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}

class _ControlledReleaseRepository extends SimRepository {
  final release = Completer<ReleaseReport>();
  var releaseCalls = 0;

  @override
  Future<ReleaseReport> releaseReportStart(String unitPath) {
    releaseCalls++;
    return release.future;
  }
}
