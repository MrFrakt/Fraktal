library;

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

import 'hmi_data_dir_io.dart';
import 'media_store_base.dart';

/// Top level on purpose: a closure created inside a method captures `this`,
/// and a store holding futures cannot be sent to another isolate.
Future<String> _hashOffIsolate(Uint8List bytes) =>
    Isolate.run(() => sha256Hex(bytes));

/// The media store sits in the machine-local data folder, not the roaming
/// one: up to the quota of photos and video must not travel with a Windows
/// roaming profile.
MediaStore createMediaStore(
        {int quotaBytes = MediaLimits.defaultQuotaBytes}) =>
    FileMediaStore(
        Directory(
            '${hmiLocalDataDirectory().path}${Platform.pathSeparator}media'),
        quotaBytes: quotaBytes);

/// `<data>/media/<sha256>.<ext>`, written once through a temporary file and a
/// rename, never modified. Hashing runs off the UI isolate: a 50 MiB video
/// takes a noticeable time in pure Dart.
///
/// Puts and collections are serialized. Reads are not (a read must not wait
/// behind a large put), so a read racing a collection sees the object or
/// its absence, never an exception.
class FileMediaStore extends MediaStore {
  FileMediaStore(this.directory,
      {this.quotaBytes = MediaLimits.defaultQuotaBytes});

  final Directory directory;
  @override
  int quotaBytes;

  @override
  bool get isPersistent => true;

  static const String _temporarySuffix = '.tmp';

  File _file(String sha, MediaKind kind) => File(
      '${directory.path}${Platform.pathSeparator}$sha.${kind.extension}');

  @override
  Future<String?> filePath(String sha256) async => (await _find(sha256))?.$1.path;

  Future<(File, MediaKind)?> _find(String sha) async {
    if (!isMediaHash(sha)) return null;
    for (final kind in MediaKind.values) {
      final file = _file(sha, kind);
      if (await file.exists()) return (file, kind);
    }
    return null;
  }

  Future<void> _serial = Future<void>.value();

  /// Puts and collections run one at a time, so a quota check and the write
  /// it allows cannot interleave with another put or a collection.
  Future<T> _exclusive<T>(Future<T> Function() body) {
    final next = _serial.then((_) => body());
    _serial = next.then((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  @override
  Future<String> put(Uint8List bytes, MediaKind kind) async {
    checkMediaPut(bytes, kind);
    return _exclusive(() async {
      final sha = await _hashOffIsolate(bytes);
      // Same bytes under any kind are one object, as in the memory store.
      final existing = await _find(sha);
      if (existing != null) {
        await existing.$1.setLastModified(DateTime.now());
        return sha;
      }
      final used = await usedBytes();
      if (used + bytes.length > quotaBytes) {
        throw MediaQuotaExceeded(used, bytes.length, quotaBytes);
      }
      await directory.create(recursive: true);
      final target = _file(sha, kind);
      final temp = File('${target.path}.$pid$_temporarySuffix');
      try {
        await temp.writeAsBytes(bytes, flush: true);
        await temp.rename(target.path);
      } finally {
        if (await temp.exists()) await temp.delete();
      }
      return sha;
    });
  }

  @override
  Future<Uint8List?> read(String sha256) async {
    final found = await _find(sha256);
    if (found == null) return null;
    final (file, kind) = found;
    final Uint8List bytes;
    try {
      // Never load more than an object of this kind may hold.
      if (await file.length() > MediaLimits.maxBytesFor(kind)) {
        throw MediaIntegrityError(sha256);
      }
      bytes = await file.readAsBytes();
    } on FileSystemException {
      return null; // collected between the lookup and the read
    }
    final actual = await _hashOffIsolate(bytes);
    if (actual != sha256) throw MediaIntegrityError(sha256);
    return bytes;
  }

  @override
  Future<bool> contains(String sha256) async => await _find(sha256) != null;

  Stream<(String, File)> _objects() async* {
    if (!await directory.exists()) return;
    await for (final entity in directory.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      final dot = name.indexOf('.');
      if (dot != 64) continue; // anything foreign
      final sha = name.substring(0, dot);
      final ext = name.substring(dot + 1);
      if (!isMediaHash(sha) ||
          !MediaKind.values.any((k) => k.extension == ext)) {
        continue;
      }
      yield (sha, entity);
    }
  }

  @override
  Future<int> usedBytes() async {
    var total = 0;
    await for (final (_, file) in _objects()) {
      try {
        total += await file.length();
      } on FileSystemException {
        // Removed while listing.
      }
    }
    return total;
  }

  @override
  Future<int> collect(Set<String> referenced,
          {Duration minAge = MediaLimits.collectGrace}) =>
      _exclusive(() async {
        if (!await directory.exists()) return 0;
        final now = DateTime.now();
        var freed = 0;
        await for (final entity in directory.list()) {
          if (entity is! File) continue;
          final name = entity.uri.pathSegments.last;
          if (!name.endsWith(_temporarySuffix) ||
              name.length <= 64 ||
              !isMediaHash(name.substring(0, 64))) {
            continue;
          }
          try {
            // A write that crashed before its rename. No write of this
            // process is in flight here (collect is exclusive); one from
            // another process is younger than the limit.
            final age = now.difference(await entity.lastModified());
            if (age >= MediaLimits.staleTemporary) {
              final size = await entity.length();
              await entity.delete();
              freed += size;
            }
          } on FileSystemException {
            // Gone already.
          }
        }
        await for (final (sha, file) in _objects()) {
          if (referenced.contains(sha)) continue;
          try {
            if (now.difference(await file.lastModified()) < minAge) continue;
            final size = await file.length();
            await file.delete();
            freed += size;
          } on FileSystemException {
            // Gone already, or (Windows) held open by a concurrent read:
            // the next collection removes it.
          }
        }
        return freed;
      });
}
