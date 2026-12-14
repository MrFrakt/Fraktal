library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;

import '../../content/atomic_file_io.dart';
import '../../content/hmi_data_dir_io.dart';
import '../../diagnostics/hmi_log.dart';
import '../../content/write_queue.dart';

File get _journal => File('${hmiLocalDataDirectory().path}'
    '${Platform.pathSeparator}capture_scratch.json');

final WriteQueue _scratchWrites = WriteQueue();

Future<T> _exclusive<T>(Future<T> Function() body) => _scratchWrites.run(body);

/// The journal, or its previous generation when the current one is missing
/// or unreadable: an interrupted atomic write leaves the list in `.bak`, and
/// forgetting it would strand those scratch files for good.
Future<List<String>> _readJournal() async {
  final file = _journal;
  for (final generation in [file, atomicBackupFile(file)]) {
    try {
      if (!await generation.exists()) continue;
      final value = jsonDecode(await generation.readAsString());
      if (value is List) return [for (final v in value) if (v is String) v];
    } on Object {
      // Try the previous generation.
    }
  }
  return [];
}

Future<void> _writeJournal(List<String> paths) async {
  final file = _journal;
  if (paths.isEmpty) {
    for (final generation in [file, atomicBackupFile(file)]) {
      if (await generation.exists()) await generation.delete();
    }
    return;
  }
  await writeFileAtomically(file, jsonEncode(paths));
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

Future<Uint8List> takeCaptureBytes(XFile file) => _exclusive(() async {
      final path = file.path;
      if (path.isEmpty) return file.readAsBytes();
      await _writeJournal([...await _readJournal(), path]);
      try {
        return await File(path).readAsBytes();
      } finally {
        // A file that could not be deleted stays in the journal for the next
        // start to retry. A journal failure must not mask a capture read error.
        if (await _deleteQuietly(path)) {
          try {
            await _writeJournal(
                [for (final p in await _readJournal()) if (p != path) p]);
          } on Object catch (error) {
            hmiLog('capture scratch: could not update journal ($error)');
          }
        }
      }
    });

Future<void> deleteLeftoverCaptureScratch() => _exclusive(() async {
      final left = await _readJournal();
      if (left.isEmpty) return;
      final kept = <String>[];
      for (final path in left) {
        if (!await _deleteQuietly(path)) kept.add(path);
      }
      hmiLog('capture scratch: removed ${left.length - kept.length} file(s) left '
          'by a crash${kept.isEmpty ? '' : ', ${kept.length} kept for retry'}');
      await _writeJournal(kept);
    });
