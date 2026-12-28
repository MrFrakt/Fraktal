import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/hmi_data_dir_io.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/media_store_io.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;
import 'package:image/image.dart' as img;

Uint8List bytesOf(int length, [int seed = 1]) => Uint8List.fromList(
    List<int>.generate(length, (i) => (i * 31 + seed) & 0xff));

void main() {
  group('MediaRef', () {
    final sha = sha256Hex(bytesOf(10));

    test('round trips and drops anything out of bounds', () {
      final ref = MediaRef(
          sha256: sha,
          kind: MediaKind.photo,
          byteSize: 1000,
          width: 640,
          height: 480,
          thumbnail: bytesOf(100));
      final back = MediaRef.fromJson(ref.toJson())!;
      expect(back.sha256, sha);
      expect(back.kind, MediaKind.photo);
      expect(back.width, 640);
      expect(back.thumbnail, ref.thumbnail);

      Map<String, Object?> json() => ref.toJson();
      expect(
          MediaRef.fromJson({...json(), 'sha256': sha.toUpperCase()}), isNull);
      expect(MediaRef.fromJson({...json(), 'kind': 'exe'}), isNull);
      expect(
          MediaRef.fromJson(
              {...json(), 'byteSize': MediaLimits.maxPhotoBytes + 1}),
          isNull);
      expect(MediaRef.fromJson({...json(), 'thumbnail': '!!'}), isNull);
      expect(MediaRef.fromJson({...json(), 'durationMs': 61000}), isNull);
    });
  });

  Future<void> contract(MediaStore Function(int quota) create) async {
    final store = create(1000);
    final a = bytesOf(400, 1);
    final sha = await store.put(a, MediaKind.photo);
    expect(sha, sha256Hex(a));
    expect(await store.put(a, MediaKind.photo), sha, reason: 'dedupe');
    expect(await store.usedBytes(), 400);
    expect(await store.contains(sha), isTrue);
    expect(await store.read(sha), a);
    expect(await store.read('0' * 64), isNull);

    final b = bytesOf(500, 2);
    final shaB = await store.put(b, MediaKind.video);
    expect(await store.nearQuota(), isTrue, reason: '900 of 1000');
    await expectLater(store.put(bytesOf(200, 3), MediaKind.photo),
        throwsA(isA<MediaQuotaExceeded>()));
    expect(await store.usedBytes(), 900,
        reason: 'a refused put writes nothing');
    expect(() => store.put(Uint8List(0), MediaKind.photo), throwsArgumentError);

    expect(await store.collect({shaB}, minAge: Duration.zero), 400);
    expect(await store.contains(sha), isFalse);
    expect(await store.read(shaB), b);
  }

  test('memory store keeps the store contract', () async {
    await contract((quota) => MemoryMediaStore(quotaBytes: quota));
  });

  test('memory store fails closed on a corrupted object', () async {
    final store = MemoryMediaStore();
    final sha = await store.put(bytesOf(50), MediaKind.photo);
    store.corrupt(sha);
    await expectLater(store.read(sha), throwsA(isA<MediaIntegrityError>()));
  });

  test('a deduplicated put restarts the collection grace period', () async {
    var now = DateTime.utc(2026, 12, 12, 8);
    final store = MemoryMediaStore(clock: () => now);
    final bytes = bytesOf(64);
    final sha = await store.put(bytes, MediaKind.photo);
    // Long past the grace period, the same picture is captured again for a
    // note that is not saved yet: collection must not take it away.
    now = now.add(MediaLimits.collectGrace * 2);
    expect(await store.put(bytes, MediaKind.photo), sha);
    expect(await store.collect({}), 0);
    expect(await store.contains(sha), isTrue);
    now = now.add(MediaLimits.collectGrace * 2);
    expect(await store.collect({}), 64);
  });

  test('a photo over the per-kind limit is refused', () {
    expect(
        () => MemoryMediaStore()
            .put(Uint8List(MediaLimits.maxPhotoBytes + 1), MediaKind.photo),
        throwsArgumentError);
  });

  group('FileMediaStore', () {
    late Directory dir;
    setUp(() async => dir = await Directory.systemTemp.createTemp('media'));
    tearDown(() async => dir.delete(recursive: true));

    test('keeps the store contract on disk', () async {
      await contract((quota) =>
          FileMediaStore(Directory('${dir.path}/m$quota'), quotaBytes: quota));
    });

    test('names objects by hash and kind, ignores foreign files', () async {
      final store = FileMediaStore(dir);
      final bytes = bytesOf(64);
      final sha = await store.put(bytes, MediaKind.video);
      expect(File('${dir.path}/$sha.mp4').existsSync(), isTrue);
      File('${dir.path}/notes.txt').writeAsStringSync('keep me');
      File('${dir.path}/$sha.mp4.123.tmp').writeAsBytesSync([1, 2]);
      expect(await store.usedBytes(), 64);
      expect(await store.collect({}, minAge: Duration.zero), 64);
      expect(File('${dir.path}/notes.txt').existsSync(), isTrue,
          reason: 'collection deletes only media objects');
    });

    test('fails closed when a stored file no longer matches its hash',
        () async {
      final store = FileMediaStore(dir);
      final sha = await store.put(bytesOf(64), MediaKind.photo);
      File('${dir.path}/$sha.jpg').writeAsBytesSync(bytesOf(64, 9));
      await expectLater(store.read(sha), throwsA(isA<MediaIntegrityError>()));
    });

    test('a deduplicated put refreshes the object on disk', () async {
      final store = FileMediaStore(dir);
      final bytes = bytesOf(64);
      final sha = await store.put(bytes, MediaKind.photo);
      final file = File('${dir.path}/$sha.jpg');
      final old = DateTime.now().subtract(const Duration(days: 2));
      await file.setLastModified(old);
      expect(await store.collect({}, minAge: const Duration(days: 1)), 64,
          reason: 'an old unreferenced object is collected');
      final again = await store.put(bytes, MediaKind.photo);
      await file.setLastModified(old);
      expect(await store.put(bytes, MediaKind.photo), again);
      expect(await store.collect({}, minAge: const Duration(days: 1)), 0,
          reason: 'the second put was a new reference in the making');
      expect(await store.contains(sha), isTrue);
    });

    test('concurrent puts cannot overrun the quota', () async {
      final store = FileMediaStore(dir, quotaBytes: 1000);
      final results = await Future.wait([
        for (var i = 0; i < 4; i++)
          store
              .put(bytesOf(400, i + 10), MediaKind.photo)
              .then<bool>((_) => true, onError: (Object _) => false),
      ]);
      expect(results.where((ok) => ok), hasLength(2));
      expect(await store.usedBytes(), 800);
    });
  });

  // Regression tests for the Medium and Low findings of the PR #30 review
  // (planning/2026-12-07-hmi-cluster/REVIEW2_CLOSURE.md).
  group('Merge, media and photo rules', () {
    group('P1-M1 canonical order', () {
      test('two panels merging each other encode the same bytes', () {
        final a = FieldNotesBook();
        final b = FieldNotesBook();
        for (var i = 0; i < 5; i++) {
          addText(a, 'a$i', 'A', t0.add(Duration(minutes: i)));
          addText(b, 'b$i', 'B', t0.add(Duration(minutes: i)));
        }
        final ab = FieldNotesBook.fromJson(jsonDecode(a.encode()))..merge(b);
        final ba = FieldNotesBook.fromJson(jsonDecode(b.encode()))..merge(a);
        expect(ab.encode(), ba.encode());
      });

      test('notes created in the same instant list by id', () {
        final book = FieldNotesBook();
        final ids = [
          for (var i = 0; i < 6; i++) addText(book, 'n$i', 'A', t0).id
        ];
        expect(
            book.entriesFor(scope).map((e) => e.id).toList(), [...ids]..sort());
      });
    });

    test('P1-M2 step keys are canonical and the separator is refused', () {
      for (final key in [
        'no:0x78',
        'no:+120',
        'no: 120 ',
        'no:0120',
        'no:-1',
        'name: * ',
        'name: x',
        'name:a|b',
        'name:',
      ]) {
        expect(FieldNoteScope.isStepMatchKey(key), isFalse, reason: key);
      }
      expect(FieldNoteScope.isStepMatchKey('no:0'), isTrue);
      expect(FieldNoteScope.isStepMatchKey('name:Clamp closed'), isTrue);
      expect(() => FieldNoteScope.guidanceStep('Press|x', 'tab', 'no:1'),
          throwsArgumentError);
      expect(() => FieldNoteScope.guidanceStep('Press', 'ta|b', 'no:1'),
          throwsArgumentError);
    });

    group('FileMediaStore', () {
      late Directory dir;
      setUp(() async => dir = await Directory.systemTemp.createTemp('media'));
      tearDown(() async => dir.delete(recursive: true));

      test('P1-M3 a read racing a collection never throws', () async {
        final store = FileMediaStore(dir);
        final shas = [
          for (var i = 0; i < 20; i++)
            await store.put(bytesOfMergeMedia(2000, i), MediaKind.photo)
        ];
        final reads = [for (final sha in shas) store.read(sha)];
        final used = store.usedBytes();
        await store.collect({}, minAge: Duration.zero);
        for (final read in reads) {
          await read; // the object or null, never an exception
        }
        await used;
        // On Windows a file a reader still holds open cannot be deleted; the
        // collection skips it and the next one removes it.
        await store.collect({}, minAge: Duration.zero);
        expect(await store.usedBytes(), 0);
      });

      test('P1-M4 crashed writes are cleaned and one object per hash',
          () async {
        final store = FileMediaStore(dir);
        final bytes = bytesOfMergeMedia(300);
        final sha = await store.put(bytes, MediaKind.photo);
        expect(await store.put(bytes, MediaKind.video), sha);
        expect(dir.listSync().whereType<File>(), hasLength(1),
            reason: 'identical bytes stored as photo then video stay one file');

        final stale = File('${dir.path}/${'d' * 64}.jpg.999.tmp')
          ..writeAsBytesSync(bytesOfMergeMedia(100));
        stale.setLastModifiedSync(
            DateTime.now().subtract(const Duration(hours: 2)));
        final fresh = File('${dir.path}/${'e' * 64}.jpg.999.tmp')
          ..writeAsBytesSync(bytesOfMergeMedia(100));
        await store.collect({sha});
        expect(stale.existsSync(), isFalse);
        expect(fresh.existsSync(), isTrue, reason: 'may be another write');
      });

      test('P1-M4 an object younger than the grace age is not collected',
          () async {
        final store = FileMediaStore(dir);
        final sha = await store.put(bytesOfMergeMedia(50), MediaKind.photo);
        expect(await store.collect({}), 0);
        expect(await store.contains(sha), isTrue);
        expect(await store.collect({}, minAge: Duration.zero), 50);
      });

      test('P1-M5 a refused put completes with an error, never throws',
          () async {
        final store = FileMediaStore(dir);
        late Future<String> pending;
        expect(() => pending = store.put(Uint8List(0), MediaKind.photo),
            returnsNormally);
        await expectLater(pending, throwsArgumentError);
      });

      test('dedupe still succeeds when the store is at 99 % of its quota',
          () async {
        final store = FileMediaStore(dir, quotaBytes: 1000);
        final bytes = bytesOfMergeMedia(990);
        final sha = await store.put(bytes, MediaKind.photo);
        expect(await store.put(bytes, MediaKind.photo), sha);
      });

      test('Low: a file over its kind limit is refused without loading it',
          () async {
        final store = FileMediaStore(dir);
        final sha = sha256Hex(bytesOfMergeMedia(10));
        final file = File('${dir.path}/$sha.jpg');
        final raf = file.openSync(mode: FileMode.write)
          ..setPositionSync(MediaLimits.maxPhotoBytes)
          ..writeByteSync(0);
        raf.closeSync();
        await expectLater(store.read(sha), throwsA(isA<MediaIntegrityError>()));
      });

      test(
          'Low: the file store says it persists, the memory one that it does not',
          () {
        expect(FileMediaStore(dir).isPersistent, isTrue);
        expect(MemoryMediaStore().isPersistent, isFalse);
      });
    });

    test('P1-M6 an oversized thumbnail is refused before it is decoded', () {
      final json =
          MediaRef(sha256: 'a' * 64, kind: MediaKind.photo, byteSize: 100)
              .toJson()
            ..['thumbnail'] = 'A' * (MediaLimits.maxThumbnailBytes * 2);
      expect(MediaRef.fromJson(json), isNull);
    });

    test('P1-M7 media goes to the machine-local folder', () {
      final local = hmiLocalDataDirectory().path;
      expect(local, endsWith('Fraktal${Platform.pathSeparator}HMI'));
      if (Platform.isWindows &&
          (Platform.environment['LOCALAPPDATA'] ?? '').isNotEmpty) {
        expect(local, startsWith(Platform.environment['LOCALAPPDATA']!));
      }
    });

    test('Low: 4:2:0 chroma is smaller than 4:4:4 on camera-like content', () {
      final image = img.Image(width: 1280, height: 960);
      var seed = 3;
      for (final p in image) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        final n = (seed >> 16) & 0x0f;
        p
          ..r = (p.x * 255 ~/ 1280 + n) & 0xff
          ..g = (p.y * 255 ~/ 960 + n) & 0xff
          ..b = ((p.x + p.y) * 255 ~/ 2240 + n) & 0xff;
      }
      final s444 =
          img.encodeJpg(image, quality: 85, chroma: img.JpegChroma.yuv444);
      final s420 =
          img.encodeJpg(image, quality: 85, chroma: img.JpegChroma.yuv420);
      // ignore: avoid_print
      print('chroma 4:4:4 ${s444.length} B, 4:2:0 ${s420.length} B '
          '(${(100 * s420.length / s444.length).round()} %)');
      expect(s420.length, lessThan(s444.length));
      expect(PhotoEncoding.chroma, img.JpegChroma.yuv420);
    });

    test('field notes never carry the local panel settings', () {
      final book = FieldNotesBook();
      addText(book, 'x', 'A', t0);
      final encoded = book.encode();
      expect(encoded, isNot(contains('mediaCaptureEnabled')));
      expect(encoded, isNot(contains('clusterUpdateEnabled')));
    });

    test('more entries than the cap merge to the same capped book both ways',
        () {
      final a = FieldNotesBook();
      final b = FieldNotesBook();
      for (var i = 0; i < FieldNotesBook.maxEntries ~/ 2 + 50; i++) {
        addText(a, 'a', 'A', t0.add(Duration(seconds: i)));
        addText(b, 'b', 'B', t0.add(Duration(seconds: i)));
      }
      final ab = FieldNotesBook.fromJson(jsonDecode(a.encode()))..merge(b);
      final ba = FieldNotesBook.fromJson(jsonDecode(b.encode()))..merge(a);
      expect(ab.entries, hasLength(FieldNotesBook.maxEntries));
      expect(ab.encode(), ba.encode());
      expect(FieldNotesBook.fromJson(jsonDecode(ab.encode())).encode(),
          ab.encode());
    });
  });
}

final DateTime t0 = DateTime.utc(2026, 12, 7, 8);
final FieldNoteScope scope = FieldNoteScope.faultInstance('Press.Clamp', 10101);
const FieldNoteSubject subject = FieldNoteSubject(sourcePath: 'Press.Clamp');

Uint8List bytesOfMergeMedia(int length, [int seed = 1]) => Uint8List.fromList(
    List<int>.generate(length, (i) => (i * 31 + seed) & 0xff));

FieldNoteEntry addText(
        FieldNotesBook book, String text, String panel, DateTime at) =>
    book.add(
        scope: scope,
        subject: subject,
        kind: FieldNoteEntryKind.text,
        panelId: panel,
        author: 'op',
        level: AccessLevel.operator,
        nowUtc: at,
        text: text);
