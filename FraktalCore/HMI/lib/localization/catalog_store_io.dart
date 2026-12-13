library;

import 'dart:convert';
import 'dart:io';
import '../content/hmi_data_dir_io.dart';
import 'catalog_store_base.dart';

CatalogStore createCatalogStore() => _FileCatalogStore();

class _FileCatalogStore implements CatalogStore {
  File get _file => hmiDataFile('language_catalogs.json');

  @override
  Future<Map<String, Object?>> load() async {
    try {
      if (!await _file.exists()) return {};
      final value = jsonDecode(await _file.readAsString());
      return value is Map ? Map<String, Object?>.from(value) : {};
    } on Object {
      return {};
    }
  }

  @override
  Future<void> save(Map<String, Object?> value) async {
    await _file.parent.create(recursive: true);
    final temp = File('${_file.path}.tmp');
    await temp.writeAsString(jsonEncode(value), flush: true);
    if (await _file.exists()) await _file.delete();
    await temp.rename(_file.path);
  }
}
