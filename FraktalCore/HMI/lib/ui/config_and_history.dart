/// §3.8a persistent-data editor + §8.3 history browser + §6.11 decision prompt.
library;

import 'dart:async';

import '../localization/localized_text.dart';
import '../data/plc_repository.dart';
import 'package:flutter/material.dart';
import 'theme_surfaces.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../state/app_state.dart';
import 'config_field_editor.dart';
import 'config_sets_dialog.dart';
import 'parameter_set_export.dart';
import 'model_creation_dialog.dart';
import 'app_theme.dart';
import 'field_notes/fault_notes.dart';

/// §3.8a/§3.8d/§3.8e - one card per kind of editable persistent data (model,
/// station, line), grouped within it by data class. Every value carries the
/// levels the PLC computed for it, so one class can be open to an OPERATOR
/// while the rest stays at ENGINEER; a value the session may not read is listed
/// without its value. Presentation only: the PLC re-checks every write (§7.7).
///
/// The model card of a root offers every model the root lists, not only the
/// running one: another model's values are read from and written to that
/// model's own record, and the running recipe is never touched by them.
class ConfigEditor extends StatefulWidget {
  final AppState app;
  final ModuleNode node;
  final CfgKind kind;
  const ConfigEditor(
      {super.key, required this.app, required this.node, required this.kind});

  /// Whether [node] publishes any value of [kind] - a card with none is not shown.
  static bool shows(ModuleNode node, CfgKind kind) =>
      node.config.any((f) => f.kind == kind);

  /// Title, what makes the kind different, and an icon.
  static const kindGroups = {
    CfgKind.parCfg: (
      'std.config.group.model',
      'std.config.group.model.note',
      Icons.inventory_2_outlined
    ),
    CfgKind.stationCfg: (
      'std.config.group.station',
      'std.config.group.station.note',
      Icons.precision_manufacturing_outlined
    ),
    CfgKind.lineCfg: (
      'std.config.group.line',
      'std.config.group.line.note',
      Icons.linear_scale
    ),
  };

  @override
  State<ConfigEditor> createState() => _ConfigEditorState();
}

class _ConfigEditorState extends State<ConfigEditor> {
  /// The model whose record is shown: 0 = the running model, n = the root's
  /// n-th `availableModels` entry (the index the PLC resolves, Core §3.8a).
  int _model = 0;

  /// That model's values, as the PLC served them; null while none is loaded.
  List<CfgField>? _modelFields;
  bool _loading = false;
  bool _refused = false;

  ModuleNode get _node => widget.node;

  /// Other models are offered for the root's OWN model config only: a child
  /// module's model config follows the running model (Core §3.8a), and a
  /// controller that marks nothing model-scoped serves the running model alone.
  bool get _offersModels =>
      widget.kind == CfgKind.parCfg &&
      widget.app.rootOf(_node.path)?.path == _node.path &&
      _node.availableModels.isNotEmpty &&
      _node.config.any((f) => f.modelScoped);

  @override
  void didUpdateWidget(covariant ConfigEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_model != 0 &&
        (oldWidget.node.path != _node.path ||
            _model > _node.availableModels.length ||
            _model > oldWidget.node.availableModels.length ||
            oldWidget.node.availableModels[_model - 1] != _node.availableModels[_model - 1] ||
            // A changeover made the shown model the running one: its row
            // left the list, so the selection follows it to entry 0 (H21).
            _node.availableModels[_model - 1] ==
                (widget.app.rootOf(_node.path)?.modelCode ?? ''))) {
      unawaited(_select(0));
    }
  }

  int _queryGeneration = 0;

  Future<void> _select(int model) async {
    setState(() {
      _model = model;
      _modelFields = null;
      _refused = false;
      _loading = model != 0;
    });
    _queryGeneration++;
    if (model != 0) await _readModel(model);
  }

  Future<void> _readModel(int model) async {
    final generation = ++_queryGeneration;
    final path = _node.path;
    final models = _node.availableModels;
    final code = model > 0 && model <= models.length ? models[model - 1] : null;
    List<CfgField>? fields;
    try {
      if (code != null) fields = await widget.app.repo.queryModelConfig(path, model);
    } on Object {
      // A lost query is shown as an unavailable record.
    }
    if (!mounted || generation != _queryGeneration ||
        _model != model || _node.path != path ||
        model > _node.availableModels.length ||
        _node.availableModels[model - 1] != code) return;
    setState(() {
      _loading = false;
      _modelFields = fields;
      _refused = fields == null;
    });
  }

  /// The values the card shows: the live ones, or the chosen model's record.
  List<CfgField> get _fields => _model == 0
      ? _node.config.where((f) => f.kind == widget.kind).toList()
      : (_modelFields ?? const []);

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final s = app.session;
    final root = app.rootOf(_node.path);
    final fields = _fields;
    final anyEditable = !app.repo.readOnly &&
        fields.any(
            (f) => f.hasWriteCapability && f.canReadIn(s) && f.canWriteIn(s));
    final classes = <String>[];
    for (final f in fields) {
      if (!classes.contains(f.classId)) classes.add(f.classId);
    }
    final (title, note, icon) = ConfigEditor.kindGroups[widget.kind]!;
    final theme = Theme.of(context);
    return FraktalCard(
      key: ValueKey('cfg-card-${widget.kind.name}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(icon),
            const SizedBox(width: 8),
            Expanded(
              child: LText(title,
                  style: theme.textTheme.titleMedium,
                  overflow: TextOverflow.ellipsis),
            ),
            // §3.8b - sets belong to the owning ROOT, whichever module is open.
            if (root != null)
              IconButton(
                tooltip: context.tr('std.gatedAction.configSet'),
                icon: const Icon(Icons.inventory_2_outlined),
                onPressed: app.repo.readOnly
                    ? null
                    : () => showConfigSetsDialog(context, app, root.path),
              ),
            if (root != null &&
                !app.repo.readOnly &&
                root.exportCurrentConfigEnabled &&
                s.permits(GatedAction.configSet))
              IconButton(
                  tooltip: context.tr('std.config.export.current'),
                  icon: const Icon(Icons.ios_share_outlined),
                  onPressed: () => showParameterSetExport(
                      context,
                      'current-${widget.kind.name}',
                      app.repo.exportCurrentConfig(root.path, widget.kind,
                          modelIndex: _model))),
            if (!anyEditable)
              const Chip(
                  avatar: Icon(Icons.lock_outline, size: 16),
                  label: LText('std.common.readOnly')),
          ]),
          LText(note, style: theme.textTheme.bodySmall),
          if (widget.kind == CfgKind.parCfg) _modelLine(context, root),
          const Divider(height: 16),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_refused)
            ListTile(
              leading: const Icon(Icons.block),
              title: const LText('std.error.modelNotAvailable'),
              trailing: IconButton(
                tooltip: context.tr('std.config.model.reload'),
                icon: const Icon(Icons.refresh),
                onPressed: () => _select(_model),
              ),
            )
          else
            ..._classRows(context, fields, classes),
        ]),
      ),
    );
  }

  /// Which model's record the card holds. Model config belongs to ONE model:
  /// saying which keeps an edit from being mistaken for a change to every
  /// recipe, and naming the running one keeps it from being mistaken for
  /// another's.
  Widget _modelLine(BuildContext context, ModuleNode? root) {
    final running = root?.modelCode ?? '';
    if (!_offersModels) {
      return running.isEmpty
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Chip(
                  visualDensity: VisualDensity.compact, label: Text(running)),
            );
    }
    final runningTag = context.tr('std.config.model.running');
    final models = _node.availableModels;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        LText('std.config.model.shown',
            style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(width: 8),
        Flexible(
          child: DropdownButton<int>(
            key: const ValueKey('cfg-model-select'),
            // Never a value no item carries, even for the frame before
            // didUpdateWidget's reset lands (H21).
            value: _model == 0 ||
                    _model > models.length ||
                    models[_model - 1] == running
                ? 0
                : _model,
            isExpanded: true,
            items: [
              DropdownMenuItem(
                  value: 0,
                  child: Text(
                      running.isEmpty ? runningTag : '$running ($runningTag)')),
              for (var i = 0; i < models.length; i++)
                // The running model is already entry 0: one record, one row.
                if (models[i] != running)
                  DropdownMenuItem(value: i + 1, child: Text(models[i])),
            ],
            onChanged: (value) {
              if (value != null && value != _model) unawaited(_select(value));
            },
          ),
        ),
        if (_node.modelCapacity > 0) ...[
          const SizedBox(width: kInlineItemGap),
          OutlinedButton.icon(
              icon: const Icon(Icons.add),
              label: const LText('std.config.model.new'),
              onPressed: !widget.app.repo.readOnly &&
                      _node.availableModels.length < _node.modelCapacity &&
                      widget.app.session.permits(GatedAction.configSet) &&
                      widget.app.session.permits(GatedAction.dataWrite)
                  ? () => showModelCreationDialog(context, widget.app, _node,
                      sourceModel: _model)
                  : null),
        ],
      ]),
    );
  }

  List<Widget> _classRows(BuildContext context, List<CfgField> fields,
      List<String> classes) {
    return [
      for (final classId in classes) ...[
        if (classId.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Row(children: [
              const Icon(Icons.folder_shared_outlined, size: 16),
              const SizedBox(width: 6),
              Text('${context.tr('std.config.dataClass')}: $classId',
                  style: Theme.of(context).textTheme.labelSmall),
            ]),
          ),
        for (final f in fields.where((f) => f.classId == classId))
          ConfigFieldEditor(
            key: ValueKey(('cfg', _model, f.name)),
            app: widget.app,
            nodePath: _node.path,
            item: f.name,
            modelIndex: _model,
            modelField: _model == 0 ? null : f,
            onWritten: _model == 0 ? null : () => _readModel(_model),
          ),
      ],
    ];
  }

}

/// §8.3 — full event history browser (gated by ALARM_HISTORY), newest-first,
/// with durations and reset-class/state, filterable by severity.
class HistoryBrowser extends StatefulWidget {
  final ModuleNode node;
  final Set<Severity>? hiddenSeverities;

  /// When given, each entry shows the field notes of its fault (cluster spec
  /// §6.6), found by the snapshot the notes keep, so a renamed or removed
  /// module's history still shows them.
  final AppState? app;
  const HistoryBrowser(
      {super.key, required this.node, this.hiddenSeverities, this.app});
  @override
  State<HistoryBrowser> createState() => _HistoryBrowserState();
}

class _HistoryBrowserState extends State<HistoryBrowser> {
  final Set<Severity> _localHidden = {};
  Set<Severity> get _hidden => widget.hiddenSeverities ?? _localHidden;
  @override
  Widget build(BuildContext context) {
    final events = widget.node.ringEvents
        .where((e) => !_hidden.contains(e.severity))
        .toList();
    return FraktalCard(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: kInlineItemGap,
              runSpacing: kInlineItemGap,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Icon(Icons.history),
                LText('std.module.card.history',
                    style: Theme.of(context).textTheme.titleMedium),
                for (final k in Severity.values)
                  PresetChip(
                    child: FilterChip(
                      chipAnimationStyle: kFilterChipAnimationStyle,
                      label: LText('std.severity.${k.name}'),
                      selected: !_hidden.contains(k),
                      onSelected: (v) => setState(
                          () => v ? _hidden.remove(k) : _hidden.add(k)),
                    ),
                  ),
              ]),
          const SizedBox(height: 8),
          if (events.isEmpty)
            const ListTile(dense: true, title: LText('std.history.noMatch'))
          else
            for (final e in events.take(50)) _row(context, e),
        ]),
      ),
    );
  }

  Widget _row(BuildContext context, AlarmEvent e) {
    final c = severityColor(context, e.severity);
    final dur = e.duration == null ? '' : '${e.duration!.inSeconds}s';
    return ListTile(
      dense: true,
      leading: Icon(
        switch (e.severity) {
          Severity.high => Icons.error,
          Severity.medium => Icons.warning_amber,
          Severity.low => Icons.info_outline
        },
        color: c,
      ),
      title: LText(e.description),
      subtitle: LText(
          '${e.sourcePath}${e.ioTag.isEmpty ? '' : ' · ${e.ioTag}${e.ioAddress.isEmpty ? '' : ' · ${e.ioAddress}'}'} · ${context.tr('std.resetClass.${e.resetClass.name}')}${e.timestampsSynchronized ? '' : ' · ${context.tr('std.clock.unsynchronizedChip')}'}'),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        if (widget.app != null) FaultNoteActions(app: widget.app!, event: e),
        LText(dur, style: Theme.of(context).textTheme.labelLarge),
      ]),
    );
  }
}

/// §6.11 — operator decision prompt (typed request; answer written back).
class DecisionPrompt extends StatefulWidget {
  final AppState app;
  final ModuleNode node;
  const DecisionPrompt({super.key, required this.app, required this.node});

  @override
  State<DecisionPrompt> createState() => _DecisionPromptState();
}

class _DecisionPromptState extends State<DecisionPrompt> {
  // One answer at a time: a second tap while the first is in flight could
  // answer the NEXT prompt the PLC raises in the same place (M11).
  bool _busy = false;

  AppState get app => widget.app;
  ModuleNode get node => widget.node;

  Future<void> _answer(int option) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final accepted = await app.repo.setDecisionAnswer(node.path, option);
      if (!accepted) {
        await app.showReleaseReportAction(
            node.path, GatedAction.startStop, 'std.release.decisionBlocked');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = node.decision;
    if (d == null || !d.pending) return const SizedBox.shrink();
    return FraktalCard(
      // Operator action, not a fault — blue like the manual panel (app_theme).
      color: operatorActionContainer(context),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.call_split),
            const SizedBox(width: 8),
            LText('std.module.card.decision',
                style: Theme.of(context).textTheme.titleMedium)
          ]),
          const SizedBox(height: 6),
          LText(d.prompt),
          const SizedBox(height: 8),
          Wrap(spacing: kInlineItemGap, runSpacing: kInlineItemGap, children: [
            for (var i = 0; i < d.options.length; i++)
              FilledButton.tonal(
                onPressed: _busy ? null : () => _answer(i + 1),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  LText(d.options[i]),
                  if (i == d.defaultOption)
                    const LText('std.decision.defaultSuffix'),
                ]),
              ),
          ]),
        ]),
      ),
    );
  }
}
