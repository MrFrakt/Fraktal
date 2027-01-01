/// Guidance step notes (HMI cluster spec §7): the Notes panel of the
/// full-screen guidance view.
///
/// A note is keyed by the module whose guidance tab is shown, the tab, and
/// the step that was actually active when it was written: every Unit's
/// default guidance tab has the same id, and a tab triggered by `*` matches
/// every step, so neither alone would say which step a note is about. These
/// notes are field additions: they never edit the ADMIN's guidance layout,
/// create no layout revision and do not go through draft and publish.
library;

import 'package:flutter/material.dart';

import '../../content/field_notes.dart';
import '../../domain/types.dart';
import '../../localization/localized_text.dart';
import '../../state/app_state.dart';
import 'fault_notes.dart' show faultSubject, sessionFor;
import 'note_sheets.dart';

/// The match key of a live step: its number when it has one, else its name.
/// Null for no step, or one that cannot key a note (`*`, `|`).
String? guidanceStepKey(StepInfo? step) {
  if (step == null) return null;
  final key = step.stepNo > 0
      ? FieldNoteScope.stepNoKey(step.stepNo)
      : FieldNoteScope.stepNameKey(step.stepName.trim());
  return FieldNoteScope.isStepMatchKey(key) ? key : null;
}

bool mayAddGuidanceNote(AppState app, String modulePath) =>
    sessionFor(app, modulePath).level.index >=
    app.content.guidanceNotesLevel.index;

/// Notes for the step a module is on now, on one guidance tab.
class GuidanceNotesPanel extends StatelessWidget {
  const GuidanceNotesPanel({
    super.key,
    required this.app,
    required this.modulePath,
    required this.tabId,
  });

  final AppState app;
  final String modulePath;
  final String tabId;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([app, app.notes, app.content]),
      builder: (context, _) {
        final node = app.rootOf(modulePath)?.find(modulePath);
        final stepKey = guidanceStepKey(node?.step);
        if (node == null || stepKey == null) return const SizedBox.shrink();
        final notes = app.notes.forGuidanceStep(modulePath, tabId, stepKey);
        final session = sessionFor(app, modulePath);
        final theme = Theme.of(context);
        return Card(
          key: const Key('guidance.notes'),
          margin: const EdgeInsets.only(top: 12),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    const Icon(Icons.sticky_note_2_outlined),
                    const SizedBox(width: 8),
                    Expanded(
                      child: LText('std.notes.onStep',
                          style: theme.textTheme.titleMedium),
                    ),
                    if (mayAddGuidanceNote(app, modulePath))
                      FilledButton.tonalIcon(
                        key: const Key('guidance.addNote'),
                        onPressed: () => showAddNoteDialog(
                          context,
                          app,
                          title: context.tr('std.notes.noteOnStep',
                              {'step': node.step!.stepNo > 0
                                  ? node.step!.stepNo
                                  : node.step!.stepName}),
                          scopes: [
                            NoteScopeOption(
                                context.tr('std.notes.thisStep'),
                                FieldNoteScope.guidanceStep(
                                    modulePath, tabId, stepKey)),
                          ],
                          subject: faultSubject(app, modulePath),
                          session: session,
                        ),
                        icon: const Icon(Icons.add_comment_outlined),
                        label: const LText('std.notes.add'),
                      ),
                  ]),
                  if (notes.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: LText('std.notes.noneOnStep',
                          style: theme.textTheme.bodyMedium),
                    ),
                  for (final n in notes.reversed)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: NoteEntryCard(
                          app: app,
                          entry: n,
                          session: session,
                          siblings: notes.reversed.toList()),
                    ),
                ]),
          ),
        );
      },
    );
  }
}
