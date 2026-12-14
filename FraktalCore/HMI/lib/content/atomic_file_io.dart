library;

import 'dart:io';

/// The backup retained by [writeFileAtomically] / [writeFileAtomicallySync].
File atomicBackupFile(File file) => File('${file.path}.bak');

// Two writes inside one clock tick must still get different scratch files.
int _temporaryCounter = 0;

File _temporary(File file) => File('${file.path}.$pid.'
    '${DateTime.now().microsecondsSinceEpoch}.${_temporaryCounter++}.tmp');

// Cleanup never replaces the error the caller needs: a locked file on
// Windows can make the restore or the delete throw as well.
void _restoreBackup(File file, File backup) {
  try {
    if (!file.existsSync() && backup.existsSync()) {
      backup.renameSync(file.path);
    }
  } on Object {
    // The original failure is rethrown by the caller.
  }
}

void _deleteQuietly(File temp) {
  try {
    if (temp.existsSync()) temp.deleteSync();
  } on Object {
    // A leftover scratch file is harmless; the write's outcome is not.
  }
}

/// Replaces [file] only after a complete, flushed temporary write succeeds.
///
/// The old generation is moved to `.bak`, never deleted before the new one is
/// ready. A failed replacement restores that generation and always removes
/// the temporary file. Every caller serializes its own writes; the unique
/// temporary name also prevents two writers from sharing one scratch file.
Future<void> writeFileAtomically(File file, String text) async {
  await file.parent.create(recursive: true);
  final temp = _temporary(file);
  final backup = atomicBackupFile(file);
  var movedPrimary = false;
  try {
    await temp.writeAsString(text, flush: true);
    if (await file.exists()) {
      if (await backup.exists()) await backup.delete();
      await file.rename(backup.path);
      movedPrimary = true;
    }
    await temp.rename(file.path);
  } on Object {
    if (movedPrimary) _restoreBackup(file, backup);
    rethrow;
  } finally {
    _deleteQuietly(temp);
  }
}

/// Synchronous counterpart for DPAPI, whose sealing and file update must be
/// one uninterrupted operation.
void writeFileAtomicallySync(File file, String text) {
  file.parent.createSync(recursive: true);
  final temp = _temporary(file);
  final backup = atomicBackupFile(file);
  var movedPrimary = false;
  try {
    temp.writeAsStringSync(text, flush: true);
    if (file.existsSync()) {
      if (backup.existsSync()) backup.deleteSync();
      file.renameSync(backup.path);
      movedPrimary = true;
    }
    temp.renameSync(file.path);
  } on Object {
    if (movedPrimary) _restoreBackup(file, backup);
    rethrow;
  } finally {
    _deleteQuietly(temp);
  }
}
