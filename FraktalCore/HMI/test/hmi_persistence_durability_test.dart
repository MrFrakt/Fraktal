// Wave 2 §2.2 of the HMI bug hunt: stores that never lose the last good
// generation, writes that land in order, and edits that are put back when
// the store refuses them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/atomic_file_io.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/hmi_data_dir_io.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/content/write_queue.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/catalog_csv.dart';
import 'package:fraktal_hmi/localization/catalog_store.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:fraktal_hmi/ui/module_information.dart';

class _FailingContentStore extends MemoryContentStore {
  bool failing = false;

  @override
  Future<void> save(Map<String, Object?> value) async {
    if (failing) throw StateError('store full');
    await super.save(value);
  }
}

class _FailingCatalogStore extends MemoryCatalogStore {
  bool failing = false;

  @override
  Future<void> save(Map<String, Object?> value) async {
    if (failing) throw StateError('catalogue store full');
    await super.save(value);
  }
}

/// A content store whose writes finish only when the test says so, in an
/// order the test chooses.
class _GatedContentStore extends MemoryContentStore {
  final List<Completer<void>> gates = [];
  final List<Map<String, Object?>> written = [];

  @override
  Future<void> save(Map<String, Object?> value) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    written.add(value);
    await super.save(value);
  }
}

LocalizationController _localization([CatalogStore? store]) =>
    LocalizationController(
        store: store, enabledLanguages: {'en'}, activeLanguage: 'en');

Map<String, Object?> _pdfJson({
  String titleKey = 'project.document.StationA.d1.title',
  List<int>? bytes,
}) =>
    {
      'id': 'd1',
      'modulePath': 'StationA',
      'fileName': 'manual.pdf',
      'titleKey': titleKey,
      'titleDefault': 'Manual',
      'bytes': base64Encode(bytes ?? '%PDF-1.7\n%%EOF'.codeUnits),
      'uploadedAt': '2026-12-12T08:00:00.000Z',
      'uploadedBy': 'engineer',
    };

const ModuleTabCapabilities _unit = ModuleTabCapabilities(unit: true);

void main() {
  group('WriteQueue', () {
    test('runs operations one at a time, in the order asked', () async {
      final queue = WriteQueue();
      final order = <String>[];
      final first = Completer<void>();
      final a = queue.run(() async {
        order.add('a start');
        await first.future;
        order.add('a end');
      });
      final b = queue.run(() async => order.add('b'));
      await Future<void>.delayed(Duration.zero);
      expect(order, ['a start'], reason: 'b waits for a');
      first.complete();
      await Future.wait([a, b]);
      expect(order, ['a start', 'a end', 'b']);
      expect(queue.busy, isFalse);
    });

    test('a failure reaches its caller and does not stop the queue', () async {
      final queue = WriteQueue();
      final failed = queue.run<void>(() => throw StateError('x'));
      final next = queue.run(() async => 42);
      await expectLater(failed, throwsStateError);
      expect(await next, 42);
    });

    test('an idle queue starts the operation in the caller zone', () async {
      final queue = WriteQueue();
      await queue.run(() async {});
      Zone? seen;
      final marker = Zone.current.fork();
      await marker.run(() => queue.run(() => seen = Zone.current));
      expect(identical(seen, marker), isTrue);
    });
  });

  group('atomic file replacement', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('atomic'));
    tearDown(() async => dir.delete(recursive: true));

    test('keeps the previous generation and leaves no scratch file', () async {
      final file = File('${dir.path}/state.json');
      await writeFileAtomically(file, 'one');
      await writeFileAtomically(file, 'two');
      expect(await file.readAsString(), 'two');
      expect(await atomicBackupFile(file).readAsString(), 'one');
      writeFileAtomicallySync(file, 'three');
      expect(file.readAsStringSync(), 'three');
      expect(atomicBackupFile(file).readAsStringSync(), 'two');
      expect(
          dir.listSync().whereType<File>().where((f) => f.path.endsWith('.tmp')),
          isEmpty);
    });

    test('a failed write keeps the old generation in place', () async {
      final file = File('${dir.path}/state.json');
      await writeFileAtomically(file, 'good');
      // A directory squatting on the backup path makes the replacement of
      // THIS file fail part-way: the new text is written to scratch, but the
      // current generation cannot be moved aside.
      await Directory(atomicBackupFile(file).path).create();
      await expectLater(writeFileAtomically(file, 'new'), throwsA(anything));
      expect(() => writeFileAtomicallySync(file, 'newer'), throwsA(anything));
      expect(await file.readAsString(), 'good');
      expect(
          dir.listSync().whereType<File>().where((f) => f.path.endsWith('.tmp')),
          isEmpty);
    });
  });

  group('hmiDataFile', () {
    test('takes one plain file name', () {
      expect(hmiDataFile('connection.json').path, endsWith('connection.json'));
      for (final bad in [
        '',
        '.',
        '..',
        '../escape.json',
        'a/b.json',
        r'a\b.json',
        'C:evil.json',
        'nul\u0000.json',
      ]) {
        expect(() => hmiDataFile(bad), throwsArgumentError, reason: bad);
      }
    });
  });

  group('ModuleDocument', () {
    test('refuses a non-project title, a non-PDF or an oversized payload', () {
      expect(ModuleDocument.fromJson(_pdfJson()), isNotNull);
      expect(ModuleDocument.fromJson(_pdfJson(titleKey: 'std.module.title')),
          isNull);
      expect(
          ModuleDocument.fromJson(_pdfJson(bytes: 'hello world'.codeUnits)),
          isNull);
      final huge = _pdfJson()
        ..['bytes'] = 'A' * (ModuleContentController.maxPdfBytes * 2);
      expect(ModuleDocument.fromJson(huge), isNull);
    });

    test('one bad stored document does not stop the rest loading', () async {
      final store = MemoryContentStore();
      final first =
          ModuleContentController(store: store, localization: _localization());
      await first.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.engineer);
      final stored = await store.load();
      await store.save({
        ...stored,
        'documents': [_pdfJson(titleKey: 'not.a.project.key'), _pdfJson()],
      });
      final restored =
          ModuleContentController(store: store, localization: _localization());
      await restored.load();
      expect(restored.documentsFor('StationA'), hasLength(1));
      expect(restored.requiredLevel('StationA', ModuleSection.documentation),
          AccessLevel.engineer);
    });
  });

  group('ModuleContentController rollback', () {
    test('a refused write leaves the panel showing what it stored', () async {
      final store = _FailingContentStore();
      final content =
          ModuleContentController(store: store, localization: _localization());
      await content.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.technician);
      store.failing = true;
      await expectLater(
          content.setRequiredLevel(
              'StationA', ModuleSection.documentation, AccessLevel.admin),
          throwsStateError);
      expect(content.requiredLevel('StationA', ModuleSection.documentation),
          AccessLevel.technician);
      await expectLater(
          content.setTabs('StationA', const [
            ModuleTabDefinition(
                id: 'notes', title: 'project.t', kind: ModuleTabKind.guidance),
          ]),
          throwsStateError);
      expect(content.hasLayout('StationA'), isFalse);
    });

    test('a corrupt document in a bundle changes nothing', () async {
      final catalog = MemoryCatalogStore();
      final localization = _localization(catalog);
      final content = ModuleContentController(
          store: MemoryContentStore(), localization: localization);
      await content.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.technician);
      final bundle = jsonDecode(content.exportBundle()) as Map<String, dynamic>;
      bundle['documents'] = [_pdfJson(bytes: 'not a pdf'.codeUnits)];
      bundle['policies'] = {
        'StationA': {'documentation': 'admin'},
      };
      await expectLater(
          content.importBundle(jsonEncode(bundle)), throwsFormatException);
      expect(content.requiredLevel('StationA', ModuleSection.documentation),
          AccessLevel.technician);
      expect(content.documentsFor('StationA'), isEmpty);
    });

    test('a bundle the store refuses is undone, catalogue included', () async {
      final sourceLocalization = _localization(MemoryCatalogStore());
      await sourceLocalization.importCsv(
        CatalogScope.project,
        'en',
        CatalogCsv.encode(
          scope: CatalogScope.project,
          locale: 'en',
          values: const {'project.custom.title': 'Imported'},
        ),
      );
      final source = ModuleContentController(
          store: MemoryContentStore(), localization: sourceLocalization);
      await source.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.admin);
      final bundle = source.exportBundle();

      final store = _FailingContentStore()..failing = true;
      final catalog = _FailingCatalogStore();
      final localization = _localization(catalog);
      final target =
          ModuleContentController(store: store, localization: localization);
      await expectLater(target.importBundle(bundle), throwsStateError);
      expect(target.requiredLevel('StationA', ModuleSection.documentation),
          isNot(AccessLevel.admin));
      expect(localization.exportPortableOverrides()['project'],
          isNot(contains('en')));
    });

    test('an import that would leave two default tabs keeps one', () async {
      final content = ModuleContentController(
          store: MemoryContentStore(), localization: _localization());
      await content.setTabs('StationA', const [
        ModuleTabDefinition(
            id: 'mine',
            title: 'project.mine',
            kind: ModuleTabKind.guidance,
            isDefault: true),
      ]);
      final source = ModuleContentController(
          store: MemoryContentStore(), localization: _localization());
      await source.setTabs('StationA', const [
        ModuleTabDefinition(
            id: 'theirs',
            title: 'project.theirs',
            kind: ModuleTabKind.guidance,
            isDefault: true),
      ]);
      await content.importBundle(source.exportBundle());
      final tabs = content
          .tabsFor('StationA', _unit)
          .where((tab) => tab.isDefault)
          .map((tab) => tab.id)
          .toList();
      expect(tabs, ['theirs']);
    });

    test('an import that would exceed the tab limit is refused whole',
        () async {
      ModuleTabDefinition tab(String id) => ModuleTabDefinition(
          id: id, title: 'project.$id', kind: ModuleTabKind.guidance);
      final content = ModuleContentController(
          store: MemoryContentStore(), localization: _localization());
      await content
          .setTabs('StationA', [for (var i = 0; i < 20; i++) tab('mine$i')]);
      final source = ModuleContentController(
          store: MemoryContentStore(), localization: _localization());
      await source
          .setTabs('StationA', [for (var i = 0; i < 20; i++) tab('theirs$i')]);
      await source.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.admin);
      await expectLater(content.importBundle(source.exportBundle()),
          throwsFormatException);
      expect(content.requiredLevel('StationA', ModuleSection.documentation),
          isNot(AccessLevel.admin));
    });

    test('writes land in the order the edits were made', () async {
      final store = _GatedContentStore();
      final content =
          ModuleContentController(store: store, localization: _localization());
      final first = content.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.technician);
      final second = content.setRequiredLevel(
          'StationA', ModuleSection.documentation, AccessLevel.admin);
      await Future<void>.delayed(Duration.zero);
      expect(store.gates, hasLength(1), reason: 'the second write waits');
      store.gates.first.complete();
      await first;
      await Future<void>.delayed(Duration.zero);
      store.gates.last.complete();
      await second;
      final restored =
          ModuleContentController(store: store, localization: _localization());
      await restored.load();
      expect(restored.requiredLevel('StationA', ModuleSection.documentation),
          AccessLevel.admin);
    });
  });

  group('LocalizationController rollback', () {
    test('a refused CSV import leaves the catalogue as it was', () async {
      final catalog = _FailingCatalogStore()..failing = true;
      final localization = _localization(catalog);
      await expectLater(
        localization.importCsv(
          CatalogScope.project,
          'en',
          CatalogCsv.encode(
            scope: CatalogScope.project,
            locale: 'en',
            values: const {'project.custom.title': 'Lost'},
          ),
        ),
        throwsStateError,
      );
      expect(localization.exportPortableOverrides()['project'],
          isNot(contains('en')));
    });
  });

  group('FieldNotesController rollback', () {
    const author = NoteAuthor('tech1', AccessLevel.technician);
    const subject = FieldNoteSubject(sourcePath: 'Press.Clamp');

    test('a note the store refuses is not shown', () async {
      final store = _FailingContentStore();
      final notes = FieldNotesController(store: store);
      final scope = FieldNoteScope.faultInstance('Press.Clamp', 10101);
      final kept = await notes.addText(
          scope: scope, subject: subject, author: author, text: 'kept');
      store.failing = true;
      await expectLater(
          notes.addText(
              scope: scope, subject: subject, author: author, text: 'lost'),
          throwsStateError);
      expect(notes.book.entries.map((e) => e.id), [kept.id]);
      await expectLater(
          notes.editText(kept.id, 'changed', author), throwsStateError);
      expect(notes.book[kept.id]!.current.text, 'kept');
    });

    test('an unsigned 32-bit reason code is a valid scope', () {
      final scope = FieldNoteScope.faultInstance('Press.Clamp', 0xfffffff0);
      expect(FieldNoteScope.fromJson(scope.toJson())?.key, scope.key);
      expect(() => FieldNoteScope.faultInstance('Press.Clamp', 0x100000000),
          throwsArgumentError);
      expect(() => FieldNoteScope.faultInstance('Press\n.Clamp', 1),
          throwsArgumentError);
    });

    test('an oversized video thumbnail is refused before the video is stored',
        () async {
      final notes = FieldNotesController();
      await expectLater(
        notes.addVideo(
          scope: FieldNoteScope.faultInstance('Press.Clamp', 1),
          subject: subject,
          author: author,
          mp4: Uint8List.fromList([0, 0, 0, 8]),
          durationMs: 1000,
          thumbnail: Uint8List(1024 * 1024 * 8),
        ),
        throwsArgumentError,
      );
      expect(await notes.media.usedBytes(), 0);
    });
  });

  testWidgets('a section access level that cannot be stored is reported (CHK-20)',
      (tester) async {
    final store = _FailingContentStore();
    final app = AppState(SimRepository(),
        content: ModuleContentController(
            store: store,
            localization: LocalizationController(
                enabledLanguages: {'en'}, activeLanguage: 'en')));
    late ModuleNode node;
    await tester.runAsync(
        () async => node = (await app.repo.forest().first).first);
    late BuildContext page;
    await tester.pumpWidget(MaterialApp(
        builder: (context, child) => LocalizationScope(
            controller: app.localization, child: child!),
        home: Scaffold(body: Builder(builder: (context) {
      page = context;
      return const SizedBox();
    }))));
    unawaited(showSectionAccessDialog(page, app, node));
    await tester.pumpAndSettle();
    store.failing = true;
    tester
        .widgetList<DropdownButton<AccessLevel>>(
            find.byType(DropdownButton<AccessLevel>))
        .first
        .onChanged!(AccessLevel.admin);
    await tester.pump();
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });

  group('Web stores', () {
    // dart.library.html is absent under dart2wasm, so whatever is selected on
    // it silently becomes its stub in a --wasm build: a store that forgets, or
    // a gateway client that cannot connect.
    test('nothing in lib uses dart:html', () {
      final uses = [
        for (final file in Directory('lib').listSync(recursive: true))
          if (file is File &&
              file.path.endsWith('.dart') &&
              RegExp(r"""dart\.library\.html|['"]dart:html['"]""")
                  .hasMatch(file.readAsStringSync()))
            file.path,
      ];
      expect(uses, isEmpty);
    });

    test('every persistent store is selected on js_interop', () {
      for (final path in [
        'lib/content/content_store.dart',
        'lib/content/media_store.dart',
        'lib/localization/catalog_store.dart',
        'lib/data/connection_settings_store.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, contains('dart.library.js_interop'), reason: path);
        expect(source, isNot(contains('dart.library.html')), reason: path);
      }
      for (final path in [
        'lib/content/content_store_web.dart',
        'lib/content/media_store_web.dart',
        'lib/localization/catalog_store_web.dart',
        'lib/data/connection_settings_store_web.dart',
      ]) {
        expect(File(path).readAsStringSync(), isNot(contains("'dart:html'")),
            reason: path);
      }
    });
  });
}
