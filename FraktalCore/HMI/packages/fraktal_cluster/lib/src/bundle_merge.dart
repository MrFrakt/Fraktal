/// Merges two panels' customization down to single properties (cluster spec
/// §5.3). Pure Dart: content in, content and open questions out.
///
/// The content is first turned into a tree in which everything that has an
/// identity is a named child, so tabs, cards and controls are matched by id
/// and not by position. One recursive comparison then serves every level: a
/// side that did not change since the common version gives way to the one that
/// did, and only what both changed differently is a question.
library;

import 'dart:math' as math;

import 'canonical_json.dart';

sealed class MergeNode {
  const MergeNode();
}

/// One value, replaced whole.
class MergeLeaf extends MergeNode {
  final Object? value;
  const MergeLeaf(this.value);
}

class MergeBranch extends MergeNode {
  final Map<String, MergeNode> children;

  /// A record's missing property is a property at its default; a collection's
  /// missing child does not exist.
  final bool record;
  const MergeBranch(this.children, {this.record = false});
}

enum MergeSide { mine, theirs }

/// Something both panels changed, or one changed and the other deleted.
class MergeConflict {
  final List<String> path;

  /// Null = not there on that side (deleted, or a property at its default).
  final MergeNode? mine;
  final MergeNode? theirs;
  const MergeConflict(this.path, this.mine, this.theirs);

  String get id => pathId(path);
}

String pathId(Iterable<String> path) => path
    .map((s) => '/${s.replaceAll('~', '~0').replaceAll('/', '~1')}')
    .join();

class MergeResult {
  final Map<String, Object?> content;

  /// Every question, answered or not. An unanswered one keeps [mine] in
  /// [content].
  final List<MergeConflict> conflicts;
  const MergeResult(this.content, this.conflicts);
}

/// Merges [theirs] into [mine]. [base] is the newest version both came from;
/// null compares two ways: nothing is deleted then, and what a panel is known
/// to have deleted ([deleted], by [pathId]) and the other still has is asked.
///
/// [choices] answers questions by path; an answer at a parent holds for all
/// below it. [whole] names paths that are not to be merged inside.
/// [mineFirst] orders what both sides added at one place; the two panels pass
/// opposite values and so arrive at the same content.
MergeResult mergeContent({
  Map<String, Object?>? base,
  required Map<String, Object?> mine,
  required Map<String, Object?> theirs,
  Set<String> deleted = const {},
  Map<String, MergeSide> choices = const {},
  Set<String> whole = const {},
  bool mineFirst = true,
}) {
  final merge = _Merge(base != null, deleted, choices, whole, mineFirst);
  final tree = merge.node(const [], base == null ? null : contentTree(base),
      contentTree(mine), contentTree(theirs), false, null);
  return MergeResult(treeContent(tree! as MergeBranch), merge.conflicts);
}

/// Paths of everything [before] has and [after] has not, topmost only.
Set<String> removedPaths(
    Map<String, Object?> before, Map<String, Object?> after) {
  final removed = <String>{};
  void walk(List<String> path, MergeBranch a, MergeBranch b) {
    for (final MapEntry(:key, value: child) in a.children.entries) {
      final other = b.children[key];
      if (other == null) {
        if (!a.record) removed.add(pathId([...path, key]));
      } else if (child is MergeBranch && other is MergeBranch) {
        walk([...path, key], child, other);
      }
    }
  }

  walk(const [], contentTree(before), contentTree(after));
  return removed;
}

/// Whether [content] has something at [path].
bool hasPath(MergeBranch tree, String path) {
  MergeNode? node = tree;
  for (final raw in path.split('/').skip(1)) {
    final key = raw.replaceAll('~1', '/').replaceAll('~0', '~');
    node = node is MergeBranch ? node.children[key] : null;
  }
  return node != null;
}

class _Merge {
  _Merge(this.hasBase, this.deleted, this.choices, this.whole, this.mineFirst);
  final bool hasBase;
  final Set<String> deleted;
  final Map<String, MergeSide> choices;
  final Set<String> whole;
  final bool mineFirst;
  final List<MergeConflict> conflicts = [];

  static bool same(MergeNode? a, MergeNode? b) => switch ((a, b)) {
        (null, null) => true,
        (MergeLeaf(value: final x), MergeLeaf(value: final y)) =>
          canonicalJson(x) == canonicalJson(y),
        (MergeBranch(children: final x), MergeBranch(children: final y)) =>
          x.length == y.length &&
              x.keys.every((key) => y.containsKey(key) && same(x[key], y[key])),
        _ => false,
      };

  MergeNode? node(List<String> path, MergeNode? base, MergeNode? mine,
      MergeNode? theirs, bool inRecord, MergeSide? inherited) {
    if (same(mine, theirs)) return mine;
    final id = pathId(path);
    final chosen = choices[id] ?? inherited;
    MergeNode? ask() {
      conflicts.add(MergeConflict(path, mine, theirs));
      return chosen == MergeSide.theirs ? theirs : mine;
    }

    if (path.isNotEmpty && whole.contains(id)) return ask();
    if (path.isNotEmpty && path.last.startsWith('~')) {
      return path.last == '~size'
          ? _size(base, mine, theirs)
          : _order(base, mine, theirs, ask);
    }
    if (hasBase) {
      if (same(mine, base)) return theirs;
      if (same(theirs, base)) return mine;
    } else if (!inRecord && (mine == null || theirs == null)) {
      return deleted.contains(id) ? ask() : mine ?? theirs;
    }
    if (mine is! MergeBranch || theirs is! MergeBranch) return ask();
    // Another kind of control is another control: its settings do not mix.
    if (mine.record &&
        path.length > 1 &&
        path[path.length - 2] == 'controls' &&
        !same(mine.children['kind'], theirs.children['kind'])) {
      return ask();
    }
    final from = base is MergeBranch ? base : null;
    final merged = <String, MergeNode>{};
    for (final key in {...mine.children.keys, ...theirs.children.keys}) {
      final child = node([...path, key], from?.children[key],
          mine.children[key], theirs.children[key], mine.record, chosen);
      if (child != null) merged[key] = child;
    }
    return MergeBranch(merged, record: mine.record);
  }

  /// A grid keeps room for both sides' cells.
  static MergeNode? _size(MergeNode? base, MergeNode? mine, MergeNode? theirs) {
    if (mine == null || theirs == null) return mine ?? theirs;
    int read(MergeNode node, String key) =>
        (((node as MergeLeaf).value as Map)[key] as num).toInt();
    return MergeLeaf({
      for (final key in ['columns', 'rows'])
        key: math.max(read(mine, key), read(theirs, key)),
    });
  }

  /// Only what both sides have can be in a different order; what one added
  /// goes after the item it followed there.
  MergeNode? _order(MergeNode? base, MergeNode? mine, MergeNode? theirs,
      MergeNode? Function() ask) {
    List<String> list(MergeNode? node) =>
        node is MergeLeaf ? (node.value as List).cast<String>() : const [];
    final a = list(mine), b = list(theirs), o = list(base);
    final common = a.toSet().intersection(b.toSet());
    String only(Set<String> kept, List<String> of) =>
        canonicalJson([for (final id in of) if (kept.contains(id)) id]);
    var lead = mineFirst ? a : b;
    if (only(common, a) != only(common, b)) {
      final all = common.intersection(o.toSet());
      final mineMoved = only(all, a) != only(all, o);
      final theirsMoved = only(all, b) != only(all, o);
      if (hasBase && mineMoved != theirsMoved) {
        lead = mineMoved ? a : b;
      } else {
        lead = list(ask());
      }
    }
    final other = identical(lead, a) ? b : a;
    final out = [...lead];
    for (var i = 0; i < other.length; i++) {
      if (out.contains(other[i])) continue;
      var at = 0;
      for (var j = i - 1; j >= 0; j--) {
        final found = out.indexOf(other[j]);
        if (found >= 0) {
          at = found + 1;
          break;
        }
      }
      // Both added here: the leading side's additions come first.
      while (at < out.length && !common.contains(out[at]) &&
          !other.contains(out[at])) {
        at++;
      }
      out.insert(at, other[i]);
    }
    return MergeLeaf(out);
  }
}

// --- the tree ----------------------------------------------------------------

/// Properties that are only valid together, merged as one.
const _controlSets = {
  '=data': {
    'binding', 'bindings', 'seriesLabels', 'states', 'rules', 'defaultToken', //
  },
  '=range': {'minimum', 'maximum', 'yMinimum', 'yMaximum'},
  '=action': {
    'action', 'actionValue', 'confirmation', 'targetPath', 'navigateTarget', //
  },
  '=image': {'imageBase64', 'imageRef', 'imageName'},
};
const _tabSets = {
  '=trigger': {
    'triggerStepNo', 'triggerStepName', 'triggerModes', 'guidanceMode', //
  },
};

Map<String, MergeNode> _properties(
    Map<Object?, Object?> json, Map<String, Set<String>> sets, Set<String> skip) {
  final out = <String, MergeNode>{};
  final grouped = <String, Map<String, Object?>>{};
  for (final MapEntry(:key as String, :value) in json.entries) {
    if (skip.contains(key)) continue;
    final set =
        sets.entries.where((s) => s.value.contains(key)).firstOrNull?.key;
    if (set == null) {
      out[key] = MergeLeaf(value);
    } else {
      (grouped[set] ??= {})[key] = value;
    }
  }
  for (final MapEntry(:key, :value) in grouped.entries) {
    out[key] = MergeLeaf(value);
  }
  return out;
}

Map<String, Object?> _plain(MergeBranch branch, Set<String> skip) => {
      for (final MapEntry(:key, :value) in branch.children.entries)
        if (!skip.contains(key))
          if (key.startsWith('='))
            ...((value as MergeLeaf).value as Map).cast<String, Object?>()
          else
            key: (value as MergeLeaf).value,
    };

MergeBranch _collection(Object? json, MergeNode Function(Object? value) child) =>
    MergeBranch({
      if (json is Map)
        for (final MapEntry(:key, :value) in json.entries)
          key as String: child(value),
    });

MergeBranch contentTree(Map<String, Object?> content) => MergeBranch({
      if (content['logo'] case final logo?) 'logo': MergeLeaf(logo),
      'notePolicy': _collection(content['notePolicy'], MergeLeaf.new),
      'localization': _collection(
          content['localization'],
          (scope) => _collection(
              scope, (language) => _collection(language, MergeLeaf.new))),
      'documents': _collection(content['documents'], MergeLeaf.new),
      'policies': _collection(content['policies'],
          (module) => _collection(module, MergeLeaf.new)),
      'tiles': _collection(content['tiles'], MergeLeaf.new),
      'layouts': _collection(content['layouts'], (tabs) => _layout(tabs as List)),
    });

MergeBranch _layout(List<Object?> tabs) => MergeBranch(record: true, {
      '~tabs': MergeLeaf([for (final tab in tabs) (tab as Map)['id']]),
      for (final tab in tabs)
        if ((tab as Map)['isDefault'] == true)
          'defaultTab': MergeLeaf(tab['id']),
      'tabs': MergeBranch(
          {for (final tab in tabs) (tab as Map)['id'] as String: _tab(tab)}),
    });

const _tabParts = {'isDefault', 'cards', 'controls', 'grid'};

String _cardKey(Map<Object?, Object?> card) => card['groupId'] == null
    ? '${card['kind']}'
    : '${card['kind']}:${card['groupId']}';

MergeBranch _tab(Map<Object?, Object?> tab) {
  final cards = (tab['cards'] as List? ?? const []).cast<Map<Object?, Object?>>();
  final controls =
      (tab['controls'] as List? ?? const []).cast<Map<Object?, Object?>>();
  final grid = tab['grid'] as Map?;
  final layers = <String, Map<Object?, Object?>>{
    if (grid != null) 'base': grid['base'] as Map,
    if (grid?['variants'] case final Map variants)
      for (final MapEntry(:key, :value) in variants.entries)
        key as String: value as Map,
  };
  return MergeBranch(record: true, {
    ..._properties(tab, _tabSets, _tabParts),
    if (cards.isNotEmpty) ...{
      '~cards': MergeLeaf([for (final card in cards) _cardKey(card)]),
      'cards': MergeBranch(
          {for (final card in cards) _cardKey(card): MergeLeaf(card)}),
    },
    if (controls.isNotEmpty) ...{
      '~controls': MergeLeaf([for (final control in controls) control['id']]),
      'controls': MergeBranch({
        for (final control in controls)
          control['id'] as String: MergeBranch(record: true, {
            ..._properties(control, _controlSets, const {}),
            // A cell belongs to its control: it is placed, kept and deleted
            // with it.
            for (final MapEntry(:key, :value) in layers.entries)
              if ((value['cells'] as Map)[control['id']] case final cell?)
                '@$key': MergeLeaf(cell),
          }),
      }),
    },
    if (layers.isNotEmpty)
      'grid': MergeBranch({
        for (final MapEntry(:key, :value) in layers.entries)
          key: MergeBranch(record: true, {
            '~size': MergeLeaf(
                {'columns': value['columns'], 'rows': value['rows']}),
          }),
      }),
  });
}

MergeBranch? _branch(MergeBranch parent, String key) =>
    parent.children[key] as MergeBranch?;

Object? _leaf(MergeBranch parent, String key) =>
    (parent.children[key] as MergeLeaf?)?.value;

/// The children of [parent]'s [name] in the order of its `~name`.
List<MapEntry<String, MergeNode>> _ordered(MergeBranch parent, String name) {
  final children = _branch(parent, name)?.children ?? const {};
  final order = (_leaf(parent, '~$name') as List? ?? const []).cast<String>();
  final rest = children.keys.where((id) => !order.contains(id)).toList()..sort();
  return [
    for (final id in [...order, ...rest])
      if (children[id] case final child?) MapEntry(id, child),
  ];
}

Map<String, Object?> treeContent(MergeBranch tree) {
  Object? plain(MergeNode node) => switch (node) {
        MergeLeaf(:final value) => value,
        MergeBranch(:final children) => {
            for (final MapEntry(:key, :value) in children.entries)
              if (plain(value) case final child
                  when value is MergeLeaf || (child as Map).isNotEmpty)
                key: child,
          },
      };
  return {
    for (final key in [
      'logo', 'notePolicy', 'localization', 'documents', 'policies', 'tiles', //
    ])
      if (tree.children[key] case final node?) key: plain(node),
    'layouts': {
      for (final MapEntry(:key, :value)
          in _branch(tree, 'layouts')?.children.entries ??
              const <MapEntry<String, MergeNode>>[])
        if (_layoutJson(value as MergeBranch) case final tabs
            when tabs.isNotEmpty)
          key: tabs,
    },
  };
}

List<Object?> _layoutJson(MergeBranch layout) {
  final defaultTab = _leaf(layout, 'defaultTab');
  return [
    for (final MapEntry(:key, :value) in _ordered(layout, 'tabs'))
      _tabJson(value as MergeBranch, key == defaultTab),
  ];
}

Map<String, Object?> _tabJson(MergeBranch tab, bool isDefault) {
  final cards = _ordered(tab, 'cards');
  final controls = _ordered(tab, 'controls');
  Map<String, Object?> layer(String name, MergeBranch grid) {
    final cells = {
      for (final MapEntry(:key, :value) in controls)
        if (_leaf(value as MergeBranch, '@$name') case final Map cell)
          key: cell,
    };
    // One side may have made the grid smaller while the other placed a
    // control where it was: the grid keeps the control.
    int needed(String size, String at, String span) => [
          ((_leaf(grid, '~size') as Map)[size] as num).toInt(),
          for (final cell in cells.values)
            ((cell[at] as num) + (cell[span] as num)).toInt(),
        ].reduce(math.max);
    return {
      'columns': needed('columns', 'column', 'columnSpan'),
      'rows': needed('rows', 'row', 'rowSpan'),
      'cells': cells,
    };
  }

  final layers = _branch(tab, 'grid')?.children ?? const {};
  final variants = {
    for (final MapEntry(:key, :value) in layers.entries)
      if (key != 'base') key: layer(key, value as MergeBranch),
  };
  return {
    ..._plain(tab, const {'cards', '~cards', 'controls', '~controls', 'grid'}),
    if (isDefault) 'isDefault': true,
    if (cards.isNotEmpty)
      'cards': [for (final card in cards) (card.value as MergeLeaf).value],
    if (layers['base'] case final MergeBranch base)
      'grid': {
        'base': layer('base', base),
        if (variants.isNotEmpty) 'variants': variants,
      },
    'controls': [
      for (final control in controls)
        _plain(control.value as MergeBranch, {
          for (final key in (control.value as MergeBranch).children.keys)
            if (key.startsWith('@')) key,
        }),
    ],
  };
}
