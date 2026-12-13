// ignore_for_file: deprecated_member_use
library;

import 'dart:convert';
import 'dart:html' as html;
import 'content_store_base.dart';

ContentStore createContentStore() => _WebContentStore(
    key: 'fraktal.hmi.moduleContent.v1.v5',
    legacyKey: 'fraktal.hmi.moduleContent.v1');

/// Field notes keep their own record (HMI cluster spec §6.7).
ContentStore createFieldNotesStore() =>
    _WebContentStore(key: 'fraktal.hmi.fieldNotes.v1');

class _WebContentStore implements ContentStore {
  _WebContentStore({required String key, String? legacyKey})
      : _key = key,
        _legacyKey = legacyKey;

  final String _key;
  final String? _legacyKey;
  static const _databaseName = 'fraktal.hmi.content';
  static const _objectStore = 'content';

  Future<dynamic> _database() async {
    final factory = html.window.indexedDB;
    if (factory == null) return null;
    return factory.open(
      _databaseName,
      version: 1,
      onUpgradeNeeded: (event) {
        final dynamic database = (event.target as dynamic).result;
        if (!database.objectStoreNames.contains(_objectStore)) {
          database.createObjectStore(_objectStore);
        }
      },
    );
  }

  @override
  Future<Map<String, Object?>> load() async {
    dynamic database;
    try {
      database = await _database();
    } on Object {
      // Local storage can still be available.
    }
    // A local, not the field: promoting a private field needs Dart 3.2 and
    // the package still declares 3.0 as its floor.
    final legacyKey = _legacyKey;
    for (final key in [_key, if (legacyKey != null) legacyKey]) {
      try {
        String? raw;
        if (database != null) {
          final transaction = database.transaction(_objectStore, 'readonly');
          final stored = await transaction.objectStore(_objectStore).getObject(key);
          await transaction.completed;
          raw = stored is String ? stored : null;
        }
        raw ??= html.window.localStorage[key];
        final value = raw == null ? null : jsonDecode(raw);
        if (value is Map) return Map<String, Object?>.from(value);
      } on Object {
        // Try the previous key without rewriting it.
      }
    }
    return {};
  }

  @override
  Future<void> save(Map<String, Object?> value) async {
    final encoded = jsonEncode(value);
    final database = await _database();
    if (database == null) {
      html.window.localStorage[_key] = encoded;
      return;
    }
    await _saveToDatabase(database, encoded);
    html.window.localStorage.remove(_key);
  }

  Future<void> _saveToDatabase(dynamic database, String encoded) async {
    final transaction = database.transaction(_objectStore, 'readwrite');
    transaction.objectStore(_objectStore).put(encoded, _key);
    await transaction.completed;
  }
}
