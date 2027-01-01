library;

import 'dart:convert';

import 'package:web/web.dart' as web;

import '../domain/connection_settings.dart';
import 'connection_settings_store_base.dart';

ConnectionSettingsStore createConnectionSettingsStore() =>
    _WebConnectionSettingsStore();

/// Browser-local connection settings, on `package:web` so a `--wasm` build
/// keeps them.
class _WebConnectionSettingsStore implements ConnectionSettingsStore {
  static const _key = bool.fromEnvironment('fraktal.simulationOnly')
      ? 'fraktal.line.connection.v1'
      : 'fraktal.hmi.connection.v1';

  @override
  Future<ConnectionSettings?> load() async {
    try {
      final raw = web.window.localStorage.getItem(_key);
      return raw == null ? null : ConnectionSettings.fromJson(jsonDecode(raw));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> save(ConnectionSettings settings) async {
    web.window.localStorage.setItem(_key, jsonEncode(settings.toJson()));
  }

  @override
  Future<void> clear() async => web.window.localStorage.removeItem(_key);
}
