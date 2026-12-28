import 'package:fraktal_cluster/fraktal_cluster_io.dart';
import 'package:fraktal_peer/fraktal_peer.dart';
import 'package:test/test.dart';

void main() {
  test('a row that names no place is a panel that cannot be reached',
      () async {
    final peers = PeerConnections()
      ..identity = await PeerIdentity.fromSeed(
          'aaaaaaaa-0000-4000-8000-000000000001', PeerIdentity.newSeed());
    addTearDown(peers.closeAll);
    for (final (address, port) in [
      ('', 8443),
      ('192.0.2.1/x', 8443),
      ('192.0.2.1', 0),
      ('192.0.2.1', 70000),
      (':::', 8443),
    ]) {
      final row = HmiPanel(
          panelId: 'bbbbbbbb-0000-4000-8000-000000000002',
          address: address,
          port: port,
          peerKey: 'ab' * 32);
      expect(await peers.probe(row), PeerState.unreachable,
          reason: '$address $port');
      await expectLater(peers.request(row, 'GET', '/notes'),
          throwsA(isA<PeerUnavailable>()));
    }
  });
}
