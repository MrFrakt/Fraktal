/// The panel's field notes (HMI cluster spec §6, §7): the notes book, its own
/// store, and the shared media store.
///
/// Saving a note is not a layout publish (§6.7): it writes only the notes
/// file and the media store, creates no layout revision and never touches an
/// ADMIN's draft.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:fraktal_cluster/fraktal_cluster.dart'
    show NotesHolder, notesIndexOf, notesNewTo;

import '../content/canonical_json.dart';
import '../content/content_store.dart';
import '../content/field_notes.dart';
import '../content/media_store.dart';
import '../content/photo_annotations.dart';
import '../content/photo_encode.dart';
import '../diagnostics/hmi_log.dart';
import '../domain/types.dart' show AccessLevel, AccessSession, AlarmEvent;
import '../localization/reason_catalog.g.dart'
    show isCommissioningGateReason;
import '../content/write_queue.dart';

/// Who wrote a revision. The level is the one the writer had at the time.
/// What tells one fault event from another that shares its reason on the
/// same module. Each commissioning gate is its own event under one reason
/// (Core §7.5), told apart only by its description key, so a gate's notes
/// are filed under it. Every other fault is one event per reason and module,
/// and keeps the key it always had.
String faultNoteDetail(AlarmEvent e) =>
    isCommissioningGateReason(e.reasonCode) ? e.description : '';

class NoteAuthor {
  const NoteAuthor(this.user, this.level);

  NoteAuthor.of(AccessSession session) : this(session.user, session.level);

  final String user;
  final AccessLevel level;
}

class FieldNotesController extends ChangeNotifier implements NotesHolder {
  FieldNotesController({
    ContentStore? store,
    MediaStore Function(int quotaBytes)? mediaFactory,
    DateTime Function()? clock,
  })  : _store = store ?? MemoryContentStore(),
        _mediaFactory = mediaFactory ??
            ((quota) => MemoryMediaStore(quotaBytes: quota)),
        _clock = clock ?? DateTime.now;

  /// The production wiring: the notes file and the platform media store.
  factory FieldNotesController.platform() => FieldNotesController(
        store: createFieldNotesStore(),
        mediaFactory: (quota) => createMediaStore(quotaBytes: quota),
      );

  final ContentStore _store;
  final MediaStore Function(int quotaBytes) _mediaFactory;
  final DateTime Function() _clock;

  FieldNotesBook _book = FieldNotesBook();
  MediaStore? _media;
  int _quotaBytes = MediaLimits.defaultQuotaBytes;
  String _panelId = 'unconfigured';
  bool _captureEnabled = false;
  final WriteQueue _writes = WriteQueue();
  final WriteQueue _mutations = WriteQueue();

  FieldNotesBook get book => _book;
  String get panelId => _panelId;
  int get quotaBytes => _quotaBytes;

  /// This panel may open its camera (cluster spec §2). Viewing notes never
  /// needs it.
  bool get captureEnabled => _captureEnabled;

  MediaStore get media => _media ??= _mediaFactory(_quotaBytes);

  /// Applies the panel-local settings. Called once the settings are read,
  /// before the shell opens, and again when an ADMIN changes them.
  void configure({
    required String panelId,
    required int quotaBytes,
    required bool captureEnabled,
  }) {
    if (panelId.isNotEmpty) _panelId = panelId;
    if (quotaBytes != _quotaBytes) {
      _quotaBytes = quotaBytes;
      // The same store, a new limit: dropping it would wipe an in-memory
      // store and leak a browser store's open database.
      _media?.quotaBytes = quotaBytes;
    }
    _captureEnabled = captureEnabled;
    notifyListeners();
  }

  set captureEnabled(bool value) {
    if (value == _captureEnabled) return;
    _captureEnabled = value;
    notifyListeners();
  }

  /// Reads the stored book and purges tombstones past their retention.
  Future<void> load() async {
    try {
      _book = FieldNotesBook.fromJson(await _store.load());
    } on Object catch (error) {
      hmiLog('field notes: store unreadable ($error); starting empty');
      _book = FieldNotesBook();
    }
    final purged = _book.purge(nowUtc: _clock().toUtc());
    if (purged > 0) await _persist();
    notifyListeners();
    // Media no note references any more: replaced drawings, purged
    // tombstones, writes a crash left half done (§6.4). Off the start path.
    unawaited(_collectQuietly());
  }

  Future<void> _collectQuietly() async {
    try {
      final freed = await collectMedia();
      if (freed > 0) hmiLog('field notes: media collection freed $freed B');
    } on Object catch (error) {
      hmiLog('field notes: media collection failed ($error)');
    }
  }

  // --- queries ---------------------------------------------------------------

  /// Notes for one fault: those written for this module and reason, then
  /// those written for every module of its type (§6.1).
  List<FieldNoteEntry> forFault({
    required String sourcePath,
    required int reasonCode,
    String typeKey = '',
    String detail = '',
  }) {
    if (sourcePath.isEmpty) return const [];
    try {
      return [
        ..._book.entriesFor(
            FieldNoteScope.faultInstance(sourcePath, reasonCode, detail)),
        if (FieldNoteScope.typeScopeAvailable(typeKey, reasonCode))
          ..._book.entriesFor(
              FieldNoteScope.faultType(typeKey, reasonCode, detail)),
      ];
    } on ArgumentError {
      return const [];
    }
  }

  List<FieldNoteEntry> forEvent(AlarmEvent e, {String typeKey = ''}) =>
      forFault(
          sourcePath: e.sourcePath,
          reasonCode: e.reasonCode,
          typeKey: typeKey,
          detail: faultNoteDetail(e));

  /// Every live fault note that applies to a module, newest first: its own
  /// instance notes and its type's notes.
  List<FieldNoteEntry> forModule(String path, {String typeKey = ''}) {
    final result = [
      for (final e in _book.entries)
        if (!e.deleted &&
            ((e.scope.kind == FieldNoteScopeKind.faultInstance &&
                    e.subject.sourcePath == path) ||
                (typeKey.isNotEmpty &&
                    e.scope.kind == FieldNoteScopeKind.faultType &&
                    e.subject.typeKey == typeKey)))
          e
    ]..sort((a, b) => b.createdAtUtc.compareTo(a.createdAtUtc));
    return result;
  }

  /// Notes for one guidance step on one module's guidance tab (§7).
  List<FieldNoteEntry> forGuidanceStep(
      String modulePath, String tabId, String stepMatchKey) {
    if (!FieldNoteScope.isStepMatchKey(stepMatchKey)) return const [];
    try {
      return _book.entriesFor(
          FieldNoteScope.guidanceStep(modulePath, tabId, stepMatchKey));
    } on ArgumentError {
      return const [];
    }
  }

  /// Authors edit their own entries; anyone else needs ENGINEER (§6.2).
  bool mayEdit(FieldNoteEntry entry, AccessSession session) =>
      session.level.index >= AccessLevel.engineer.index ||
      (session.user.isNotEmpty &&
          entry.createdBy == session.user &&
          session.level != AccessLevel.none);

  // --- writes ----------------------------------------------------------------

  Future<FieldNoteEntry> addText({
    required FieldNoteScope scope,
    required FieldNoteSubject subject,
    required NoteAuthor author,
    required String text,
  }) =>
      _add(
          scope: scope,
          subject: subject,
          author: author,
          kind: FieldNoteEntryKind.text,
          text: text.trim());

  /// Stores an edited photo: the redacted base (when a drawing sits on it)
  /// and the flattened photo everyone sees.
  Future<FieldNoteEntry> addPhoto({
    required FieldNoteScope scope,
    required FieldNoteSubject subject,
    required NoteAuthor author,
    required EncodedPhoto flattened,
    EncodedPhoto? base,
    AnnotationLayer? drawing,
    String text = '',
  }) async {
    final shown = await _putPhoto(flattened);
    MediaRef? baseRef;
    AnnotationLayer? layer;
    if (base != null && drawing != null && !drawing.isEmpty) {
      baseRef = await _putPhoto(base);
      layer = drawing;
    }
    return _add(
        scope: scope,
        subject: subject,
        author: author,
        kind: FieldNoteEntryKind.photo,
        text: text.trim(),
        media: shown,
        baseMedia: baseRef,
        drawing: layer);
  }

  Future<FieldNoteEntry> addVideo({
    required FieldNoteScope scope,
    required FieldNoteSubject subject,
    required NoteAuthor author,
    required Uint8List mp4,
    required int durationMs,
    int width = 0,
    int height = 0,
    Uint8List? thumbnail,
    String text = '',
  }) async {
    if (thumbnail != null &&
        thumbnail.length > MediaLimits.maxThumbnailBytes) {
      throw ArgumentError('video thumbnail over '
          '${MediaLimits.maxThumbnailBytes} B');
    }
    final sha = await media.put(mp4, MediaKind.video);
    final ref = MediaRef(
      sha256: sha,
      kind: MediaKind.video,
      byteSize: mp4.length,
      width: width,
      height: height,
      durationMs: durationMs.clamp(0, MediaLimits.maxVideoDurationMs),
      thumbnail: thumbnail,
    );
    return _add(
        scope: scope,
        subject: subject,
        author: author,
        kind: FieldNoteEntryKind.video,
        text: text.trim(),
        media: ref);
  }

  /// Replaces the text of an entry; a photo or video entry keeps its media.
  Future<FieldNoteEntry> editText(
      String id, String text, NoteAuthor author) =>
      _commitEntry(() {
        final current = _book[id];
        if (current == null || current.deleted) {
          throw StateError('no such note $id');
        }
        return _book.edit(
          id,
          panelId: _panelId,
          author: author.user,
          level: author.level,
          nowUtc: _clock().toUtc(),
          text: text.trim(),
          media: current.current.media,
          baseMedia: current.current.baseMedia,
          drawing: current.current.drawing,
        );
      });

  /// Replaces the drawing of a photo entry: a new flattened photo over the
  /// same redacted base.
  Future<FieldNoteEntry> editDrawing(String id, NoteAuthor author,
      {required EncodedPhoto flattened,
      required AnnotationLayer drawing}) async {
    final current = _book[id];
    final base = current?.current.baseMedia ?? current?.current.media;
    if (current == null ||
        current.deleted ||
        current.kind != FieldNoteEntryKind.photo ||
        base == null) {
      throw StateError('no such photo note $id');
    }
    final shown = await _putPhoto(flattened);
    return _commitEntry(() {
      // The upload yields to the event loop. Re-read the note so a delete or a
      // concurrent text edit cannot be overwritten by this older operation.
      final latest = _book[id];
      final latestBase = latest?.current.baseMedia ?? latest?.current.media;
      if (latest == null ||
          latest.deleted ||
          latest.kind != FieldNoteEntryKind.photo ||
          latestBase == null) {
        throw StateError('no such photo note $id');
      }
      return _book.edit(
        id,
        panelId: _panelId,
        author: author.user,
        level: author.level,
        nowUtc: _clock().toUtc(),
        text: latest.current.text,
        media: shown,
        baseMedia: drawing.isEmpty ? null : latestBase,
        drawing: drawing.isEmpty ? null : drawing,
      );
    });
  }

  Future<void> delete(String id, NoteAuthor by) async {
    await _commit(() => _book.delete(id,
        by: by.user.isEmpty ? by.level.name : by.user,
        nowUtc: _clock().toUtc()));
    final deleted = _book[id];
    if (deleted != null) onSaved?.call(deleted);
  }

  Future<Uint8List?> readMedia(MediaRef ref) async =>
      await media.read(ref.sha256) ?? await fetchMissing?.call(ref);

  // --- cluster (§6.7) --------------------------------------------------------

  /// Called with each entry this panel wrote, once it is saved.
  void Function(FieldNoteEntry entry)? onSaved;

  /// Finds a media object this panel does not hold.
  Future<Uint8List?> Function(MediaRef ref)? fetchMissing;

  @override
  Map<String, String> syncIndex() => notesIndexOf(_book, _clock());

  @override
  FieldNoteEntry? entry(String id) => _book[id];

  @override
  String get syncHash => canonicalHash(syncIndex());

  /// Union with [entries] of another panel. Returns how many changed anything
  /// here. Not announced through [onSaved]: a received note is never re-sent.
  @override
  Future<int> mergeRemote(List<FieldNoteEntry> entries) async {
    final fresh = notesNewTo(_book, entries, _clock());
    if (fresh.isEmpty) return 0;
    await _commit(() => _book.merge(FieldNotesBook(fresh)));
    return fresh.length;
  }

  /// Frees media nothing references any more (§6.4).
  Future<int> collectMedia({Set<String> alsoReferenced = const {}}) =>
      media.collect({..._book.referencedMedia(), ...alsoReferenced});

  Future<MediaRef> _putPhoto(EncodedPhoto photo) async {
    final sha = await media.put(photo.jpeg, MediaKind.photo);
    return MediaRef(
      sha256: sha,
      kind: MediaKind.photo,
      byteSize: photo.jpeg.length,
      width: photo.width,
      height: photo.height,
      thumbnail: photo.thumbnail.length <= MediaLimits.maxThumbnailBytes
          ? photo.thumbnail
          : null,
    );
  }

  Future<FieldNoteEntry> _add({
    required FieldNoteScope scope,
    required FieldNoteSubject subject,
    required NoteAuthor author,
    required FieldNoteEntryKind kind,
    String text = '',
    MediaRef? media,
    MediaRef? baseMedia,
    AnnotationLayer? drawing,
  }) async {
    final entry = await _commitEntry(() => _book.add(
          scope: scope,
          subject: subject,
          kind: kind,
          panelId: _panelId,
          author: author.user,
          level: author.level,
          nowUtc: _clock().toUtc(),
          text: text,
          media: media,
          baseMedia: baseMedia,
          drawing: drawing,
        ));
    hmiLog('field note ${entry.id} added: ${kind.name} on ${scope.key} '
        'by ${author.user.isEmpty ? author.level.name : author.user}');
    return entry;
  }

  Future<FieldNoteEntry> _commitEntry(FieldNoteEntry Function() mutation) async {
    final entry = await _commit(mutation);
    onSaved?.call(entry);
    return entry;
  }

  /// Serializes the mutation as well as its save. Otherwise an older failed
  /// save could roll back a newer in-memory edit while that edit is in flight.
  Future<T> _commit<T>(T Function() mutation) {
    return _mutations.run(() async {
      // The book mutates in place, so the rollback point is a copy.
      final previous = FieldNotesBook(_book.entries);
      final T result;
      try {
        result = mutation();
        await _persist();
      } on Object {
        _book = previous;
        rethrow;
      }
      notifyListeners();
      return result;
    });
  }

  /// Writes run one at a time, so two quick saves cannot interleave.
  Future<void> _persist() {
    final snapshot = _book.toJson();
    return _writes.run(() => _store.save(snapshot));
  }
}
