// HMI cluster spec §5: layouts, texts, pictures and documents reach every
// panel; what two panels changed differently waits for an ADMIN.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/bundle_merge.dart';
import 'package:fraktal_hmi/content/canonical_json.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/data/panel_key_store.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/catalog_csv.dart';
import 'package:fraktal_hmi/localization/catalog_store.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/peer/peer_runtime_io.dart';
import 'package:fraktal_hmi/state/cluster_controller.dart';
import 'package:fraktal_hmi/state/content_sync.dart';

const _ids = [
  '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d',
  '1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e',
  '2c3d4e5f-6a7b-4c8d-9e0f-1a2b3c4d5e6f',
];
const _caps = ModuleTabCapabilities();

ModuleControlDefinition _control(String id, String label) =>
    ModuleControlDefinition.fromJson({
      'id': id,
      'kind': 'value',
      'label': label,
      'binding': 'Press.X',
      'bindings': ['Press.X'],
    })!;

ModuleTabDefinition _tab(String id, String title,
        [List<ModuleControlDefinition> controls = const []]) =>
    ModuleTabDefinition(
        id: id, title: title, kind: ModuleTabKind.custom, controls: controls);

final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, //
]);
final _pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 test'));

/// Runs [onSave] once, while the next save of either store is under way.
class _Interrupt {
  void Function()? onSave;
  Future<void> saving() async {
    final run = onSave;
    onSave = null;
    run?.call();
  }
}

class _ContentStore extends MemoryContentStore {
  _ContentStore(this.interrupt);
  final _Interrupt interrupt;
  @override
  Future<void> save(Map<String, Object?> value) async {
    await interrupt.saving();
    await super.save(value);
  }
}

class _CatalogStore extends MemoryCatalogStore {
  _CatalogStore(this.interrupt);
  final _Interrupt interrupt;
  @override
  Future<void> save(Map<String, Object?> value) async {
    await interrupt.saving();
    await super.save(value);
  }
}

class _Panel {
  _Panel(this.repo, this.id, {MemoryPanelKeyStore? keys})
      : keys = keys ?? MemoryPanelKeyStore() {
    localization = LocalizationController(
        store: _CatalogStore(savingTexts),
        enabledLanguages: {'en'},
        activeLanguage: 'en');
    content = ModuleContentController(
        store: _ContentStore(savingContent), localization: localization);
    start(const ClusterSettings());
  }
  final SimRepository repo;
  final String id;
  final savingTexts = _Interrupt(), savingContent = _Interrupt();
  Duration settle = const Duration(milliseconds: 20);
  late final LocalizationController localization;
  final MemoryPanelKeyStore keys;
  final ContentStore history = MemoryContentStore();
  late final ModuleContentController content;
  late ClusterController cluster;
  late ContentSync sync;
  late StreamSubscription<Object?> feed;

  void start(ClusterSettings settings) {
    cluster = ClusterController(
        runtime: NativePeerRuntime(),
        keyStore: keys,
        heartbeatInterval: const Duration(days: 1))
      ..configure(panelId: id, settings: settings);
    sync = ContentSync(cluster, content, localization,
        store: history, settle: settle)
      ..author = () => 'user-${id[0]}';
    feed = repo.forest().listen((forest) =>
        cluster.observe(repo, forest.last.panels, live: true));
  }

  Future<void> stop() async {
    await feed.cancel();
    sync.dispose();
    await cluster.runtime.stop();
    cluster.dispose();
  }

  /// The switch goes on as the panels page does it.
  Future<bool> join([ReviewAsk? ask]) async {
    final socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    final port = socket.port;
    await socket.close();
    expect(
        await sync.whileJoining(() => cluster.switchOn(ClusterSettings(
            name: 'P${id[0]}', address: '127.0.0.1', port: port))),
        '');
    await pumpEventQueue();
    final joined = await sync.reconcile(ask ?? (_) async => fail('no question'));
    if (!joined) await cluster.switchOff();
    return joined;
  }

  Future<void> publish(List<ModuleTabDefinition> tabs, {String at = 'Press'}) =>
      content.publishTabs(at, tabs, _caps, author: 'user-${id[0]}');

  List<ModuleTabDefinition> get tabs => [
        for (final tab in content.tabsFor('Press', _caps))
          if (tab.kind == ModuleTabKind.custom) tab,
      ];
  String get titles => tabs.map((t) => t.title).join(',');
  String get hash => canonicalHash(content.clusterContent());
}

Future<void> _until(bool Function() done, [String? reason]) async {
  for (var i = 0; i < 300 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue, reason: reason);
}

/// Answers every question with [side].
ReviewAsk _all(MergeSide side, [List<String>? asked]) => (review) async {
      final open = review.resolve(const {}, const {});
      asked?.addAll(open.result.conflicts.map((c) => c.id));
      return review.resolve(
          {for (final c in open.result.conflicts) c.id: side}, const {});
    };

void main() {
  late SimRepository repo;
  final panels = <_Panel>[];
  _Panel add(int index) {
    final panel = _Panel(repo, _ids[index]);
    panels.add(panel);
    return panel;
  }

  setUp(() async {
    repo = SimRepository();
    final demo = (await repo.forest().first).last.panels!;
    for (final row in demo.rows) {
      await repo.removePanel('StationA', row.panelId);
    }
  });
  tearDown(() async {
    for (final panel in panels) {
      await panel.stop();
    }
    panels.clear();
    repo.dispose();
  });

  test('joining merges, then every kind of change reaches the others',
      () async {
    final a = add(0), b = add(1), c = add(2);
    await pumpEventQueue();
    await a.publish([_tab('t1', 'from a')]);
    await b.publish([_tab('t2', 'from b')], at: 'Other');
    await a.join();
    await b.join();
    await c.join();
    await _until(() => a.hash == b.hash && b.hash == c.hash);
    expect(a.content.hasLayout('Other'), isTrue);
    expect(c.titles, 'from a');

    await a.publish([_tab('t1', 'edited')]);
    await _until(() => b.titles == 'edited' && c.titles == 'edited');
    expect(b.content.revisionsFor('Press').first.author, 'user-0');
    expect(b.sync.standing, isNotEmpty);

    await b.content.setLogo(bytes: _png, fileName: 'logo.png');
    await _until(() => a.content.logo?.imageName == 'logo.png');
    expect(base64Decode(a.content.logo!.imageBase64), _png);
    await b.content.addPdf(
        modulePath: 'Press', fileName: 'm.pdf', bytes: _pdf,
        title: 'Manual', uploadedBy: 'b');
    await _until(() => c.content.documentsFor('Press').isNotEmpty);
    final document = c.content.documentsFor('Press').single;
    expect(document.bytes, _pdf);
    expect(c.localization.resolve(document.titleKey), 'Manual');
    await c.content.removeDocument(document);
    await _until(() => a.content.documentsFor('Press').isEmpty);
    await a.content.setRequiredLevel(
        'Press', ModuleSection.history, AccessLevel.admin);
    await _until(() => b.content.requiredLevel('Press', ModuleSection.history) ==
        AccessLevel.admin);
    await a.localization.importCsv(CatalogScope.project, 'en',
        a.localization.exportCsv(CatalogScope.project, 'en'));
    await _until(() => a.hash == c.hash);
    await a.content.clearLogo();
    await a.content.clearLayout('Press', _caps, author: 'x');
    await _until(() => !c.content.hasLayout('Press') && c.content.logo == null);
    await a.content.restoreRevision(
        'Press', a.content.revisionsFor('Press').first.id, _caps, author: 'x');
    await _until(() => c.titles == 'edited');
    await _until(() => a.hash == b.hash && b.hash == c.hash);
  });

  test('two panels that change different things need nobody', () async {
    final a = add(0), b = add(1);
    await a.publish([
      _tab('t1', 'x', [_control('c1', 'one'), _control('c2', 'two')])
    ]);
    await a.join();
    await b.join();
    await _until(() => a.hash == b.hash);
    a.sync.draftOpen = true;
    b.sync.draftOpen = true;
    await a.publish([
      _tab('t1', 'x', [_control('c1', 'ONE'), _control('c2', 'two')])
    ]);
    await b.publish([
      _tab('t1', 'x', [_control('c1', 'one'), _control('c2', 'TWO')])
    ]);
    await _until(() =>
        a.sync.standing[_ids[1]] == ContentStanding.waiting &&
        b.sync.standing[_ids[0]] == ContentStanding.waiting);
    expect(a.sync.needsReview || b.sync.needsReview, isFalse);
    expect(a.tabs.single.controls.last.label, 'two', reason: 'draft open');
    a.sync.draftOpen = false;
    b.sync.draftOpen = false;
    await _until(() => a.hash == b.hash);
    expect([for (final c in a.tabs.single.controls) c.label], ['ONE', 'TWO']);
  });

  // An edit made while another panel's change is being taken in was counted as
  // sent, or overwritten, and stayed on its panel until the next edit there.
  for (final (name, point) in [
    ('texts', (_Panel p) => p.savingTexts),
    ('layouts', (_Panel p) => p.savingContent),
  ]) {
    test('an edit while the $name of another panel are stored reaches it',
        () async {
      final a = add(0), b = add(1);
      await a.join();
      await b.join();
      await _until(() => a.hash == b.hash);
      late Future<void> edit;
      point(b).onSave = () => edit = b.publish([_tab('t2', 'b')], at: 'Other');
      await a.publish([_tab('t1', 'a')]);
      await _until(() => b.titles == 'a');
      await edit;
      await _until(() => a.content.hasLayout('Other'));
      expect((a.titles, a.hash), ('a', b.hash));
    });
  }

  test('an edit is sent although another change came in before it was',
      () async {
    final a = add(0);
    final b = add(1);
    await a.join();
    await b.sync.cluster.switchOff();
    await b.stop();
    b
      ..settle = const Duration(milliseconds: 500)
      ..start(const ClusterSettings());
    await b.join();
    await _until(() => a.hash == b.hash);
    await b.publish([_tab('t2', 'b')], at: 'Other');
    await a.publish([_tab('t1', 'a')]);
    await _until(() => b.titles == 'a');
    await _until(() => a.content.hasLayout('Other'));
    expect(a.hash, b.hash);
  });

  test('an edit made while an ADMIN answers is kept and sent', () async {
    final a = add(0), b = add(1);
    await a.publish([_tab('t1', 'x')]);
    await a.join();
    await b.join();
    await _until(() => a.hash == b.hash);
    a.sync.draftOpen = b.sync.draftOpen = true;
    await a.publish([_tab('t1', 'A')]);
    await b.publish([_tab('t1', 'B')]);
    await _until(() =>
        a.sync.standing[_ids[1]] == ContentStanding.waiting &&
        b.sync.standing[_ids[0]] == ContentStanding.waiting);
    a.sync.draftOpen = b.sync.draftOpen = false;
    await _until(() => b.sync.needsReview);
    var asked = 0;
    expect(await b.sync.reconcile((review) async {
      if (asked++ == 0) {
        await b.publish([_tab('t2', 'late')], at: 'Other');
        await Future<void>.delayed(const Duration(milliseconds: 60));
      }
      return _all(MergeSide.mine)(review);
    }), isTrue);
    await _until(() => a.titles == 'B' && a.content.hasLayout('Other'));
    expect(a.hash, b.hash);

    // Also when the answer is to leave everything as it is.
    a.sync.draftOpen = b.sync.draftOpen = true;
    await a.publish([_tab('t1', 'A2')]);
    await b.publish([_tab('t1', 'B2')]);
    await _until(() => a.sync.standing[_ids[1]] == ContentStanding.waiting);
    a.sync.draftOpen = b.sync.draftOpen = false;
    await _until(() => a.sync.needsReview && b.sync.needsReview);
    expect(await b.sync.reconcile((_) async {
      await b.publish([_tab('t3', 'later')], at: 'Third');
      await Future<void>.delayed(const Duration(milliseconds: 60));
      return null;
    }), isFalse);
    final before = b.cluster.contentHash();
    await _until(() => b.cluster.contentHash() != before,
        'the edit became a version');
  });

  test('texts go back when the rest of a change is refused', () async {
    final a = add(0);
    final profile = {
      ...a.content.clusterContent(),
      'localization': {
        'standard': {
          'en': {'std.settings.sizeLarge': 'Huge'}
        },
        'project': <String, Object?>{},
      },
    };
    a.savingContent.onSave = () => throw StateError('disk full');
    await expectLater(
        a.content.applyClusterContent(profile, const {},
            replaces: a.hash, author: '', comment: ''),
        throwsStateError);
    expect(a.localization.resolve('std.settings.sizeLarge'), 'Large');
    await a.localization.load();
    expect(a.localization.resolve('std.settings.sizeLarge'), 'Large');
  });

  test('a real conflict waits, and one answer settles it everywhere',
      () async {
    final a = add(0), b = add(1), c = add(2);
    await a.publish([_tab('t1', 'x')]);
    await a.join();
    await b.join();
    await c.join();
    await _until(() => a.hash == b.hash && b.hash == c.hash);
    a.sync.draftOpen = true;
    b.sync.draftOpen = true;
    c.sync.draftOpen = true;
    await a.publish([_tab('t1', 'A')]);
    await b.publish([_tab('t1', 'B')]);
    await _until(() =>
        a.sync.standing[_ids[1]] == ContentStanding.waiting &&
        b.sync.standing[_ids[0]] == ContentStanding.waiting);
    a.sync.draftOpen = false;
    b.sync.draftOpen = false;
    await _until(() => a.sync.needsReview && b.sync.needsReview);
    expect((a.titles, b.titles), ('A', 'B'));

    expect(await b.sync.reconcile((_) async => null), isFalse);
    expect(b.titles, 'B');
    c.sync.draftOpen = false;
    final asked = <String>[];
    expect(await b.sync.reconcile(_all(MergeSide.theirs, asked)), isTrue);
    expect(asked, contains('/layouts/Press/tabs/t1/title'));
    await _until(() => a.hash == b.hash && b.hash == c.hash);
    expect(c.titles, 'A');
    await _until(() => !a.sync.needsReview && !b.sync.needsReview);
  });

  test('joining with a conflict: declined leaves all as it was', () async {
    final a = add(0), b = add(1);
    await a.publish([_tab('t1', 'A')]);
    await b.publish([_tab('t1', 'B')]);
    await a.join();
    final before = b.hash;
    expect(await b.join((_) async => null), isFalse);
    expect(b.cluster.enabled, isFalse);
    expect(b.hash, before);
    expect(b.content.revisionsFor('Press'), hasLength(1));
    expect(a.titles, 'A');
    expect(await b.join(_all(MergeSide.mine)), isTrue);
    await _until(() => a.titles == 'B');
  });

  test('a panel that was off gets the changes and gives its own', () async {
    final a = add(0), b = add(1);
    await a.publish([_tab('t1', 'x'), _tab('t2', 'y')]);
    await a.join();
    await b.join();
    await _until(() => a.hash == b.hash);
    final settings = b.cluster.settings;
    await b.stop();
    await a.publish([_tab('t2', 'y')]); // t1 deleted
    await b.publish([_tab('t1', 'x'), _tab('t2', 'y'), _tab('t3', 'z')]);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    b.start(settings);
    await _until(() => a.hash == b.hash && a.titles == 'y,z');
  });

  test('a panel that lost its content gets it back', () async {
    final a = add(0), b = add(1);
    await a.publish([_tab('t1', 'x')]);
    await a.join();
    await b.join();
    await _until(() => a.hash == b.hash);
    final settings = b.cluster.settings;
    await b.stop();
    await b.content.clearLayout('Press', _caps, author: 'disk');
    b.start(settings);
    await _until(() => b.titles == 'x');
    expect(a.titles, 'x');
  });

  test('a content this panel cannot show changes nothing', () async {
    final a = add(0);
    await a.publish([_tab('t1', 'x')]);
    final before = a.hash;
    final broken = {
      ...a.content.clusterContent(),
      'layouts': {
        'Press': [
          {'id': 't', 'kind': 'custom', 'title': 5, 'controls': 3},
        ],
      },
    };
    expect(() => a.content.checkClusterContent(broken, const {}),
        throwsA(isA<ClusterContentInvalid>()
            .having((e) => e.path, 'path', '/layouts/Press')));
    await expectLater(
        a.content.applyClusterContent(broken, const {},
            replaces: before, author: '', comment: ''),
        throwsA(isA<ClusterContentInvalid>()));
    expect(a.hash, before);
  });
}
