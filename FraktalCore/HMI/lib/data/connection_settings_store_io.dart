library;

import 'dart:convert';
import 'dart:io';
import '../content/atomic_file_io.dart';
import '../content/hmi_data_dir_io.dart';
import '../domain/connection_settings.dart';
import 'connection_settings_store_base.dart';
import '../content/write_queue.dart';

ConnectionSettingsStore createConnectionSettingsStore() =>
    _FileConnectionSettingsStore();

class _FileConnectionSettingsStore implements ConnectionSettingsStore {
  File get _file => hmiDataFile('connection.json');
  final WriteQueue _writes = WriteQueue();

  Future<T> _exclusive<T>(Future<T> Function() body) => _writes.run(body);

  @override
  Future<ConnectionSettings?> load() async {
    for (final file in [_file, atomicBackupFile(_file)]) {
      try {
        if (!await file.exists()) continue;
        // Valid JSON that is not valid settings (null) falls through to the
        // previous generation like a parse failure does.
        final settings = ConnectionSettings.fromJson(
            jsonDecode(await file.readAsString()));
        if (settings != null) return settings;
      } on Object {
        // Corrupt/unreadable settings deliberately return to the wizard after
        // trying the previous valid generation.
      }
    }
    return null;
  }

  @override
  Future<void> save(ConnectionSettings settings) {
    final encoded = jsonEncode(settings.toJson());
    return _exclusive(() => writeFileAtomically(_file, encoded));
  }

  @override
  Future<void> clear() => _exclusive(() async {
        for (final file in [_file, atomicBackupFile(_file)]) {
          if (await file.exists()) await file.delete();
        }
      });
}
