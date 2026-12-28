// P4 guidance step notes (HMI cluster spec §7): keyed by module, tab and the
// live step; never by `*`; no layout revision per note.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/module_layout.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:fraktal_hmi/ui/field_notes/guidance_notes.dart';

const guidanceTab = 'operator-guidance';

ModuleNode unit(String name,
        {int stepNo = 120,
        String stepName = 'Confirm the new tool',
        AccessLevel level = AccessLevel.technician}) =>
    ModuleNode(
      name: name,
      path: name,
      type: ModuleType.unit,
      access: AccessSession(level: level, user: 'tech1'),
      step: StepInfo(
          stepNo: stepNo,
          stepName: stepName,
          timeClass: TimeClass.waitOperator),
    );

class GuidanceRepository extends SimRepository {
  final updates = StreamController<List<ModuleNode>>.broadcast();
  @override
  Stream<List<ModuleNode>> forest() => updates.stream;
  @override
  void dispose() {
    unawaited(updates.close());
    super.dispose();
  }
}

const NoteAuthor tech = NoteAuthor('tech1', AccessLevel.technician);

FieldNoteSubject subject(String path) => FieldNoteSubject(sourcePath: path);

void main() {
  test('the live step keys a note; the wildcard never does', () {
    expect(guidanceStepKey(const StepInfo(stepNo: 120)), 'no:120');
    expect(guidanceStepKey(const StepInfo(stepName: 'Load part')),
        'name:Load part');
    expect(guidanceStepKey(const StepInfo(stepName: '*')), isNull);
    expect(guidanceStepKey(const StepInfo()), isNull);
    expect(guidanceStepKey(null), isNull);
  });

  test('a note shows only on its step and only on its module, though both '
      'Units use the same default tab id', () async {
    final notes = FieldNotesController();
    await notes.addText(
        scope: FieldNoteScope.guidanceStep('PressA', guidanceTab, 'no:120'),
        subject: subject('PressA'),
        author: tech,
        text: 'Torque the clamp to 12 Nm');
    expect(notes.forGuidanceStep('PressA', guidanceTab, 'no:120'), hasLength(1));
    expect(notes.forGuidanceStep('PressA', guidanceTab, 'no:130'), isEmpty);
    expect(notes.forGuidanceStep('PressB', guidanceTab, 'no:120'), isEmpty);
    expect(notes.forGuidanceStep('PressA', guidanceTab, '*'), isEmpty);
  });

  test('25 note saves leave the 20 layout revisions untouched', () async {
    final app = AppState(GuidanceRepository());
    addTearDown(app.dispose);
    const caps = ModuleTabCapabilities(unit: true);
    for (var i = 0; i < 20; i++) {
      await app.content.publishTabs(
          'PressA',
          [
            ...ModuleTabDefinition.defaults(caps),
            ModuleTabDefinition(
                id: 'extra', title: 'Extra $i', kind: ModuleTabKind.custom),
          ],
          caps,
          author: 'admin1');
    }
    final before = app.content.revisionsFor('PressA');
    expect(before, hasLength(20));
    final bundleBefore = app.content.exportBundle();
    for (var i = 0; i < 25; i++) {
      await app.notes.addText(
          scope: FieldNoteScope.guidanceStep('PressA', guidanceTab, 'no:120'),
          subject: subject('PressA'),
          author: tech,
          text: 'note $i');
    }
    final after = app.content.revisionsFor('PressA');
    expect([for (final r in after) r.id], [for (final r in before) r.id]);
    expect(app.content.exportBundle(), bundleBefore);
    expect(
        app.notes.forGuidanceStep('PressA', guidanceTab, 'no:120'), hasLength(25));
  });

  group('Notes panel', () {
    Future<(AppState, GuidanceRepository)> mount(WidgetTester tester,
        {AccessLevel level = AccessLevel.technician}) async {
      final repo = GuidanceRepository();
      final app = AppState(repo);
      addTearDown(app.dispose);
      await tester.binding.setSurfaceSize(const Size(1000, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(LocalizationScope(
        controller: app.localization,
        child: MaterialApp(
          home: Scaffold(
            body: ListView(children: [
              GuidanceNotesPanel(
                  key: const Key('panelA'),
                  app: app,
                  modulePath: 'PressA',
                  tabId: guidanceTab),
              GuidanceNotesPanel(
                  key: const Key('panelB'),
                  app: app,
                  modulePath: 'PressB',
                  tabId: guidanceTab),
            ]),
          ),
        ),
      ));
      repo.updates.add([
        unit('PressA', level: level),
        unit('PressB', level: level),
      ]);
      await tester.pump();
      app.select('PressA');
      await tester.pump();
      return (app, repo);
    }

    testWidgets('a note written on PressA does not appear on PressB',
        (tester) async {
      await mount(tester);
      final addA = find.descendant(
          of: find.byKey(const Key('panelA')),
          matching: find.byKey(const Key('guidance.addNote')));
      await tester.tap(addA);
      await tester.pumpAndSettle();
      await tester.enterText(
          find.byKey(const Key('notes.text')), 'Torque to 12 Nm');
      await tester.pump();
      await tester.tap(find.byKey(const Key('notes.save')));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byKey(const Key('panelA')),
              matching: find.text('Torque to 12 Nm')),
          findsOneWidget);
      expect(
          find.descendant(
              of: find.byKey(const Key('panelB')),
              matching: find.text('Torque to 12 Nm')),
          findsNothing);
    });

    testWidgets('the panel follows the live step', (tester) async {
      final (app, repo) = await mount(tester);
      await app.notes.addText(
          scope: FieldNoteScope.guidanceStep('PressA', guidanceTab, 'no:120'),
          subject: subject('PressA'),
          author: tech,
          text: 'Step 120 note');
      await tester.pump();
      expect(find.text('Step 120 note'), findsOneWidget);
      repo.updates.add([unit('PressA', stepNo: 130), unit('PressB')]);
      await tester.pump();
      await tester.pump();
      expect(find.text('Step 120 note'), findsNothing);
    });

    testWidgets('below the guidance-notes level there is no Add note',
        (tester) async {
      final (app, _) = await mount(tester, level: AccessLevel.operator);
      expect(find.byKey(const Key('guidance.addNote')), findsNothing);
      await app.content.setNoteLevels(guidanceNotes: AccessLevel.operator);
      await tester.pump();
      expect(find.byKey(const Key('guidance.addNote')), findsNWidgets(2));
    });
  });
}
