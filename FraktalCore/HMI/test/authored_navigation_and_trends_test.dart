import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/hmi_clock.dart';
import 'package:fraktal_hmi/state/module_view_state.dart';
import 'package:fraktal_hmi/ui/authored_trend.dart';
import 'package:fraktal_hmi/ui/module_detail.dart';
import 'package:fraktal_hmi/ui/module_layout_editor.dart';

const cycle = 'Profiler/History[1]/CycleNo';
const count = 'Oee/OeeTrend[1]/Count';
const chart = ModuleControlDefinition(
  id: 'trend',
  kind: ModuleControlKind.chart,
  bindings: [cycle, count],
  samplePeriodMs: 250,
  historyPoints: 20,
  settings: ModuleControlSettings(
    seriesLabels: ['Cycle number', 'Part count'],
    yMinimum: -2,
    yMaximum: 50,
  ),
);

class _ChartRepository extends SimRepository {
  final snapshots = StreamController<List<ModuleNode>>.broadcast(sync: true);
  Set<String>? containers;

  @override
  Stream<List<ModuleNode>> forest() => snapshots.stream;

  @override
  Stream<LinkState> linkState() => const Stream.empty();

  @override
  void setModuleDetailActive(String rootPath, bool active,
      {Set<String>? containers}) {
    this.containers = active ? containers : null;
  }
}

const text = ModuleControlDefinition(
  id: 'text',
  kind: ModuleControlKind.text,
  text: 'Destination content',
);
const other = ModuleTabDefinition(
  id: 'local',
  title: 'Local view',
  kind: ModuleTabKind.custom,
  controls: [text],
);

ModuleContentController content() => ModuleContentController(
      store: MemoryContentStore(),
      localization: LocalizationController(
          enabledLanguages: {'en'}, activeLanguage: 'en'),
    );

Future<void> mount(WidgetTester tester, AppState app) async {
  await tester.binding.setSurfaceSize(const Size(1150, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(LocalizationScope(
    controller: app.localization,
    child: MaterialApp(
        home: Scaffold(
            body: ListenableBuilder(
      listenable: Listenable.merge([app, app.content]),
      builder: (context, _) => ModuleDetail(app: app),
    ))),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('trend samples preserve both clocks, collapse gaps and cap history', () {
    final buffer = ModuleTrendBuffer(chart);
    final origin = DateTime.utc(2026, 11, 19);
    var reads = 0;
    void sample(int index, PublishedTagValue value) {
      buffer.sample(origin.add(Duration(milliseconds: index * 250)), {count},
          (_) {
        reads++;
        return value;
      });
    }

    final source = origin.subtract(const Duration(seconds: 3));
    sample(0, PublishedTagValue(value: 10, sourceTimestamp: source));
    sample(1, const PublishedTagValue(value: 10, statusCode: 0x80000000));
    sample(2, const PublishedTagValue(value: 10, statusCode: 0x80000000));
    sample(
        3,
        PublishedTagValue(
            value: 13,
            sourceTimestamp: source.subtract(const Duration(seconds: 1))));
    expect(buffer.points(cycle).map((point) => point.value), [10, null, 13]);
    expect(buffer.points(cycle).first.sourceAt, source);
    expect(buffer.points(cycle)[1].quality, PublishedTagQuality.bad);
    expect(buffer.points(cycle).last.receivedAt,
        origin.add(const Duration(milliseconds: 750)));
    expect(buffer.points(cycle).last.sourceAt!.isBefore(source), isTrue);
    expect(buffer.points(count), isEmpty);
    expect(reads, 4);

    buffer.pause();
    sample(7, const PublishedTagValue(value: 17));
    expect(buffer.points(cycle).map((point) => point.value),
        [10, null, 13, null, 17]);
    for (var index = 8; index < 50; index++) {
      sample(index, PublishedTagValue(value: index));
    }
    expect(buffer.points(cycle), hasLength(20));
    expect(buffer.points(cycle).last.value, 49);
  });

  test(
      'chart cache uses least-recently-used eviction and replaces edited buffers',
      () {
    final cache = ModuleTrendCache();
    ModuleTrendKey key(int index) => ('Station', 'tab', '$index');
    for (var index = 0; index < ModuleTrendCache.capacity; index++) {
      cache.use(key(index), chart);
    }
    final first = cache.use(key(0), chart);
    cache.use(key(ModuleTrendCache.capacity), chart);
    expect(cache.length, ModuleTrendCache.capacity);
    expect(cache.peek(key(0)), same(first));
    expect(cache.peek(key(1)), isNull);
    expect(cache.use(key(0), chart.copyWith(samplePeriodMs: 1000)),
        isNot(same(first)));
    expect(trendAxis([5], null, null), (minimum: 4.0, maximum: 6.0));
    expect(trendAxis([0, 100], null, null), (minimum: -5.0, maximum: 105.0));
    expect(trendAxis([50, 100], 0, 12), (minimum: 0.0, maximum: 12.0));
  });

  test(
      'stage 3 settings round-trip and malformed targets and bounds are rejected',
      () async {
    final source = content();
    final restored = content();
    addTearDown(source.dispose);
    addTearDown(restored.dispose);
    const shape = ModuleControlDefinition(
      id: 'navigate',
      kind: ModuleControlKind.shape,
      shape: ModuleShape.triangle,
      action: ModuleActionKind.navigate,
      settings: ModuleControlSettings(
        navigateTarget: ModuleNavigateTarget(path: 'Clamp', tab: 'local'),
      ),
    );
    const capabilities = ModuleTabCapabilities();
    final tab = other.copyWith(controls: [chart, shape]);
    await source.setTabs('Station', [tab]);
    final encoded = source.exportBundle();
    final json = jsonDecode(encoded) as Map;
    expect(json['schemaVersion'], 5);
    await restored.importBundle(encoded);
    final imported = restored
        .tabsFor('Station', capabilities)
        .singleWhere((tab) => tab.id == other.id);
    expect(imported.controls.map((control) => control.toJson()),
        [chart.toJson(), shape.toJson()]);
    final raw = ((json['layouts']['Station'][0]['controls']) as List)[1] as Map;
    raw['navigateTarget']['path'] = '../External';
    await expectLater(
        restored.importBundle(jsonEncode(json)),
        throwsA(isA<FormatException>().having(
            (error) => error.message.toString(),
            'path',
            contains('/navigateTarget/path'))));
    expect(
        chart
            .copyWith(settings: const ModuleControlSettings(yMinimum: 10))
            .invalidSetting,
        '/yMaximum');
    expect(
        chart
            .copyWith(
                settings:
                    const ModuleControlSettings(yMinimum: 10, yMaximum: 9))
            .invalidSetting,
        '/yMaximum');
    expect(
        chart
            .copyWith(
                settings:
                    const ModuleControlSettings(seriesLabels: ['only one']))
            .invalidSetting,
        '/seriesLabels');
  });

  testWidgets('shape editor saves a navigation target without a PLC binding',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1300, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final localization =
        LocalizationController(enabledLanguages: {'en'}, activeLanguage: 'en');
    addTearDown(localization.dispose);
    ModuleControlDefinition? saved;
    await tester.pumpWidget(LocalizationScope(
      controller: localization,
      child: MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                    body: TextButton(
                      child: const Text('Edit link'),
                      onPressed: () async {
                        saved = await showModuleControlEditor(
                          context,
                          node: const ModuleNode(
                              path: 'Station',
                              name: 'Station',
                              type: ModuleType.unit),
                          existing: const ModuleControlDefinition(
                            id: 'shape-link',
                            kind: ModuleControlKind.shape,
                            action: ModuleActionKind.navigate,
                            settings: ModuleControlSettings(
                              navigateTarget:
                                  ModuleNavigateTarget(tab: 'local'),
                            ),
                          ),
                          navigationTabs: (_) => [
                            other,
                            other.copyWith(
                                id: 'inspection', title: 'Inspection view'),
                          ],
                        );
                      },
                    ),
                  ))),
    ));
    await tester.tap(find.text('Edit link'));
    await tester.pumpAndSettle();
    final destination = find.byTooltip('Choose a destination tab');
    await tester.ensureVisible(destination);
    await tester.tap(destination);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Inspection view'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(saved?.linkedBindings, isEmpty);
    expect(saved?.settings.navigateTarget?.tab, 'inspection');
  });

  testWidgets(
      'tab switching retains trend history and visible series own reads',
      (tester) async {
    final repo = _ChartRepository();
    final app = AppState(repo);
    final originalClock = hmiNow;
    final origin = DateTime.utc(2026, 11, 19);
    var time = origin;
    hmiNow = () => time;
    addTearDown(() {
      hmiNow = originalClock;
      app.dispose();
      unawaited(repo.snapshots.close());
    });
    const path = 'Station';
    const trendTab = ModuleTabDefinition(
        id: 'trend',
        title: 'Trend tab',
        kind: ModuleTabKind.custom,
        controls: [chart]);
    await app.content.setTabs(path, [trendTab, other]);
    app.link = LinkState.live;

    void push(int value, {int status = 0}) {
      repo.snapshots.add([
        ModuleNode(
            path: path,
            name: path,
            type: ModuleType.unit,
            publishedTags: {
              cycle: PublishedTagValue(
                  value: value, statusCode: status, sourceTimestamp: time),
              count:
                  PublishedTagValue(value: value + 10, sourceTimestamp: time),
            }),
      ]);
    }

    push(1);
    app.select(path);
    await mount(tester, app);
    const trendKey = (path, 'trend', 'trend');
    final buffer = app.trends.peek(trendKey)!;
    expect(buffer.points(cycle).single.value, 1);
    expect(repo.containers, {'History', 'OeeTrend'});

    await tester
        .tap(find.byKey(const ValueKey(('trend-series', 'trend', cycle))));
    await tester.pumpAndSettle();
    expect(repo.containers, {'OeeTrend'});
    time = origin.add(const Duration(milliseconds: 300));
    push(2);
    await tester.pumpAndSettle();
    expect(buffer.points(cycle).map((point) => point.value), [1]);
    await tester
        .tap(find.byKey(const ValueKey(('trend-series', 'trend', cycle))));
    await tester.pumpAndSettle();
    expect(repo.containers, {'History', 'OeeTrend'});

    Future<void> tab(String title) async {
      await tester.tap(
          find.descendant(of: find.byType(TabBar), matching: find.text(title)));
      await tester.pumpAndSettle();
    }

    await tab('Local view');
    expect(repo.containers, isEmpty);
    time = origin.add(const Duration(seconds: 2));
    push(3);
    await tester.pumpAndSettle();
    await tab('Trend tab');
    expect(app.trends.peek(trendKey), same(buffer));
    expect(buffer.points(cycle).map((point) => point.value), [1, null, 3]);
    time = origin.add(const Duration(milliseconds: 2300));
    push(4, status: 0x80000000);
    await tester.pumpAndSettle();
    expect(buffer.points(cycle).last.quality, PublishedTagQuality.bad);
    expect(buffer.points(cycle).last.value, isNull);

    await tester.tap(find.byTooltip('Freeze trend'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Jump to live'), findsOneWidget);
    await tester.tap(find.text('50%'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Move back a quarter window'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey(('trend-plot', 'trend'))));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Close'), findsOneWidget);
    expect(find.textContaining('/2026'), findsWidgets,
        reason: 'the cursor displays a receipt timestamp');
    await tester.tap(find.byTooltip('Jump to live'));
    await tester.pumpAndSettle();

    await tab('Local view');
    await app.content.setTabs(path, [
      trendTab.copyWith(controls: [chart.copyWith(historyPoints: 30)]),
      other,
    ]);
    expect(app.trends.peek(trendKey), isNull);
    await tab('Trend tab');
    expect(app.trends.peek(trendKey), isNotNull);
    app.scopeTo(path);
    expect(app.trends.peek(trendKey), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
      'relative navigation stays in scope and rechecks destination access',
      (tester) async {
    final repo = _ChartRepository();
    final app = AppState(repo);
    addTearDown(() {
      app.dispose();
      unawaited(repo.snapshots.close());
    });
    const type = 'project.moduleType.parent';
    const childType = 'project.moduleType.clamp';
    ModuleNode station(String name) => ModuleNode(
          path: name,
          name: name,
          type: ModuleType.unit,
          typeKey: type,
          access: const AccessSession(level: AccessLevel.operator),
          children: [
            ModuleNode(
                path: '$name.Clamp',
                name: 'Clamp',
                type: ModuleType.controlModule,
                typeKey: childType),
          ],
        );
    ModuleControlDefinition link(
            String id, String label, String path, String tab,
            {ModuleControlKind kind = ModuleControlKind.button}) =>
        ModuleControlDefinition(
          id: id,
          label: label,
          kind: kind,
          action: ModuleActionKind.navigate,
          settings: ModuleControlSettings(
              navigateTarget: ModuleNavigateTarget(path: path, tab: tab)),
        );

    await app.content.setTabs(ModuleContentController.typeScope(type), [
      ModuleTabDefinition(
        id: 'panel',
        title: 'Links',
        kind: ModuleTabKind.custom,
        controls: [
          link('same', 'Open local tab', '', 'local'),
          link('clamp', 'Open clamp tab', 'Clamp', 'local',
              kind: ModuleControlKind.shape),
          link('nearby', 'Other root', 'StationB.Clamp', 'local'),
          link('locked', 'Locked clamp tab', 'Clamp', 'restricted'),
          link('absent', 'Absent clamp tab', 'Clamp', 'absent'),
        ],
      ),
      other,
    ]);
    await app.content.setTabs(ModuleContentController.typeScope(childType), [
      other,
      other.copyWith(
          id: 'restricted',
          title: 'Restricted',
          requiredLevel: AccessLevel.admin),
    ]);
    app.link = LinkState.live;
    repo.snapshots.add([station('StationA'), station('StationB')]);
    app.scopeTo('StationA');
    app.select('StationA');
    await mount(tester, app);

    Future<void> press(String label) async {
      final button = find.text(label);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    await press('Other root');
    expect(app.selectedPath, 'StationA');
    expect(app.releaseReport!.reasons.single.description,
        'std.module.custom.navigationMissingModule');
    await press('Locked clamp tab');
    expect(app.selectedPath, 'StationA');
    expect(app.releaseReport!.reasons.single.description,
        'std.module.custom.navigationAccess');
    await press('Absent clamp tab');
    expect(app.releaseReport!.reasons.single.description,
        'std.module.custom.navigationMissingTab');
    await press('Open local tab');
    expect(find.text('Destination content'), findsOneWidget);
    expect(app.selectedPath, 'StationA');
    await tester.tap(find.text('Links'));
    await tester.pumpAndSettle();
    await press('Open clamp tab');
    expect(app.selectedPath, 'StationA.Clamp');
    expect(find.text('Destination content'), findsOneWidget);

    app.scopeTo('StationB');
    app.select('StationB');
    await tester.pumpAndSettle();
    await press('Open clamp tab');
    expect(app.selectedPath, 'StationB.Clamp');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
