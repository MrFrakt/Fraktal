/// Field notes between cluster panels (cluster spec §6.7).
///
/// Notes merge as a union, so there is never a conflict to ask about: a saved
/// note is sent to every panel at once, and each heartbeat compares one hash
/// per panel to catch up on whatever a panel missed. No clock takes part: what
/// differs is found by content, entry by entry.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:fraktal_cluster/fraktal_cluster.dart' show NotesExchange;

import '../content/field_notes.dart';
import '../content/media_store.dart';
import 'cluster_controller.dart';
import 'field_notes_controller.dart';

class NotesSync {
  final ClusterController cluster;
  final FieldNotesController notes;

  final NotesExchange _exchange;

  NotesSync(this.cluster, this.notes, {int maxBatchBytes = 6 * 1024 * 1024})
      : _exchange = NotesExchange(notes, cluster.request,
            maxBatchBytes: maxBatchBytes) {
    cluster
      ..addRoute('/notes', _exchange.serve)
      ..addMedia(notes.media.read)
      ..addSync(_exchange.syncWith)
      ..notesHash = (() => notes.syncHash);
    notes
      ..onSaved = _push
      ..fetchMissing = _fetchMedia;
  }

  /// A note was saved here. A panel that does not get it now catches up at a
  /// later heartbeat.
  void _push(FieldNoteEntry entry) {
    unawaited(cluster.forEachPeer((peer) => _exchange.send(peer, [entry])));
  }

  final Map<String, Future<Uint8List?>> _fetching = {};

  /// Media is fetched when somebody opens it, from the first panel that has
  /// it, and kept. Bytes that are not what the note names are refused.
  Future<Uint8List?> _fetchMedia(MediaRef ref) =>
      _fetching[ref.sha256] ??= _fetchFrom(ref);

  Future<Uint8List?> _fetchFrom(MediaRef ref) async {
    // Lets the caller file this future before it can end.
    await null;
    try {
      final bytes = await cluster.findMedia(ref.sha256,
          maxBytes: MediaLimits.maxBytesFor(ref.kind));
      if (bytes == null) return null;
      try {
        await notes.media.put(bytes, ref.kind);
      } on Object {
        // Full or unwritable store: still show it now.
      }
      return bytes;
    } finally {
      unawaited(_fetching.remove(ref.sha256));
    }
  }
}
