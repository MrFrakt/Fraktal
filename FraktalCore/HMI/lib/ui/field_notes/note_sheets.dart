/// The note viewer and the note composer (HMI cluster spec §6.3, §6.6, §7),
/// shared by fault notes and guidance step notes.
library;

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../content/field_notes.dart';
import '../../content/media_store_base.dart';
import '../../content/photo_encode.dart';
import '../../domain/types.dart' show AccessLevel, AccessSession;
import '../../localization/localized_text.dart';
import '../../state/app_state.dart';
import '../../state/field_notes_controller.dart';
import '../image_editor/photo_edit_save.dart';
import '../image_editor/photo_editor_screen.dart';
import '../touch_text_field.dart';
import 'camera_capture_screen.dart';
import 'field_notes_settings.dart' show confirmAllowCamera;
import 'video_source.dart';

/// One way a new note can be filed, e.g. "this module" or "every cylinder".
class NoteScopeOption {
  const NoteScopeOption(this.label, this.scope);
  final String label;
  final FieldNoteScope scope;
}

/// A small count badge for an item that has notes.
class NoteBadge extends StatelessWidget {
  const NoteBadge({super.key, required this.count, this.onTap, this.color});

  final int count;
  final VoidCallback? onTap;

  /// Ink of the badge; defaults to the theme's primary.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ink = color ?? scheme.primary;
    return Tooltip(
      message: context.tr('{n} field note(s)', {'n': count}),
      child: InkWell(
        key: const Key('notes.badge'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.sticky_note_2_outlined, size: 20, color: ink),
              const SizedBox(width: 4),
              Text('$count',
                  style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
    );
  }
}

String _when(DateTime utc) {
  final t = utc.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}';
}

String _scopeLabel(BuildContext context, FieldNoteEntry e) =>
    switch (e.scope.kind) {
      FieldNoteScopeKind.faultInstance =>
        context.tr('This module: {path}', {'path': e.subject.sourcePath}),
      FieldNoteScopeKind.faultType => context.tr('Every module of type {type}',
          {'type': context.trLabel(e.subject.typeKey)}),
      FieldNoteScopeKind.guidanceStep => context.tr('This step'),
    };

/// The note viewer: every entry, newest first, with photo carousel and video
/// player. [entries], [session] and [onAdd] are re-read on every rebuild: when
/// the notes change, and when the user logs in or out or the note levels
/// change while the sheet is open, so a stale session never keeps its
/// buttons. [onAdd] returns the "Add note" action, or null for a user below
/// the note level; it receives the sheet's own context, which stays mounted
/// while the sheet is open even if the widget that opened it is gone.
/// The sheet has its own messenger, so an error a note card reports shows
/// above the sheet, not behind it.
Future<void> showNotesSheet(
  BuildContext context,
  AppState app, {
  required String title,
  required List<FieldNoteEntry> Function() entries,
  required AccessSession Function() session,
  Future<void> Function()? Function(BuildContext sheet)? onAdd,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => FractionallySizedBox(
      heightFactor: 0.85,
      child: ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: ListenableBuilder(
            listenable: Listenable.merge([app, app.notes, app.content]),
            builder: (context, _) {
              final list = entries().reversed.toList();
              final current = session();
              final add = onAdd?.call(context);
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                      child: Row(children: [
                        Expanded(
                            child: Text(title,
                                style: Theme.of(context).textTheme.titleLarge)),
                        if (add != null)
                          FilledButton.icon(
                            key: const Key('notes.add'),
                            onPressed: add,
                            icon: const Icon(Icons.add_comment_outlined),
                            label: const LText('Add note'),
                          ),
                      ]),
                    ),
                    const Divider(height: 1),
                    Expanded(
                      child: list.isEmpty
                          ? const Center(child: LText('No field notes yet.'))
                          : ListView.separated(
                              padding: const EdgeInsets.all(12),
                              itemCount: list.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (context, i) => NoteEntryCard(
                                  app: app,
                                  entry: list[i],
                                  session: current,
                                  siblings: list),
                            ),
                    ),
                  ]);
            },
          ),
        ),
      ),
    ),
  );
}

/// One entry: who and when, the text, and its photo or video.
class NoteEntryCard extends StatelessWidget {
  const NoteEntryCard({
    super.key,
    required this.app,
    required this.entry,
    required this.session,
    this.siblings = const [],
  });

  final AppState app;
  final FieldNoteEntry entry;
  final AccessSession session;

  /// The list this card sits in; the photo viewer pages through its photos.
  final List<FieldNoteEntry> siblings;

  @override
  Widget build(BuildContext context) {
    final r = entry.current;
    final theme = Theme.of(context);
    final mayEdit = app.notes.mayEdit(entry, session);
    final author = entry.createdBy.isEmpty
        ? context.tr(entry.first.level.name)
        : entry.createdBy;
    return Card(
      key: ValueKey('note.${entry.id}'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 4, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(
                switch (entry.kind) {
                  FieldNoteEntryKind.text => Icons.notes,
                  FieldNoteEntryKind.photo => Icons.photo_outlined,
                  FieldNoteEntryKind.video => Icons.videocam_outlined,
                },
                size: 20,
                color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$author · ${_when(entry.createdAtUtc)}'
                '${entry.revisions.length > 1 ? ' · ${context.tr('edited {when}', {
                        'when': _when(r.editedAtUtc)
                      })}' : ''}',
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
              ),
            ),
            if (mayEdit)
              PopupMenuButton<String>(
                key: Key('note.menu.${entry.id}'),
                tooltip: context.tr('More'),
                onSelected: (action) => _reported(
                    context,
                    () => switch (action) {
                          'text' => _editText(context),
                          'drawing' => _editDrawing(context),
                          _ => _delete(context),
                        }),
                itemBuilder: (context) => [
                  const PopupMenuItem(
                      value: 'text', child: const LText('Edit text')),
                  if (entry.kind == FieldNoteEntryKind.photo)
                    const PopupMenuItem(
                        value: 'drawing', child: const LText('Edit drawing')),
                  const PopupMenuItem(
                      value: 'delete', child: const LText('Delete')),
                ],
              ),
          ]),
          Text(_scopeLabel(context, entry),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          if (r.text.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8, right: 12),
              child: SelectableText(r.text, style: theme.textTheme.bodyLarge),
            ),
          if (r.media != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: _MediaTile(app: app, entry: entry, siblings: siblings),
            ),
        ]),
      ),
    );
  }

  /// Runs an edit and tells the user when it fails: a full media store
  /// (saving a redrawn photo), or a store that cannot be written.
  Future<void> _reported(
      BuildContext context, Future<void> Function() action) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final full = context
        .tr('The media store on this panel is full. Ask an administrator '
            'to raise the quota or remove old notes.');
    final failed = context.tr('The note could not be saved.');
    try {
      await action();
    } on MediaQuotaExceeded {
      messenger?.showSnackBar(SnackBar(content: Text(full)));
    } on Object catch (error) {
      messenger?.showSnackBar(SnackBar(content: Text('$failed ($error)')));
    }
  }

  Future<void> _editText(BuildContext context) async {
    final controller = TextEditingController(text: entry.current.text);
    final text = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LText('Edit text'),
        content: SizedBox(
          width: 480,
          child: TouchTextField(
            controller: controller,
            autofocus: true,
            maxLines: 6,
            maxLength: FieldNotesBook.maxTextLength,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const LText('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const LText('Save')),
        ],
      ),
    );
    controller.dispose();
    if (text == null) return;
    if (entry.kind == FieldNoteEntryKind.text && text.trim().isEmpty) return;
    await app.notes.editText(entry.id, text, NoteAuthor.of(session));
  }

  Future<void> _editDrawing(BuildContext context) async {
    final r = entry.current;
    final baseRef = r.baseMedia ?? r.media;
    if (baseRef == null) return;
    final bytes = await app.notes.readMedia(baseRef);
    if (bytes == null || !context.mounted) return;
    final edited = await openPhotoEditor(
      context,
      existingBase: EncodedPhoto(
          jpeg: bytes,
          width: baseRef.width,
          height: baseRef.height,
          quality: 0,
          thumbnail: baseRef.thumbnail ?? Uint8List(0)),
      layer: r.drawing,
    );
    if (edited == null) return;
    await app.notes.editDrawing(entry.id, NoteAuthor.of(session),
        flattened: edited.flattened, drawing: edited.layer);
  }

  Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LText('Delete this note?'),
        content: const LText(
            'The note is hidden at once. Its record and media are kept for '
            '180 days, then removed.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const LText('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const LText('Delete')),
        ],
      ),
    );
    if (ok == true) await app.notes.delete(entry.id, NoteAuthor.of(session));
  }
}

class _MediaTile extends StatelessWidget {
  const _MediaTile(
      {required this.app, required this.entry, required this.siblings});
  final AppState app;
  final FieldNoteEntry entry;
  final List<FieldNoteEntry> siblings;

  @override
  Widget build(BuildContext context) {
    final ref = entry.current.media!;
    final thumb = ref.thumbnail;
    final scheme = Theme.of(context).colorScheme;
    final video = ref.kind == MediaKind.video;
    return InkWell(
      key: Key('note.media.${entry.id}'),
      borderRadius: BorderRadius.circular(8),
      onTap: () => video ? _openVideo(context) : _openPhotos(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(alignment: Alignment.center, children: [
          if (thumb != null && thumb.isNotEmpty)
            Image.memory(thumb, height: 160, fit: BoxFit.cover)
          else
            Container(
              width: 240,
              height: 135,
              color: scheme.surfaceContainerHighest,
              child: Icon(video ? Icons.movie_outlined : Icons.image_outlined,
                  size: 48, color: scheme.onSurfaceVariant),
            ),
          if (video)
            Container(
              decoration: const BoxDecoration(
                  color: Color(0x99000000), shape: BoxShape.circle),
              padding: const EdgeInsets.all(8),
              child:
                  const Icon(Icons.play_arrow, color: Colors.white, size: 40),
            ),
          if (video && ref.durationMs > 0)
            Positioned(
              right: 6,
              bottom: 6,
              child: Container(
                color: const Color(0x99000000),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text('${(ref.durationMs / 1000).round()} s',
                    style: const TextStyle(color: Colors.white)),
              ),
            ),
        ]),
      ),
    );
  }

  void _openPhotos(BuildContext context) {
    final photos = [
      for (final e in siblings)
        if (e.current.media?.kind == MediaKind.photo) e
    ];
    final start = photos.indexWhere((e) => e.id == entry.id);
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _PhotoCarousel(
          app: app, photos: photos, initial: start < 0 ? 0 : start),
    ));
  }

  Future<void> _openVideo(BuildContext context) async {
    final ref = entry.current.media!;
    if (!videoPlaybackSupported) {
      final bytes = await app.notes.readMedia(ref);
      if (bytes == null) return;
      await FilePicker.saveFile(
        dialogTitle: context.mounted ? context.tr('Save video to file') : null,
        // A peer-synced id can be shorter than eight characters (L3).
        fileName: 'field-note-${entry.id.substring(0, math.min(8, entry.id.length))}.mp4',
        bytes: bytes,
      );
      return;
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _VideoScreen(app: app, ref: ref),
    ));
  }
}

class _PhotoCarousel extends StatefulWidget {
  const _PhotoCarousel(
      {required this.app, required this.photos, required this.initial});
  final AppState app;
  final List<FieldNoteEntry> photos;
  final int initial;

  @override
  State<_PhotoCarousel> createState() => _PhotoCarouselState();
}

class _PhotoCarouselState extends State<_PhotoCarousel> {
  late final PageController _pages =
      PageController(initialPage: widget.initial);
  late int _index = widget.initial;

  /// One read per photo while the carousel is open: swiping back does not
  /// read and hash the JPEG again or flash a spinner.
  final Map<String, Future<Uint8List?>> _reads = {};

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1} / ${widget.photos.length}'),
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.photos.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (context, i) {
          final ref = widget.photos[i].current.media!;
          return FutureBuilder<Uint8List?>(
            future: _reads.putIfAbsent(
                ref.sha256, () => widget.app.notes.readMedia(ref)),
            builder: (context, snap) {
              if (snap.hasError) {
                return const Center(
                    child: LText('This photo could not be read.',
                        style: TextStyle(color: Colors.white)));
              }
              final bytes = snap.data;
              if (bytes == null) {
                return snap.connectionState == ConnectionState.done
                    ? const Center(
                        child: LText('This photo is not on this panel yet.',
                            style: TextStyle(color: Colors.white)))
                    : const Center(child: CircularProgressIndicator());
              }
              return InteractiveViewer(
                minScale: 1,
                maxScale: 6,
                child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
              );
            },
          );
        },
      ),
    );
  }
}

class _VideoScreen extends StatefulWidget {
  const _VideoScreen({required this.app, required this.ref});
  final AppState app;
  final MediaRef ref;

  @override
  State<_VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<_VideoScreen> {
  PlayableVideo? _video;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      // Each await may outlive the screen (a large video takes a while to
      // read and hash), so every step checks it is still mounted.
      final bytes = await widget.app.notes.readMedia(widget.ref);
      if (!mounted) return;
      if (bytes == null) {
        setState(() => _error = 'This video is not on this panel yet.');
        return;
      }
      final video =
          await playableVideo(widget.app.notes.media, widget.ref, bytes);
      if (!mounted) {
        await video?.dispose();
        return;
      }
      if (video == null) {
        setState(() => _error = 'This panel cannot play the video.');
        return;
      }
      try {
        await video.controller.initialize();
      } on Object {
        // A video that fails to open still holds its player and, on the
        // Web, its object URL (H28).
        await video.dispose();
        rethrow;
      }
      if (!mounted) {
        await video.dispose();
        return;
      }
      video.controller.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() => _video = video);
      await video.controller.play();
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  void dispose() {
    unawaited(_video?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;
    final c = video?.controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar:
          AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Column(children: [
        Expanded(
          child: Center(
            child: _error != null
                ? LText(_error!, style: const TextStyle(color: Colors.white))
                : c == null
                    ? const CircularProgressIndicator()
                    : AspectRatio(
                        aspectRatio: c.value.aspectRatio,
                        child: VideoPlayer(c)),
          ),
        ),
        if (c != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              IconButton(
                iconSize: 40,
                color: Colors.white,
                tooltip: context.tr(c.value.isPlaying ? 'Pause' : 'Play'),
                icon: Icon(c.value.isPlaying ? Icons.pause : Icons.play_arrow),
                onPressed: () => c.value.isPlaying ? c.pause() : c.play(),
              ),
              Expanded(
                child: VideoProgressIndicator(c,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(vertical: 16)),
              ),
            ]),
          ),
      ]),
    );
  }
}

// --- composer ----------------------------------------------------------------

sealed class _Attachment {}

class _PhotoAttachment extends _Attachment {
  _PhotoAttachment(this.photo);
  final EditedPhoto photo;
}

class _VideoAttachment extends _Attachment {
  _VideoAttachment(this.video);
  final CapturedVideo video;
}

/// Opens the composer. Returns the saved entry, or null when cancelled.
Future<FieldNoteEntry?> showAddNoteDialog(
  BuildContext context,
  AppState app, {
  required String title,
  required List<NoteScopeOption> scopes,
  required FieldNoteSubject subject,
  required AccessSession session,
}) {
  assert(scopes.isNotEmpty);
  return showDialog<FieldNoteEntry>(
    context: context,
    builder: (_) => _AddNoteDialog(
        app: app,
        title: title,
        scopes: scopes,
        subject: subject,
        session: session),
  );
}

class _AddNoteDialog extends StatefulWidget {
  const _AddNoteDialog({
    required this.app,
    required this.title,
    required this.scopes,
    required this.subject,
    required this.session,
  });

  final AppState app;
  final String title;
  final List<NoteScopeOption> scopes;
  final FieldNoteSubject subject;
  final AccessSession session;

  @override
  State<_AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends State<_AddNoteDialog> {
  final TextEditingController _text = TextEditingController();
  late NoteScopeOption _scope = widget.scopes.first;
  _Attachment? _attachment;
  bool _busy = false;
  String? _error;
  bool _nearQuota = false;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    unawaited(widget.app.notes.media.nearQuota().then((near) {
      if (mounted && near) setState(() => _nearQuota = true);
    }, onError: (Object _) {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _canCapture =>
      widget.app.notes.captureEnabled && cameraPlatformSupported;

  Future<void> _editPhoto(Uint8List bytes) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final image = await compute(decodePhotoForEditingSync, bytes);
      if (!mounted) return;
      setState(() => _busy = false);
      final edited = await openPhotoEditor(context, source: image);
      if (edited != null && mounted) {
        setState(() => _attachment = _PhotoAttachment(edited));
      }
    } on PhotoEncodeError catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.message;
        });
      }
    }
  }

  /// Camera capture is off on this panel, but an ADMIN may switch it on
  /// from here, with the same policy prompt as Settings (cluster spec §2).
  bool get _mayEnableCapture =>
      !widget.app.notes.captureEnabled &&
      cameraPlatformSupported &&
      widget.session.level == AccessLevel.admin;

  Future<void> _enableCaptureAndTakePhoto() async {
    if (!await confirmAllowCamera(context) || !mounted) return;
    if (!widget.app.setMediaCaptureEnabled(true)) {
      setState(() => _error = context.tr('Only an admin can switch the camera on.'));
      return;
    }
    setState(() {});
    await _takePhoto();
  }

  Future<void> _takePhoto() async {
    final bytes = await capturePhoto(context);
    if (bytes != null && mounted) await _editPhoto(bytes);
  }

  Future<void> _recordVideo() async {
    final video = await captureVideo(context);
    if (video != null && mounted) {
      setState(() => _attachment = _VideoAttachment(video));
    }
  }

  Future<void> _pickPhoto() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png'],
      withData: true,
    );
    final bytes = picked?.files.singleOrNull?.bytes;
    if (bytes != null && mounted) await _editPhoto(bytes);
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    final attachment = _attachment;
    if (text.isEmpty && attachment == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final notes = widget.app.notes;
    final author = NoteAuthor.of(widget.session);
    try {
      final FieldNoteEntry entry;
      switch (attachment) {
        case null:
          entry = await notes.addText(
              scope: _scope.scope,
              subject: widget.subject,
              author: author,
              text: text);
        case _PhotoAttachment(:final photo):
          entry = await notes.addPhoto(
              scope: _scope.scope,
              subject: widget.subject,
              author: author,
              flattened: photo.flattened,
              base: photo.base,
              drawing: photo.layer,
              text: text);
        case _VideoAttachment(:final video):
          entry = await notes.addVideo(
              scope: _scope.scope,
              subject: widget.subject,
              author: author,
              mp4: video.mp4,
              durationMs: video.durationMs,
              text: text);
      }
      if (mounted) Navigator.of(context).pop(entry);
    } on MediaQuotaExceeded {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = context
              .tr('The media store on this panel is full. Ask an administrator '
                  'to raise the quota or remove old notes.');
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final attachment = _attachment;
    final canSave =
        !_busy && (_text.text.trim().isNotEmpty || attachment != null);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.scopes.length > 1) ...[
                  LText('Show this note on', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  SegmentedButton<NoteScopeOption>(
                    key: const Key('notes.scope'),
                    segments: [
                      for (final s in widget.scopes)
                        ButtonSegment(value: s, label: Text(s.label)),
                    ],
                    selected: {_scope},
                    showSelectedIcon: false,
                    onSelectionChanged:
                        _busy ? null : (s) => setState(() => _scope = s.first),
                  ),
                  const SizedBox(height: 16),
                ],
                TouchTextField(
                  key: const Key('notes.text'),
                  controller: _text,
                  maxLines: 5,
                  maxLength: FieldNotesBook.maxTextLength,
                  decoration: InputDecoration(
                    labelText: context.tr('What did you find or do?'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                if (attachment != null)
                  _AttachmentPreview(
                    attachment: attachment,
                    onRemove:
                        _busy ? null : () => setState(() => _attachment = null),
                  )
                else
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (_canCapture) ...[
                      OutlinedButton.icon(
                        key: const Key('notes.takePhoto'),
                        onPressed: _busy ? null : _takePhoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const LText('Take photo'),
                      ),
                      OutlinedButton.icon(
                        key: const Key('notes.recordVideo'),
                        onPressed: _busy ? null : _recordVideo,
                        icon: const Icon(Icons.videocam_outlined),
                        label: const LText('Record video'),
                      ),
                    ] else if (cameraPlatformSupported)
                      // Shown even while capture is off, so the option is
                      // never hidden: an ADMIN switches it on from here.
                      OutlinedButton.icon(
                        key: const Key('notes.takePhoto'),
                        onPressed: _busy || !_mayEnableCapture
                            ? null
                            : _enableCaptureAndTakePhoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const LText('Take photo'),
                      ),
                    OutlinedButton.icon(
                      key: const Key('notes.pickPhoto'),
                      onPressed: _busy ? null : _pickPhoto,
                      icon: const Icon(Icons.image_outlined),
                      label: const LText('Choose photo'),
                    ),
                  ]),
                if (!widget.app.notes.captureEnabled)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LText(
                        _mayEnableCapture
                            ? 'Camera capture is switched off on this panel. '
                                'Take photo switches it on.'
                            : 'Camera capture is switched off on this panel. '
                                'An admin can switch it on in Settings.',
                        style: theme.textTheme.bodySmall),
                  ),
                if (_nearQuota)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LText(
                        'The media store on this panel is over 80 % full.',
                        style: theme.textTheme.bodySmall),
                  ),
                if (!widget.app.notes.media.isPersistent && attachment != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LText(
                        'This browser may clear stored photos and videos.',
                        style: theme.textTheme.bodySmall),
                  ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_error!,
                        style: TextStyle(color: theme.colorScheme.error)),
                  ),
              ]),
        ),
      ),
      actions: [
        TextButton(
          key: const Key('notes.cancel'),
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const LText('Cancel'),
        ),
        FilledButton(
          key: const Key('notes.save'),
          onPressed: canSave ? _save : null,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const LText('Save note'),
        ),
      ],
    );
  }
}

class _AttachmentPreview extends StatelessWidget {
  const _AttachmentPreview({required this.attachment, this.onRemove});
  final _Attachment attachment;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: switch (attachment) {
          _PhotoAttachment(:final photo) =>
            Image.memory(photo.flattened.thumbnail, height: 96),
          _VideoAttachment() => Container(
              width: 128,
              height: 72,
              color: scheme.surfaceContainerHighest,
              child: Icon(Icons.movie_outlined, color: scheme.onSurfaceVariant),
            ),
        },
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(switch (attachment) {
          _PhotoAttachment() => context.tr('Photo ready'),
          _VideoAttachment(:final video) => context
              .tr('Video, {s} s', {'s': (video.durationMs / 1000).round()}),
        }),
      ),
      IconButton(
        key: const Key('notes.removeAttachment'),
        tooltip: context.tr('Remove'),
        icon: const Icon(Icons.delete_outline),
        onPressed: onRemove,
      ),
    ]);
  }
}
