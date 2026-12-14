// The browser content and catalogue stores, run in a real browser (and under
// dart2wasm, where `dart.library.html` does not exist):
//   flutter test --platform chrome test/hmi_web_content_store_test.dart
//   flutter test --platform chrome --wasm test/hmi_web_content_store_test.dart
// The VM suite skips it.
@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/localization/catalog_store.dart';

void main() {
  test('the platform content store is the persistent one', () async {
    final store = createFieldNotesStore();
    expect(store, isNot(isA<MemoryContentStore>()));
    await store.save({'probe': 1});
    expect((await createFieldNotesStore().load())['probe'], 1,
        reason: 'a new instance reads what the old one wrote');
  });

  test('saves land in the order they were asked for', () async {
    final store = createFieldNotesStore();
    await Future.wait([
      for (var i = 0; i < 8; i++) store.save({'generation': i}),
    ]);
    expect((await createFieldNotesStore().load())['generation'], 7);
  });

  test('the catalogue store survives a new instance', () async {
    await createCatalogStore().save({'schemaVersion': 1, 'probe': 'x'});
    expect((await createCatalogStore().load())['probe'], 'x');
  });
}
