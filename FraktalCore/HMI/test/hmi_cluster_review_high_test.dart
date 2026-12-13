// Regression tests for the High findings of the PR #30 review
// (planning/2026-12-07-hmi-cluster/REVIEW2_CLOSURE.md). Written against the
// API as it was before the fixes, so each one is shown to fail without its
// fix.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:image/image.dart' as img;

final DateTime t0 = DateTime.utc(2026, 12, 7, 8);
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
  void u32(int v) => b.add([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, v >> 24]);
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

void main() {
  group('P1-H1 decoder exceptions surface as PhotoEncodeError', () {
    final valid = img.encodeJpg(img.Image(width: 64, height: 48), quality: 90);
    for (final (name, bytes) in [
      ('empty input', Uint8List(0)),
      ('short PNG signature', Uint8List.fromList([0x89, 0x50, 0x4e])),
      ('truncated JPEG', Uint8List.sublistView(valid, 0, valid.length ~/ 3)),
      ('JPEG marker only', Uint8List.fromList([0xff, 0xd8, 0xff])),
    ]) {
      test(name, () {
        expect(() => encodePhotoSync(bytes), throwsA(isA<PhotoEncodeError>()));
      });
    }
  });

  test('P1-H2 a header whose area wraps negative is refused before decoding',
      () {
    expect(() => encodePhotoSync(hugeTiff()), throwsA(isA<PhotoEncodeError>()));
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

  group('P1-H4 merge stays within what a reload accepts and is symmetric', () {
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
              nowUtc: t0,
              text: 'first')
          .id;
      final b = reload(a);
      for (var i = 0; i < 40; i++) {
        a.edit(id,
            panelId: 'A',
            author: 'op',
            level: AccessLevel.operator,
            nowUtc: t0.add(Duration(minutes: i + 1)),
            text: 'A$i');
        b.edit(id,
            panelId: 'B',
            author: 'op',
            level: AccessLevel.operator,
            nowUtc: t0.add(Duration(minutes: i + 1, seconds: 30)),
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
              nowUtc: t0,
              text: 'x')
          .id;
      final b = reload(a);
      a.delete(id, by: 'zeta', nowUtc: t0.add(const Duration(hours: 1)));
      b.delete(id, by: 'alpha', nowUtc: t0.add(const Duration(hours: 1)));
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
          revisions: [rev(1, 'A', t0, 'words')]);
      final photo = FieldNoteEntry(
          id: 'n1',
          scope: scope,
          subject: subject,
          kind: FieldNoteEntryKind.photo,
          revisions: [
            FieldNoteRevision(
                revision: 2,
                editedAtUtc: t0,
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
          rev(1, 'A', t0, 'original'),
          rev(2, 'B', t0.subtract(const Duration(minutes: 5)), 'corrected'),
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

    test('an entry whose content contradicts its kind is refused on read', () {
      final json = FieldNoteEntry(
          id: 'n1',
          scope: scope,
          subject: subject,
          kind: FieldNoteEntryKind.photo,
          revisions: [rev(1, 'A', t0, 'no photo here')]).toJson();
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
              nowUtc: t0,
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
}
