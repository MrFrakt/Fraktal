/// Field notes on faults and guidance steps (HMI cluster spec §6, §7).
///
/// Notes are field knowledge written while the machine runs, so they live in
/// their own store, apart from the ADMIN-authored customization (§6.7):
/// saving one creates no layout revision and never touches a draft.
///
/// The model is built so that two panels can never conflict over notes:
/// an entry is immutable apart from appended revisions, a revision is keyed
/// by `(revision number, panel)`, and a deletion is a tombstone. Merging two
/// books is a deterministic union: the same result, byte for byte, whichever
/// side runs it, and never larger than what a reload accepts.
///
/// Every rule is written once and applied on both paths: what [FieldNotesBook]
/// writes is exactly what its reader accepts, so nothing saved can silently
/// disappear on the next start.
library;

import 'dart:convert';

import '../domain/types.dart' show AccessLevel;
import 'ids.dart';
import 'media_store_base.dart';
import 'photo_annotations.dart';

/// Length bounds shared by the writer and the reader.
abstract final class FieldNoteLimits {
  static const int maxPathLength = 400;
  static const int maxStepNameLength = 200;
  static const int maxIdLength = 64;
  static const int maxKeyLength = 1100;
}

bool _boundedText(Object? value, int maxLength, {bool allowEmpty = true}) =>
    value is String &&
    value.length <= maxLength &&
    (allowEmpty || value.isNotEmpty);

/// What a note is attached to (§6.1, §7).
enum FieldNoteScopeKind { faultInstance, faultType, guidanceStep }

/// The key a note is stored and found under. Build one with the factories,
/// which enforce the spec's rules; [key] is the stable string form, and
/// [fromJson] re-parses it through the same factories.
class FieldNoteScope {
  const FieldNoteScope._(this.kind, this.key);

  final FieldNoteScopeKind kind;
  final String key;

  static void _checkReason(int reasonCode) {
    if (reasonCode < -0x80000000 || reasonCode > 0xffffffff) {
      throw ArgumentError.value(reasonCode, 'reasonCode', '32-bit reason code');
    }
  }

  /// That fault on that module only: `sourcePath` + `reasonCode`.
  ///
  /// [detail] tells apart events that share one reason on one module, which
  /// a reason code alone cannot: each commissioning gate is its own event
  /// under reason 2030 (Core §7.5). Empty for every other fault, so their
  /// keys are unchanged. See [faultNoteDetail].
  factory FieldNoteScope.faultInstance(String sourcePath, int reasonCode,
      [String detail = '']) {
    _checkPath(sourcePath, 'sourcePath');
    _checkReason(reasonCode);
    _checkDetail(sourcePath, detail);
    return FieldNoteScope._(FieldNoteScopeKind.faultInstance,
        'fault:$reasonCode@$sourcePath${_detailSuffix(detail)}');
  }

  /// That fault on every module of a published type. Only offered when the
  /// type key is known and the fault has a registered reason (§6.1).
  factory FieldNoteScope.faultType(String typeKey, int reasonCode,
      [String detail = '']) {
    if (!typeScopeAvailable(typeKey, reasonCode)) {
      throw ArgumentError('type scope needs a typeKey and a reasonCode');
    }
    _checkPath(typeKey, 'typeKey');
    _checkReason(reasonCode);
    _checkDetail(typeKey, detail);
    return FieldNoteScope._(FieldNoteScopeKind.faultType,
        'faultType:$reasonCode@$typeKey${_detailSuffix(detail)}');
  }

  static String _detailSuffix(String detail) =>
      detail.isEmpty ? '' : '#$detail';

  /// `#` separates the detail, so neither part may hold one.
  static void _checkDetail(String path, String detail) {
    if (path.contains('#') ||
        detail.contains('#') ||
        path.contains('\n') ||
        path.contains('\r') ||
        detail.contains('\n') ||
        detail.contains('\r')) {
      throw ArgumentError('invalid fault key separator or line break');
    }
    if (detail.length > FieldNoteLimits.maxPathLength) {
      throw ArgumentError('detail over ${FieldNoteLimits.maxPathLength} '
          'characters');
    }
  }

  /// A guidance step: the module whose guidance tab is shown, the tab, and
  /// the step that was actually active (§7). Never the `*` wildcard; `|`
  /// separates the parts, so it is refused inside them.
  factory FieldNoteScope.guidanceStep(
      String modulePath, String tabId, String stepMatchKey) {
    _checkPath(modulePath, 'modulePath');
    _checkPath(tabId, 'tabId');
    if (modulePath.contains('|') || tabId.contains('|')) {
      throw ArgumentError('| is the guidance key separator');
    }
    if (!isStepMatchKey(stepMatchKey)) {
      throw ArgumentError('step match key must be no:<n> or name:<step>');
    }
    return FieldNoteScope._(FieldNoteScopeKind.guidanceStep,
        'guidance:$modulePath|$tabId|$stepMatchKey');
  }

  static void _checkPath(String value, String name) {
    if (!_boundedText(value, FieldNoteLimits.maxPathLength,
        allowEmpty: false)) {
      throw ArgumentError('$name empty or over '
          '${FieldNoteLimits.maxPathLength} characters');
    }
  }

  static bool typeScopeAvailable(String typeKey, int reasonCode) =>
      typeKey.isNotEmpty && reasonCode != 0;

  static String stepNoKey(int stepNo) => 'no:$stepNo';
  static String stepNameKey(String stepName) => 'name:$stepName';

  /// Canonical decimal: no sign, no leading zero, no hex, no blanks.
  static final RegExp _stepNo = RegExp(r'^no:(0|[1-9][0-9]{0,9})$');

  static bool isStepMatchKey(String key) {
    if (key.startsWith('no:')) return _stepNo.hasMatch(key);
    if (!key.startsWith('name:')) return false;
    final name = key.substring(5);
    return name.isNotEmpty &&
        name.length <= FieldNoteLimits.maxStepNameLength &&
        name.trim() == name &&
        name != '*' &&
        !name.contains('|');
  }

  static final RegExp _faultKey =
      RegExp(r'^(fault|faultType):(-?[0-9]+)@([^#]+)(?:#([^#]+))?$');

  /// Rebuilds a stored scope through the factories, so a key the writer
  /// would refuse is refused on read too.
  static FieldNoteScope? fromJson(Object? value) {
    if (value is! Map) return null;
    final kind = value['kind'];
    final key = value['key'];
    if (!_boundedText(key, FieldNoteLimits.maxKeyLength, allowEmpty: false)) {
      return null;
    }
    final text = key as String;
    try {
      final FieldNoteScope scope;
      if (kind == FieldNoteScopeKind.guidanceStep.name) {
        if (!text.startsWith('guidance:')) return null;
        final parts = text.substring(9).split('|');
        if (parts.length != 3) return null;
        scope = FieldNoteScope.guidanceStep(parts[0], parts[1], parts[2]);
      } else {
        final match = _faultKey.firstMatch(text);
        if (match == null) return null;
        final code = int.tryParse(match.group(2)!);
        if (code == null || code < -0x80000000 || code > 0xffffffff) {
          return null;
        }
        if (kind == FieldNoteScopeKind.faultInstance.name &&
            match.group(1) == 'fault') {
          scope = FieldNoteScope.faultInstance(
              match.group(3)!, code, match.group(4) ?? '');
        } else if (kind == FieldNoteScopeKind.faultType.name &&
            match.group(1) == 'faultType') {
          scope = FieldNoteScope.faultType(
              match.group(3)!, code, match.group(4) ?? '');
        } else {
          return null;
        }
      }
      // Rejects non-canonical spellings such as a leading zero in the code.
      return scope.key == text ? scope : null;
    } on ArgumentError {
      return null;
    }
  }

  Map<String, Object?> toJson() => {'kind': kind.name, 'key': key};

  @override
  bool operator ==(Object other) =>
      other is FieldNoteScope && other.kind == kind && other.key == key;

  @override
  int get hashCode => Object.hash(kind, key);
}

/// What the note was about when it was written (§6.1): kept so alarm history
/// still shows notes for a module renamed or removed since.
class FieldNoteSubject {
  const FieldNoteSubject(
      {required this.sourcePath, this.typeKey = '', this.displayName = ''});

  final String sourcePath;
  final String typeKey;
  final String displayName;

  bool get isValid =>
      _boundedText(sourcePath, FieldNoteLimits.maxPathLength,
          allowEmpty: false) &&
      _boundedText(typeKey, FieldNoteLimits.maxPathLength) &&
      _boundedText(displayName, FieldNoteLimits.maxPathLength);

  Map<String, Object?> toJson() => {
        'sourcePath': sourcePath,
        if (typeKey.isNotEmpty) 'typeKey': typeKey,
        if (displayName.isNotEmpty) 'displayName': displayName,
      };

  static FieldNoteSubject? fromJson(Object? value) {
    if (value is! Map) return null;
    final source = value['sourcePath'];
    final type = value['typeKey'] ?? '';
    final name = value['displayName'] ?? '';
    if (source is! String || type is! String || name is! String) return null;
    final subject =
        FieldNoteSubject(sourcePath: source, typeKey: type, displayName: name);
    return subject.isValid ? subject : null;
  }
}

enum FieldNoteEntryKind { text, photo, video }

/// One version of an entry's content.
class FieldNoteRevision {
  const FieldNoteRevision({
    required this.revision,
    required this.editedAtUtc,
    required this.panelId,
    required this.author,
    required this.level,
    this.text = '',
    this.media,
    this.baseMedia,
    this.drawing,
  });

  final int revision;
  final DateTime editedAtUtc;
  final String panelId;
  final String author;
  final AccessLevel level;
  final String text;
  final MediaRef? media;

  /// For an edited photo (spec §6.5): the redacted base the drawing sits on.
  /// [media] is then the flattened rendering shown to everyone; re-editing
  /// starts from this base and [drawing], never from the original capture,
  /// which was never stored.
  final MediaRef? baseMedia;

  /// The editable drawing over [baseMedia]; present only with it.
  final AnnotationLayer? drawing;

  /// Identity inside an entry: two panels writing "revision 2" at once both
  /// keep theirs.
  String get identity => '$revision@$panelId';

  /// The same rules for a revision being written and one being read.
  bool get isValid =>
      revision >= 1 &&
      revision <= 0x7fffffff &&
      _boundedText(panelId, FieldNoteLimits.maxIdLength, allowEmpty: false) &&
      _boundedText(author, FieldNoteLimits.maxIdLength) &&
      _boundedText(text, FieldNotesBook.maxTextLength) &&
      (media == null || MediaRef.fromJson(media!.toJson()) != null) &&
      (baseMedia == null ||
          (media?.kind == MediaKind.photo &&
              baseMedia!.kind == MediaKind.photo &&
              MediaRef.fromJson(baseMedia!.toJson()) != null)) &&
      (drawing == null || (baseMedia != null && drawing!.isValid));

  Map<String, Object?> toJson() => {
        'revision': revision,
        'editedAtUtc': editedAtUtc.toUtc().toIso8601String(),
        'panelId': panelId,
        'author': author,
        'level': level.name,
        if (text.isNotEmpty) 'text': text,
        if (media != null) 'media': media!.toJson(),
        if (baseMedia != null) 'baseMedia': baseMedia!.toJson(),
        if (drawing != null) 'drawing': drawing!.toJson(),
      };

  static FieldNoteRevision? fromJson(Object? value) {
    if (value is! Map) return null;
    final revision = value['revision'];
    final edited = DateTime.tryParse('${value['editedAtUtc']}');
    final panel = value['panelId'];
    final author = value['author'];
    final text = value['text'] ?? '';
    AccessLevel? level;
    for (final candidate in AccessLevel.values) {
      if (candidate.name == value['level']) level = candidate;
    }
    if (revision is! int ||
        edited == null ||
        panel is! String ||
        author is! String ||
        level == null ||
        text is! String) {
      return null;
    }
    MediaRef? media;
    if (value['media'] != null) {
      media = MediaRef.fromJson(value['media']);
      if (media == null) return null;
    }
    MediaRef? baseMedia;
    if (value['baseMedia'] != null) {
      baseMedia = MediaRef.fromJson(value['baseMedia']);
      if (baseMedia == null) return null;
    }
    AnnotationLayer? drawing;
    if (value['drawing'] != null) {
      drawing = AnnotationLayer.fromJson(value['drawing']);
      if (drawing == null) return null;
    }
    final parsed = FieldNoteRevision(
      revision: revision,
      editedAtUtc: edited.toUtc(),
      panelId: panel,
      author: author,
      level: level,
      text: text,
      media: media,
      baseMedia: baseMedia,
      drawing: drawing,
    );
    return parsed.isValid ? parsed : null;
  }
}

/// One note entry: text, a photo or a video, with its revision history.
class FieldNoteEntry {
  FieldNoteEntry({
    required this.id,
    required this.scope,
    required this.subject,
    required this.kind,
    required List<FieldNoteRevision> revisions,
    this.deletedAtUtc,
    this.deletedBy = '',
  }) : revisions = List.unmodifiable(_sorted(revisions)) {
    if (this.revisions.isEmpty) throw ArgumentError('entry without content');
  }

  final String id;
  final FieldNoteScope scope;
  final FieldNoteSubject subject;
  final FieldNoteEntryKind kind;

  /// Oldest first, ordered by revision number, then edit time, then panel.
  /// The number decides, not the clock: a panel whose clock is behind still
  /// writes a later revision, and every panel shows the same current one.
  final List<FieldNoteRevision> revisions;
  final DateTime? deletedAtUtc;
  final String deletedBy;

  bool get deleted => deletedAtUtc != null;
  FieldNoteRevision get current => revisions.last;
  FieldNoteRevision get first => revisions.first;
  DateTime get createdAtUtc => first.editedAtUtc;
  String get createdBy => first.author;

  static int _compare(FieldNoteRevision a, FieldNoteRevision b) {
    final byNo = a.revision.compareTo(b.revision);
    if (byNo != 0) return byNo;
    final byTime = a.editedAtUtc.compareTo(b.editedAtUtc);
    return byTime != 0 ? byTime : a.panelId.compareTo(b.panelId);
  }

  static List<FieldNoteRevision> _sorted(List<FieldNoteRevision> list) =>
      [...list]..sort(_compare);

  /// Every hash this entry references, in any revision.
  Iterable<String> get mediaHashes sync* {
    for (final r in revisions) {
      if (r.media != null) yield r.media!.sha256;
      if (r.baseMedia != null) yield r.baseMedia!.sha256;
    }
  }

  /// The parts two copies of one entry must agree on to be merged.
  String get _header => jsonEncode({
        'scope': scope.toJson(),
        'subject': subject.toJson(),
        'kind': kind.name,
        'first': first.toJson(),
      });

  /// Whether the entry as a whole satisfies every rule the writer applies.
  bool get isValid =>
      _boundedText(id, FieldNoteLimits.maxIdLength, allowEmpty: false) &&
      subject.isValid &&
      _boundedText(deletedBy, FieldNoteLimits.maxIdLength) &&
      revisions.length <= FieldNotesBook.maxRevisionsPerEntry &&
      revisions.map((r) => r.identity).toSet().length == revisions.length &&
      revisions.every((r) =>
          r.isValid && FieldNotesBook._contentError(kind, r.text, r.media) == null);

  FieldNoteEntry _with(
          {List<FieldNoteRevision>? revisions,
          DateTime? deletedAtUtc,
          String? deletedBy}) =>
      FieldNoteEntry(
        id: id,
        scope: scope,
        subject: subject,
        kind: kind,
        revisions: revisions ?? this.revisions,
        deletedAtUtc: deletedAtUtc ?? this.deletedAtUtc,
        deletedBy: deletedBy ?? this.deletedBy,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'scope': scope.toJson(),
        'subject': subject.toJson(),
        'kind': kind.name,
        'revisions': [for (final r in revisions) r.toJson()],
        if (deletedAtUtc != null)
          'deletedAtUtc': deletedAtUtc!.toUtc().toIso8601String(),
        if (deletedBy.isNotEmpty) 'deletedBy': deletedBy,
      };

  static FieldNoteEntry? fromJson(Object? value) {
    if (value is! Map) return null;
    final id = value['id'];
    final scope = FieldNoteScope.fromJson(value['scope']);
    final subject = FieldNoteSubject.fromJson(value['subject']);
    FieldNoteEntryKind? kind;
    for (final candidate in FieldNoteEntryKind.values) {
      if (candidate.name == value['kind']) kind = candidate;
    }
    final rawRevisions = value['revisions'];
    if (id is! String ||
        scope == null ||
        subject == null ||
        kind == null ||
        rawRevisions is! List ||
        rawRevisions.isEmpty ||
        rawRevisions.length > FieldNotesBook.maxRevisionsPerEntry) {
      return null;
    }
    final revisions = <FieldNoteRevision>[];
    for (final raw in rawRevisions) {
      final revision = FieldNoteRevision.fromJson(raw);
      if (revision == null) return null;
      revisions.add(revision);
    }
    DateTime? deletedAt;
    if (value['deletedAtUtc'] != null) {
      deletedAt = DateTime.tryParse('${value['deletedAtUtc']}')?.toUtc();
      if (deletedAt == null) return null;
    }
    final deletedBy = value['deletedBy'] ?? '';
    if (deletedBy is! String) return null;
    final entry = FieldNoteEntry(
      id: id,
      scope: scope,
      subject: subject,
      kind: kind,
      revisions: revisions,
      deletedAtUtc: deletedAt,
      deletedBy: deletedBy,
    );
    return entry.isValid ? entry : null;
  }
}

/// All notes of one panel, with the operations §6.7 needs.
class FieldNotesBook {
  FieldNotesBook([Iterable<FieldNoteEntry> entries = const []]) {
    for (final entry in entries) {
      final known = _entries[entry.id];
      _entries[entry.id] = known == null ? entry : _mergeEntry(known, entry);
    }
    _enforceEntryCap();
  }

  static const int schemaVersion = 1;
  static const int maxTextLength = 2000;
  static const int maxRevisionsPerEntry = 50;
  static const int maxEntries = 10000;

  /// Default retention of a deleted entry and its media (Q12).
  static const Duration defaultRetention = Duration(days: 180);

  final Map<String, FieldNoteEntry> _entries = {};

  /// Every entry, in id order.
  Iterable<FieldNoteEntry> get entries {
    final ids = _entries.keys.toList()..sort();
    return [for (final id in ids) _entries[id]!];
  }

  FieldNoteEntry? operator [](String id) => _entries[id];

  /// Live (not deleted) entries for [scope], oldest first, id breaking ties.
  List<FieldNoteEntry> entriesFor(FieldNoteScope scope) => [
        for (final e in _entries.values)
          if (!e.deleted && e.scope == scope) e
      ]..sort((a, b) {
          final byTime = a.createdAtUtc.compareTo(b.createdAtUtc);
          return byTime != 0 ? byTime : a.id.compareTo(b.id);
        });

  /// Adds a new entry and returns it.
  FieldNoteEntry add({
    required FieldNoteScope scope,
    required FieldNoteSubject subject,
    required FieldNoteEntryKind kind,
    required String panelId,
    required String author,
    required AccessLevel level,
    required DateTime nowUtc,
    String text = '',
    MediaRef? media,
    MediaRef? baseMedia,
    AnnotationLayer? drawing,
  }) {
    if (_entries.length >= maxEntries) {
      throw StateError('field notes full ($maxEntries entries)');
    }
    final entry = FieldNoteEntry(
      id: newUuidV4(),
      scope: scope,
      subject: subject,
      kind: kind,
      revisions: [
        FieldNoteRevision(
          revision: 1,
          editedAtUtc: nowUtc.toUtc(),
          panelId: panelId,
          author: author,
          level: level,
          text: text,
          media: media,
          baseMedia: baseMedia,
          drawing: drawing,
        ),
      ],
    );
    _checkWritable(entry);
    _entries[entry.id] = entry;
    return entry;
  }

  /// Appends a revision; earlier revisions stay in the entry's history, up to
  /// [maxRevisionsPerEntry] (the first and the newest are kept).
  FieldNoteEntry edit(
    String id, {
    required String panelId,
    required String author,
    required AccessLevel level,
    required DateTime nowUtc,
    String text = '',
    MediaRef? media,
    MediaRef? baseMedia,
    AnnotationLayer? drawing,
  }) {
    final entry = _entries[id];
    if (entry == null || entry.deleted) throw StateError('no such note $id');
    if (entry.current.revision >= 0x7fffffff) {
      throw StateError('note revision limit reached');
    }
    final updated = entry._with(
        revisions: _capRevisions([
      ...entry.revisions,
      FieldNoteRevision(
        revision: entry.current.revision + 1,
        editedAtUtc: nowUtc.toUtc(),
        panelId: panelId,
        author: author,
        level: level,
        text: text,
        media: media,
        baseMedia: baseMedia,
        drawing: drawing,
      ),
    ]));
    _checkWritable(updated);
    _entries[id] = updated;
    return updated;
  }

  /// Tombstones an entry. It keeps its content and media until [purge].
  void delete(String id, {required String by, required DateTime nowUtc}) {
    final entry = _entries[id];
    if (entry == null || entry.deleted) return;
    final updated = entry._with(deletedAtUtc: nowUtc.toUtc(), deletedBy: by);
    _checkWritable(updated);
    _entries[id] = updated;
  }

  /// Refuses to keep anything the reader would drop on the next start.
  static void _checkWritable(FieldNoteEntry entry) {
    for (final r in entry.revisions) {
      final error = _contentError(entry.kind, r.text, r.media);
      if (error != null) throw ArgumentError(error);
    }
    if (!entry.isValid) {
      throw ArgumentError('note fields out of bounds (panel, author, '
          'subject or media reference)');
    }
  }

  /// Union with another panel's book (§6.7). Deterministic, so
  /// `a.merge(b)` and `b.merge(a)` encode to the same bytes, and bounded by
  /// the same caps the reader applies.
  void merge(FieldNotesBook other) {
    for (final theirs in other._entries.values) {
      final mine = _entries[theirs.id];
      _entries[theirs.id] = mine == null ? theirs : _mergeEntry(mine, theirs);
    }
    _enforceEntryCap();
  }

  static FieldNoteEntry _mergeEntry(FieldNoteEntry a, FieldNoteEntry b) {
    // Two copies that disagree on what the entry IS (scope, subject, kind,
    // first revision) are not the same note: one is corrupt or forged. Keep
    // one whole, chosen by a rule both sides compute alike; never mix
    // a video revision into a text note.
    final headerA = a._header;
    final headerB = b._header;
    if (headerA != headerB) {
      return headerA.compareTo(headerB) <= 0 ? a : b;
    }
    final byIdentity = <String, FieldNoteRevision>{};
    for (final r in [...a.revisions, ...b.revisions]) {
      final known = byIdentity[r.identity];
      if (known == null ||
          jsonEncode(r.toJson()).compareTo(jsonEncode(known.toJson())) < 0) {
        byIdentity[r.identity] = r;
      }
    }
    var deletedAt = a.deletedAtUtc;
    var deletedBy = a.deletedBy;
    final other = b.deletedAtUtc;
    if (other != null &&
        (deletedAt == null ||
            other.isBefore(deletedAt) ||
            (other == deletedAt && b.deletedBy.compareTo(deletedBy) < 0))) {
      deletedAt = other;
      deletedBy = b.deletedBy;
    }
    return FieldNoteEntry(
      id: a.id,
      scope: a.scope,
      subject: a.subject,
      kind: a.kind,
      revisions: _capRevisions(byIdentity.values.toList()),
      deletedAtUtc: deletedAt,
      deletedBy: deletedBy,
    );
  }

  /// Keeps the first revision (who wrote the note) and the newest ones.
  static List<FieldNoteRevision> _capRevisions(List<FieldNoteRevision> list) {
    if (list.length <= maxRevisionsPerEntry) return list;
    final sorted = FieldNoteEntry._sorted(list);
    return [
      sorted.first,
      ...sorted.sublist(sorted.length - (maxRevisionsPerEntry - 1)),
    ];
  }

  /// Over [maxEntries], keeps live entries before tombstones, then the most
  /// recently edited, then by id: a function of the set alone.
  void _enforceEntryCap() {
    if (_entries.length <= maxEntries) return;
    final ranked = _entries.values.toList()
      ..sort((a, b) {
        if (a.deleted != b.deleted) return a.deleted ? 1 : -1;
        final byTime = b.current.editedAtUtc.compareTo(a.current.editedAtUtc);
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    for (final dropped in ranked.skip(maxEntries)) {
      _entries.remove(dropped.id);
    }
  }

  /// Removes tombstoned entries older than [retention]; returns how many.
  int purge({required DateTime nowUtc, Duration retention = defaultRetention}) {
    final before = _entries.length;
    _entries.removeWhere((_, e) =>
        e.deletedAtUtc != null &&
        nowUtc.toUtc().difference(e.deletedAtUtc!) >= retention);
    return before - _entries.length;
  }

  /// Every media hash still referenced, tombstoned entries included: the
  /// media store keeps these when it collects (§6.4).
  Set<String> referencedMedia() =>
      {for (final e in _entries.values) ...e.mediaHashes};

  static String? _contentError(
      FieldNoteEntryKind kind, String text, MediaRef? media) {
    if (text.length > maxTextLength) {
      return 'note text over $maxTextLength characters';
    }
    switch (kind) {
      case FieldNoteEntryKind.text:
        if (text.trim().isEmpty || media != null) {
          return 'a text entry has text and no media';
        }
      case FieldNoteEntryKind.photo:
        if (media?.kind != MediaKind.photo) {
          return 'a photo entry references a photo';
        }
      case FieldNoteEntryKind.video:
        if (media?.kind != MediaKind.video) {
          return 'a video entry references a video';
        }
    }
    return null;
  }

  Map<String, Object?> toJson() => {
        'schemaVersion': schemaVersion,
        'entries': [for (final e in entries) e.toJson()],
      };

  String encode() => jsonEncode(toJson());

  /// Reads a stored book. Unknown schema versions read as empty; malformed
  /// entries are skipped one by one, so one bad record does not lose every
  /// note. The entry cap is applied by the same rule as [merge].
  static FieldNotesBook fromJson(Object? value) {
    if (value is! Map || value['schemaVersion'] != schemaVersion) {
      return FieldNotesBook();
    }
    final raw = value['entries'];
    if (raw is! List) return FieldNotesBook();
    final entries = <FieldNoteEntry>[];
    // Bounded work: a hostile file cannot make the reader parse without end.
    for (final item in raw.take(maxEntries * 2)) {
      final entry = FieldNoteEntry.fromJson(item);
      if (entry != null) entries.add(entry);
    }
    return FieldNotesBook(entries);
  }
}
