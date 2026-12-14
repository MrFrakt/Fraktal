// The persistent browser media store, run in a real browser:
//   flutter test --platform chrome test/hmi_cluster_web_media_store_test.dart
// The VM suite skips it.
@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/media_store_web.dart';
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

Uint8List bytesOf(int length, [int seed = 1]) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (i * 31 + seed) & 0xff));

var _db = 0;
WebMediaStore fresh({int quota = 1000}) => WebMediaStore(
    quotaBytes: quota,
    databaseName: 'fraktal.test.media.${DateTime.now().microsecondsSinceEpoch}.${_db++}');

void main() {
  test('keeps the store contract in IndexedDB', () async {
    final store = fresh();
    final a = bytesOf(400, 1);
    final sha = await store.put(a, MediaKind.photo);
    expect(sha, sha256Hex(a));
    expect(await store.put(a, MediaKind.video), sha, reason: 'dedupe');
    expect(await store.usedBytes(), 400);
    expect(await store.read(sha), a);
    expect(await store.read('0' * 64), isNull);
    final shaB = await store.put(bytesOf(500, 2), MediaKind.video);
    await expectLater(store.put(bytesOf(200, 3), MediaKind.photo),
        throwsA(isA<MediaQuotaExceeded>()));
    expect(await store.usedBytes(), 900);
    expect(await store.collect({}), 0, reason: 'grace age');
    expect(await store.collect({shaB}, minAge: Duration.zero), 400);
    expect(await store.contains(sha), isFalse);
    expect(await store.usedBytes(), 500);
  });

  test('survives a new store instance on the same database', () async {
    final name = 'fraktal.test.media.reopen.${DateTime.now().microsecondsSinceEpoch}';
    final sha = await WebMediaStore(databaseName: name)
        .put(bytesOf(64), MediaKind.photo);
    final reopened = WebMediaStore(databaseName: name);
    expect(await reopened.read(sha), bytesOf(64));
    expect(await reopened.usedBytes(), 64);
  });

  test('a deduplicated put restarts the collection grace period', () async {
    final store = fresh();
    final bytes = bytesOf(64);
    final sha = await store.put(bytes, MediaKind.photo);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(await store.put(bytes, MediaKind.photo), sha);
    expect(await store.collect({}, minAge: const Duration(milliseconds: 100)),
        0, reason: 'the second put is a reference in the making');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(await store.collect({}, minAge: const Duration(milliseconds: 100)),
        64);
    expect(await store.contains(sha), isFalse);
  });
}
