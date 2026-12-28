import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/ids.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:image/image.dart' as img;

final DateTime t0 = DateTime.utc(2026, 12, 6, 8);
final FieldNoteScope clampFault =
    FieldNoteScope.faultInstance('Press.Clamp', 10101);
const FieldNoteSubject clamp = FieldNoteSubject(
    sourcePath: 'Press.Clamp', typeKey: 'project.moduleType.cylinder');

FieldNoteEntry addText(FieldNotesBook book, String text,
        {String panel = 'panel-a', DateTime? at}) =>
    book.add(
        scope: clampFault,
        subject: clamp,
        kind: FieldNoteEntryKind.text,
        panelId: panel,
        author: 'op1',
        level: AccessLevel.operator,
        nowUtc: at ?? t0,
        text: text);

void main() {
  test('scope rules of §6.1 and §7', () {
    expect(FieldNoteScope.faultInstance('Press.Clamp', 10101).key,
        'fault:10101@Press.Clamp');
    expect(FieldNoteScope.faultType('project.moduleType.cylinder', 10101).kind,
        FieldNoteScopeKind.faultType);
    expect(FieldNoteScope.typeScopeAvailable('', 10101), isFalse);
    expect(
        FieldNoteScope.typeScopeAvailable('project.moduleType.x', 0), isFalse);
    expect(() => FieldNoteScope.faultType('', 10101), throwsArgumentError);
    expect(
        FieldNoteScope.guidanceStep(
                'Press', 'tab-1', FieldNoteScope.stepNoKey(120))
            .key,
        'guidance:Press|tab-1|no:120');
    expect(() => FieldNoteScope.guidanceStep('Press', 'tab-1', 'name:*'),
        throwsArgumentError,
        reason: 'a note is about the step that was active, never a wildcard');
    expect(() => FieldNoteScope.guidanceStep('Press', 'tab-1', '*'),
        throwsArgumentError);
  });

  test('add, edit and delete keep history and tombstones', () {
    final book = FieldNotesBook();
    final entry = addText(book, 'Check the reed switch first');
    expect(isUuidV4(entry.id), isTrue);
    book.edit(entry.id,
        panelId: 'panel-a',
        author: 'tech1',
        level: AccessLevel.technician,
        nowUtc: t0.add(const Duration(minutes: 5)),
        text: 'Check the reed switch, then the air');
    final edited = book[entry.id]!;
    expect(edited.revisions, hasLength(2));
    expect(edited.current.text, 'Check the reed switch, then the air');
    expect(edited.createdBy, 'op1');
    expect(book.entriesFor(clampFault), hasLength(1));

    book.delete(entry.id, by: 'eng1', nowUtc: t0.add(const Duration(days: 1)));
    expect(book.entriesFor(clampFault), isEmpty);
    expect(book[entry.id]!.deleted, isTrue,
        reason: 'a deletion is a tombstone, so it propagates');
    expect(
        () => book.edit(entry.id,
            panelId: 'panel-a',
            author: 'x',
            level: AccessLevel.operator,
            nowUtc: t0,
            text: 'late'),
        throwsStateError);
  });

  test('content is checked against the entry kind and the size bound', () {
    final book = FieldNotesBook();
    expect(() => addText(book, '   '), throwsArgumentError);
    expect(() => addText(book, 'x' * (FieldNotesBook.maxTextLength + 1)),
        throwsArgumentError);
    final video =
        MediaRef(sha256: 'a' * 64, kind: MediaKind.video, byteSize: 1000);
    expect(
        () => book.add(
            scope: clampFault,
            subject: clamp,
            kind: FieldNoteEntryKind.photo,
            panelId: 'p',
            author: 'a',
            level: AccessLevel.operator,
            nowUtc: t0,
            media: video),
        throwsArgumentError);
  });

  test('merge is a union, the same in either direction', () {
    final a = FieldNotesBook();
    final shared = addText(a, 'original');
    final b = FieldNotesBook.fromJson(jsonDecode(a.encode()));

    a.edit(shared.id,
        panelId: 'panel-a',
        author: 'op1',
        level: AccessLevel.operator,
        nowUtc: t0.add(const Duration(minutes: 1)),
        text: 'from A');
    b.edit(shared.id,
        panelId: 'panel-b',
        author: 'op2',
        level: AccessLevel.operator,
        nowUtc: t0.add(const Duration(minutes: 2)),
        text: 'from B');
    addText(b, 'only on B', panel: 'panel-b');
    b.delete(shared.id, by: 'eng', nowUtc: t0.add(const Duration(hours: 2)));
    a.delete(shared.id, by: 'eng2', nowUtc: t0.add(const Duration(hours: 1)));

    final ab = FieldNotesBook.fromJson(jsonDecode(a.encode()))..merge(b);
    final ba = FieldNotesBook.fromJson(jsonDecode(b.encode()))..merge(a);
    expect(ab.encode(), ba.encode());
    for (final book in [ab, ba]) {
      final merged = book[shared.id]!;
      expect(merged.revisions.map((r) => r.identity).toSet(),
          {'1@panel-a', '2@panel-a', '2@panel-b'},
          reason: 'concurrent revision 2 from two panels both survive');
      expect(merged.current.text, 'from B');
      expect(merged.deletedAtUtc, t0.add(const Duration(hours: 1)),
          reason: 'earliest deletion wins, so retention agrees everywhere');
      expect(book.entries, hasLength(2));
    }
  });

  test('purge honours retention and media stays referenced until then', () {
    final book = FieldNotesBook();
    final photo =
        MediaRef(sha256: 'b' * 64, kind: MediaKind.photo, byteSize: 2000);
    final entry = book.add(
        scope: clampFault,
        subject: clamp,
        kind: FieldNoteEntryKind.photo,
        panelId: 'p',
        author: 'a',
        level: AccessLevel.operator,
        nowUtc: t0,
        media: photo);
    book.delete(entry.id, by: 'eng', nowUtc: t0);
    expect(book.referencedMedia(), {'b' * 64});
    expect(book.purge(nowUtc: t0.add(const Duration(days: 179))), 0);
    expect(book.referencedMedia(), {'b' * 64});
    expect(book.purge(nowUtc: t0.add(FieldNotesBook.defaultRetention)), 1);
    expect(book.referencedMedia(), isEmpty);
  });

  test('a stored book survives a round trip; bad entries are skipped alone',
      () async {
    final store = MemoryContentStore();
    final book = FieldNotesBook();
    addText(book, 'one');
    addText(book, 'two');
    await store.save(jsonDecode(book.encode()) as Map<String, Object?>);

    final raw = Map<String, Object?>.of(await store.load());
    raw['entries'] = [
      ...raw['entries'] as List,
      {'id': 'broken'}
    ];
    final restored = FieldNotesBook.fromJson(raw);
    expect(restored.entries.map((e) => e.current.text).toSet(), {'one', 'two'});
    expect(
        FieldNotesBook.fromJson({'schemaVersion': 99, 'entries': []}).entries,
        isEmpty);
  });

  // Regression tests for the High findings of the PR #30 review
  // (planning/2026-12-07-hmi-cluster/REVIEW2_CLOSURE.md). Written against the
  // API as it was before the fixes, so each one is shown to fail without its
  // fix.
  group('Decoder, merge and reader rules', () {
    group('P1-H1 decoder exceptions surface as PhotoEncodeError', () {
      final valid =
          img.encodeJpg(img.Image(width: 64, height: 48), quality: 90);
      for (final (name, bytes) in [
        ('empty input', Uint8List(0)),
        ('short PNG signature', Uint8List.fromList([0x89, 0x50, 0x4e])),
        ('truncated JPEG', Uint8List.sublistView(valid, 0, valid.length ~/ 3)),
        ('JPEG marker only', Uint8List.fromList([0xff, 0xd8, 0xff])),
      ]) {
        test(name, () {
          expect(
              () => encodePhotoSync(bytes), throwsA(isA<PhotoEncodeError>()));
        });
      }
    });

    test('P1-H2 a header whose area wraps negative is refused before decoding',
        () {
      expect(
          () => encodePhotoSync(hugeTiff()), throwsA(isA<PhotoEncodeError>()));
    });

    test('P1-H3 extreme aspect ratios keep at least one pixel per side', () {
      for (final (w, h) in [(1920, 1), (5000, 1), (1, 5000)]) {
        final source = img.encodePng(img.Image(width: w, height: h));
        final photo = encodePhotoSync(source);
        expect(photo.width, greaterThanOrEqualTo(1));
        expect(photo.height, greaterThanOrEqualTo(1));
        final thumb = img.decodeJpg(photo.thumbnail)!;
        expect(thumb.width, greaterThanOrEqualTo(1), reason: '$w x $h');
        expect(thumb.height, greaterThanOrEqualTo(1), reason: '$w x $h');
        expect(img.decodeJpg(photo.jpeg), isNotNull, reason: '$w x $h');
      }
    });

    group('P1-H4 merge stays within what a reload accepts and is symmetric',
        () {
      test('a union over the revision cap survives a reload', () {
        final a = FieldNotesBook();
        final id = a
            .add(
                scope: scope,
                subject: subject,
                kind: FieldNoteEntryKind.text,
                panelId: 'A',
                author: 'op',
                level: AccessLevel.operator,
                nowUtc: t0DecoderMerge,
                text: 'first')
            .id;
        final b = reload(a);
        for (var i = 0; i < 40; i++) {
          a.edit(id,
              panelId: 'A',
              author: 'op',
              level: AccessLevel.operator,
              nowUtc: t0DecoderMerge.add(Duration(minutes: i + 1)),
              text: 'A$i');
          b.edit(id,
              panelId: 'B',
              author: 'op',
              level: AccessLevel.operator,
              nowUtc: t0DecoderMerge.add(Duration(minutes: i + 1, seconds: 30)),
              text: 'B$i');
        }
        a.merge(b);
        final again = reload(a);
        expect(again[id], isNotNull, reason: 'the merged note must not vanish');
        expect(again[id]!.revisions.length,
            lessThanOrEqualTo(FieldNotesBook.maxRevisionsPerEntry));
        expect(again[id]!.first.text, 'first');
      });

      test('equal deletion times merge the same way in both directions', () {
        final a = FieldNotesBook();
        final id = a
            .add(
                scope: scope,
                subject: subject,
                kind: FieldNoteEntryKind.text,
                panelId: 'A',
                author: 'op',
                level: AccessLevel.operator,
                nowUtc: t0DecoderMerge,
                text: 'x')
            .id;
        final b = reload(a);
        a.delete(id,
            by: 'zeta', nowUtc: t0DecoderMerge.add(const Duration(hours: 1)));
        b.delete(id,
            by: 'alpha', nowUtc: t0DecoderMerge.add(const Duration(hours: 1)));
        final ab = reload(a)..merge(b);
        final ba = reload(b)..merge(a);
        expect(ab.encode(), ba.encode());
      });

      test('copies that disagree on the kind are never mixed', () {
        final text = FieldNoteEntry(
            id: 'n1',
            scope: scope,
            subject: subject,
            kind: FieldNoteEntryKind.text,
            revisions: [rev(1, 'A', t0DecoderMerge, 'words')]);
        final photo = FieldNoteEntry(
            id: 'n1',
            scope: scope,
            subject: subject,
            kind: FieldNoteEntryKind.photo,
            revisions: [
              FieldNoteRevision(
                  revision: 2,
                  editedAtUtc: t0DecoderMerge,
                  panelId: 'B',
                  author: 'op',
                  level: AccessLevel.operator,
                  media: MediaRef(
                      sha256: 'c' * 64, kind: MediaKind.photo, byteSize: 10)),
            ]);
        final ab = FieldNotesBook([text])..merge(FieldNotesBook([photo]));
        final ba = FieldNotesBook([photo])..merge(FieldNotesBook([text]));
        expect(ab.encode(), ba.encode());
        expect(reload(ab)['n1'], isNotNull,
            reason: 'the kept copy is consistent, so a reload keeps it');
      });
    });

    test('P1-H5 a later revision from a panel whose clock is behind is current',
        () {
      final entry = FieldNoteEntry(
          id: 'n1',
          scope: scope,
          subject: subject,
          kind: FieldNoteEntryKind.text,
          revisions: [
            rev(1, 'A', t0DecoderMerge, 'original'),
            rev(2, 'B', t0DecoderMerge.subtract(const Duration(minutes: 5)),
                'corrected'),
          ]);
      expect(entry.current.text, 'corrected');
      expect(entry.first.panelId, 'A');
    });

    group('P1-H6 the reader and the writer apply the same rules', () {
      test('scopes the factories refuse are refused on read', () {
        for (final json in [
          {'kind': 'faultType', 'key': 'faultType:0@'},
          {'kind': 'faultType', 'key': 'faultType:0@project.moduleType.x'},
          {'kind': 'guidanceStep', 'key': 'guidance:Press|tab-1|name:*'},
          {'kind': 'guidanceStep', 'key': 'guidance:Press|tab-1|*'},
          {'kind': 'faultInstance', 'key': 'nonsense'},
        ]) {
          expect(FieldNoteScope.fromJson(json), isNull, reason: '$json');
        }
      });

      test('an entry whose content contradicts its kind is refused on read',
          () {
        final json = FieldNoteEntry(
            id: 'n1',
            scope: scope,
            subject: subject,
            kind: FieldNoteEntryKind.photo,
            revisions: [rev(1, 'A', t0DecoderMerge, 'no photo here')]).toJson();
        expect(FieldNoteEntry.fromJson(json), isNull);
      });

      test('fields the reader would refuse are refused on write', () {
        final book = FieldNotesBook();
        Object? attempt(String panel, String author) {
          try {
            book.add(
                scope: scope,
                subject: subject,
                kind: FieldNoteEntryKind.text,
                panelId: panel,
                author: author,
                level: AccessLevel.operator,
                nowUtc: t0DecoderMerge,
                text: 'x');
            return null;
          } on Object catch (e) {
            return e;
          }
        }

        expect(attempt('', 'op'), isA<ArgumentError>());
        expect(attempt('A', 'x' * 65), isA<ArgumentError>());
        expect(attempt('p' * 65, 'op'), isA<ArgumentError>());
        expect(book.entries, isEmpty,
            reason: 'nothing that would vanish on reload is kept');
      });
    });
  });

  // Follow-up to the Release 1 review of the field notes (HMI cluster):
  // media collection on load, the quota kept on the same store, note levels
  // that need a logged-in user, and a schema 6 bundle's omitted default policy.
  group('Store and level settings', () {
    group('field notes media', () {
      test('load collects media no note references', () async {
        var now = DateTime.utc(2026, 12, 8, 9);
        final store = MemoryMediaStore(clock: () => now);
        final notes =
            FieldNotesController(mediaFactory: (_) => store, clock: () => now);
        final orphan = await notes.media
            .put(Uint8List.fromList([1, 2, 3]), MediaKind.photo);
        now = now.add(MediaLimits.collectGrace + const Duration(minutes: 1));
        await notes.load();
        await pumpEventQueue();
        expect(await store.contains(orphan), isFalse);
      });

      test('a quota change keeps the store and its objects', () async {
        final notes = FieldNotesController();
        final store = notes.media;
        final sha =
            await store.put(Uint8List.fromList([4, 5, 6]), MediaKind.photo);
        notes.configure(
            panelId: '', quotaBytes: 4 * 1024 * 1024, captureEnabled: false);
        expect(identical(notes.media, store), isTrue);
        expect(notes.media.quotaBytes, 4 * 1024 * 1024);
        expect(await notes.media.contains(sha), isTrue);
        await expectLater(
            notes.media.put(Uint8List(5 * 1024 * 1024), MediaKind.video),
            throwsA(isA<MediaQuotaExceeded>()));
      });
    });

    group('note levels', () {
      ModuleContentController content() => ModuleContentController(
          localization: LocalizationController(
              enabledLanguages: {'en'}, activeLanguage: 'en'));

      test('none is refused when set', () async {
        final c = content();
        await expectLater(
            c.setNoteLevels(faultNotes: AccessLevel.none), throwsArgumentError);
        await expectLater(c.setNoteLevels(guidanceNotes: AccessLevel.none),
            throwsArgumentError);
        expect(c.faultNotesLevel, AccessLevel.technician);
      });

      test('none is refused in an imported bundle', () async {
        final source = content();
        await source.setNoteLevels(faultNotes: AccessLevel.operator);
        final bundle = jsonDecode(source.exportBundle()) as Map;
        (bundle['notePolicy'] as Map)['guidanceNotes'] = 'none';
        final target = content();
        await expectLater(target.importBundle(jsonEncode(bundle)),
            throwsA(isA<FormatException>()));
        expect(target.guidanceNotesLevel, AccessLevel.technician);
      });

      test('a schema 6 bundle without a policy restores the default levels',
          () async {
        final source = content();
        await source.setNoteLevels(faultNotes: AccessLevel.operator);
        final bundle = jsonDecode(source.exportBundle()) as Map
          ..remove('notePolicy');
        final target = content();
        await target.setNoteLevels(
            faultNotes: AccessLevel.admin, guidanceNotes: AccessLevel.engineer);
        await target.importBundle(jsonEncode(bundle));
        expect(target.faultNotesLevel, AccessLevel.technician);
        expect(target.guidanceNotesLevel, AccessLevel.technician);
      });
    });
  });

  // A note on one commissioning gate stays on that gate: every gate is its own
  // event under reason 2030 on the same module (Core §7.5).
  group('Gate scope', () {
    test('two gates on one module get two note keys; other faults keep theirs',
        () {
      final sim = event('std.engineering.gate.useSimulation', 2030);
      final force = event('std.engineering.gate.outputForcing', 2030);
      String key(AlarmEvent e) => FieldNoteScope.faultInstance(
              e.sourcePath, e.reasonCode, faultNoteDetail(e))
          .key;
      expect(key(sim), isNot(key(force)));
      expect(
          key(sim), 'fault:2030@ConveyorB#std.engineering.gate.useSimulation');
      // An ordinary fault is one event per reason and module: unchanged key,
      // so notes written by earlier builds are still found.
      final jam = event('project.reason.cartonJam', 10101);
      expect(faultNoteDetail(jam), isEmpty);
      expect(key(jam), 'fault:10101@ConveyorB');
    });

    test('a key with a detail reads back; a stray # is refused', () {
      final scope = FieldNoteScope.faultInstance('ConveyorB', 2030, 'gate.a');
      final back =
          FieldNoteScope.fromJson({'kind': scope.kind.name, 'key': scope.key});
      expect(back?.key, scope.key);
      final type = FieldNoteScope.faultType('project.moduleType.x', 2030, 'g');
      expect(
          FieldNoteScope.fromJson({'kind': type.kind.name, 'key': type.key})
              ?.key,
          type.key);
      expect(
          () => FieldNoteScope.faultInstance('A#B', 2030), throwsArgumentError);
      expect(() => FieldNoteScope.faultInstance('A', 2030, 'x#y'),
          throwsArgumentError);
      expect(
          FieldNoteScope.fromJson(
              {'kind': 'faultInstance', 'key': 'fault:1@A#'}),
          isNull);
    });
  });
}

final DateTime t0DecoderMerge = DateTime.utc(2026, 12, 7, 8);
final FieldNoteScope scope = FieldNoteScope.faultInstance('Press.Clamp', 10101);
const FieldNoteSubject subject = FieldNoteSubject(sourcePath: 'Press.Clamp');

FieldNotesBook reload(FieldNotesBook book) =>
    FieldNotesBook.fromJson(jsonDecode(book.encode()));

FieldNoteRevision rev(int no, String panel, DateTime at, String text) =>
    FieldNoteRevision(
        revision: no,
        editedAtUtc: at,
        panelId: panel,
        author: 'op',
        level: AccessLevel.operator,
        text: text);

/// A little-endian TIFF header declaring a 0xC0000000 × 0xC0000000 image:
/// the product of the two sides wraps negative in 64-bit arithmetic.
Uint8List hugeTiff() {
  final b = BytesBuilder();
  void u16(int v) => b.add([v & 0xff, v >> 8]);
  void u32(int v) =>
      b.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, v >> 24]);
  b.add([0x49, 0x49]);
  u16(42);
  u32(8);
  u16(4);
  for (final (tag, type, value) in [
    (256, 4, 0xC0000000),
    (257, 4, 0xC0000000),
    (258, 3, 8),
    (259, 3, 1),
  ]) {
    u16(tag);
    u16(type);
    u32(1);
    u32(value);
  }
  u32(0);
  return b.toBytes();
}

AlarmEvent event(String description, int reason) => AlarmEvent(
      severity: Severity.low,
      description: description,
      sourcePath: 'ConveyorB',
      resetClass: ResetClass.autoReset,
      state: AlarmState.active,
      comeAt: DateTime.utc(2026, 12, 9),
      reasonCode: reason,
    );
