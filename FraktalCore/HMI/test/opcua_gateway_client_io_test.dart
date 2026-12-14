import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/opcua_gateway_client_io.dart';
import 'package:fraktal_hmi/data/opcua_session_client.dart';

void main() {
  test('native gateway pins one discovery revision across read batches',
      () async {
    final fixture = await _GatewayFixture.start([
      for (var index = 0; index <= opcUaTargetReadBatchSize; index++)
        'PLC1/MAIN/Value$index',
    ]);
    addTearDown(fixture.close);
    final client = await fixture.connect();
    addTearDown(client.close);
    // Rediscovery lands while the first batch is still unanswered. The second
    // batch must keep the revision the read started with, not adopt the new one.
    fixture.onFirstRead = () async {
      fixture.revision = 8;
      await client.discoverPaths();
    };

    final values = await client.readValues(fixture.paths);

    expect(values, hasLength(fixture.paths.length));
    expect(values['0'], 'value0');
    expect(
        values['$opcUaTargetReadBatchSize'], 'value$opcUaTargetReadBatchSize');
    expect(fixture.readBatchSizes, [opcUaTargetReadBatchSize, 1]);
    expect(fixture.readRevisions, [7, 7]);
  });

  test('native gateway retains acknowledged tiers after a rejected update',
      () async {
    final fixture = await _GatewayFixture.start([
      'PLC1/MAIN/A',
      'PLC1/MAIN/B',
      'PLC1/MAIN/C',
    ]);
    addTearDown(fixture.close);
    final client = await fixture.connect();
    addTearDown(client.close);
    await client.setReadTiers(['PLC1/MAIN/A'], ['PLC1/MAIN/C']);
    fixture.rejectNextTierUpdate = true;

    await expectLater(
      client.setSlowPaths(['PLC1/MAIN/B']),
      throwsA(isA<OpcUaRemoteException>()),
    );
    await client.refreshSlowPaths();

    expect(fixture.tierUpdates, hasLength(3));
    expect(fixture.tierUpdates.last['slow'], [0]);
    expect(fixture.tierUpdates.last['excluded'], [2]);
    expect(fixture.tierUpdates.last['refreshSlow'], isTrue);
  });
}

class _GatewayFixture {
  int revision = 7;
  Future<void> Function()? onFirstRead;

  final HttpServer _server;
  final StreamSubscription<HttpRequest> _subscription;
  final List<String> paths;
  final readRevisions = <Object?>[];
  final readBatchSizes = <int>[];
  final tierUpdates = <Map<String, Object?>>[];
  bool rejectNextTierUpdate = false;

  _GatewayFixture._(this._server, this._subscription, this.paths);

  static Future<_GatewayFixture> start(List<String> paths) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    late final _GatewayFixture fixture;
    final subscription = server.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((dynamic message) async {
        final request = jsonDecode(message as String) as Map<String, dynamic>;
        final method = request['method'];
        final params = (request['params'] as Map).cast<String, Object?>();
        Object? result;
        var ok = true;
        switch (method) {
          case 'discoverPaths':
            result = {'revision': fixture.revision, 'paths': fixture.paths};
          case 'readValues':
            final indices = (params['indices'] as List).cast<int>();
            fixture.readRevisions.add(params['revision']);
            final onFirstRead = fixture.onFirstRead;
            fixture.onFirstRead = null;
            if (onFirstRead != null) await onFirstRead();
            fixture.readBatchSizes.add(indices.length);
            result = {
              for (final index in indices) '$index': 'value$index',
            };
          case 'setReadTiers':
            fixture.tierUpdates.add(Map<String, Object?>.from(params));
            if (fixture.rejectNextTierUpdate) {
              fixture.rejectNextTierUpdate = false;
              ok = false;
            }
          default:
            throw StateError('Unexpected gateway method: $method');
        }
        socket.add(jsonEncode({
          'id': request['id'],
          'ok': ok,
          if (ok) 'result': result else 'error': 'Publication rejected.',
          if (!ok) 'code': 'REJECTED',
        }));
      });
    });
    fixture = _GatewayFixture._(server, subscription, paths);
    return fixture;
  }

  Future<IoGatewayOpcUaClient> connect() {
    final endpoint = Uri.parse(
      'ws://${InternetAddress.loopbackIPv4.address}:${_server.port}/fraktal',
    );
    return IoGatewayOpcUaClient.connect(endpoint);
  }

  Future<void> close() async {
    await _subscription.cancel();
    await _server.close(force: true);
  }
}
