library;

import 'dart:convert';
import 'dart:io';
import '../diagnostics/hmi_log.dart';
import 'atomic_file_io.dart';
import 'content_store_base.dart';
import 'hmi_data_dir_io.dart';
import 'write_queue.dart';

ContentStore createContentStore() => _FileContentStore(
    primary: hmiDataFile('module_content.v5.json'),
    legacy: hmiDataFile('module_content.json'));

/// Field notes keep their own file (HMI cluster spec §6.7): saving a note is
/// not a layout publish and never rewrites the customization file.
ContentStore createFieldNotesStore() =>
    _FileContentStore(primary: hmiDataFile('field_notes.v1.json'));

/// The cluster's shared history of the customization. Losing it is harmless:
/// the panel then merges as if it joined for the first time.
ContentStore createClusterContentStore() =>
    _FileContentStore(primary: hmiDataFile('cluster_content.v1.json'));

class _FileContentStore implements ContentStore {
  _FileContentStore({required File primary, File? legacy})
      : _file = primary,
        _legacyFile = legacy;

  final File _file;
  final File? _legacyFile;

  File get _backup => atomicBackupFile(_file);

  Future<Map<String, Object?>> _read(File file) async {
    if (!await file.exists()) return {};
    final value = jsonDecode(await file.readAsString());
    if (value is! Map) throw const FormatException('Invalid content store');
    return Map<String, Object?>.from(value);
  }

  @override
  Future<Map<String, Object?>> load() async {
    final legacy = _legacyFile;
    for (final file in [
      _file,
      _backup,
      if (legacy != null) ...[legacy, File('${legacy.path}.bak')],
    ]) {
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
    return _saving.run(() => _save(value));
  }

  Future<void> _save(Map<String, Object?> value) {
    final text = hmiTimedSync('content: encode', () => jsonEncode(value));
    return hmiTimed('content: write ${text.length ~/ 1024} KiB',
        () => writeFileAtomically(_file, text));
  }
}
