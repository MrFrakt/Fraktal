// HMI cluster spec §5.3: the conflict form.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/bundle_merge.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/hmi_panel.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/content_sync.dart';
import 'package:fraktal_hmi/ui/app_theme.dart';
import 'package:fraktal_hmi/ui/cluster_merge_form.dart';

typedef J = Map<String, Object?>;

J _control(String id, String label, [J more = const {}]) => {
      'id': id, 'kind': 'value', 'label': label, 'binding': 'StationA.X', //
      'bindings': ['StationA.X'], ...more,
    };
J _content(String title, String label, String text, {J more = const {}}) => {
      'layouts': {
        'StationA': [
          {
            'id': 't1', 'title': title, 'kind': 'custom', //
            'controls': [_control('c1', label, more), _control('c2', 'Speed')],
          },
        ],
      },
      'localization': {
        'project': {'en': {'project.x': text}},
      },
    };

void main() {
  late SimRepository repo;
  late AppState app;
  ContentResolution? answer;
  var closed = false;
  var invalidUntilWhole = false;

  ContentVersion version(String author) => ContentVersion(
      3, 'ab' * 32, 'p', author, DateTime.utc(2026, 12, 26, 10, 30));

  ContentReview review(J mine, J theirs) => ContentReview(
        const HmiPanel(
            panelId: 'p2', name: 'Press rear', address: '10.0.0.8', port: 8447,
            peerKey: ''),
        version('maria'),
        version('jorge'),
        mine,
        theirs,
        (choices, whole) => mergeContent(
            base: _content('Overview', 'Force', 'a'),
            mine: mine,
            theirs: theirs,
            choices: choices,
            whole: whole),
        (content) {
          if (!invalidUntilWhole) return null;
          final tab =
              ((content['layouts'] as Map)['StationA'] as List).single as Map;
          // Only one side's tab as a whole is valid here.
          return tab['title'] == 'Main' && '$tab'.contains('Kraft')
              ? '/layouts/StationA'
              : null;
        },
        ModuleTabDefinition.fromJson,
        (_) => null,
      );

  Future<void> open(WidgetTester tester, ContentReview review) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    closed = false;
    answer = null;
    await tester.pumpWidget(LocalizationScope(
      controller: app.localization,
      child: MaterialApp(
        theme: themeAt(0),
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () async {
                  answer = await showClusterMergeForm(context, app, review);
                  closed = true;
                },
                child: const Text('open'))),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    invalidUntilWhole = false;
    repo = SimRepository();
    app = AppState(repo,
        localization: LocalizationController(
            enabledLanguages: {'en'}, activeLanguage: 'en'));
  });
  tearDown(() {
    app.dispose();
    repo.dispose();
  });

  bool canApply(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.byKey(const Key('merge.apply')))
          .onPressed !=
      null;
  Finder choice(String side, String path) =>
      find.byKey(ValueKey('merge.$side:$path'));

  testWidgets('every question needs an answer; a parent answers for its own',
      (tester) async {
    await open(tester,
        review(_content('Main', 'Load', 'b'), _content('Start', 'Kraft', 'c')));
    expect(find.text('Still to choose: 3'), findsOneWidget);
    expect(find.text('Element Load'), findsOneWidget);
    expect(canApply(tester), isFalse);
    await tester.tap(choice('theirs', '/layouts/StationA'));
    await tester.pumpAndSettle();
    expect(find.text('Still to choose: 1'), findsOneWidget);
    await tester
        .tap(choice('mine', '/layouts/StationA/tabs/t1/controls/c1/label'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
        choice('mine', '/localization/project/en/project.x'));
    await tester.tap(choice('mine', '/localization/project/en/project.x'));
    await tester.pumpAndSettle();
    expect(canApply(tester), isTrue);
    await tester.tap(find.byKey(const Key('merge.apply')));
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(answer!.result.content, treeContent(contentTree(_content('Start', 'Load', 'b'))));
  });

  testWidgets('all from one panel, compare, and cancel', (tester) async {
    await open(tester,
        review(_content('Main', 'Load', 'b'), _content('Start', 'Kraft', 'c')));
    await tester.tap(find.byKey(
        const ValueKey('merge.preview:/layouts/StationA/tabs/t1')));
    await tester.pumpAndSettle();
    expect(find.text('Kraft'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('merge.all.theirs')));
    await tester.pumpAndSettle();
    expect(canApply(tester), isTrue);
    await tester.tap(find.byKey(const Key('merge.cancel')));
    await tester.pumpAndSettle();
    expect((closed, answer), (true, null));
  });

  testWidgets('a combination that does not work is taken whole',
      (tester) async {
    invalidUntilWhole = true;
    await open(tester,
        review(_content('Main', 'Load', 'a'), _content('Start', 'Kraft', 'a')));
    await tester.tap(choice('mine', '/layouts/StationA/tabs/t1/title'));
    await tester.pumpAndSettle();
    await tester
        .tap(choice('theirs', '/layouts/StationA/tabs/t1/controls/c1/label'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('merge.invalid')), findsOneWidget);
    expect(canApply(tester), isFalse);
    await tester.tap(find.byKey(const Key('merge.whole.theirs')));
    await tester.pumpAndSettle();
    expect(canApply(tester), isTrue);
    await tester.tap(find.byKey(const Key('merge.apply')));
    await tester.pumpAndSettle();
    expect(answer!.result.content, treeContent(contentTree(_content('Start', 'Kraft', 'a'))));
  });
}
