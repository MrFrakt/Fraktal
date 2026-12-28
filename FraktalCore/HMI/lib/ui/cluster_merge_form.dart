/// The questions of a cluster merge (cluster spec §5.3): what this panel and
/// another changed differently, side by side, as a tree from the module down to
/// one property. A choice made at a parent holds for everything below it until
/// something below is chosen by itself.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../content/bundle_merge.dart';
import '../content/module_content_controller.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../localization/localized_text.dart';
import '../state/app_state.dart';
import '../state/content_sync.dart';
import 'custom_module_tabs.dart';

Future<ContentResolution?> showClusterMergeForm(
        BuildContext context, AppState app, ContentReview review) =>
    showDialog<ContentResolution>(
      context: context,
      barrierDismissible: false,
      builder: (context) => ClusterMergeForm(app: app, review: review),
    );

/// Answers what waits for an ADMIN on this panel.
Future<void> reviewClusterChanges(BuildContext context, AppState app) async {
  final sync = app.contentSync;
  if (sync == null || app.session.level != AccessLevel.admin) return;
  await sync.reconcile((review) async => context.mounted
      ? showClusterMergeForm(context, app, review)
      : null);
}

/// "Changes from other panels are waiting", on every screen and never in the
/// way: the operator keeps working with what is shown.
class ClusterReviewBanner extends StatelessWidget {
  const ClusterReviewBanner({super.key, required this.app});
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final sync = app.contentSync;
    if (sync == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: sync,
      builder: (context, _) {
        if (!sync.needsReview) return const SizedBox.shrink();
        final scheme = Theme.of(context).colorScheme;
        final admin = app.session.level == AccessLevel.admin;
        return Material(
          key: const Key('cluster.review.banner'),
          color: scheme.secondaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(children: [
              Icon(Icons.call_merge, color: scheme.onSecondaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: LText(
                    admin ? 'std.merge.waiting' : 'std.merge.waitingAdmin',
                    style: TextStyle(color: scheme.onSecondaryContainer)),
              ),
              if (admin)
                FilledButton(
                  key: const Key('cluster.review.open'),
                  onPressed: () => reviewClusterChanges(context, app),
                  child: const LText('std.merge.review'),
                ),
            ]),
          ),
        );
      },
    );
  }
}

class ClusterMergeForm extends StatefulWidget {
  const ClusterMergeForm({super.key, required this.app, required this.review});
  final AppState app;
  final ContentReview review;

  @override
  State<ClusterMergeForm> createState() => _ClusterMergeFormState();
}

/// One line of the tree: a parent with children, or one question.
class _Line {
  _Line(this.path, this.label);
  final List<String> path;
  final String label;
  MergeConflict? conflict;
  final Map<String, _Line> children = {};

  Iterable<MergeConflict> get conflicts => [
        if (conflict case final own?) own,
        for (final child in children.values) ...child.conflicts,
      ];
}

class _ClusterMergeFormState extends State<ClusterMergeForm> {
  final Map<String, MergeSide> _choices = {};
  final Set<String> _whole = {};
  late ContentResolution _now = widget.review.resolve(_choices, _whole);

  ContentReview get review => widget.review;

  void _choose(List<String> path, MergeSide side) => setState(() {
        final id = pathId(path);
        // The choice above replaces the ones below it.
        _choices
          ..removeWhere((key, _) => key.startsWith('$id/'))
          ..[id] = side;
        _now = review.resolve(_choices, _whole);
      });

  void _chooseAll(MergeSide side) => setState(() {
        _choices.clear();
        for (final conflict in _now.result.conflicts) {
          _choices[pathId(conflict.path.take(1))] = side;
        }
        _now = review.resolve(_choices, _whole);
      });

  void _takeWhole(String id, MergeSide side) => setState(() {
        _whole.add(id);
        _choices
          ..removeWhere((key, _) => key.startsWith('$id/'))
          ..[id] = side;
        _now = review.resolve(_choices, _whole);
      });

  MergeSide? _choiceOf(List<String> path) =>
      ContentResolution.choiceFor(_choices, path);

  // --- names -----------------------------------------------------------------

  String _tr(String key, [Map<String, Object?> args = const {}]) =>
      context.tr(key, args);

  String _scope(String scope) => ModuleContentController.isTypeScope(scope)
      ? _tr('std.merge.type', {'name': _tr(scope.substring('type:'.length))})
      : scope;

  Map<Object?, Object?>? _tabJson(String scope, String id) {
    for (final content in [review.mineContent, review.theirContent]) {
      final tabs = (content['layouts'] as Map?)?[scope];
      for (final tab in tabs is List ? tabs : const []) {
        if (tab is Map && tab['id'] == id) return tab;
      }
    }
    return null;
  }

  String _named(Object? name, String fallback) =>
      name is String && name.trim().isNotEmpty ? _tr(name) : fallback;

  String _tabName(String scope, String id) =>
      _named(_tabJson(scope, id)?['title'], id);

  String _controlName(String scope, String tab, String id) {
    for (final control
        in _tabJson(scope, tab)?['controls'] as List? ?? const []) {
      if (control is Map && control['id'] == id) {
        return _named(control['label'], _named(control['text'], id));
      }
    }
    return id;
  }

  static const _known = {
    'title', 'label', 'text', 'kind', 'unit', 'width', 'requiredLevel', //
    'columns', 'background', 'viewClass', 'tabIcon', 'readBudget', 'groupId',
    'layer', 'placement', 'visibleWhen', 'enabledWhen', 'layerConditions',
    'format', 'faultNotes', 'guidanceNotes', 'data', 'range', 'action', 'image',
    'trigger', 'order', 'defaultTab',
  };

  String _property(String key) {
    if (key.startsWith('@')) {
      final layer = key.substring(1);
      return layer == 'base'
          ? _tr('std.merge.prop.cell')
          : _tr('std.merge.prop.cellAt', {'size': layer});
    }
    final name = key.startsWith('~')
        ? 'order'
        : key.startsWith('=')
            ? key.substring(1)
            : key;
    return _known.contains(name) ? _tr('std.merge.prop.$name') : name;
  }

  /// The lines from the top down to the question at [path], each with the path
  /// a choice made there holds for.
  List<(List<String>, String)> _trail(List<String> path) {
    List<String> to(int length) => path.sublist(0, length);
    final section = path.first;
    switch (section) {
      case 'layouts':
        final scope = path[1];
        return [
          (to(2), _scope(scope)),
          if (path.length > 2)
            if (path[2] != 'tabs')
              (path, _property(path[2]))
            else ...[
              (to(4), _tr('std.merge.tab', {'name': _tabName(scope, path[3])})),
              if (path.length > 4)
                if (path[4] == 'controls' && path.length > 5) ...[
                  (
                    to(6),
                    _tr('std.merge.control',
                        {'name': _controlName(scope, path[3], path[5])})
                  ),
                  if (path.length > 6) (path, _property(path[6])),
                ] else if (path[4] == 'cards' && path.length > 5)
                  (path, _tr('std.merge.card', {'name': path[5]}))
                else
                  (path, _property(path[4])),
            ],
        ];
      case 'localization':
        return [
          (to(1), _tr('std.merge.texts')),
          (path, path.length > 3 ? '${path[3]} (${path[2]})' : path.last),
        ];
      case 'notePolicy':
        return [(path, _property(path.last))];
      case 'policies' || 'tiles' || 'documents':
        return [
          (to(1), _tr('std.merge.$section')),
          (
            path,
            section == 'documents'
                ? _documentName(path.last)
                : path.skip(1).map(_scope).join(' · ')
          ),
        ];
      default:
        return [(path, _tr('std.merge.logo'))];
    }
  }

  String _documentName(String id) {
    for (final content in [review.mineContent, review.theirContent]) {
      final document = (content['documents'] as Map?)?[id];
      if (document is Map) return '${document['fileName']}';
    }
    return id;
  }

  _Line _tree() {
    final root = _Line(const [], '');
    for (final conflict in _now.result.conflicts) {
      var line = root;
      for (final (path, label) in _trail(conflict.path)) {
        line = line.children[pathId(path)] ??= _Line(path, label);
      }
      line.conflict = conflict;
    }
    return root;
  }

  // --- values ----------------------------------------------------------------

  Widget _value(MergeNode? node, List<String> path) {
    Widget text(String value, {bool muted = false}) => Text(value,
        maxLines: 8,
        overflow: TextOverflow.ellipsis,
        style: muted
            ? TextStyle(
                fontStyle: FontStyle.italic,
                color: Theme.of(context).colorScheme.onSurfaceVariant)
            : TextStyle(color: Theme.of(context).colorScheme.onSurface));
    if (node == null) {
      // In a tab or control a missing property is at its default; anything
      // else is not there at all.
      final property = path.length > 4 && path[4] != 'cards' && path.length != 6;
      return text(_tr(property ? 'std.merge.default' : 'std.merge.absent'),
          muted: true);
    }
    if (node is MergeBranch) {
      return text(_tr('std.merge.present'), muted: true);
    }
    final value = (node as MergeLeaf).value;
    final key = path.last;
    if (key.startsWith('~') && value is List) {
      final names = [
        for (final id in value.cast<String>())
          switch (key) {
            '~tabs' => _tabName(path[1], id),
            '~controls' => _controlName(path[1], path[3], id),
            _ => id,
          },
      ];
      return text(names.join('\n'));
    }
    if (key == 'defaultTab') return text(_tabName(path[1], '$value'));
    final image = _imageOf(value);
    if (image != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Image.memory(image,
            height: 96,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image)),
        if ((value! as Map)['imageName'] case final String name)
          text(name, muted: true),
      ]);
    }
    if (value is Map) {
      return text([
        for (final MapEntry(:key, :value) in value.entries)
          if (value != '' && value != null) '$key: ${_plain(value)}',
      ].join('\n'));
    }
    return text(_plain(value));
  }

  static String _plain(Object? value) => switch (value) {
        final List<Object?> list => list.map(_plain).join(', '),
        final Map<Object?, Object?> map =>
          map.entries.map((e) => '${e.key}=${_plain(e.value)}').join(' '),
        _ => '$value',
      };

  Uint8List? _imageOf(Object? value) {
    if (value is! Map) return null;
    final ref = value['imageRef'];
    return ref is String ? review.blob(ref.replaceFirst('sha256-', '')) : null;
  }

  // --- the preview of a tab --------------------------------------------------

  ModuleNode? _nodeFor(String scope) {
    ModuleNode? search(ModuleNode node) {
      if (node.path == scope ||
          (node.typeKey.isNotEmpty &&
              ModuleContentController.typeScope(node.typeKey) == scope)) {
        return node;
      }
      for (final child in node.children) {
        if (search(child) case final found?) return found;
      }
      return null;
    }

    for (final root in widget.app.forest) {
      if (search(root) case final found?) return found;
    }
    return null;
  }

  Future<void> _preview(String scope, String tabId) async {
    final node = _nodeFor(scope);
    if (node == null) return;
    final sides = [
      (_tr('std.merge.thisPanel'), review.tab(MergeSide.mine, scope, tabId)),
      (review.peer.name, review.tab(MergeSide.theirs, scope, tabId)),
    ];
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        child: Scaffold(
          appBar: AppBar(title: LText(_tabName(scope, tabId))),
          body: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final (name, tab) in sides)
              Expanded(
                child: Column(children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(name,
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                  Expanded(
                    child: tab == null
                        ? const Center(child: LText('std.merge.absent'))
                        : CustomModuleTabView(
                            app: widget.app,
                            node: node,
                            tab: tab,
                            previewSession: widget.app.session),
                  ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  // --- layout ----------------------------------------------------------------

  Widget _sideButton(List<String> path, MergeSide side, String label) {
    final chosen = _choiceOf(path) == side;
    return ChoiceChip(
      key: ValueKey('merge.${side.name}:${pathId(path)}'),
      label: Text(label),
      selected: chosen,
      onSelected: (_) => _choose(path, side),
    );
  }

  Widget _side(MergeConflict conflict, MergeSide side, String label) {
    final scheme = Theme.of(context).colorScheme;
    final chosen = _choiceOf(conflict.path) == side;
    return Expanded(
      child: InkWell(
        key: ValueKey('merge.${side.name}:${conflict.id}'),
        onTap: () => _choose(conflict.path, side),
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            border: Border.all(
                color: chosen ? scheme.primary : scheme.outlineVariant,
                width: chosen ? 2 : 1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(
                  chosen
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: chosen ? scheme.primary : scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Expanded(
                  child: Text(label,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelLarge)),
            ]),
            const SizedBox(height: 6),
            _value(side == MergeSide.mine ? conflict.mine : conflict.theirs,
                conflict.path),
          ]),
        ),
      ),
    );
  }

  List<Widget> _lines(_Line line, int depth) {
    final theme = Theme.of(context);
    final mine = _tr('std.merge.thisPanel');
    final theirs = review.peer.name;
    final conflict = line.conflict;
    final isTab = line.path.length == 4 &&
        line.path.first == 'layouts' &&
        line.path[2] == 'tabs';
    return [
      Padding(
        padding: EdgeInsets.only(left: depth * 20.0, top: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(line.label,
                  style: line.children.isEmpty
                      ? theme.textTheme.bodyLarge
                      : theme.textTheme.titleMedium),
              if (line.children.isNotEmpty) ...[
                Text('(${line.conflicts.length})',
                    style: theme.textTheme.bodyMedium),
                _sideButton(line.path, MergeSide.mine, mine),
                _sideButton(line.path, MergeSide.theirs, theirs),
              ],
              if (isTab)
                TextButton.icon(
                  key: ValueKey('merge.preview:${pathId(line.path)}'),
                  onPressed: () => _preview(line.path[1], line.path[3]),
                  icon: const Icon(Icons.visibility_outlined),
                  label: const LText('std.merge.preview'),
                ),
            ],
          ),
          if (conflict != null) ...[
            const SizedBox(height: 6),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _side(conflict, MergeSide.mine, mine),
              const SizedBox(width: 10),
              _side(conflict, MergeSide.theirs, theirs),
            ]),
          ],
        ]),
      ),
      for (final child in line.children.values) ..._lines(child, depth + 1),
    ];
  }

  String _who(ContentVersion version) {
    final t = version.at.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return _tr('std.merge.changedBy', {
      'name': version.author.isEmpty ? '-' : version.author,
      'time': '${t.year}-${two(t.month)}-${two(t.day)} '
          '${two(t.hour)}:${two(t.minute)}',
    });
  }

  Widget _invalid(String id) {
    final scheme = Theme.of(context).colorScheme;
    final name = id.split('/').last.replaceAll('~1', '/').replaceAll('~0', '~');
    return Container(
      key: const Key('merge.invalid'),
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: scheme.errorContainer, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LText('std.merge.invalid',
            args: {'name': _scope(name)},
            style: TextStyle(color: scheme.onErrorContainer)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonal(
              key: const Key('merge.whole.mine'),
              onPressed: () => _takeWhole(id, MergeSide.mine),
              child: const LText('std.merge.thisPanel')),
          FilledButton.tonal(
              key: const Key('merge.whole.theirs'),
              onPressed: () => _takeWhole(id, MergeSide.theirs),
              child: Text(review.peer.name)),
        ]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final open = _now.open;
    final invalid = _now.invalid;
    return Dialog.fullscreen(
      child: Scaffold(
        appBar: AppBar(
          title: LText('std.merge.title', args: {'name': review.peer.name}),
          leading: IconButton(
              key: const Key('merge.cancel'),
              tooltip: context.tr('std.common.cancel'),
              icon: const Icon(Icons.close),
              onPressed: () => Navigator.pop(context)),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(20),
                      children: [
                        const LText('std.merge.help'),
                        const SizedBox(height: 8),
                        Text('${_tr('std.merge.thisPanel')}: '
                            '${_who(review.mine)}'),
                        Text('${review.peer.name}: ${_who(review.theirs)}'),
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          OutlinedButton(
                              key: const Key('merge.all.mine'),
                              onPressed: () => _chooseAll(MergeSide.mine),
                              child: const LText('std.merge.allMine')),
                          OutlinedButton(
                              key: const Key('merge.all.theirs'),
                              onPressed: () => _chooseAll(MergeSide.theirs),
                              child: LText('std.merge.allTheirs',
                                  args: {'name': review.peer.name})),
                        ]),
                        if (invalid != null && open == 0) _invalid(invalid),
                        for (final line in _tree().children.values)
                          ..._lines(line, 0),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Expanded(
                        child: LText(
                            open == 0
                                ? 'std.merge.allAnswered'
                                : 'std.merge.open',
                            args: {'count': open},
                            style: theme.textTheme.bodyLarge),
                      ),
                      FilledButton(
                        key: const Key('merge.apply'),
                        onPressed: _now.complete
                            ? () => Navigator.pop(context, _now)
                            : null,
                        child: const LText('std.merge.apply'),
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
