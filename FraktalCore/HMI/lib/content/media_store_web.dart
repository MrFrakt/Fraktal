/// The browser's persistent media store (HMI cluster spec §6.4, review M5).
///
/// IndexedDB through `package:web` and `dart:js_interop`, as §6.4 requires,
/// not the deprecated `dart:html`. Objects live in their own database; a
/// single index record lists each object's kind, size and storage time,
/// written in the same transaction as the object, so the quota is computed
/// without reading every object.
///
/// Browsers may evict site data under storage pressure: the store asks once
/// for persistent storage and reports [isPersistent] as the browser answers,
/// so the panel can warn before capture.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;
import 'package:web/web.dart' as web;

import 'media_store_base.dart';

MediaStore createMediaStore(
        {int quotaBytes = MediaLimits.defaultQuotaBytes}) =>
    WebMediaStore(quotaBytes: quotaBytes);

Future<JSAny?> _request(web.IDBRequest request) {
  final done = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) => done.complete(request.result)).toJS;
  request.onerror = ((web.Event _) =>
          done.completeError(StateError('IndexedDB request failed')))
      .toJS;
  return done.future;
}

Future<void> _finished(web.IDBTransaction transaction) {
  final done = Completer<void>();
  transaction.oncomplete = ((web.Event _) => done.complete()).toJS;
  transaction.onerror = ((web.Event _) {
    if (!done.isCompleted) done.completeError(StateError('transaction failed'));
  }).toJS;
  transaction.onabort = ((web.Event _) {
    if (!done.isCompleted) {
      done.completeError(StateError('transaction aborted'));
    }
  }).toJS;
  return done.future;
}

class WebMediaStore extends MediaStore {
  WebMediaStore(
      {this.quotaBytes = MediaLimits.defaultQuotaBytes,
      this.databaseName = 'fraktal.hmi.media'});

  @override
  int quotaBytes;
  final String databaseName;

  static const _objects = 'objects';
  static const _meta = 'meta';
  static const _indexKey = 'index';

  bool _persistent = false;

  /// True once the browser granted persistent storage.
  @override
  bool get isPersistent => _persistent;

  Future<web.IDBDatabase>? _opened;

  Future<web.IDBDatabase> _database() => _opened ??= _open();

  Future<web.IDBDatabase> _open() async {
    final request = web.window.indexedDB.open(databaseName, 1);
    request.onupgradeneeded = ((web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_objects)) {
        db.createObjectStore(_objects);
      }
      if (!db.objectStoreNames.contains(_meta)) db.createObjectStore(_meta);
    }).toJS;
    final database = await _request(request) as web.IDBDatabase;
    try {
      _persistent =
          (await web.window.navigator.storage.persist().toDart).toDart;
    } on Object {
      _persistent = false;
    }
    return database;
  }

  Future<void> _serial = Future<void>.value();

  Future<T> _exclusive<T>(Future<T> Function() body) {
    final next = _serial.then((_) => body());
    _serial = next.then((_) {}, onError: (Object _, StackTrace __) {});
    return next;
  }

  Future<web.IDBTransaction> _transaction(
      List<String> stores, String mode) async {
    final database = await _database();
    return database.transaction(
        [for (final s in stores) s.toJS].toJS, mode);
  }

  /// `sha → [kind, bytes, storedAtMs]`.
  static Future<Map<String, List<Object?>>> _index(
      web.IDBTransaction transaction) async {
    final raw =
        await _request(transaction.objectStore(_meta).get(_indexKey.toJS));
    if (raw == null) return {};
    final Object? decoded;
    try {
      // A cast, not `isA` (Dart 3.4): the package floor is 3.0. Anything that
      // is not the JSON string this store writes reads as an empty index.
      decoded = jsonDecode((raw as JSString).toDart);
    } on Object {
      return {};
    }
    if (decoded is! Map) return {};
    return {
      for (final entry in decoded.entries)
        if (isMediaHash(entry.key) && entry.value is List)
          entry.key as String: List<Object?>.from(entry.value as List),
    };
  }

  static int _size(List<Object?> row) =>
      row.length > 1 && row[1] is int ? row[1] as int : 0;

  @override
  Future<String> put(Uint8List bytes, MediaKind kind) async {
    checkMediaPut(bytes, kind);
    return _exclusive(() async {
      final sha = sha256Hex(bytes);
      final transaction = await _transaction([_objects, _meta], 'readwrite');
      final finished = _finished(transaction);
      final index = await _index(transaction);
      if (!index.containsKey(sha)) {
        final used = index.values.fold<int>(0, (sum, row) => sum + _size(row));
        if (used + bytes.length > quotaBytes) {
          transaction.abort();
          await finished.catchError((Object _) {});
          throw MediaQuotaExceeded(used, bytes.length, quotaBytes);
        }
        index[sha] = [
          kind.name,
          bytes.length,
          DateTime.now().millisecondsSinceEpoch,
        ];
        transaction
            .objectStore(_objects)
            .put(Uint8List.fromList(bytes).toJS, sha.toJS);
        transaction
            .objectStore(_meta)
            .put(jsonEncode(index).toJS, _indexKey.toJS);
      }
      await finished;
      return sha;
    });
  }

  @override
  Future<Uint8List?> read(String sha256) async {
    if (!isMediaHash(sha256)) return null;
    final transaction = await _transaction([_objects], 'readonly');
    final raw =
        await _request(transaction.objectStore(_objects).get(sha256.toJS));
    if (raw == null) return null;
    final Uint8List bytes;
    try {
      bytes = (raw as JSUint8Array).toDart;
    } on Object {
      throw MediaIntegrityError(sha256);
    }
    if (bytes.length > MediaLimits.maxVideoBytes ||
        sha256Hex(bytes) != sha256) {
      throw MediaIntegrityError(sha256);
    }
    return bytes;
  }

  @override
  Future<bool> contains(String sha256) async {
    if (!isMediaHash(sha256)) return false;
    final index = await _index(await _transaction([_meta], 'readonly'));
    return index.containsKey(sha256);
  }

  @override
  Future<int> usedBytes() async {
    final index = await _index(await _transaction([_meta], 'readonly'));
    return index.values.fold<int>(0, (sum, row) => sum + _size(row));
  }

  @override
  Future<int> collect(Set<String> referenced,
          {Duration minAge = MediaLimits.collectGrace}) =>
      _exclusive(() async {
        final transaction = await _transaction([_objects, _meta], 'readwrite');
        final finished = _finished(transaction);
        final index = await _index(transaction);
        final now = DateTime.now().millisecondsSinceEpoch;
        var freed = 0;
        for (final sha in index.keys.toList()) {
          if (referenced.contains(sha)) continue;
          final row = index[sha]!;
          final storedAt = row.length > 2 && row[2] is int ? row[2] as int : 0;
          if (now - storedAt < minAge.inMilliseconds) continue;
          transaction.objectStore(_objects).delete(sha.toJS);
          freed += _size(row);
          index.remove(sha);
        }
        transaction
            .objectStore(_meta)
            .put(jsonEncode(index).toJS, _indexKey.toJS);
        await finished;
        return freed;
      });
}
