// HMI cluster spec §2, §3.2, §4, §5.0: the "Cluster update" switch, the
// panel's registry row, its heartbeat and the panels it can reach.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/panel_key_store.dart';
import 'package:fraktal_hmi/data/panel_key_store_io.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/hmi_panel.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/peer/gateway_link.dart';
import 'package:fraktal_hmi/peer/peer_runtime.dart';
import 'package:fraktal_hmi/peer/peer_runtime_io.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/cluster_controller.dart';
import 'package:fraktal_hmi/state/gateway_cluster_controller.dart';
import 'package:fraktal_hmi/ui/panels_page.dart';

const _id = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d';
const _otherId = '1b2c3d4e-5f6a-4b7c-8d9e-0f1a2b3c4d5e';

class _FakeRuntime implements PeerRuntime {
  String? startFailure;
  PeerState answer = PeerState.reachable;
  String? Function(String)? keyOf;
  @override
  bool supported = true;
  @override
  bool running = false;
  @override
  String newKey() => '11' * 32;
  @override
  Future<String> start({
    required String panelId,
    required String key,
    required int port,
    required String? Function(String panelId) keyOf,
    required Map<String, Object?> Function() describe,
    required ClusterHandler handler,
  }) async {
    final failure = startFailure;
    if (failure != null) throw ClusterException(failure);
    this.keyOf = keyOf;
    running = true;
    return 'ab' * 32;
  }

  @override
  Future<void> stop() async => running = false;
  @override
  Future<List<String>> localAddresses({String towards = ''}) async =>
      ['10.0.0.7'];
  @override
  Future<PeerState> probe(HmiPanel peer) async => answer;
  @override
  Future<ClusterReply> request(HmiPanel peer, String method, String target,
          {Object? json}) async =>
      throw PeerUnavailable(answer);
  @override
  Future<Uint8List?> fetchMedia(HmiPanel peer, String sha256,
          {required int maxBytes}) async =>
      null;
}

class _BrokenStore implements PanelKeyStore {
  @override
  Future<String?> load() async => throw StateError('locked');
  @override
  Future<void> save(String seedHex) async => throw StateError('locked');
}

/// A gateway that says of itself neither address nor port.
class _StatusLink implements GatewayLink {
  @override
  Future<(int, Uint8List)> call(String method, String route,
          {Uint8List? body}) async =>
      (200, utf8.encode('{"panelId":"$_otherId","port":0,"enabled":false}'));
}

void main() {
  late SimRepository repo;
  late _FakeRuntime runtime;
  late MemoryPanelKeyStore keys;
  late ClusterController cluster;
  late StreamSubscription<Object?> feed;
  var saves = 0;

  const wanted = ClusterSettings(name: 'Press front');

  Future<PanelRegistry> table() async =>
      (await repo.forest().first).last.panels!;

  Future<void> attach(ClusterController controller) async {
    feed = repo.forest().listen((forest) =>
        controller.observe(repo, forest.last.panels, live: true));
    await pumpEventQueue();
  }

  setUp(() {
    saves = 0;
    repo = SimRepository();
    runtime = _FakeRuntime();
    keys = MemoryPanelKeyStore();
    cluster = ClusterController(
        runtime: runtime,
        keyStore: keys,
        heartbeatInterval: const Duration(days: 1))
      ..configure(panelId: _id, settings: const ClusterSettings())
      ..onSettingsChanged = () => saves++;
  });
  tearDown(() async {
    await feed.cancel();
    cluster.dispose();
    repo.dispose();
  });

  test('on registers the row, off removes it', () async {
    await attach(cluster);
    expect(await cluster.switchOn(wanted), '');
    expect(cluster.enabled, isTrue);
    expect(runtime.running, isTrue);
    expect(keys.value, '11' * 32);
    final row = (await table()).byId(_id)!;
    expect(row.name, 'Press front');
    expect(row.address, '10.0.0.7');
    expect(row.port, ConnectionSettings.defaultPeerPort);
    expect(row.peerKey, 'ab' * 32);
    expect(row.peerServiceUp, isTrue);
    expect(saves, 1);

    expect(await cluster.switchOff(), '');
    expect(cluster.enabled, isFalse);
    expect(runtime.running, isFalse);
    expect((await table()).byId(_id), isNull);
    expect(cluster.settings.name, 'Press front', reason: 'kept for next time');
    expect(keys.value, isNotNull, reason: 'the identity stays');
    expect(saves, 2);
  });

  test('a refusal leaves everything as it was', () async {
    await repo.login('StationA', 'admin1', '2468');
    await repo.setAccessLevel(
        'StationA', GatedAction.accessPolicy, AccessLevel.admin);
    await repo.logout('StationA');
    await attach(cluster);
    expect(await cluster.switchOn(wanted), 'std.error.panelLevelRequired');
    expect(cluster.enabled, isFalse);
    expect(runtime.running, isFalse);
    expect(saves, 0);

    await repo.login('StationA', 'admin1', '2468');
    expect(await cluster.switchOn(wanted), '');
    await repo.logout('StationA');
    expect(await cluster.switchOff(), 'std.error.panelLevelRequired');
    expect(cluster.enabled, isTrue);
    expect(runtime.running, isTrue);
  });

  test('no key store, no port, no controller: each says so and joins nothing',
      () async {
    await attach(cluster);
    runtime.startFailure = 'std.panels.portInUse';
    expect(await cluster.switchOn(wanted), 'std.panels.portInUse');
    expect(await cluster.switchOn(const ClusterSettings(name: 'a|b')),
        'std.panels.nameInvalid');
    cluster.observe(repo, null, live: false);
    expect(await cluster.switchOn(wanted), kPanelNoAnswer);
    final broken =
        ClusterController(runtime: _FakeRuntime(), keyStore: _BrokenStore())
          ..configure(panelId: _id, settings: const ClusterSettings())
          ..observe(repo, await table(), live: true);
    addTearDown(broken.dispose);
    expect(await broken.switchOn(wanted), 'std.panels.keyStoreFailed');
    expect((await table()).byId(_id), isNull);
  });

  test('after a restart the panel resumes and reports itself', () async {
    keys.value = '11' * 32;
    await repo.registerPanel(
        'StationA',
        HmiPanel(
            panelId: _id,
            name: 'Press front',
            address: '10.0.0.99',
            port: 8447,
            peerKey: 'ab' * 32));
    cluster.configure(
        panelId: _id,
        settings: const ClusterSettings(enabled: true, name: 'Press front'));
    await attach(cluster);
    await pumpEventQueue();
    expect(runtime.running, isTrue);
    expect(cluster.problem, isNull);
    expect((await table()).byId(_id)!.address, '10.0.0.7');
    expect(runtime.keyOf!(_id), 'ab' * 32);
    expect(runtime.keyOf!(_otherId), isNull);
  });

  test('a panel removed elsewhere is told, and does not add itself again',
      () async {
    await attach(cluster);
    await cluster.switchOn(wanted);
    await repo.removePanel('StationA', _id);
    await cluster.beat();
    expect(cluster.problem, 'std.panels.removed');
    expect((await table()).byId(_id), isNull);
    expect(await cluster.switchOff(), '');
    expect(cluster.problem, isNull);
  });

  test('a lost key is reported and nothing is replaced', () async {
    cluster.configure(
        panelId: _id,
        settings: const ClusterSettings(enabled: true, name: 'Press front'));
    await attach(cluster);
    await pumpEventQueue();
    expect(cluster.problem, 'std.panels.keyMissing');
    expect(keys.value, isNull);
    expect(runtime.running, isFalse);
  });

  test('two panels reach each other by their registry rows', () async {
    // The widget test binding answers every HttpClient itself.
    final overrides = HttpOverrides.current;
    HttpOverrides.global = null;
    addTearDown(() => HttpOverrides.global = overrides);
    Future<int> freePort() async {
      final socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
      final port = socket.port;
      await socket.close();
      return port;
    }

    ClusterController panel(String id) => ClusterController(
        runtime: NativePeerRuntime(),
        keyStore: MemoryPanelKeyStore(),
        heartbeatInterval: const Duration(days: 1))
      ..configure(panelId: id, settings: const ClusterSettings());
    final a = panel(_id);
    final b = panel(_otherId);
    addTearDown(a.dispose);
    addTearDown(b.dispose);
    feed = repo.forest().listen((forest) {
      a.observe(repo, forest.last.panels, live: true);
      b.observe(repo, forest.last.panels, live: true);
    });
    await pumpEventQueue();
    for (final (panel, name) in [(a, 'A'), (b, 'B')]) {
      expect(
          await panel.switchOn(ClusterSettings(
              name: name, address: '127.0.0.1', port: await freePort())),
          '');
    }
    await pumpEventQueue();
    // Only the two real ones: the demo's example rows answer nobody.
    for (final row in (await table()).rows) {
      if (row.panelId != _id && row.panelId != _otherId) {
        await repo.removePanel('StationA', row.panelId);
      }
    }
    await pumpEventQueue();
    await a.checkPeers();
    expect(a.peers, {_otherId: PeerState.reachable});
    await a.switchOff();
    await b.checkPeers();
    expect(b.peers, isEmpty);
  });

  test('the address on the controller\'s network comes first', () async {
    feed = const Stream<Object?>.empty().listen(null);
    expect(
        rankAddresses(['172.20.1.4', '192.168.0.9', '192.0.2.40'],
            '192.0.2.6'),
        ['192.0.2.40', '192.168.0.9', '172.20.1.4']);
    expect(rankAddresses(['172.20.1.4', '10.0.0.1'], ''),
        ['172.20.1.4', '10.0.0.1']);
    const plc = '192.0.2.6';
    expect(controllerHostOf('ads://$plc.1.1:851'), plc);
    expect(controllerHostOf('ads://127.0.0.1.1.1:851'), '');
    expect(controllerHostOf('s7web://10.1.2.3?pin=x'), '10.1.2.3');
  });

  test('settings round trip, and the Windows key store seals the key',
      () async {
    feed = const Stream<Object?>.empty().listen(null);
    final settings = const ConnectionSettings().copyWith(
        clusterUpdateEnabled: true,
        panelName: 'Press front',
        peerAddress: '10.0.0.7',
        peerPort: 9000);
    final restored = ConnectionSettings.fromJson(settings.toJson())!;
    expect(restored.panelName, 'Press front');
    expect(restored.peerAddress, '10.0.0.7');
    expect(restored.peerPort, 9000);

    if (!Platform.isWindows) return;
    final directory = await Directory.systemTemp.createTemp('fraktal_key_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/panel_key.json');
    final store = DpapiPanelKeyStore(file);
    expect(await store.load(), isNull);
    await store.save('5a' * 32);
    expect(file.readAsStringSync(), isNot(contains('5a5a')));
    expect(await store.load(), '5a' * 32);
    file.writeAsStringSync('{"version":1,"sealed":"AAAA"}');
    await expectLater(store.load(), throwsA(anything));
  });

  testWidgets('a browser is asked only for a name', (tester) async {
    feed = const Stream<Object?>.empty().listen(null);
    final link = _StatusLink();
    final browser = GatewayClusterController(link)
      ..configure(panelId: _id, settings: const ClusterSettings());
    final app = AppState(repo,
        localization: LocalizationController(), cluster: browser);
    await tester.pumpWidget(LocalizationScope(
      controller: app.localization,
      child: MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => showPanelsPage(context, app),
                child: const Text('open'))),
      ),
    ));
    app.select('StationA');
    await repo.login('StationA', 'admin1', '2468');
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('panels.cluster')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('panels.join.port')), findsNothing);
    await tester.enterText(
        find.descendant(
            of: find.byKey(const Key('panels.join.name')),
            matching: find.byType(EditableText)),
        'Office');
    await tester.tap(find.byKey(const Key('panels.join.confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('panels.join.confirm')), findsNothing,
        reason: 'no error waits on a field nobody can see');
    await tester.pumpWidget(const SizedBox());
    app.dispose();
    browser.dispose();
  });

  testWidgets('an ADMIN joins from the page; others see why not',
      (tester) async {
    feed = const Stream<Object?>.empty().listen(null);
    final app = AppState(repo,
        localization: LocalizationController(), cluster: cluster);
    await tester.pumpWidget(LocalizationScope(
      controller: app.localization,
      child: MaterialApp(
        home: Builder(
            builder: (context) => TextButton(
                onPressed: () => showPanelsPage(context, app),
                child: const Text('open'))),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    SwitchListTile tile() =>
        tester.widget(find.byKey(const Key('panels.cluster')));
    expect(tile().onChanged, isNull);

    app.select('StationA');
    await repo.login('StationA', 'admin1', '2468');
    await tester.pumpAndSettle();
    expect(tile().onChanged, isNotNull);
    await tester.tap(find.byKey(const Key('panels.cluster')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('panels.join.confirm')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Enter 1 to 32'), findsOneWidget);
    await tester.enterText(
        find.descendant(
            of: find.byKey(const Key('panels.join.name')),
            matching: find.byType(EditableText)),
        'Press front');
    await tester.tap(find.byKey(const Key('panels.join.confirm')));
    await tester.pumpAndSettle();
    expect(cluster.enabled, isTrue);
    expect(cluster.settings.address, '', reason: 'follows the detected one');
    expect(find.text('Press front'), findsOneWidget);
    expect(find.text('Connected'), findsWidgets);
    await cluster.switchOff();
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });
}
