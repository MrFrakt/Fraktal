library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;

import '../../content/hmi_data_dir_io.dart';
import '../../diagnostics/hmi_log.dart';

File get _journal => File('${hmiLocalDataDirectory().path}'
    '${Platform.pathSeparator}capture_scratch.json');

Future<List<String>> _readJournal() async {
  try {
    final file = _journal;
    if (!await file.exists()) return [];
    final value = jsonDecode(await file.readAsString());
    return value is List ? [for (final v in value) if (v is String) v] : [];
  } on Object {
    return [];
  }
}

Future<void> _writeJournal(List<String> paths) async {
  final file = _journal;
  if (paths.isEmpty) {
    if (await file.exists()) await file.delete();
    return;
  }
  await file.parent.create(recursive: true);
  await file.writeAsString(jsonEncode(paths), flush: true);
}

/// Whether [path] is gone afterwards: true when it was deleted or was
/// already absent, false when it is still on disk.
Future<bool> _deleteQuietly(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
    return true;
  } on Object catch (error) {
    hmiLog('capture scratch: could not delete $path ($error)');
    return false;
  }
}

Future<Uint8List> takeCaptureBytes(XFile file) async {
  final path = file.path;
  if (path.isEmpty) return file.readAsBytes();
  await _writeJournal([...await _readJournal(), path]);
  try {
    return await File(path).readAsBytes();
  } finally {
    // A file that could not be deleted stays in the journal for the next
    // start to retry.
    if (await _deleteQuietly(path)) {
      await _writeJournal(
          [for (final p in await _readJournal()) if (p != path) p]);
    }
  }
}

Future<void> deleteLeftoverCaptureScratch() async {
  final left = await _readJournal();
  if (left.isEmpty) return;
  final kept = <String>[];
  for (final path in left) {
    if (!await _deleteQuietly(path)) kept.add(path);
  }
  hmiLog('capture scratch: removed ${left.length - kept.length} file(s) left '
      'by a crash${kept.isEmpty ? '' : ', ${kept.length} kept for retry'}');
  await _writeJournal(kept);
}
