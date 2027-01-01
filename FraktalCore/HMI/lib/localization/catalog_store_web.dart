library;

import 'dart:convert';

import 'package:web/web.dart' as web;

import 'catalog_store_base.dart';

CatalogStore createCatalogStore() => _WebCatalogStore();

/// Browser-local catalogue overrides. `package:web`, not `dart:html`, so a
/// `--wasm` build keeps them instead of silently falling back to the stub.
class _WebCatalogStore implements CatalogStore {
  static const _key = bool.fromEnvironment('fraktal.simulationOnly')
      ? 'fraktal.line.languageCatalogs.v1'
      : 'fraktal.hmi.languageCatalogs.v1';

  @override
  Future<Map<String, Object?>> load() async {
    try {
      final raw = web.window.localStorage.getItem(_key);
      final value = raw == null ? null : jsonDecode(raw);
      return value is Map ? Map<String, Object?>.from(value) : {};
    } on Object {
      return {};
    }
  }

  @override
  Future<void> save(Map<String, Object?> value) async {
    web.window.localStorage.setItem(_key, jsonEncode(value));
  }
}
