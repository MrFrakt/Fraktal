import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/media_store_io.dart';
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

Uint8List bytesOf(int length, [int seed = 1]) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (i * 31 + seed) & 0xff));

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
      expect(MediaRef.fromJson({...json(), 'sha256': sha.toUpperCase()}), isNull);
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
    expect(await store.usedBytes(), 900, reason: 'a refused put writes nothing');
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
      await contract(
          (quota) => FileMediaStore(Directory('${dir.path}/m$quota'),
              quotaBytes: quota));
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
}
