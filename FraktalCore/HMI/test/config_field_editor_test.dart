import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/data/plc_repository.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/config_and_history.dart';
import 'package:fraktal_hmi/ui/config_field_editor.dart';
import 'package:fraktal_hmi/ui/custom_module_tabs.dart';
import 'package:fraktal_hmi/ui/control_graphics.dart';
import 'package:fraktal_hmi/ui/module_detail.dart';

class _ConfigurationRepository extends SimRepository
    implements PlcRepositoryWritePolicy {
  @override
  bool readOnly = false;

  final requests = <(String, String, int, String, int)>[];
  final reply = Completer<bool>.sync();
  Set<String>? detailContainers;

  @override
  void setModuleDetailActive(String rootPath, bool active,
      {Set<String>? containers}) {
    if (active) detailContainers = containers;
  }

  @override
  Stream<List<ModuleNode>> forest() => const Stream.empty();

  @override
  Stream<LinkState> linkState() => const Stream.empty();

  @override
  Future<bool> writeConfig(String nodePath, CfgField field, String value,
      {int modelIndex = 0}) {
    requests.add(
        (nodePath, field.writeKey, field.writeRevision, value, modelIndex));
    return reply.future;
  }
}

const item = 'StationCfg/Policy';
const type = 'project.moduleType.testUnit';
const tab = ModuleTabDefinition(
  id: 'settings',
  title: 'Settings',
  kind: ModuleTabKind.custom,
  controls: [
    ModuleControlDefinition(
      id: 'status',
      kind: ModuleControlKind.value,
      binding: item,
      settings: ModuleControlSettings(
        format: ModuleControlFormat(kind: ModuleValueFormat.enumLabel),
      ),
    ),
    ModuleControlDefinition(
      id: 'policy',
      kind: ModuleControlKind.textInput,
      binding: item,
      action: ModuleActionKind.writeConfig,
      settings: ModuleControlSettings(variant: ModuleInputVariant.radio),
    ),
  ],
);

ModuleNode station(String path, String value,
        {AccessLevel level = AccessLevel.engineer,
        int revision = 7,
        bool capability = true,
        bool requiresReady = false,
        bool badQuality = false,
        ExecState state = ExecState.ready}) =>
    ModuleNode(
      path: path,
      name: path,
      type: ModuleType.unit,
      typeKey: type,
      state: state,
      access: AccessSession(level: level),
      config: [
        if (capability)
          CfgField(item, CfgKind.stationCfg, CfgType.number, value,
              labelKey: 'Policy',
              writable: true,
              writeKey: 'station.policy',
              writeRevision: revision,
              requiresReady: requiresReady,
              enumDomain: const ['2', '5'],
              enumLabelKey: 'std.mode',
              writeLevel: AccessLevel.engineer),
      ],
      publishedTags: {
        if (badQuality)
          item: PublishedTagValue(value: int.parse(value), statusCode: 0x80000000),
      },
      publishedValues: {
        item: int.parse(value),
        'Oee/OeeTrend[1]/Visible': true,
        'Profiler/History[1]/CycleNo': 15,
      },
    );

void main() {
  late _ConfigurationRepository repo;
  late AppState app;
  setUp(() {
    repo = _ConfigurationRepository();
    app = AppState(repo);
    app.forest = [station('CellA', '2'), station('CellB', '5')];
    app.link = LinkState.live;
    app.select('CellA');
  });
  tearDown(() => app.dispose());

  testWidgets('type-authored cards share config controls and isolate overrides',
      (tester) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    app.forest = [
      station('CellA', '2', level: AccessLevel.admin),
      station('CellB', '5', level: AccessLevel.admin),
    ];
    const group = ModuleControlDefinition(
      id: 'settings-group',
      kind: ModuleControlKind.group,
      label: 'Shared settings',
      layer: 'Settings layer',
      visibleWhen: ModuleCondition(binding: 'Oee/OeeTrend[1]/Visible'),
    );
    const cardKey = ValueKey('module-card-authored:settings-group');
    final overview = ModuleTabDefinition(
      id: 'overview',
      title: 'Overview',
      kind: ModuleTabKind.overview,
      cards: const [
        ModuleCardPlacement(ModuleCardKind.authored, groupId: 'settings-group',
            requiredLevel: AccessLevel.engineer),
      ],
      controls: [
        group,
        for (final control in tab.controls)
          control.copyWith(groupId: group.id),
        const ModuleControlDefinition(
          id: 'gauge',
          kind: ModuleControlKind.level,
          groupId: 'settings-group',
          binding: 'Profiler/History[1]/CycleNo',
          settings: ModuleControlSettings(levelVariant: ModuleLevelVariant.gauge),
        ),
      ],
    );
    const caps = ModuleTabCapabilities(unit: true);
    await app.content.publishTabs(ModuleContentController.typeScope(type),
        [overview], caps, author: 'test');
    await tester.pumpWidget(LocalizationScope(
      controller: app.localization,
      child: MaterialApp(home: Scaffold(body: ListenableBuilder(
        listenable: Listenable.merge([app, app.content]),
        builder: (context, _) => ModuleDetail(app: app),
      ))),
    ));
    await tester.pumpAndSettle();
    expect(find.byKey(cardKey), findsOneWidget);
    expect(find.byType(ConfigFieldEditor), findsOneWidget);
    expect(repo.detailContainers, {'History', 'OeeTrend'});

    final layer = find.byKey(const ValueKey('layer-Settings layer'));
    await tester.tap(layer);
    await tester.pumpAndSettle();
    expect(find.byKey(cardKey), findsNothing);
    expect(repo.detailContainers, {'OeeTrend'});
    await tester.tap(layer);
    await tester.pumpAndSettle();
    expect(repo.detailContainers, {'History', 'OeeTrend'});

    app.select('CellB');
    await tester.pumpAndSettle();
    expect(find.byKey(cardKey), findsOneWidget);
    expect(find.text('Shared settings'), findsOneWidget);
    await app.content.publishTabs('CellB', [
      overview.copyWith(controls: [
        group.copyWith(label: 'Cell B settings'),
        ...overview.controls.skip(1),
      ]),
    ], caps, author: 'test', typeKey: type);
    await tester.pumpAndSettle();
    expect(find.text('Cell B settings'), findsOneWidget);
    app.select('CellA');
    await tester.pumpAndSettle();
    expect(find.text('Shared settings'), findsOneWidget);

    await tester.tap(find.byKey(const Key('module-layout-edit-toggle')));
    await tester.pumpAndSettle();
    final previewButton = find.byTooltip('Preview authored controls');
    await tester.ensureVisible(previewButton);
    await tester.tap(previewButton);
    await tester.pumpAndSettle();
    expect(find.byKey(cardKey), findsOneWidget);
    expect(find.text('400 dp'), findsOneWidget);
    final painter = find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is ModuleLevelPainter);
    ModuleLevelPainter gauge() =>
        tester.widget<CustomPaint>(painter).painter! as ModuleLevelPainter;
    expect(gauge().value, 15);
    await tester.tap(find.byKey(const Key('preview-panel-width')));
    await tester.pumpAndSettle();
    expect(find.text('1280 dp'), findsOneWidget);
    await tester.tap(find.byKey(const Key('preview-bad-quality')));
    await tester.pumpAndSettle();
    expect(gauge().value, isNull);
    expect(find.text('?'), findsOneWidget);
    final editor = find.byType(ConfigFieldEditor);
    expect(find.ancestor(of: editor, matching: find.byWidgetPredicate(
        (widget) => widget is IgnorePointer && widget.ignoring)), findsWidgets);
    await tester.tap(find.byKey(const Key('preview-operator')));
    await tester.pumpAndSettle();
    expect(find.byKey(cardKey), findsNothing);
    expect(repo.requests, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<void> mount(WidgetTester tester, {bool authored = true}) async {
    await app.content.publishTabs(ModuleContentController.typeScope(type),
        [tab], const ModuleTabCapabilities(unit: true),
        author: 'test');
    await tester.pumpWidget(LocalizationScope(
      controller: app.localization,
      child: MaterialApp(
          home: Scaffold(
              body: ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final node = app.selected!;
          return authored
              ? CustomModuleTabView(
                  app: app,
                  node: node,
                  tab: app.content
                      .tabsFor(
                          node.path, const ModuleTabCapabilities(unit: true),
                          typeKey: node.typeKey)
                      .singleWhere((tab) => tab.id == 'settings'))
              : ConfigEditor(app: app, node: node, kind: CfgKind.stationCfg);
        },
      ))),
    ));
    await tester.pump();
    expect(find.byType(ConfigFieldEditor), findsOneWidget);
  }

  final apply = find.byKey(const ValueKey('cfg-apply-$item'));
  final second = find.byKey(const ValueKey('cfg-radio-$item:5'));

  testWidgets(
      'a type-scoped radio uses the catalog value and sends one request',
      (tester) async {
    await mount(tester);
    expect(find.text('#2'), findsOneWidget);
    await tester.tap(second);
    await tester.pump();
    expect(repo.requests, isEmpty);
    final click = tester.widget<IconButton>(apply).onPressed!;
    click();
    click();
    await tester.pump();
    expect(repo.requests, [('CellA', 'station.policy', 7, '5', 0)]);
    expect(find.text('Waiting for PLC acknowledgment…'), findsOneWidget);
    repo.reply.complete(true);
    app.forest = [station('CellA', '5'), station('CellB', '5')];
    app.select('CellA');
    await tester.pump();
    final accepted = find.text('Configuration write accepted.');
    expect(accepted, findsOneWidget);
    expect(
      tester.widgetList<Semantics>(find.ancestor(of: accepted, matching: find.byType(Semantics)))
          .any((node) => node.properties.liveRegion == true),
      isTrue,
    );
    expect(find.text('#5'), findsOneWidget);
    expect(app.forest.last.config.single.value, '5');
  });

  testWidgets('the built-in card stages and writes the same Item',
      (tester) async {
    await mount(tester, authored: false);
    final chooser = find.byWidgetPredicate(
        (widget) => widget is DropdownButtonFormField<String>);
    await tester.tap(chooser);
    await tester.pumpAndSettle();
    await tester.tap(find.text('5').last);
    await tester.pumpAndSettle();
    expect(repo.requests, isEmpty);
    await tester.tap(apply);
    expect(repo.requests, [('CellA', 'station.policy', 7, '5', 0)]);
    repo.reply.complete(false);
    await tester.pump();
    expect(app.releasePanelVisible, isTrue);
    expect(find.text('Configuration write rejected by PLC.'), findsOneWidget);
    app.clearRelease();
  });

  testWidgets(
      'capability revision, role, and read-only scope discard a candidate',
      (tester) async {
    await mount(tester);
    await tester.tap(second);
    await tester.pump();
    final staleApply = tester.widget<IconButton>(apply).onPressed!;
    app.forest = [station('CellA', '2', revision: 8), station('CellB', '5')];
    // Re-resolve even if the widget hasn't received its next frame.
    staleApply();
    await tester.pump();
    expect(repo.requests, isEmpty);
    await tester.tap(second);
    await tester.pump();
    app.forest = [
      station('CellA', '2', level: AccessLevel.operator),
      station('CellB', '5')
    ];
    app.select('CellA');
    await tester.pump();
    expect(apply, findsNothing);
    expect(find.text('This field requires write access.'), findsOneWidget);
    repo.readOnly = true;
    app.select('CellB');
    await tester.pump();
    expect(find.text('This connection is read-only.'), findsOneWidget);
    repo.readOnly = false;
    app.forest = [
      station('CellA', '2', capability: false),
      station('CellB', '5')
    ];
    app.select('CellA');
    await tester.pump();
    expect(
        find.text('No PLC write capability for this field.'), findsOneWidget);
    expect(repo.requests, isEmpty);
  });

  testWidgets('Bad quality and a non-READY unit prevent authored writes',
      (tester) async {
    app.forest = [
      station('CellA', '2', requiresReady: true, state: ExecState.busy),
      station('CellB', '5'),
    ];
    await mount(tester);
    expect(find.text('Unit must be READY.'), findsOneWidget);
    expect(apply, findsNothing);

    app.forest = [station('CellA', '2', badQuality: true), station('CellB', '5')];
    app.select('CellA');
    await tester.pump();
    expect(find.text('UNAVAILABLE'), findsOneWidget);
    expect(apply, findsNothing);
    expect(repo.requests, isEmpty);
  });

  testWidgets('a disconnected write reports an unknown result without replay',
      (tester) async {
    await mount(tester);
    await tester.tap(second);
    await tester.pump();
    await tester.tap(apply);
    app.link = LinkState.stale;
    app.select('CellA');
    await tester.pump();
    expect(find.text('Result unknown. Check the PLC value.'), findsOneWidget);
    repo.reply.complete(true);
    app.link = LinkState.live;
    app.select('CellA');
    await tester.pump();
    expect(repo.requests, hasLength(1));
    expect(find.text('Result unknown. Check the PLC value.'), findsOneWidget);
  });

  test('an incompatible configured variant uses the automatic editor', () {
    const field = CfgField(item, CfgKind.stationCfg, CfgType.number, '2',
        minimum: 1, maximum: 1);
    expect(inputVariantFor(field, ModuleInputVariant.radio),
        ModuleInputVariant.field);
    expect(inputVariantFor(field, ModuleInputVariant.slider),
        ModuleInputVariant.field);
    expect(inputVariantFor(field, ModuleInputVariant.stepper),
        ModuleInputVariant.stepper);
  });
}
