import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/ids.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/domain/types.dart';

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
    expect(FieldNoteScope.typeScopeAvailable('project.moduleType.x', 0),
        isFalse);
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
    final video = MediaRef(
        sha256: 'a' * 64, kind: MediaKind.video, byteSize: 1000);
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
    final photo = MediaRef(
        sha256: 'b' * 64, kind: MediaKind.photo, byteSize: 2000);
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
    await store.save(
        jsonDecode(book.encode()) as Map<String, Object?>);

    final raw = Map<String, Object?>.of(await store.load());
    raw['entries'] = [...raw['entries'] as List, {'id': 'broken'}];
    final restored = FieldNotesBook.fromJson(raw);
    expect(restored.entries.map((e) => e.current.text).toSet(), {'one', 'two'});
    expect(FieldNotesBook.fromJson({'schemaVersion': 99, 'entries': []}).entries,
        isEmpty);
  });
}
