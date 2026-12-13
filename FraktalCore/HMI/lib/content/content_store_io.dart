library;

import 'dart:convert';
import 'dart:io';
import '../diagnostics/hmi_log.dart';
import 'content_store_base.dart';
import 'hmi_data_dir_io.dart';

ContentStore createContentStore() => _FileContentStore(
    primary: hmiDataFile('module_content.v5.json'),
    legacy: hmiDataFile('module_content.json'));

/// Field notes keep their own file (HMI cluster spec §6.7): saving a note is
/// not a layout publish and never rewrites the customization file.
ContentStore createFieldNotesStore() =>
    _FileContentStore(primary: hmiDataFile('field_notes.v1.json'));

class _FileContentStore implements ContentStore {
  _FileContentStore({required File primary, File? legacy})
      : _file = primary,
        _legacyFile = legacy;

  final File _file;
  final File? _legacyFile;

  File get _backup => File('${_file.path}.bak');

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

  Future<void> _saving = Future<void>.value();

  @override
  Future<void> save(Map<String, Object?> value) {
    final next = _saving.then((_) => _save(value));
    _saving = next.then((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<void> _save(Map<String, Object?> value) async {
    await _file.parent.create(recursive: true);
    final temp = File(
        '${_file.path}.${pid}.${DateTime.now().microsecondsSinceEpoch}.tmp');
    final text = hmiTimedSync('content: encode', () => jsonEncode(value));
    await hmiTimed('content: write ${text.length ~/ 1024} KiB',
        () => temp.writeAsString(text, flush: true));
    var movedPrimary = false;
    try {
      if (await _file.exists()) {
        if (await _backup.exists()) await _backup.delete();
        await _file.rename(_backup.path);
        movedPrimary = true;
      }
      await temp.rename(_file.path);
    } on Object {
      if (movedPrimary && !await _file.exists() && await _backup.exists()) {
        await _backup.rename(_file.path);
      }
      rethrow;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}
