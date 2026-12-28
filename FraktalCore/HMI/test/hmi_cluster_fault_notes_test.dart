// P3 fault notes (HMI cluster spec §2, §6): the notes controller, customization
// schema 6 note levels, the local-only settings, and the alarm UI.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/content/photo_annotations.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:fraktal_hmi/ui/field_notes/fault_notes.dart';
import 'package:fraktal_hmi/ui/overview_and_indicators.dart';
import 'package:image/image.dart' as img;

const cylinderType = 'std.moduleType.cylinder';
const extendNotReached = 10101;

AlarmEvent fault(String path,
        {int reason = extendNotReached,
        AlarmState state = AlarmState.active}) =>
    AlarmEvent(
      severity: Severity.high,
      description: 'Extend not reached',
      sourcePath: path,
      resetClass: ResetClass.manualReset,
      state: state,
      comeAt: DateTime.utc(2026, 12, 8, 9),
      reasonCode: reason,
    );

ModuleNode cylinder(String name, {List<AlarmEvent> events = const []}) =>
    ModuleNode(
      name: name,
      path: 'Press.$name',
      type: ModuleType.controlModule,
      typeKey: cylinderType,
      activeEvents: events,
    );

ModuleNode press({
  List<AlarmEvent> clampEvents = const [],
  AccessLevel level = AccessLevel.technician,
  String user = 'tech1',
}) =>
    ModuleNode(
      name: 'Press',
      path: 'Press',
      type: ModuleType.unit,
      access: AccessSession(level: level, user: user),
      children: [
        cylinder('Clamp', events: clampEvents),
        cylinder('Door'),
      ],
    );

/// The sim repository with a forest the test controls.
class FaultRepository extends SimRepository {
  final updates = StreamController<List<ModuleNode>>.broadcast();
  @override
  Stream<List<ModuleNode>> forest() => updates.stream;
  @override
  void dispose() {
    unawaited(updates.close());
    super.dispose();
  }
}

const FieldNoteSubject clampSubject = FieldNoteSubject(
    sourcePath: 'Press.Clamp', typeKey: cylinderType, displayName: 'Clamp');
const NoteAuthor tech = NoteAuthor('tech1', AccessLevel.technician);

EncodedPhoto photo({int blue = 90}) {
  final image = img.Image(width: 64, height: 48);
  for (final p in image) {
    p
      ..r = p.x * 4
      ..g = p.y * 5
      ..b = blue;
  }
  return encodeImageLadder(image);
}

void main() {
  group('notes controller', () {
    test('an instance note shows on its fault only; a type note on every '
        'module of the type', () async {
      final notes = FieldNotesController();
      await notes.addText(
        scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
        subject: clampSubject,
        author: tech,
        text: 'Sensor B12 bracket loose',
      );
      await notes.addText(
        scope: FieldNoteScope.faultType(cylinderType, extendNotReached),
        subject: clampSubject,
        author: tech,
        text: 'Check the air pressure first',
      );
      List<String> texts(String path, {int reason = extendNotReached}) => [
            for (final e in notes.forFault(
                sourcePath: path, reasonCode: reason, typeKey: cylinderType))
              e.current.text
          ];
      expect(texts('Press.Clamp'),
          ['Sensor B12 bracket loose', 'Check the air pressure first']);
      expect(texts('Press.Door'), ['Check the air pressure first']);
      expect(texts('Press.Clamp', reason: 10102), isEmpty);
      expect(notes.forModule('Press.Door', typeKey: cylinderType), hasLength(1));
      expect(notes.forModule('Press.Clamp', typeKey: cylinderType),
          hasLength(2));
    });

    test('notes survive a restart through their own store', () async {
      final store = MemoryContentStore();
      final first = FieldNotesController(store: store);
      first.configure(
          panelId: '11111111-2222-4333-8444-555555555555',
          quotaBytes: MediaLimits.defaultQuotaBytes,
          captureEnabled: false);
      await first.addText(
          scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
          subject: clampSubject,
          author: tech,
          text: 'kept');
      final second = FieldNotesController(store: store);
      await second.load();
      final entry = second.forFault(
              sourcePath: 'Press.Clamp', reasonCode: extendNotReached)
          .single;
      expect(entry.current.text, 'kept');
      expect(entry.current.panelId, '11111111-2222-4333-8444-555555555555');
    });

    test('a photo note stores the redacted base and the flattened photo',
        () async {
      final notes = FieldNotesController();
      final base = photo();
      final shown = photo(blue: 200);
      final entry = await notes.addPhoto(
        scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
        subject: clampSubject,
        author: tech,
        flattened: shown,
        base: base,
        drawing: AnnotationLayer([
          AnnotationShape(
              kind: AnnotationKind.arrow,
              color: AnnotationColor.red,
              points: const [AnnotationPoint(0, 0), AnnotationPoint(1, 1)]),
        ]),
      );
      expect(entry.kind, FieldNoteEntryKind.photo);
      expect(entry.current.media!.thumbnail, isNotNull);
      expect(entry.current.baseMedia, isNotNull);
      expect(notes.book.referencedMedia(),
          containsAll([entry.current.media!.sha256,
              entry.current.baseMedia!.sha256]));
      expect(await notes.readMedia(entry.current.media!), shown.jpeg);
    });

    test('a full media store refuses the photo and keeps no note', () async {
      final notes = FieldNotesController(
          mediaFactory: (_) => MemoryMediaStore(quotaBytes: 16));
      await expectLater(
        notes.addPhoto(
          scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
          subject: clampSubject,
          author: tech,
          flattened: photo(),
        ),
        throwsA(isA<MediaQuotaExceeded>()),
      );
      expect(notes.book.entries, isEmpty);
    });

    test('authors edit their own notes; others need ENGINEER', () async {
      final notes = FieldNotesController();
      final entry = await notes.addText(
          scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
          subject: clampSubject,
          author: tech,
          text: 'mine');
      expect(
          notes.mayEdit(entry,
              const AccessSession(level: AccessLevel.technician, user: 'tech1')),
          isTrue);
      expect(
          notes.mayEdit(entry,
              const AccessSession(level: AccessLevel.technician, user: 'tech2')),
          isFalse);
      expect(
          notes.mayEdit(entry,
              const AccessSession(level: AccessLevel.engineer, user: 'eng')),
          isTrue);
    });
  });

  group('customization schema 6', () {
    ModuleContentController content() => ModuleContentController(
        localization: LocalizationController(
            enabledLanguages: {'en'}, activeLanguage: 'en'));

    test('default note levels add nothing and keep the lower schema', () {
      final c = content();
      expect(c.faultNotesLevel, AccessLevel.technician);
      expect(c.guidanceNotesLevel, AccessLevel.technician);
      final bundle = jsonDecode(c.exportBundle()) as Map;
      expect(bundle['schemaVersion'], lessThan(6));
      expect(bundle.containsKey('notePolicy'), isFalse);
    });

    test('raised levels travel in a schema 6 bundle and import elsewhere',
        () async {
      final source = content();
      await source.setNoteLevels(
          faultNotes: AccessLevel.operator,
          guidanceNotes: AccessLevel.engineer);
      final bundle = jsonDecode(source.exportBundle()) as Map;
      expect(bundle['schemaVersion'], 6);
      expect(bundle['notePolicy'],
          {'faultNotes': 'operator', 'guidanceNotes': 'engineer'});
      final target = content();
      await target.importBundle(jsonEncode(bundle));
      expect(target.faultNotesLevel, AccessLevel.operator);
      expect(target.guidanceNotesLevel, AccessLevel.engineer);
    });

    test('the reserved push envelope is accepted by shape and refused '
        'when malformed', () async {
      final source = content();
      await source.setNoteLevels(faultNotes: AccessLevel.operator);
      final bundle = jsonDecode(source.exportBundle()) as Map
        ..['contentHash'] = 'abc'
        ..['parentHashes'] = ['def']
        ..['panelId'] = 'p'
        ..['publishSeq'] = 3
        ..['ancestors'] = []
        ..['tombstones'] = [];
      await content().importBundle(jsonEncode(bundle));
      bundle['publishSeq'] = 'three';
      await expectLater(content().importBundle(jsonEncode(bundle)),
          throwsA(isA<FormatException>()));
    });

    test('a schema 5 bundle carrying a note policy is refused', () async {
      final bundle = jsonDecode(content().exportBundle()) as Map
        ..['schemaVersion'] = 5
        ..['notePolicy'] = {'faultNotes': 'operator'};
      await expectLater(content().importBundle(jsonEncode(bundle)),
          throwsA(isA<FormatException>()));
    });

    test('schema 5 bundles still import', () async {
      final bundle = jsonDecode(content().exportBundle()) as Map
        ..['schemaVersion'] = 5
        ..['assets'] = {};
      await content().importBundle(jsonEncode(bundle));
    });
  });

  group('local-only settings (cluster spec §2)', () {
    test('panel id and quota round-trip; malformed values fall back', () {
      const settings = ConnectionSettings(
          panelId: '11111111-2222-4333-8444-555555555555',
          mediaQuotaMiB: 4096,
          mediaCaptureEnabled: true);
      final back = ConnectionSettings.fromJson(settings.toJson())!;
      expect(back.panelId, settings.panelId);
      expect(back.mediaQuotaMiB, 4096);
      expect(back.mediaCaptureEnabled, isTrue);
      final json = settings.toJson()
        ..['panelId'] = 'not-a-uuid'
        ..['mediaQuotaMiB'] = 1;
      final odd = ConnectionSettings.fromJson(json)!;
      expect(odd.panelId, isEmpty);
      expect(odd.mediaQuotaMiB, ConnectionSettings.minMediaQuotaMiB);
      expect(const ConnectionSettings().toJson().containsKey('mediaQuotaMiB'),
          isFalse);
    });

    test('neither the bundle nor the notes snapshot carries a local setting',
        () async {
      final notes = FieldNotesController()
        ..configure(
            panelId: '11111111-2222-4333-8444-555555555555',
            quotaBytes: 4096 * 1024 * 1024,
            captureEnabled: true);
      await notes.addText(
          scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
          subject: clampSubject,
          author: tech,
          text: 'x');
      final content = ModuleContentController(
          localization: LocalizationController(
              enabledLanguages: {'en'}, activeLanguage: 'en'));
      await content.setNoteLevels(faultNotes: AccessLevel.operator);
      for (final text in [content.exportBundle(), notes.book.encode()]) {
        for (final key in [
          'mediaCaptureEnabled',
          'clusterUpdateEnabled',
          'mediaQuotaMiB',
        ]) {
          expect(text.contains(key), isFalse, reason: key);
        }
      }
    });
  });

  group('alarm UI', () {
    Future<(AppState, FaultRepository)> mount(WidgetTester tester,
        {AccessLevel level = AccessLevel.technician,
        bool captureEnabled = false,
        Widget Function(AppState app)? body}) async {
      final repo = FaultRepository();
      final app = AppState(repo);
      app.notes.configure(
          panelId: '11111111-2222-4333-8444-555555555555',
          quotaBytes: MediaLimits.defaultQuotaBytes,
          captureEnabled: captureEnabled);
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(LocalizationScope(
        controller: app.localization,
        child: MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: app,
              builder: (context, _) => Column(children: [
                GlobalAlarmBanner(app: app),
                if (app.forest.isNotEmpty)
                  for (final e in app.allActiveEvents)
                    ListTile(
                      title: Text(e.description),
                      trailing: FaultNoteActions(app: app, event: e),
                    ),
              ]),
            ),
          ),
        ),
      ));
      repo.updates.add([
        press(clampEvents: [fault('Press.Clamp')], level: level)
      ]);
      await tester.pump();
      app.select('Press');
      await tester.pump();
      addTearDown(app.dispose);
      return (app, repo);
    }

    testWidgets('no badge without notes; one appears with a count',
        (tester) async {
      final (app, _) = await mount(tester);
      expect(find.byKey(const Key('notes.badge')), findsNothing);
      await app.notes.addText(
          scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
          subject: clampSubject,
          author: tech,
          text: 'Bracket loose');
      await tester.pump();
      // Banner and list row both show it.
      expect(find.byKey(const Key('notes.badge')), findsNWidgets(2));
      expect(find.text('1'), findsNWidgets(2));
    });

    testWidgets('the badge opens the viewer with the note', (tester) async {
      final (app, _) = await mount(tester);
      await app.notes.addText(
          scope: FieldNoteScope.faultInstance('Press.Clamp', extendNotReached),
          subject: clampSubject,
          author: tech,
          text: 'Bracket loose');
      await tester.pump();
      await tester.tap(find.byKey(const Key('notes.badge')).first);
      await tester.pumpAndSettle();
      expect(find.text('Bracket loose'), findsOneWidget);
      expect(find.byKey(const Key('notes.add')), findsOneWidget);
    });

    testWidgets('below the fault-notes level there is no Add note',
        (tester) async {
      await mount(tester, level: AccessLevel.operator);
      expect(find.byKey(const Key('notes.addOnFault')), findsNothing);
    });

    testWidgets('the level comes from the bundle, not the PLC',
        (tester) async {
      final (app, _) = await mount(tester, level: AccessLevel.operator);
      await app.content.setNoteLevels(faultNotes: AccessLevel.operator);
      await tester.pump();
      expect(find.byKey(const Key('notes.addOnFault')), findsOneWidget);
    });

    testWidgets('capture off: Take photo stays visible but only an admin '
        'can use it; choosing a file stays', (tester) async {
      await mount(tester);
      await tester.tap(find.byKey(const Key('notes.addOnFault')));
      await tester.pumpAndSettle();
      final take = find.byKey(const Key('notes.takePhoto'));
      expect(take, findsOneWidget);
      expect(tester.widget<OutlinedButton>(take).onPressed, isNull,
          reason: 'a technician cannot switch the camera on');
      expect(find.byKey(const Key('notes.recordVideo')), findsNothing);
      expect(find.byKey(const Key('notes.pickPhoto')), findsOneWidget);
      expect(find.textContaining('An admin can switch it on in Settings'),
          findsOneWidget);
    });

    testWidgets('capture off: an admin switches it on from Take photo, '
        'after the photo policy', (tester) async {
      final (app, _) = await mount(tester, level: AccessLevel.admin);
      await tester.tap(find.byKey(const Key('notes.addOnFault')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Take photo switches it on'), findsOneWidget);
      await tester.tap(find.byKey(const Key('notes.takePhoto')));
      await tester.pumpAndSettle();
      expect(find.text('Allow camera on this panel?'), findsOneWidget);
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
      expect(app.notes.captureEnabled, isFalse,
          reason: 'declining the policy leaves the camera off');
    });

    testWidgets('capture on shows the camera buttons on a camera platform',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await mount(tester, captureEnabled: true);
      await tester.tap(find.byKey(const Key('notes.addOnFault')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notes.takePhoto')), findsOneWidget);
      expect(find.byKey(const Key('notes.recordVideo')), findsOneWidget);
      await tester.tap(find.byKey(const Key('notes.cancel')));
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('Linux offers no camera even with capture on',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      await mount(tester, captureEnabled: true);
      await tester.tap(find.byKey(const Key('notes.addOnFault')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notes.takePhoto')), findsNothing);
      expect(find.byKey(const Key('notes.pickPhoto')), findsOneWidget);
      await tester.tap(find.byKey(const Key('notes.cancel')));
      await tester.pumpAndSettle();
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('a technician writes a text note on a cylinder fault, '
        'filed for every cylinder', (tester) async {
      final (app, _) = await mount(tester);
      await tester.tap(find.byKey(const Key('notes.addOnFault')));
      await tester.pumpAndSettle();
      // Type scope is offered: the module has a type key and the fault a
      // registered reason.
      expect(find.byKey(const Key('notes.scope')), findsOneWidget);
      await tester.tap(find.textContaining('Every '));
      await tester.pump();
      await tester.enterText(
          find.byKey(const Key('notes.text')), 'Check the air pressure');
      await tester.pump();
      await tester.tap(find.byKey(const Key('notes.save')));
      await tester.pumpAndSettle();
      final saved = app.notes
          .forFault(
              sourcePath: 'Press.Door',
              reasonCode: extendNotReached,
              typeKey: cylinderType)
          .single;
      expect(saved.scope.kind, FieldNoteScopeKind.faultType);
      expect(saved.current.text, 'Check the air pressure');
      expect(saved.createdBy, 'tech1');
      expect(saved.subject.displayName, 'Clamp');
    });

    testWidgets('a fault without a registered reason offers only this '
        'module', (tester) async {
      final repo = FaultRepository();
      final app = AppState(repo);
      addTearDown(app.dispose);
      await tester.pumpWidget(LocalizationScope(
        controller: app.localization,
        child: MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: app,
              builder: (context, _) => Column(children: [
                for (final e in app.allActiveEvents)
                  FaultNoteActions(app: app, event: e),
              ]),
            ),
          ),
        ),
      ));
      repo.updates.add([press(clampEvents: [fault('Press.Clamp', reason: 0)])]);
      await tester.pump();
      app.select('Press');
      await tester.pump();
      await tester.tap(find.byKey(const Key('notes.addOnFault')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('notes.scope')), findsNothing);
    });
  });

  test('history shows a removed module\'s notes from the snapshot', () async {
    final repo = FaultRepository();
    final app = AppState(repo);
    addTearDown(app.dispose);
    await app.notes.addText(
        scope: FieldNoteScope.faultType(cylinderType, extendNotReached),
        subject: clampSubject,
        author: tech,
        text: 'type note');
    await app.notes.addText(
        scope: FieldNoteScope.faultInstance('Press.Gone', extendNotReached),
        subject: const FieldNoteSubject(
            sourcePath: 'Press.Gone', typeKey: cylinderType),
        author: tech,
        text: 'instance note');
    // No live module at Press.Gone: the type key comes from the note.
    final notes = notesForEvent(
        app, fault('Press.Gone', state: AlarmState.closed));
    expect([for (final n in notes) n.current.text],
        ['instance note', 'type note']);
  });
}
