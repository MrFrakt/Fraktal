// HMI cluster spec §5.3: merging two panels' customization, level by level.
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/bundle_merge.dart';
import 'package:fraktal_hmi/content/canonical_json.dart';

typedef J = Map<String, Object?>;

J control(String id, [J more = const {}]) =>
    {'id': id, 'kind': 'value', 'label': id, 'binding': 'a', 'bindings': ['a'], ...more};
J tab(String id, {List<J> controls = const [], J more = const {}}) =>
    {'id': id, 'title': id, 'kind': 'custom', ...more, 'controls': controls};
J content({J layouts = const {}, J more = const {}}) =>
    {'notePolicy': {'faultNotes': 'technician'}, 'layouts': layouts, ...more};
J press(List<J> tabs) => content(layouts: {'Press': tabs});
J cell(int c, int r) =>
    {'column': c, 'row': r, 'columnSpan': 1, 'rowSpan': 1};
J grid(int c, int r, J cells) =>
    {'grid': {'base': {'columns': c, 'rows': r, 'cells': cells}}};

List<J> tabsOf(J c) => ((c['layouts'] as Map)['Press'] as List).cast<J>();
List<J> controlsOf(J c) => (tabsOf(c).first['controls'] as List).cast<J>();
List<Object?> ids(List<J> of) => [for (final item in of) item['id']];

/// Merges both ways, as the two panels would, and expects one outcome.
MergeResult merge(J? base, J mine, J theirs,
    {Set<String> deleted = const {}}) {
  final here = mergeContent(
      base: base, mine: mine, theirs: theirs, deleted: deleted);
  final there = mergeContent(
      base: base, mine: theirs, theirs: mine, deleted: deleted, mineFirst: false);
  expect([for (final c in here.conflicts) c.id],
      unorderedEquals([for (final c in there.conflicts) c.id]));
  if (here.conflicts.isEmpty) {
    expect(canonicalHash(there.content), canonicalHash(here.content));
  }
  return here;
}

List<String> asked(MergeResult r) => [for (final c in r.conflicts) c.id];

void main() {
  test('content survives the tree unchanged', () {
    final c = content(layouts: {
      'Press': [
        tab('t1', controls: [control('c1'), control('c2')], more: {
          'triggerStepNo': 0,
          'cards': [
            {'kind': 'status'},
            {'kind': 'authored', 'groupId': 'g1', 'hidden': true},
          ],
          'grid': {
            'base': {'columns': 4, 'rows': 4, 'cells': {'c1': cell(0, 0)}},
            'variants': {
              'large': {'columns': 6, 'rows': 2, 'cells': {'c2': cell(5, 1)}},
            },
          },
        }),
        tab('t2', more: {'isDefault': true}),
      ],
    }, more: {
      'logo': {'imageRef': 'sha256-x', 'imageName': 'l.png'},
      'localization': {
        'project': {'en': {'project.a/b~c': 'x'}},
      },
      'documents': {'d': {'sha256': 'y'}},
      'policies': {'Press': {'history': 'admin'}},
      'tiles': {'type:x': {'metrics': <Object?>[]}},
    });
    expect(canonicalJson(treeContent(contentTree(c))), canonicalJson(c));
  });

  test('one side changed: taken; both alike: no question', () {
    final base = press([tab('t', controls: [control('c1')])]);
    final edited = press([tab('t', controls: [control('c1', {'label': 'x'})])]);
    expect(controlsOf(merge(base, base, edited).content).single['label'], 'x');
    expect(merge(base, edited, edited).conflicts, isEmpty);
  });

  test('two properties of one control merge, the same one is asked', () {
    final base = press([tab('t', controls: [control('c1')])]);
    final label = press([tab('t', controls: [control('c1', {'label': 'x'})])]);
    final unit = press([tab('t', controls: [control('c1', {'unit': 'mm'})])]);
    final merged = merge(base, label, unit);
    expect(merged.conflicts, isEmpty);
    expect(controlsOf(merged.content).single, containsPair('unit', 'mm'));
    expect(controlsOf(merged.content).single, containsPair('label', 'x'));

    final other = press([tab('t', controls: [control('c1', {'label': 'y'})])]);
    const at = '/layouts/Press/tabs/t/controls/c1/label';
    expect(asked(merge(base, label, other)), [at]);
    for (final (path, side, expected) in [
      (at, MergeSide.theirs, 'y'),
      (at, MergeSide.mine, 'x'),
      ('/layouts/Press', MergeSide.theirs, 'y'),
    ]) {
      final chosen = mergeContent(
          base: base, mine: label, theirs: other, choices: {path: side});
      expect(controlsOf(chosen.content).single['label'], expected);
      expect(asked(chosen), [at], reason: 'the question stays listed');
    }
  });

  test('settings that belong together are one question', () {
    final base = press([tab('t', controls: [control('c1')])]);
    final a = press([
      tab('t', controls: [control('c1', {'binding': 'b', 'bindings': ['b']})])
    ]);
    final b = press([
      tab('t', controls: [control('c1', {'seriesLabels': ['s']})])
    ]);
    expect(asked(merge(base, a, b)),
        ['/layouts/Press/tabs/t/controls/c1/=data']);
    final kind = press([
      tab('t', controls: [control('c1', {'kind': 'level', 'label': 'x'})])
    ]);
    final other = press([
      tab('t', controls: [control('c1', {'kind': 'chart'})])
    ]);
    expect(asked(merge(base, kind, other)),
        ['/layouts/Press/tabs/t/controls/c1']);
  });

  test('moving different controls is no question; the grid keeps both', () {
    J at(J c1, J c2, [int columns = 4]) => press([
          tab('t',
              controls: [control('c1'), control('c2')],
              more: grid(columns, 4, {'c1': c1, 'c2': c2})),
        ]);
    final base = at(cell(0, 0), cell(1, 0));
    final merged =
        merge(base, at(cell(3, 3), cell(1, 0)), at(cell(0, 0), cell(1, 1), 2));
    expect(merged.conflicts, isEmpty);
    expect(tabsOf(merged.content).single['grid'],
        grid(4, 4, {'c1': cell(3, 3), 'c2': cell(1, 1)})['grid']);
    expect(
        asked(merge(
            base, at(cell(2, 0), cell(1, 0)), at(cell(3, 0), cell(1, 0)))),
        ['/layouts/Press/tabs/t/controls/c1/@base']);
  });

  test('additions keep their place, two new orders are asked', () {
    J order(List<String> of) =>
        press([tab('t', controls: [for (final id in of) control(id)])]);
    final base = order(['a', 'b', 'c']);
    final added = merge(base, order(['a', 'x', 'b', 'c']),
        order(['a', 'y', 'b', 'c', 'z']));
    expect(added.conflicts, isEmpty);
    expect(ids(controlsOf(added.content)), ['a', 'x', 'y', 'b', 'c', 'z']);
    final moved =
        merge(base, order(['c', 'a', 'b']), order(['a', 'b', 'c', 'z']));
    expect(moved.conflicts, isEmpty);
    expect(ids(controlsOf(moved.content)), ['c', 'z', 'a', 'b']);
    expect(asked(merge(base, order(['c', 'a', 'b']), order(['b', 'a', 'c']))),
        ['/layouts/Press/tabs/t/~0controls']);
  });

  test('deleted here and unchanged there: gone; edited there: asked', () {
    final base = press([tab('t', controls: [control('c1'), control('c2')])]);
    final deleted = press([tab('t', controls: [control('c2')])]);
    final gone = merge(base, deleted, base);
    expect(gone.conflicts, isEmpty);
    expect(ids(controlsOf(gone.content)), ['c2']);
    final edited = press([
      tab('t', controls: [control('c1', {'label': 'x'}), control('c2')])
    ]);
    final question = merge(base, deleted, edited);
    expect(asked(question), ['/layouts/Press/tabs/t/controls/c1']);
    expect(question.conflicts.single.mine, isNull);
    final kept = mergeContent(
        base: base,
        mine: deleted,
        theirs: edited,
        choices: {question.conflicts.single.id: MergeSide.theirs});
    expect(ids(controlsOf(kept.content)), ['c1', 'c2']);
    final all = merge(base, content(), base);
    expect(all.content['layouts'], isEmpty);
  });

  test('without a common version nothing is deleted silently', () {
    final a = press([tab('t1'), tab('t2')]);
    final b = press([tab('t2'), tab('t3')]);
    final merged = merge(null, a, b);
    expect(merged.conflicts, isEmpty);
    expect(ids(tabsOf(merged.content)), ['t1', 't2', 't3']);
    expect(asked(merge(null, a, b, deleted: {'/layouts/Press/tabs/t1'})),
        ['/layouts/Press/tabs/t1']);
    // A property at its default is a value, not something missing.
    final hidden = press([tab('t1', more: {'columns': 2}), tab('t2')]);
    expect(asked(merge(null, a, hidden)), ['/layouts/Press/tabs/t1/columns']);
    expect(removedPaths(a, b), {'/layouts/Press/tabs/t1'});
    expect(removedPaths(a, content()), {'/layouts/Press'});
    expect(hasPath(contentTree(a), '/layouts/Press/tabs/t1'), isTrue);
    expect(hasPath(contentTree(b), '/layouts/Press/tabs/t1'), isFalse);
  });

  test('cards, tiles, texts, levels, documents, logo and the default tab', () {
    J card(String kind, [J more = const {}]) => {'kind': kind, ...more};
    J with_(List<J> cards, {J more = const {}, bool first = true}) =>
        content(layouts: {
          'Press': [
            tab('t1', more: {'cards': cards, if (first) 'isDefault': true}),
            tab('t2', more: {if (!first) 'isDefault': true}),
          ],
        }, more: more);
    J texts(J en) => {'localization': {'project': {'en': en}}};
    final base = with_([card('a'), card('b')], more: texts({'k': '1'}));
    final merged = merge(
        base,
        with_([card('a', {'hidden': true}), card('b')], more: {
          ...texts({'k': '1', 'm': '2'}),
          'tiles': {'x': {'metrics': 1}},
        }),
        with_([card('a'), card('b', {'hidden': true})], first: false, more: {
          ...texts({'k': '3'}),
          'policies': {'Press': {'history': 'admin'}},
          'documents': {'d': {'sha256': 'y'}},
          'logo': {'imageRef': 'z'},
        }));
    expect(merged.conflicts, isEmpty);
    expect(tabsOf(merged.content).first['cards'], [
      card('a', {'hidden': true}),
      card('b', {'hidden': true}),
    ]);
    expect(tabsOf(merged.content).last['isDefault'], isTrue);
    expect(tabsOf(merged.content).first.containsKey('isDefault'), isFalse);
    expect(merged.content['localization'],
        texts({'k': '3', 'm': '2'})['localization']);
    expect(merged.content.keys,
        containsAll(['tiles', 'policies', 'documents', 'logo']));
    expect(
        asked(merge(base, with_([card('a'), card('b')], more: texts({'k': 'x'})),
            with_([card('a'), card('b')], more: texts({})))),
        ['/localization/project/en/k']);
  });

  test('a path marked whole is one question', () {
    final a = press([tab('t1')]);
    final b = press([tab('t2')]);
    final result = mergeContent(
        base: null,
        mine: a,
        theirs: b,
        whole: {'/layouts/Press'},
        choices: {'/layouts/Press': MergeSide.theirs});
    expect(asked(result), ['/layouts/Press']);
    expect(ids(tabsOf(result.content)), ['t2']);
  });
}
