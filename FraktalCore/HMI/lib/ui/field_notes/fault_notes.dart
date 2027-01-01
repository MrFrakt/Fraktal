/// Fault notes on alarms (HMI cluster spec §6): who may add one, the scopes
/// it can be filed under, and the viewer for one fault or one module.
library;

import 'package:flutter/material.dart';

import '../../content/field_notes.dart';
import '../../domain/module_node.dart';
import '../../domain/types.dart';
import '../../localization/localized_text.dart';
import '../../state/app_state.dart';
import '../../state/field_notes_controller.dart' show faultNoteDetail;
import 'note_sheets.dart';

ModuleNode? _node(AppState app, String path) =>
    app.rootOf(path)?.find(path);

/// The published type key of the module that raised an alarm, if known.
String faultTypeKey(AppState app, String sourcePath) =>
    _node(app, sourcePath)?.typeKey ?? '';

/// The access session that applies to a module: its root's.
AccessSession sessionFor(AppState app, String path) =>
    app.rootOf(path)?.access ?? app.session;

/// Whether the current user may add a fault note (§6.2). The PLC plays no
/// part (Q7): the level travels in the customization bundle.
bool mayAddFaultNote(AppState app, String sourcePath) =>
    sessionFor(app, sourcePath).level.index >=
    app.content.faultNotesLevel.index;

/// What the note was about, captured now so alarm history can still show it
/// after the module is renamed or removed (§6.1).
FieldNoteSubject faultSubject(AppState app, String sourcePath) {
  final node = _node(app, sourcePath);
  final name = node == null
      ? ''
      : node.displayNameKey.isEmpty
          ? node.name
          : app.localization.resolve(node.displayNameKey);
  return FieldNoteSubject(
      sourcePath: sourcePath, typeKey: node?.typeKey ?? '', displayName: name);
}

/// Instance scope first (the default); type scope only with a type key and a
/// registered reason (§6.1).
List<NoteScopeOption> faultScopes(
    BuildContext context, AppState app, AlarmEvent e) {
  final typeKey = faultTypeKey(app, e.sourcePath);
  return [
    NoteScopeOption(context.tr('std.module.editor.scopeModule'),
        FieldNoteScope.faultInstance(
            e.sourcePath, e.reasonCode, faultNoteDetail(e))),
    if (FieldNoteScope.typeScopeAvailable(typeKey, e.reasonCode))
      NoteScopeOption(
          context.tr('std.module.editor.scopeType', {'type': context.trLabel(typeKey)}),
          FieldNoteScope.faultType(
              typeKey, e.reasonCode, faultNoteDetail(e))),
  ];
}

/// Notes for one alarm, by its live module's type key or, for history of a
/// module that is gone, by the type key the notes recorded.
List<FieldNoteEntry> notesForEvent(AppState app, AlarmEvent e) {
  final live = faultTypeKey(app, e.sourcePath);
  if (live.isNotEmpty) return app.notes.forEvent(e, typeKey: live);
  final instance = app.notes.forEvent(e);
  final recorded = instance
      .map((n) => n.subject.typeKey)
      .firstWhere((k) => k.isNotEmpty, orElse: () => '');
  return recorded.isEmpty ? instance : app.notes.forEvent(e, typeKey: recorded);
}

Future<void> addFaultNote(
    BuildContext context, AppState app, AlarmEvent e) async {
  await showAddNoteDialog(
    context,
    app,
    title: context.tr('std.notes.noteOnFault', {'fault': context.tr(e.description)}),
    scopes: faultScopes(context, app, e),
    subject: faultSubject(app, e.sourcePath),
    session: sessionFor(app, e.sourcePath),
  );
}

/// The viewer for one fault, with "Add note" for a user at the level.
Future<void> openFaultNotes(
    BuildContext context, AppState app, AlarmEvent e) {
  final active = e.state != AlarmState.closed;
  return showNotesSheet(
    context,
    app,
    title: '${context.tr(e.description)}  ·  ${e.sourcePath}',
    entries: () => notesForEvent(app, e),
    session: () => sessionFor(app, e.sourcePath),
    onAdd: (sheet) => active && mayAddFaultNote(app, e.sourcePath)
        ? () => addFaultNote(sheet, app, e)
        : null,
  );
}

/// Badge plus "Add note" for an alarm row: the badge when the fault has
/// notes, the add button on an active fault for a user at the level.
class FaultNoteActions extends StatelessWidget {
  const FaultNoteActions({super.key, required this.app, required this.event});

  final AppState app;
  final AlarmEvent event;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The level lives in the bundle: a changed level shows at once.
      listenable: Listenable.merge([app.notes, app.content]),
      builder: (context, _) {
        final count = notesForEvent(app, event).length;
        final canAdd = event.state != AlarmState.closed &&
            mayAddFaultNote(app, event.sourcePath);
        return Row(mainAxisSize: MainAxisSize.min, children: [
          if (count > 0)
            NoteBadge(
                count: count,
                onTap: () => openFaultNotes(context, app, event)),
          if (canAdd)
            IconButton(
              key: const Key('notes.addOnFault'),
              tooltip: context.tr('std.notes.add'),
              icon: const Icon(Icons.add_comment_outlined),
              onPressed: () => addFaultNote(context, app, event),
            ),
        ]);
      },
    );
  }
}

/// The module's fault notes, for its Diagnostics (events) card (§6.6).
class ModuleFaultNotesSection extends StatelessWidget {
  const ModuleFaultNotesSection(
      {super.key, required this.app, required this.node});

  final AppState app;
  final ModuleNode node;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.notes]),
      builder: (context, _) {
        final notes = app.notes.forModule(node.path, typeKey: node.typeKey);
        if (notes.isEmpty) return const SizedBox.shrink();
        final session = sessionFor(app, node.path);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              Row(children: [
                const Icon(Icons.sticky_note_2_outlined, size: 20),
                const SizedBox(width: 8),
                LText('std.notes.title',
                    style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(width: 8),
                Text('${notes.length}'),
              ]),
              const SizedBox(height: 8),
              for (final n in notes.take(5))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: NoteEntryCard(
                      app: app, entry: n, session: session, siblings: notes),
                ),
              if (notes.length > 5)
                TextButton(
                  onPressed: () => showNotesSheet(context, app,
                      title: context.tr('std.notes.title'),
                      entries: () => app.notes
                          .forModule(node.path, typeKey: node.typeKey)
                          .reversed
                          .toList(),
                      session: () => sessionFor(app, node.path)),
                  child: LText('std.notes.showAll', args: {'n': notes.length}),
                ),
            ]);
      },
    );
  }
}
