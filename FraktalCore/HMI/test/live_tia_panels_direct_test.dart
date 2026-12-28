@Tags(['live'])
library;

// Opt-in: the HMI panel list of a TIA station over the direct S7 Web API link
// (s7web://, no gateway). Two panels join and leave through the same controller
// the Settings page drives, with their real peer services on this computer.
// It writes the panel list, the access policy and logs in; enable only against
// an isolated simulated CPU staged with `prepare_services.py --web`.
//
// FRAKTAL_TIA_PANELS_LIVE=1, FRAKTAL_TIA_DIRECT_ENDPOINT=s7web://<cpu>?pin=…,
// FRAKTAL_TIA_WEB_USER / FRAKTAL_TIA_WEB_PASSWORD, FRAKTAL_TIA_ADMIN_PIN, optional
// FRAKTAL_TIA_DIRECT_OUTPUT for the JSON record.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/external_repository_factory_native.dart';
import 'package:fraktal_hmi/data/panel_key_store.dart';
import 'package:fraktal_hmi/data/plc_repository.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/hmi_panel.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/peer/peer_runtime.dart';
import 'package:fraktal_hmi/state/cluster_controller.dart';

const _root = 'Cell';
String _id(int n) => '0a1b2c3d-4e5f-4a6b-8c7d-${'$n'.padLeft(12, '0')}';

void main() {
  final environment = Platform.environment;
  final live = environment['FRAKTAL_TIA_PANELS_LIVE'] == '1';

  test('HMI panel list over s7web://: join, refuse, heartbeat, remove, leave',
      () async {
    final record = <String, Object?>{};
    final steps = <String>[];
    final PlcRepository repository = await createExternalRepository(
        ConnectionSettings(
            transport: ConnectionTransport.gateway,
            endpoint: environment['FRAKTAL_TIA_DIRECT_ENDPOINT']!));
    final panels = [
      for (var n = 1; n <= 2; n++)
        ClusterController(
            keyStore: MemoryPanelKeyStore(),
            heartbeatInterval: const Duration(hours: 1))
          ..configure(panelId: _id(n), settings: const ClusterSettings()),
    ];
    ClusterSettings wanted(int n) => ClusterSettings(
        name: 'Panel $n', address: '127.0.0.1', port: 18446 + n);
    var forest = const <ModuleNode>[];
    final subscription = repository.forest().listen((nodes) {
      forest = nodes;
      for (final root in nodes.where((n) => n.path == _root)) {
        for (final panel in panels) {
          panel.observe(repository, root.panels, live: true);
        }
      }
    });
    PanelRegistry table() => forest.singleWhere((n) => n.path == _root).panels!;

    Future<void> until(String what, bool Function() predicate) async {
      bool ok() =>
          forest.any((n) => n.path == _root && n.panels != null) && predicate();
      final deadline = Stopwatch()..start();
      while (!ok() && deadline.elapsed < const Duration(seconds: 40)) {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      steps.add('${ok() ? 'ok' : 'FAIL'}: $what');
      expect(ok(), isTrue, reason: 'deadline: $what');
    }

    void same(String what, Object? actual, Object? wanted) {
      steps.add('${actual == wanted ? 'ok' : 'FAIL'}: $what');
      expect(actual, wanted, reason: what);
    }

    HmiPanel row(int n, {String hash = '', String? name}) => HmiPanel(
        panelId: _id(n),
        name: name ?? 'Panel $n',
        address: '10.0.0.$n',
        port: 8447,
        peerKey: '$n$n' * 32,
        contentHash: hash,
        flags: HmiPanel.flagPeerServiceUp);
    Future<bool> admin() =>
        repository.login(_root, 'admin', environment['FRAKTAL_TIA_ADMIN_PIN']!);

    try {
      await until('the list is published by Cell, empty',
          () => table().ownerPath == _root && table().rows.isEmpty);
      same('capacity', table().capacity, 8);
      same('admin logs in', await admin(), true);
      same(
          'the access policy asks for an administrator',
          await repository.setAccessLevel(
              _root, GatedAction.accessPolicy, AccessLevel.admin),
          true);
      await repository.logout(_root);
      same('joining without a login is refused',
          await panels[0].switchOn(wanted(1)), 'std.error.panelLevelRequired');
      same('a refused panel stays outside', panels[0].enabled, false);
      same('admin logs in again', await admin(), true);
      for (var n = 1; n <= 2; n++) {
        same('panel $n joins', await panels[n - 1].switchOn(wanted(n)), '');
      }
      await until(
          'both rows are read back',
          () =>
              table().rows.length == 2 &&
              table().byId(_id(2))?.name == 'Panel 2' &&
              table().byId(_id(1))?.port == 18447 &&
              table().rows.every((r) => PanelRequest.isKey(r.peerKey)));
      record['lastSeen'] = '${table().rows.first.lastSeen}';
      for (var n = 1; n <= 2; n++) {
        await panels[n - 1].checkPeers();
        same('panel $n proves the other panel\'s key',
            panels[n - 1].peers[_id(3 - n)], PeerState.reachable);
      }
      await repository.logout(_root);
      panels[0].contentHash = () => 'cd' * 32;
      await panels[0].beat();
      same('a heartbeat needs no login', panels[0].problem, null);
      await until('the heartbeat\'s hash is read back',
          () => table().byId(_id(1))?.contentHash == 'cd' * 32);
      same(
          'a new panel without a login is refused',
          await repository.registerPanel(_root, row(3)),
          'std.error.panelLevelRequired');
      same(
          'removing without a login is refused',
          await repository.removePanel(_root, _id(2)),
          'std.error.panelLevelRequired');
      same('admin logs in a third time', await admin(), true);
      for (var n = 3; n <= 8; n++) {
        same('panel $n is added', await repository.registerPanel(_root, row(n)),
            '');
      }
      same(
          'a ninth panel is refused',
          await repository.registerPanel(_root, row(9)),
          'std.error.panelRegistryFull');
      same(
          'a panel is renamed',
          await repository.registerPanel(_root, row(8, name: 'Press rear')),
          '');
      await until(
          'eight rows and the new name are read back',
          () =>
              table().rows.length == 8 &&
              table().byId(_id(8))?.name == 'Press rear');
      for (var n = 3; n <= 8; n++) {
        same('panel $n is removed', await repository.removePanel(_root, _id(n)),
            '');
      }
      same(
          'removing it again is refused',
          await repository.removePanel(_root, _id(8)),
          'std.error.panelUnknown');
      same('panel 1 is removed at another panel',
          await repository.removePanel(_root, _id(1)), '');
      await panels[0].beat();
      same('panel 1 reports it', panels[0].problem, 'std.panels.removed');
      same('panel 2 leaves', await panels[1].switchOff(), '');
      await until('the list is empty again', () => table().rows.isEmpty);
      await repository.logout(_root);
      record['result'] = 'PASS';
    } finally {
      await subscription.cancel();
      for (final panel in panels) {
        panel.dispose();
      }
      repository.dispose();
      record['steps'] = steps;
      final output = environment['FRAKTAL_TIA_DIRECT_OUTPUT'] ?? '';
      if (output.isNotEmpty) {
        File('$output/panels_direct.json').writeAsStringSync(
            const JsonEncoder.withIndent('  ').convert(record));
      }
    }
  },
      skip: live ? false : 'opt-in: FRAKTAL_TIA_PANELS_LIVE=1',
      timeout: const Timeout(Duration(minutes: 5)));
}
