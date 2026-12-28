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

Future<JSAny?> _request(web.IDBRequest request, {bool blockedFails = false}) {
  final done = Completer<JSAny?>();
  request.onsuccess = ((web.Event _) {
    if (!done.isCompleted) done.complete(request.result);
  }).toJS;
  request.onerror = ((web.Event _) {
    if (!done.isCompleted) {
      done.completeError(StateError('IndexedDB request failed'));
    }
  }).toJS;
  if (blockedFails) {
    (request as web.IDBOpenDBRequest).onblocked = ((web.Event _) {
      if (!done.isCompleted) {
        done.completeError(StateError('IndexedDB open is blocked'));
      }
    }).toJS;
  }
  return done.future;
}

Future<void> _finished(web.IDBTransaction transaction) {
  final done = Completer<void>();
  transaction.oncomplete = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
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

  Future<web.IDBDatabase> _database() {
    final existing = _opened;
    if (existing != null) return existing;
    late final Future<web.IDBDatabase> opening;
    // A close or version change only forgets THIS connection: a newer
    // opening that already replaced it stays.
    opening = _open(() {
      if (identical(_opened, opening)) _opened = null;
    });
    _opened = opening;
    // A rejected Future must not become the permanent state of the store.
    // Attach the observer now as well, so an unlucky caller cannot leave an
    // unhandled error behind when it stops awaiting the open.
    unawaited(opening.then<void>((_) {}, onError: (Object _, StackTrace __) {
      if (identical(_opened, opening)) _opened = null;
    }));
    return opening;
  }

  Future<web.IDBDatabase> _open(void Function() forget) async {
    final request = web.window.indexedDB.open(databaseName, 1);
    request.onupgradeneeded = ((web.Event _) {
      final db = request.result as web.IDBDatabase;
      if (!db.objectStoreNames.contains(_objects)) {
        db.createObjectStore(_objects);
      }
      if (!db.objectStoreNames.contains(_meta)) db.createObjectStore(_meta);
    }).toJS;
    final database = await _request(request, blockedFails: true)
        as web.IDBDatabase;
    var closed = false;
    database.onversionchange = ((web.Event _) {
      database.close();
      closed = true;
      forget();
    }).toJS;
    database.onclose = ((web.Event _) {
      closed = true;
      forget();
    }).toJS;
    try {
      _persistent =
          (await web.window.navigator.storage.persist().toDart).toDart;
    } on Object {
      _persistent = false;
    }
    // Closed while the persistence prompt was answered: fail this open so
    // the next caller opens a live connection instead of a dead one.
    if (closed) throw StateError('IndexedDB closed while opening');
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

  /// `sha → [kind, bytes, storedAtMs]`. Corrupt metadata fails closed: an
  /// empty fallback would both bypass the quota and strand every object.
  static Future<Map<String, List<Object?>>> _index(
      web.IDBTransaction transaction) async {
    final raw =
        await _request(transaction.objectStore(_meta).get(_indexKey.toJS));
    if (raw == null) return {};
    final Object? decoded;
    try {
      decoded = jsonDecode((raw as JSString).toDart);
    } on Object {
      throw StateError('Invalid media index');
    }
    if (decoded is! Map) throw StateError('Invalid media index');
    final result = <String, List<Object?>>{};
    for (final entry in decoded.entries) {
      final key = entry.key;
      final value = entry.value;
      if (!isMediaHash(key) || value is! List || value.length != 3) {
        throw StateError('Invalid media index entry');
      }
      final kind = MediaKind.byName(value[0]);
      final size = value[1];
      final storedAt = value[2];
      if (kind == null ||
          size is! int ||
          size <= 0 ||
          size > MediaLimits.maxBytesFor(kind) ||
          storedAt is! int ||
          storedAt < 0) {
        throw StateError('Invalid media index entry');
      }
      result[key as String] = List<Object?>.from(value);
    }
    return result;
  }

  static int _size(List<Object?> row) => row[1] as int;

  @override
  Future<String> put(Uint8List bytes, MediaKind kind) async {
    checkMediaPut(bytes, kind);
    return _exclusive(() async {
      final sha = sha256Hex(bytes);
      final transaction = await _transaction([_objects, _meta], 'readwrite');
      final finished = _finished(transaction);
      // Observe transaction errors even if reading the index fails before the
      // normal `await finished` is reached.
      unawaited(finished.catchError((Object _) {}));
      try {
        final index = await _index(transaction);
        final existing = index[sha];
        if (existing == null) {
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
        } else {
          index[sha] = [
            existing[0],
            existing[1],
            DateTime.now().millisecondsSinceEpoch,
          ];
        }
        transaction
            .objectStore(_meta)
            .put(jsonEncode(index).toJS, _indexKey.toJS);
        await finished;
        return sha;
      } on Object {
        // Aborting an already-finished transaction is itself an exception.
        try {
          transaction.abort();
        } on Object {
          // It has already completed or aborted.
        }
        rethrow;
      }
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
        unawaited(finished.catchError((Object _) {}));
        try {
          final index = await _index(transaction);
          final objects = transaction.objectStore(_objects);
          final keys = await _request(objects.getAllKeys()) as JSArray<JSAny?>;
          // An object without metadata cannot contribute to quota and was
          // invisible to the old index-only collector. Reconcile both sides.
          for (final key in keys.toDart) {
            // `is JSString` is always true under dart2wasm, where every JS
            // value shares one representation type; typeof checks the JS value.
            final sha = key != null && key.typeofEquals('string')
                ? (key as JSString).toDart
                : null;
            if (sha == null || !index.containsKey(sha)) objects.delete(key);
          }
          final now = DateTime.now().millisecondsSinceEpoch;
          var freed = 0;
          for (final sha in index.keys.toList()) {
            if (referenced.contains(sha)) continue;
            final row = index[sha]!;
            final storedAt = row[2] as int;
            if (now - storedAt < minAge.inMilliseconds) continue;
            objects.delete(sha.toJS);
            freed += _size(row);
            index.remove(sha);
          }
          transaction
              .objectStore(_meta)
              .put(jsonEncode(index).toJS, _indexKey.toJS);
          await finished;
          return freed;
        } on Object {
          try {
            transaction.abort();
          } on Object {
            // It has already completed or aborted.
          }
          rethrow;
        }
      });
}
