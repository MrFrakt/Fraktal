library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'content_store_base.dart';
import 'write_queue.dart';

const _prefix = bool.fromEnvironment('fraktal.simulationOnly') ? 'fraktal.line' : 'fraktal.hmi';

ContentStore createContentStore() => _WebContentStore(
    key: '$_prefix.moduleContent.v1.v5',
    legacyKey: '$_prefix.moduleContent.v1');

/// Field notes keep their own record (HMI cluster spec §6.7).
ContentStore createFieldNotesStore() =>
    _WebContentStore(key: '$_prefix.fieldNotes.v1');

/// A browser is no cluster panel itself: nothing to remember.
ContentStore createClusterContentStore() => MemoryContentStore();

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

class _WebContentStore implements ContentStore {
  _WebContentStore({required String key, String? legacyKey})
      : _key = key,
        _legacyKey = legacyKey;

  final String _key;
  final String? _legacyKey;
  static const _databaseName = '$_prefix.content';
  static const _objectStore = 'content';

  Future<web.IDBDatabase?>? _opened;
  final WriteQueue _saving = WriteQueue();

  Future<web.IDBDatabase?> _database() {
    final existing = _opened;
    if (existing != null) return existing;
    late final Future<web.IDBDatabase?> opening;
    opening = _open(() {
      if (identical(_opened, opening)) _opened = null;
    });
    _opened = opening;
    unawaited(opening.then<void>((_) {}, onError: (Object _, StackTrace __) {
      if (identical(_opened, opening)) _opened = null;
    }));
    return opening;
  }

  Future<web.IDBDatabase?> _open(void Function() forget) async {
    final web.IDBFactory factory;
    try {
      factory = web.window.indexedDB;
    } on Object {
      return null;
    }
    final request = factory.open(_databaseName, 1);
    request.onupgradeneeded = ((web.Event _) {
      final database = request.result as web.IDBDatabase;
      if (!database.objectStoreNames.contains(_objectStore)) {
        database.createObjectStore(_objectStore);
      }
    }).toJS;
    final database =
        await _request(request, blockedFails: true) as web.IDBDatabase;
    database.onversionchange = ((web.Event _) {
      database.close();
      forget();
    }).toJS;
    database.onclose = ((web.Event _) => forget()).toJS;
    return database;
  }

  @override
  Future<Map<String, Object?>> load() async {
    web.IDBDatabase? database;
    try {
      database = await _database();
    } on Object {
      // Local storage can still be available.
    }
    final legacyKey = _legacyKey;
    for (final key in [_key, if (legacyKey != null) legacyKey]) {
      // Each source is read on its own, so an unreadable or corrupt
      // IndexedDB entry still falls back to this key's localStorage copy
      // before the previous key is tried.
      if (database != null) {
        try {
          final transaction = database
              .transaction([_objectStore.toJS].toJS, 'readonly');
          final stored = await _request(
              transaction.objectStore(_objectStore).get(key.toJS));
          final value = _decode(stored == null ? null : (stored as JSString).toDart);
          if (value != null) return value;
        } on Object {
          // Fall back to localStorage for this key.
        }
      }
      try {
        final value = _decode(web.window.localStorage.getItem(key));
        if (value != null) return value;
      } on Object {
        // Try the previous key without rewriting it.
      }
    }
    return {};
  }

  @override
  Future<void> save(Map<String, Object?> value) {
    final encoded = jsonEncode(value);
    return _saving.run(() => _save(encoded));
  }

  static Map<String, Object?>? _decode(String? raw) {
    final value = raw == null ? null : jsonDecode(raw);
    return value is Map ? Map<String, Object?>.from(value) : null;
  }

  /// localStorage is a fallback only when IndexedDB is unavailable. A
  /// failed IndexedDB write is reported, never diverted: load() reads
  /// IndexedDB first, so a localStorage copy written beside an older
  /// IndexedDB entry would be shadowed and silently lost on reload.
  Future<void> _save(String encoded) async {
    web.IDBDatabase? database;
    try {
      database = await _database();
    } on Object {
      database = null;
    }
    if (database == null) {
      web.window.localStorage.setItem(_key, encoded);
      return;
    }
    final transaction =
        database.transaction([_objectStore.toJS].toJS, 'readwrite');
    final finished = _finished(transaction);
    unawaited(finished.catchError((Object _) {}));
    transaction.objectStore(_objectStore).put(encoded.toJS, _key.toJS);
    await finished;
    try {
      web.window.localStorage.removeItem(_key);
    } on Object {
      // IndexedDB is authoritative. An unavailable localStorage cleanup
      // must not turn a durable save into a reported failure.
    }
  }
}
