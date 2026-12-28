import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:fraktal_cluster/fraktal_cluster.dart'
    show ClusterMedia, WriteQueue;
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

final _sha = RegExp(r'^[0-9a-f]{64}$');

/// What came of an upload.
enum BlobUpload { stored, tooLarge, refused }

// On its own, so that the isolate is handed the path and nothing else.
Future<String> _hashFile(String path) =>
    Isolate.run(() => sha256Hex(File(path).readAsBytesSync()));

/// Pictures, documents, photos and videos the browsers of this gateway share
/// with the cluster: one file per object, named by the hash of its bytes.
class ClusterBlobs {
  final Directory directory;
  final int quotaBytes;
  ClusterBlobs(this.directory, {this.quotaBytes = 2 * 1024 * 1024 * 1024});

  static bool isHash(Object? value) => value is String && _sha.hasMatch(value);

  File _file(String sha) =>
      File('${directory.path}${Platform.pathSeparator}$sha');

  Future<bool> contains(String sha) async =>
      isHash(sha) && await _file(sha).exists();

  /// The object, read from disk only as it is sent.
  Future<ClusterMedia?> open(String sha) async {
    if (!isHash(sha)) return null;
    final file = _file(sha);
    try {
      return ClusterMedia(
          await file.length(), (start, end) => file.openRead(start, end));
    } on FileSystemException {
      return null;
    }
  }

  int _writes = 0;

  /// FALSE when [bytes] are not what [sha] names, or the store is full.
  Future<bool> put(String sha, Uint8List bytes) async {
    if (!isHash(sha)) return false;
    // A 50 MiB video takes a noticeable time; the PLC session shares this
    // isolate.
    if (await Isolate.run(() => sha256Hex(bytes)) != sha) return false;
    if (await contains(sha)) return true;
    await directory.create(recursive: true);
    if (await _used() + bytes.length > quotaBytes) return false;
    final temp = File('${_file(sha).path}.${_writes++}.tmp');
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(_file(sha).path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
    return true;
  }

  /// Uploads are checked one at a time: that is the one moment an object lies
  /// in memory as a whole.
  final WriteQueue _checks = WriteQueue();

  /// Writes [body] to disk as it arrives and keeps it when it is what [sha]
  /// names. [announced] is the length the sender gave, or -1.
  Future<BlobUpload> receive(String sha, Stream<List<int>> body,
      {required int announced, required int maxBytes}) async {
    if (announced > maxBytes) return BlobUpload.tooLarge;
    if (!isHash(sha)) return BlobUpload.refused;
    await directory.create(recursive: true);
    if (await _used() + (announced < 0 ? 0 : announced) > quotaBytes) {
      return BlobUpload.refused;
    }
    final temp = File('${_file(sha).path}.${_writes++}.tmp');
    try {
      final out = await temp.open(mode: FileMode.writeOnly);
      try {
        var length = 0;
        await for (final chunk in body) {
          length += chunk.length;
          if (length > maxBytes) return BlobUpload.tooLarge;
          await out.writeFrom(chunk);
        }
        await out.flush();
      } finally {
        await out.close();
      }
      return await _checks.run(() async {
        if (await _hashFile(temp.path) != sha) return BlobUpload.refused;
        if (await contains(sha)) return BlobUpload.stored;
        // The temporary file is counted already.
        if (await _used() > quotaBytes) return BlobUpload.refused;
        await temp.rename(_file(sha).path);
        return BlobUpload.stored;
      });
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<int> _used() async {
    var total = 0;
    await for (final entity in directory.list()) {
      if (entity is File) total += await entity.length();
    }
    return total;
  }

  /// Removes what nothing refers to any more. What came in less than [grace]
  /// ago may belong to a change that is still on its way.
  Future<void> collect(Set<String> referenced,
      {Duration grace = const Duration(hours: 1)}) async {
    if (!await directory.exists()) return;
    final now = DateTime.now();
    try {
      await for (final entity in directory.list()) {
        if (entity is! File) continue;
        if (referenced.contains(entity.uri.pathSegments.last)) continue;
        try {
          if (now.difference(await entity.lastModified()) >= grace) {
            await entity.delete();
          }
        } on FileSystemException {
          // In use or gone already.
        }
      }
    } on FileSystemException {
      // The folder cannot be read, or went while it was read. The next
      // clean-up tries again; nobody awaits this one, so it must not throw.
    }
  }
}
