// Core §3.10.3 / HMI cluster spec §3: the panel registry as the HMI reads,
// changes and shows it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/opcua_field_tier.dart';
import 'package:fraktal_hmi/data/opcua_repository.dart';
import 'package:fraktal_hmi/data/opcua_session_client.dart';
import 'package:fraktal_hmi/data/opcua_snapshot_mapper.dart';
import 'package:fraktal_hmi/data/scoped_plc_repository.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/hmi_panel.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/state/panel_address_log.dart';
import 'package:fraktal_hmi/ui/panels_page.dart';

const _id = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d';
final _panel = HmiPanel(
    panelId: _id,
    name: 'Press front',
    address: '10.0.0.7',
    port: 8443,
    peerKey: 'ab' * 32,
    contentHash: 'cd' * 32,
    flags: HmiPanel.flagPeerServiceUp);

Map<String, Object?> _document(int firstIndex, {String owner = 'Press'}) {
  const base = 'PLC1/MAIN/Press';
  final row = '$base/Panels/Rows[$firstIndex]';
  final spare = '$base/Panels/Rows[${firstIndex + 1}]';
  return {
    'protocol': 'fraktal.opcua.snapshot.v1',
    'values': <String, Object?>{
      '$base/Status/Name': 'Press',
      '$base/Status/ModuleType': 1,
      '$base/Status/State': 0,
      '$base/Panels/OwnerPath': owner,
      '$base/Panels/Count': 1,
      '$base/Panels/Generation': 7,
      '$row/PanelId': _id,
      '$row/Name': 'Press front',
      '$row/Address': '10.0.0.7',
      '$row/Port': 8443,
      '$row/PeerKey': 'ab' * 32,
      '$row/ContentHash': '',
      '$row/Flags': 6,
      '$row/LastSeen': '2026-12-26T08:00:00Z',
      '$row/TimeSynchronized': true,
      '$row/KeyChanged': '2026-12-01T08:00:00Z',
      '$spare/PanelId': '',
      '$spare/Port': 0,
    },
  };
}

class _RecordingClient implements OpcUaSessionClient {
  final written = <String, Object>{};
  final requests = <Map<String, Object>>[];
  bool accept = true;
  String diagnostic = '';
  int _sequence = 0;

  @override
  Future<Map<String, Object?>> snapshot() async {
    final document = _document(1);
    (document['values'] as Map<String, Object?>).addAll({
      'PLC1/MAIN/Press/HmiResponse/AckSequence': _sequence,
      'PLC1/MAIN/Press/HmiResponse/Accepted': accept,
      'PLC1/MAIN/Press/HmiResponse/Diagnostic': diagnostic,
    });
    return {
      ...document,
      'nodeCount': 20,
      'truncated': false,
      'rootChildren': ['4:PLC1(Object)'],
      'namespaces': ['http://opcfoundation.org/UA/'],
    };
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) async {
    written[path.split('/').last] = value;
    if (path.endsWith('/HmiRequest/Sequence')) {
      _sequence = (value as num).toInt();
      requests.add(Map.of(written));
    }
    return true;
  }

  @override
  Future<void> close() async {}
}

void main() {
  group('reading', () {
    for (final first in const [0, 1]) {
      test('the table maps when the controller counts from $first', () {
        final root = OpcUaSnapshotMapper().map(_document(first)).forest.single;
        final panels = root.panels!;
        expect(panels.present, isTrue);
        expect(panels.ownerPath, 'Press');
        expect(panels.capacity, 2);
        expect(panels.generation, 7);
        final row = panels.rows.single;
        expect(row.panelId, _id);
        expect(row.address, '10.0.0.7');
        expect(row.port, 8443);
        expect(row.peerServiceUp, isTrue);
        expect(row.viaGateway, isTrue);
        expect(row.isStatic, isFalse);
        expect(row.lastSeen, DateTime.utc(2026, 12, 26, 8));
      });
    }

    test('a root with no registry offers none', () {
      final empty =
          OpcUaSnapshotMapper().map(_document(1, owner: '')).forest.single;
      expect(empty.panels!.present, isFalse);
      final older = _document(1);
      (older['values'] as Map<String, Object?>)
          .removeWhere((path, _) => path.contains('/Panels/'));
      expect(OpcUaSnapshotMapper().map(older).forest.single.panels, isNull);
    });

    test('the table is read on the slow heartbeat', () {
      expect(OpcUaFieldTier.classify('PLC1/MAIN/Press/Panels/Rows[1]/Name'),
          FieldTier.slow);
    });

    test('a row goes stale after 30 days unless it is fixed', () {
      final now = DateTime.utc(2026, 12, 26);
      final old = _panel.copyWith(lastSeen: DateTime.utc(2026, 11, 1));
      expect(old.isStale(now), isTrue);
      expect(old.copyWith(flags: HmiPanel.flagStaticEntry).isStale(now),
          isFalse);
      expect(_panel.isStale(now), isFalse, reason: 'never seen = filled in');
    });
  });

  group('requests', () {
    test('carry the fixed-order fields the controller parses', () async {
      final client = _RecordingClient();
      final repo = await OpcUaRepository.connectWithClient(client,
          refreshInterval: const Duration(days: 1));
      addTearDown(repo.dispose);

      expect(await repo.registerPanel('Press', _panel), '');
      expect(client.requests.last['Kind'], 39);
      expect(client.requests.last['NameValue'], '$_id|Press front');
      expect(client.requests.last['TextValue'],
          '10.0.0.7|${'ab' * 32}|${'cd' * 32}');
      expect(client.requests.last['IntValue'], 8443);
      expect(client.requests.last['DurationMs'], 2);

      expect(await repo.removePanel('Press', _id), '');
      expect(client.requests.last['Kind'], 40);
      expect(client.requests.last['NameValue'], _id);
      expect(client.requests.last['TextValue'], '');

      expect(await repo.panelHeartbeat('Press', _panel), '');
      expect(client.requests.last['Kind'], 41);
      expect(client.requests.last['NameValue'], _id);
      expect(client.requests.last['TextValue'], '10.0.0.7|${'cd' * 32}');
    });

    test('a refusal is the controller\'s own reason', () async {
      final client = _RecordingClient()
        ..accept = false
        ..diagnostic = 'std.error.panelRegistryFull';
      final repo = await OpcUaRepository.connectWithClient(client,
          refreshInterval: const Duration(days: 1));
      addTearDown(repo.dispose);
      expect(await repo.registerPanel('Press', _panel),
          'std.error.panelRegistryFull');
      expect(await repo.registerPanel('Elsewhere', _panel), kPanelNoAnswer);
    });

    test('fields are checked as the controller checks them', () {
      expect(PanelRequest.isValid(_panel), isTrue);
      expect(PanelRequest.isValid(_panel.copyWith(name: 'a|b')), isFalse);
      expect(PanelRequest.isValid(_panel.copyWith(name: 'x' * 33)), isFalse);
      expect(PanelRequest.isValid(_panel.copyWith(address: 'https://a')),
          isFalse);
      expect(PanelRequest.isValid(_panel.copyWith(address: 'fe80::1')), isTrue);
      expect(PanelRequest.isValid(_panel.copyWith(port: 0)), isFalse);
      expect(PanelRequest.isValid(_panel.copyWith(peerKey: 'AB' * 32)),
          isFalse);
      expect(PanelRequest.isValid(_panel.copyWith(contentHash: '')), isTrue);
    });

    test('the registry belongs to the station, not to the assigned Units',
        () async {
      final sim = SimRepository();
      final scoped = ScopedPlcRepository(sim,
          allowedRoots: const ['ConveyorB'], configured: true);
      addTearDown(scoped.dispose);
      await sim.forest().first;
      await pumpEventQueue();
      expect(await scoped.registerPanel('StationA', _panel), '');
      expect(await scoped.registerPanel('Nowhere', _panel), kPanelNoAnswer);
    });
  });

  test('the simulator applies the controller\'s rules', () async {
    final repo = SimRepository();
    addTearDown(repo.dispose);
    Future<PanelRegistry> table() async =>
        (await repo.forest().first).last.panels!;

    expect(await repo.registerPanel('ConveyorB', _panel),
        'std.error.panelWrongRoot');
    expect(await repo.registerPanel('StationA', _panel), '');
    expect((await table()).byId(_id)!.lastSeen, isNotNull);

    // Commission the policy, then try without a login.
    expect(await repo.login('StationA', 'admin1', '2468'), isTrue);
    expect(
        await repo.setAccessLevel(
            'StationA', GatedAction.accessPolicy, AccessLevel.admin),
        isTrue);
    await repo.logout('StationA');
    expect(await repo.registerPanel('StationA', _panel), '',
        reason: 'an identical registration is a heartbeat');
    expect(
        await repo.registerPanel(
            'StationA', _panel.copyWith(peerKey: 'ef' * 32)),
        'std.error.panelKeyChangeRefused');
    expect(await repo.registerPanel('StationA', _panel.copyWith(name: 'Other')),
        'std.error.panelLevelRequired');
    expect(await repo.removePanel('StationA', _id),
        'std.error.panelLevelRequired');

    // A heartbeat moves the address and cannot touch the fixed bits.
    expect(
        await repo.panelHeartbeat(
            'StationA',
            _panel.copyWith(
                address: '10.0.0.9', flags: HmiPanel.flagStaticEntry)),
        '');
    final row = (await table()).byId(_id)!;
    expect(row.address, '10.0.0.9');
    expect(row.flags, 0);
    final fixed = (await table()).rows.firstWhere((r) => r.isStatic);
    expect(await repo.panelHeartbeat('StationA', fixed),
        'std.error.panelStaticRow');
  });

  test('address changes are kept newest first and bounded', () {
    final log = PanelAddressLog();
    PanelRegistry at(String address) => PanelRegistry(
        ownerPath: 'Press', rows: [_panel.copyWith(address: address)]);
    log.observe(at('10.0.0.1'), DateTime.utc(2026));
    expect(log.changes, isEmpty, reason: 'the first sight is not a change');
    for (var i = 2; i < 80; i++) {
      log.observe(at('10.0.0.$i'), DateTime.utc(2026, 1, 1, 0, i));
    }
    expect(log.changes, hasLength(PanelAddressLog.capacity));
    expect(log.changes.first.to, '10.0.0.79:8443');
  });

  group('page', () {
    late SimRepository repo;
    late AppState app;

    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(LocalizationScope(
        controller: app.localization,
        child: MaterialApp(
          home: Builder(
              builder: (context) => TextButton(
                  onPressed: () => showPanelsPage(context, app),
                  child: const Text('open'))),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    setUp(() async {
      repo = SimRepository();
      app = AppState(repo, localization: LocalizationController());
    });
    tearDown(() => app.dispose());

    testWidgets('lists the panels, warns on an open policy and removes a row',
        (tester) async {
      await tester.pump();
      await open(tester);
      expect(find.text('2 of 8 panels in use'), findsOneWidget);
      expect(find.text('Control desk'), findsOneWidget);
      expect(find.text('Fixed entry'), findsOneWidget);
      expect(find.byKey(const Key('panels.openWarning')), findsOneWidget);

      final row = app.panelRegistry!.rows.first;
      await tester.tap(find.byKey(ValueKey('panels.remove.${row.panelId}')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('panels.remove.confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Control desk'), findsNothing);
      expect(find.text('1 of 8 panels in use'), findsOneWidget);
    });

    testWidgets('a session below the level gets the reasons, not a dead button',
        (tester) async {
      await repo.login('StationA', 'admin1', '2468');
      await repo.setAccessLevel(
          'StationA', GatedAction.accessPolicy, AccessLevel.admin);
      await repo.logout('StationA');
      await tester.pump();
      await open(tester);
      expect(find.byKey(const Key('panels.openWarning')), findsNothing);
      final row = app.panelRegistry!.rows.first;
      await tester.tap(find.byKey(ValueKey('panels.remove.${row.panelId}')));
      await tester.pumpAndSettle();
      expect(app.releasePanelVisible, isTrue);
      expect(app.panelRegistry!.rows, hasLength(2));
      app.clearRelease();
    });
  });
}
