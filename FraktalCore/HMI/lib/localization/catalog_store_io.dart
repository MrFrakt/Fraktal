library;

import 'dart:convert';
import 'dart:io';
import '../content/atomic_file_io.dart';
import '../content/hmi_data_dir_io.dart';
import 'catalog_store_base.dart';
import '../content/write_queue.dart';

CatalogStore createCatalogStore() => _FileCatalogStore();

class _FileCatalogStore implements CatalogStore {
  File get _file => hmiDataFile('language_catalogs.json');

  Future<Map<String, Object?>> _read(File file) async {
    final value = jsonDecode(await file.readAsString());
    if (value is! Map) throw const FormatException('Invalid catalog store');
    return Map<String, Object?>.from(value);
  }

  @override
  Future<Map<String, Object?>> load() async {
    for (final file in [_file, atomicBackupFile(_file)]) {
      try {
        if (await file.exists()) return await _read(file);
      } on Object {
        // Try the previous valid generation.
      }
    }
    return {};
  }

  final WriteQueue _saving = WriteQueue();

  @override
  Future<void> save(Map<String, Object?> value) {
    final encoded = jsonEncode(value);
    return _saving.run(() => writeFileAtomically(_file, encoded));
  }
}
