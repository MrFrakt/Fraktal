/// Field notes between two holders (cluster spec §6.7): compare one hash, then
/// one hash per entry, then move only what differs, both ways.
library;

import 'dart:convert';

import 'canonical_json.dart';
import 'field_notes.dart';
import 'hmi_panel.dart';
import 'peer_runtime.dart';

/// Who keeps the notes: a panel, or the gateway for its browsers.
abstract class NotesHolder {
  /// Equal on two holders exactly when their notes are.
  String get syncHash;

  /// Entry id to content hash.
  Map<String, String> syncIndex();
  FieldNoteEntry? entry(String id);

  /// Union with [entries]; returns how many changed anything here.
  Future<int> mergeRemote(List<FieldNoteEntry> entries);
}

bool _expired(FieldNoteEntry entry, DateTime now) {
  final deleted = entry.deletedAtUtc;
  return deleted != null &&
      now.toUtc().difference(deleted) >= FieldNotesBook.defaultRetention;
}

final Expando<String> _entryHash = Expando();

/// Entry id to content hash, of everything the cluster should hold. A
/// deletion past its retention is left out, so holders that purge at different
/// times do not hand it back to each other.
Map<String, String> notesIndexOf(FieldNotesBook book, DateTime now) => {
      for (final entry in book.entries)
        if (!_expired(entry, now))
          entry.id: _entryHash[entry] ??= canonicalHash(entry.toJson()),
    };

/// Those of [entries] that would change anything in [book].
List<FieldNoteEntry> notesNewTo(
    FieldNotesBook book, List<FieldNoteEntry> entries, DateTime now) {
  final incoming = [
    for (final entry in entries)
      if (!_expired(entry, now)) entry,
  ];
  if (incoming.isEmpty) return incoming;
  final before = notesIndexOf(book, now);
  final trial = FieldNotesBook(book.entries)..merge(FieldNotesBook(incoming));
  return [
    for (final entry in incoming)
      if (trial[entry.id] case final merged?
          when canonicalHash(merged.toJson()) != before[entry.id])
        entry,
  ];
}

typedef PeerRequester = Future<ClusterReply> Function(
    HmiPanel peer, String method, String target,
    {Object? json});

class NotesExchange {
  final NotesHolder notes;
  final PeerRequester request;

  /// One message stays well below the peer service's body limit.
  final int maxBatchBytes;
  static const int maxIdsPerRead = 500;

  NotesExchange(this.notes, this.request,
      {this.maxBatchBytes = 6 * 1024 * 1024});

  // --- serving -------------------------------------------------------------

  Future<ClusterReply> serve(ClusterRequest request) async {
    final operation = request.uri.path.split('/notes').last;
    if (request.method == 'GET' && operation.isEmpty) {
      final hash = notes.syncHash;
      return ClusterReply(200, {
        'hash': hash,
        if (request.uri.queryParameters['have'] != hash)
          'index': notes.syncIndex(),
      });
    }
    if (request.method != 'POST') return const ClusterReply(405, null);
    final Object? body;
    try {
      body = jsonDecode(utf8.decode(request.body));
    } on FormatException {
      return const ClusterReply(400, {'error': 'peer.malformed'});
    }
    if (body is! Map) return const ClusterReply(400, {'error': 'peer.malformed'});
    if (operation == '/read') {
      final ids = body['ids'];
      if (ids is! List || ids.length > maxIdsPerRead) {
        return const ClusterReply(400, {'error': 'peer.malformed'});
      }
      final entries = [
        for (final id in ids)
          if (notes.entry(id is String ? id : '') case final entry?) entry,
      ];
      // At least one, then as many as fit; the caller asks again for the rest.
      return ClusterReply(200, {'entries': _batches(entries).firstOrNull ?? []});
    }
    if (operation.isEmpty) {
      final accepted = await notes.mergeRemote(entriesOf(body['entries']));
      return ClusterReply(200, {'accepted': accepted});
    }
    return const ClusterReply(404, {'error': 'peer.unknownRoute'});
  }

  // --- asking --------------------------------------------------------------

  /// The well-formed entries of a message.
  static List<FieldNoteEntry> entriesOf(Object? raw) => [
        if (raw is List)
          for (final item in raw)
            if (FieldNoteEntry.fromJson(item) case final entry?) entry,
      ];

  List<List<Object?>> _batches(Iterable<FieldNoteEntry> entries) {
    final batches = <List<Object?>>[];
    var size = 0;
    for (final entry in entries) {
      final json = entry.toJson();
      final bytes = utf8.encode(jsonEncode(json)).length;
      if (batches.isEmpty || size + bytes > maxBatchBytes) {
        batches.add([]);
        size = 0;
      }
      batches.last.add(json);
      size += bytes;
    }
    return batches;
  }

  /// Brings this panel and [peer] to the same notes, both ways.
  Future<void> syncWith(HmiPanel peer) async {
    final answer = await request(
        peer, 'GET', '/notes?have=${notes.syncHash}');
    if (answer.status != 200) return;
    final body = answer.json;
    final index = body is Map ? body['index'] : null;
    if (index is! Map) return; // the same notes
    final mine = notes.syncIndex();
    var wanted = [
      for (final MapEntry(:key, :value) in index.entries)
        if (key is String && mine[key] != value) key,
    ];
    while (wanted.isNotEmpty) {
      final asked = wanted.take(maxIdsPerRead).toList();
      final read = await request(
          peer, 'POST', '/notes/read', json: {'ids': asked});
      final json = read.json;
      final raw = json is Map ? json['entries'] : null;
      if (read.status != 200 || raw is! List || raw.isEmpty) break;
      await notes.mergeRemote(entriesOf(raw));
      final got = {for (final item in raw) if (item is Map) item['id']};
      final rest = [for (final id in wanted) if (!got.contains(id)) id];
      if (rest.length == wanted.length) break;
      wanted = rest;
    }
    final missingThere = [
      for (final MapEntry(:key, :value) in notes.syncIndex().entries)
        if (index[key] != value) notes.entry(key)!,
    ];
    await send(peer, missingThere);
  }

  Future<void> send(HmiPanel peer, Iterable<FieldNoteEntry> entries) async {
    for (final batch in _batches(entries)) {
      final answer = await request(
          peer, 'POST', '/notes', json: {'entries': batch});
      if (answer.status != 200) return;
    }
  }
}
