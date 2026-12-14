/// Content-addressed, write-once media store (HMI cluster spec §6.4).
///
/// Photos and videos never go into the single customization JSON file: an
/// object is stored once under the SHA-256 of its bytes and referenced by that
/// hash from field notes (and, later, from the bundle). The same hash is how a
/// peer fetches a missing object, so a mismatch on read fails closed.
library;

import 'dart:convert' show base64;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

/// What a stored object is. The file extension follows from it, so a caller
/// cannot store a video under `.jpg` or smuggle an arbitrary extension in.
enum MediaKind {
  photo('jpg'),
  video('mp4');

  const MediaKind(this.extension);
  final String extension;

  static MediaKind? byName(Object? name) {
    for (final kind in values) {
      if (kind.name == name) return kind;
    }
    return null;
  }
}

/// Default limits of spec §6.4 (Q3). The quota default is provisional until
/// the panels' disk sizes are known (P0a).
abstract final class MediaLimits {
  static const int defaultQuotaBytes = 2 * 1024 * 1024 * 1024;
  static const double warningFraction = 0.8;
  static const int maxPhotoBytes = 2 * 1024 * 1024;
  static const int maxVideoBytes = 50 * 1024 * 1024;
  static const int maxVideoDurationMs = 60 * 1000;
  static const int maxPhotoLongSide = 1920;

  /// Thumbnails travel inline in note JSON, so they stay small.
  static const int maxThumbnailBytes = 64 * 1024;

  /// An object younger than this is never collected: a note that will
  /// reference it may not be saved yet (§6.4).
  static const Duration collectGrace = Duration(minutes: 10);

  /// A temporary file older than this is a crashed write and is removed.
  static const Duration staleTemporary = Duration(hours: 1);

  static int maxBytesFor(MediaKind kind) =>
      kind == MediaKind.photo ? maxPhotoBytes : maxVideoBytes;
}

final RegExp _sha256Hex = RegExp(r'^[0-9a-f]{64}$');

bool isMediaHash(Object? value) => value is String && _sha256Hex.hasMatch(value);

/// A reference to one stored object, as notes carry it: the hash, what it is,
/// its size and geometry, and an optional small inline JPEG thumbnail so a
/// list renders without fetching the object.
class MediaRef {
  const MediaRef({
    required this.sha256,
    required this.kind,
    required this.byteSize,
    this.width = 0,
    this.height = 0,
    this.durationMs = 0,
    this.thumbnail,
  });

  final String sha256;
  final MediaKind kind;
  final int byteSize;
  final int width;
  final int height;
  final int durationMs;
  final Uint8List? thumbnail;

  Map<String, Object?> toJson() => {
        'sha256': sha256,
        'kind': kind.name,
        'byteSize': byteSize,
        if (width > 0) 'width': width,
        if (height > 0) 'height': height,
        if (durationMs > 0) 'durationMs': durationMs,
        if (thumbnail != null) 'thumbnail': _base64(thumbnail!),
      };

  /// Null for anything malformed or out of bounds; a reference that cannot be
  /// trusted is dropped rather than half-read.
  static MediaRef? fromJson(Object? value) {
    if (value is! Map) return null;
    final sha = value['sha256'];
    final kind = MediaKind.byName(value['kind']);
    final size = value['byteSize'];
    if (!isMediaHash(sha) || kind == null || size is! int) return null;
    if (size <= 0 || size > MediaLimits.maxBytesFor(kind)) return null;
    int dim(String key, int max) {
      final raw = value[key];
      if (raw == null) return 0; // omitted by toJson when zero
      return raw is int && raw >= 0 && raw <= max ? raw : -1;
    }

    final width = dim('width', 100000);
    final height = dim('height', 100000);
    final duration = dim('durationMs', MediaLimits.maxVideoDurationMs);
    if (width < 0 || height < 0 || duration < 0) return null;
    Uint8List? thumb;
    final rawThumb = value['thumbnail'];
    if (rawThumb != null) {
      if (rawThumb is! String) return null;
      // Bound the work before decoding: base64 is 4 characters per 3 bytes.
      if (rawThumb.length > (MediaLimits.maxThumbnailBytes + 2) ~/ 3 * 4) {
        return null;
      }
      try {
        thumb = _unbase64(rawThumb);
      } on FormatException {
        return null;
      }
      if (thumb.length > MediaLimits.maxThumbnailBytes) return null;
    }
    return MediaRef(
      sha256: sha as String,
      kind: kind,
      byteSize: size,
      width: width,
      height: height,
      durationMs: duration,
      thumbnail: thumb,
    );
  }
}

String _base64(Uint8List bytes) => base64.encode(bytes);
Uint8List _unbase64(String text) => base64.decode(text);

/// Refusal to store because the panel's media quota would be exceeded.
class MediaQuotaExceeded implements Exception {
  const MediaQuotaExceeded(this.usedBytes, this.requestedBytes, this.quotaBytes);
  final int usedBytes;
  final int requestedBytes;
  final int quotaBytes;
  @override
  String toString() =>
      'MediaQuotaExceeded(used $usedBytes + $requestedBytes > $quotaBytes)';
}

/// A stored object whose bytes no longer match its hash. Never served.
class MediaIntegrityError implements Exception {
  const MediaIntegrityError(this.sha256);
  final String sha256;
  @override
  String toString() => 'MediaIntegrityError($sha256)';
}

abstract class MediaStore {
  /// The panel's quota. Settable: an ADMIN changing it keeps the same store
  /// (and, for the in-memory and browser stores, its objects and handle);
  /// the next [put] is checked against the new value.
  int get quotaBytes;
  set quotaBytes(int value);

  /// Whether stored objects survive a restart. A panel shows a warning
  /// before capture when they do not (the Web build, for now).
  bool get isPersistent;

  /// Stores [bytes] and returns their hash. Storing bytes that are already
  /// present (under any kind) is free and returns the same hash, even when
  /// the store is full. Completes with [MediaQuotaExceeded] before writing
  /// anything, and with [ArgumentError] for an empty object or one over the
  /// per-kind limit; it never throws synchronously.
  Future<String> put(Uint8List bytes, MediaKind kind);

  /// The object's bytes, or null when absent. Throws [MediaIntegrityError]
  /// when the stored bytes do not hash to [sha256].
  Future<Uint8List?> read(String sha256);

  Future<bool> contains(String sha256);

  /// The object's file, for a player that streams from disk (native video).
  /// Null where objects are not files. Call [read] first: this does not
  /// verify the hash.
  Future<String?> filePath(String sha256) async => null;

  /// Bytes currently stored.
  Future<int> usedBytes();

  /// Whether the store is past the warning fraction of its quota.
  Future<bool> nearQuota() async =>
      await usedBytes() >= quotaBytes * MediaLimits.warningFraction;

  /// Deletes every object whose hash is not in [referenced] and that is
  /// older than [minAge]; returns the number of bytes freed. The caller
  /// passes every hash still referenced (notes, including tombstoned entries
  /// inside their retention, layout revisions and ancestor snapshots).
  Future<int> collect(Set<String> referenced,
      {Duration minAge = MediaLimits.collectGrace});
}

void checkMediaPut(Uint8List bytes, MediaKind kind) {
  if (bytes.isEmpty) throw ArgumentError('empty media object');
  if (bytes.length > MediaLimits.maxBytesFor(kind)) {
    throw ArgumentError('${kind.name} over ${MediaLimits.maxBytesFor(kind)} B');
  }
}

/// In-memory store: tests, and platforms without a persistent store yet.
class MemoryMediaStore extends MediaStore {
  MemoryMediaStore(
      {this.quotaBytes = MediaLimits.defaultQuotaBytes, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  @override
  int quotaBytes;
  final DateTime Function() _clock;
  final Map<String, Uint8List> _objects = {};
  final Map<String, DateTime> _storedAt = {};

  @override
  bool get isPersistent => false;

  @override
  Future<String> put(Uint8List bytes, MediaKind kind) async {
    checkMediaPut(bytes, kind);
    final sha = sha256Hex(bytes);
    if (_objects.containsKey(sha)) {
      // A deduplicated put is a new reference in the making. Restart the grace
      // period so collection cannot orphan the note that is about to use it.
      _storedAt[sha] = _clock();
      return sha;
    }
    final used = await usedBytes();
    if (used + bytes.length > quotaBytes) {
      throw MediaQuotaExceeded(used, bytes.length, quotaBytes);
    }
    _objects[sha] = Uint8List.fromList(bytes);
    _storedAt[sha] = _clock();
    return sha;
  }

  @override
  Future<Uint8List?> read(String sha256) async {
    final bytes = _objects[sha256];
    if (bytes == null) return null;
    if (sha256Hex(bytes) != sha256) throw MediaIntegrityError(sha256);
    return Uint8List.fromList(bytes);
  }

  @override
  Future<bool> contains(String sha256) async => _objects.containsKey(sha256);

  @override
  Future<int> usedBytes() async =>
      _objects.values.fold<int>(0, (sum, b) => sum + b.length);

  @override
  Future<int> collect(Set<String> referenced,
      {Duration minAge = MediaLimits.collectGrace}) async {
    final now = _clock();
    var freed = 0;
    _objects.removeWhere((sha, bytes) {
      if (referenced.contains(sha)) return false;
      if (now.difference(_storedAt[sha]!) < minAge) return false;
      freed += bytes.length;
      _storedAt.remove(sha);
      return true;
    });
    return freed;
  }

  /// Test hook: corrupt a stored object in place.
  @visibleForTesting
  void corrupt(String sha256) => _objects[sha256]?[0] ^= 0xff;
}
