import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_cluster/fraktal_cluster.dart' show AccessLevel;
import 'package:fraktal_gateway/fraktal_gateway.dart';
import 'package:fraktal_hmi/data/opcua_gateway_client_io.dart';
import 'package:fraktal_hmi/data/opcua_session_client.dart';
import 'package:fraktal_hmi/data/reconnecting_opcua_session_client.dart';

void main() {
  late _FakeOpcUaClient client;
  FraktalGatewayServer? server;

  setUp(() {
    client = _FakeOpcUaClient();
  });

  tearDown(() async {
    await server?.close();
  });

  Future<WebSocket> connect({String origin = 'http://localhost:7357'}) =>
      WebSocket.connect(
        'ws://127.0.0.1:${server!.port}/fraktal',
        headers: {'origin': origin},
      );

  test('old gateway configuration method is unavailable with no fallback',
      () async {
    final old = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final methods = <String>[];
    old.listen((request) async {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((message) {
        final input = jsonDecode(message as String) as Map;
        methods.add(input['method'] as String);
        socket.add(jsonEncode({
          'id': input['id'],
          'ok': false,
          'error': 'Unsupported gateway method.'
        }));
      });
    });
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${old.port}/fraktal'));
    try {
      expect(await gateway.readConfigurationPage('Press', 0), isNull);
      expect(methods, ['readConfigurationPage']);
    } finally {
      await gateway.close();
      await old.close(force: true);
    }
  });
  test('gateway relays the active transport configuration heartbeat policy',
      () async {
    final configuration = _ConfigurationOpcUaClient();
    client = configuration;
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': {'Press/HmiResponse/AckSequence': 0}
    };
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    expect(gateway.configurationContainersUseHeartbeat, isFalse);
    final snapshot = await gateway.snapshot();
    expect(snapshot['configurationContainersUseHeartbeat'], isTrue);
    expect(gateway.configurationContainersUseHeartbeat, isTrue);
  });

  test('read-only configuration RPC preserves the page without mailbox writes',
      () async {
    final configuration = _ConfigurationOpcUaClient();
    client = configuration;
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(
            port: 0,
            readRoots: {'Press'},
            allowMailboxConfigurationQueries: false));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    expect(await gateway.readConfigurationPage('Press', 2), configuration.page);
    expect(configuration.pageCalls, 1);
    expect(configuration.writes, isEmpty);
    expect(configuration.batchCalls, 0);
  });
  test(
      'configuration RPC scope and discovered Unit checks precede provider reads',
      () async {
    final configuration = _ConfigurationOpcUaClient();
    client = configuration;
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: 0, readRoots: {'Press'}));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    for (final root in ['Other', 'Press/Child']) {
      await expectLater(gateway.readConfigurationPage(root, 0),
          throwsA(isA<OpcUaRemoteException>()));
    }
    for (final model in [-1, 0x80000000]) {
      await expectLater(gateway.readConfigurationPage('Press', model),
          throwsA(isA<OpcUaRemoteException>()));
    }
    expect(configuration.pageCalls, 0);
    expect(configuration.writes, isEmpty);
  });
  test(
      'unsupported configuration provider returns unavailable without querying mailbox',
      () async {
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    expect(await gateway.readConfigurationPage('Press', 0), isNull);
    expect(client.writes, isEmpty);
  });
  test('CIP viewer policy forbids the legacy QUERY_CONFIG write exception',
      () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': {
        'PLC1/MAIN/Unit/HmiResponse/AckSequence': 0,
        'PLC1/MAIN/Unit/HmiResponse/ConfigPage/TotalEntries': 0,
      }
    };
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(
            port: 0, allowMailboxConfigurationQueries: false));
    await server!.start();
    final socket = await connect();
    socket.add(_queryRequest(1, 1));
    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['ok'], isFalse);
    expect(client.writes, isEmpty);
    await socket.close();
  });

  test('the cluster reads the panel list and the level from the controller',
      () async {
    const press = 'PLC1/MAIN/Press';
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': <String, Object?>{
        'PLC1/MAIN/Robot/Panels/OwnerPath': '',
        'PLC1/MAIN/Robot/Access/CurrentLevel': 9,
        '$press/Panels/OwnerPath': 'Press',
        '$press/Panels/Count': 2,
        '$press/Panels/Rows[1]/PanelId': 'a',
        '$press/Panels/Rows[1]/Port': 8443,
        '$press/Panels/Rows[1]/PeerKey': 'ab' * 32,
        '$press/Panels/Rows[2]/PanelId': 'b',
        '$press/Panels/Rows[10]/PanelId': '',
        // A controller that has only REALs says it so.
        '$press/Access/CurrentLevel': AccessLevel.engineer.index.toDouble(),
        '$press/Access/CurrentUser': 'eng1',
        'PLC1/MAIN/Oven/Access/CurrentLevel': double.nan,
        'PLC1/MAIN/Saw/Access/CurrentLevel': 2.5,
        'PLC1/MAIN/Lift/Access/CurrentLevel': 0,
      },
    };
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final registry = (await server!.readRegistry())!;
    expect(registry.ownerPath, 'Press');
    expect(registry.rows.map((row) => row.panelId), ['a', 'b']);
    expect(registry.byId('a')!.port, 8443);
    expect(registry.capacity, 3);
    expect(await server!.readSessions(),
        [(level: AccessLevel.engineer, user: 'eng1')],
        reason: 'a level that does not exist counts for nothing');
    expect(server!.readOnly, isTrue);
  });

  test('path discovery does not acquire unrequested station values', () async {
    client = _DiscoveryOpcUaClient()
      ..snapshotError = StateError('full station read is not ready');
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gatewayClient = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gatewayClient.close);
    expect(await gatewayClient.discoverPaths(), ['PLC1/MAIN/Unit/Status/Name']);
    expect(client.snapshotCalls, 0);
  });

  test('snapshot reply preserves the native snapshot document', () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 2,
      'truncated': false,
      'values': {'PLC1/MAIN/Unit/Status/Name': 'Unit'},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));

    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['id'], 1);
    expect(reply['ok'], isTrue);
    expect((reply['result'] as Map)['values'], client.document['values']);
    expect((reply['result'] as Map)['paths'], [
      'PLC1/MAIN/Unit/Status/Name',
    ]);
    await socket.close();
  });

  test('readiness degrades after an observed PLC failure but liveness stays up',
      () async {
    client.snapshotError = StateError('PLC session lost');
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));
    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['ok'], isFalse);

    final http = HttpClient();
    addTearDown(http.close);
    final readyRequest = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/readyz'),
    );
    final readyResponse = await readyRequest.close();
    expect(readyResponse.statusCode, HttpStatus.serviceUnavailable);
    await readyResponse.drain<void>();
    final liveRequest = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/livez'),
    );
    final liveResponse = await liveRequest.close();
    expect(liveResponse.statusCode, HttpStatus.ok);
    await liveResponse.drain<void>();
    await socket.close();
  });

  for (final policy in [
    (name: 'read-only', roots: <String>{}, allowAll: false, enabled: false),
    (name: 'scoped', roots: {'PLC1/MAIN/Unit'}, allowAll: false, enabled: true),
    (name: 'all-roots', roots: <String>{}, allowAll: true, enabled: true),
    (
      name: 'explicit roots override all-roots',
      roots: {'PLC1/MAIN/Unit', 'PLC1/MAIN/Oven'},
      allowAll: true,
      enabled: true
    ),
  ]) {
    test('all health routes report ${policy.name} mutation access', () async {
      server = FraktalGatewayServer(
        client,
        config: FraktalGatewayConfig(
          port: 0,
          writeRoots: policy.roots,
          allowAllRootMailboxes: policy.allowAll,
        ),
      );
      await server!.start();
      final http = HttpClient();
      addTearDown(() => http.close(force: true));
      final expected = {
        'enabled': policy.enabled,
        'roots': policy.roots.toList()..sort(),
        'allRootMailboxes': policy.name == 'all-roots',
      };
      Future<Map> health(String route, int status) async {
        final request = await http.getUrl(
          Uri.parse('http://127.0.0.1:${server!.port}$route'),
        );
        final response = await request.close();
        expect(response.statusCode, status);
        final body =
            jsonDecode(await response.transform(utf8.decoder).join()) as Map;
        expect(body['writeAccess'], expected);
        return body;
      }

      for (final route in ['/healthz', '/livez', '/readyz']) {
        final body = await health(
          route,
          route == '/readyz' ? HttpStatus.serviceUnavailable : HttpStatus.ok,
        );
        expect(body['plcReady'], isFalse);
      }
      expect(client.snapshotCalls, 0);
      expect(client.writes, isEmpty);

      // Check the live write policy, then prove readiness changes do not turn
      // a read-only viewer into a commanding one (or hide configured access).
      final socket = await connect();
      socket.add(_writeRequest(
        1,
        'PLC1/MAIN/Unit/HmiRequest/Kind',
        'int32',
        4,
      ));
      final replies = socket.asBroadcastStream();
      final reply = jsonDecode(await replies.first as String) as Map;
      expect(reply['ok'], policy.enabled);
      expect(client.writes.length, policy.enabled ? 1 : 0);
      socket.add(jsonEncode({
        'protocol': kFraktalGatewayProtocol,
        'id': 2,
        'method': 'snapshot',
        'params': <String, Object?>{},
      }));
      expect((jsonDecode(await replies.first as String) as Map)['ok'], isTrue);
      expect((await health('/readyz', HttpStatus.ok))['plcReady'], isTrue);
      await socket.close();
    });
  }

  test('a controller wall clock is observed on /healthz and logged once',
      () async {
    final log = <String>[];
    final clocked = _ClockedOpcUaClient()
      ..sample = const ControllerClockSample(
          1000000 + 2500000, 1000000, 1000000 + 4000); // 2.498 s ahead
    server = FraktalGatewayServer(
      clocked,
      config: FraktalGatewayConfig(
          port: 0, controllerClockInterval: const Duration(milliseconds: 20)),
      log: log.add,
    );
    await server!.start();
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final request = await http
        .getUrl(Uri.parse('http://127.0.0.1:${server!.port}/healthz'));
    final body = jsonDecode(
        await (await request.close()).transform(utf8.decoder).join()) as Map;
    expect(body['controllerClock'], containsPair('offsetMs', 2498));
    expect(body['controllerClock'], containsPair('roundTripMs', 4));
    // Sampled repeatedly, logged once: the offset did not move by a second.
    expect(clocked.reads, greaterThan(1));
    expect(log.where((l) => l.contains('stage=controller-clock ')).toList(),
        ['[Fraktal/Gateway] stage=controller-clock offsetMs=2498 roundTripMs=4']);
    // A client that cannot read a clock leaves the field out.
    await server!.close();
    server = FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final plain = await http
        .getUrl(Uri.parse('http://127.0.0.1:${server!.port}/healthz'));
    final plainBody = jsonDecode(
        await (await plain.close()).transform(utf8.decoder).join()) as Map;
    expect(plainBody.containsKey('controllerClock'), isFalse);
  });

  test('one host runs an instance per PLC, each naming itself on /healthz',
      () async {
    // A multi-PLC host is several of these processes, one per controller. The
    // health reply is the only thing that says WHICH PLC answered, so a probe
    // on the wrong port must be obvious rather than plausible.
    final pressClient = _FakeOpcUaClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'nodeCount': 1,
        'truncated': false,
        'values': {'PLC1/MAIN/Press/Status/Name': 'Press'},
      };
    final ovenClient = _FakeOpcUaClient()
      ..snapshotError = StateError('PLC session lost');
    final press = FraktalGatewayServer(
      pressClient,
      config: FraktalGatewayConfig(port: 0, instanceName: 'press'),
    );
    final oven = FraktalGatewayServer(
      ovenClient,
      config: FraktalGatewayConfig(port: 0, instanceName: 'oven'),
    );
    addTearDown(press.close);
    addTearDown(oven.close);
    await press.start();
    await oven.start();
    expect(press.port, isNot(oven.port));

    final http = HttpClient();
    addTearDown(http.close);
    Future<Map<Object?, Object?>> health(int port) async {
      final request = await http.getUrl(
        Uri.parse('http://127.0.0.1:$port/healthz'),
      );
      final response = await request.close();
      return jsonDecode(await response.transform(utf8.decoder).join()) as Map;
    }

    final pressSocket = await WebSocket.connect(
      'ws://127.0.0.1:${press.port}/fraktal',
      headers: {'origin': 'http://localhost:7357'},
    );
    pressSocket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));
    expect(
      (jsonDecode(await pressSocket.first as String) as Map)['ok'],
      isTrue,
    );
    await pressSocket.close();

    // One PLC being unreachable says nothing about the other: the sessions are
    // separate, and so is readiness.
    expect((await health(press.port))['instance'], 'press');
    expect((await health(press.port))['plcReady'], isTrue);
    expect((await health(oven.port))['instance'], 'oven');
    expect((await health(oven.port))['plcReady'], isFalse);

    // A single-gateway host stays exactly as it was: no instance field.
    server = FraktalGatewayServer(
      _FakeOpcUaClient(),
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    expect(await health(server!.port), isNot(contains('instance')));

    // The name also becomes a folder and a log directory, so it is constrained
    // rather than accepted verbatim.
    expect(
      () => FraktalGatewayConfig(port: 0, instanceName: '../evil'),
      throwsArgumentError,
    );
  });

  test('truncated snapshots are refused and keep readiness degraded', () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 20000,
      'truncated': true,
      'values': {'PLC1/MAIN/Unit/Status/Name': 'Unit'},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));

    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['ok'], isFalse);
    expect(reply['error'], allOf(contains('truncated'), contains('20000')));

    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final request = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/readyz'),
    );
    final response = await request.close();
    expect(response.statusCode, HttpStatus.serviceUnavailable);
    await response.drain<void>();
    await socket.close();
  });

  test('readiness is fail-closed until a PLC operation succeeds', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));

    final initialRequest = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/readyz'),
    );
    final initialResponse = await initialRequest.close();
    expect(initialResponse.statusCode, HttpStatus.serviceUnavailable);
    await initialResponse.drain<void>();

    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));
    await socket.first;

    final readyRequest = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/readyz'),
    );
    final readyResponse = await readyRequest.close();
    expect(readyResponse.statusCode, HttpStatus.ok);
    await readyResponse.drain<void>();
    await socket.close();
  });

  test('optional Web root serves the HMI and SPA routes from the same origin',
      () async {
    final webRoot = await Directory.systemTemp.createTemp('fraktal-web-test-');
    addTearDown(() => webRoot.delete(recursive: true));
    await File('${webRoot.path}/index.html').writeAsString('<h1>Fraktal</h1>');
    await File('${webRoot.path}/main.dart.js').writeAsString('main();');
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0, webRoot: webRoot),
    );
    await server!.start();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));

    for (final path in ['/', '/operator']) {
      final request = await http.getUrl(
        Uri.parse('http://127.0.0.1:${server!.port}$path'),
      );
      final response = await request.close();
      expect(response.statusCode, HttpStatus.ok);
      expect(response.headers.contentType?.mimeType, 'text/html');
      expect(await utf8.decodeStream(response), contains('Fraktal'));
    }
    final scriptRequest = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/main.dart.js'),
    );
    final scriptResponse = await scriptRequest.close();
    expect(scriptResponse.statusCode, HttpStatus.ok);
    expect(scriptResponse.headers.value('x-content-type-options'), 'nosniff');
    await scriptResponse.drain<void>();

    final missingRequest = await http.getUrl(
      Uri.parse('http://127.0.0.1:${server!.port}/missing.js'),
    );
    final missingResponse = await missingRequest.close();
    expect(missingResponse.statusCode, HttpStatus.notFound);
    await missingResponse.drain<void>();
  });

  test('native IO client uses the same snapshot and write protocol', () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': {'PLC1/MAIN/Unit/Status/Name': 'Unit'},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        writeRoots: {'PLC1/MAIN/Unit'},
      ),
    );
    await server!.start();
    final gatewayClient = await IoGatewayOpcUaClient.connect(
      Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
      headers: {'origin': 'http://localhost:7357'},
    );

    expect(
      (await gatewayClient.snapshot())['values'],
      client.document['values'],
    );
    expect(
      await gatewayClient.write(
        'PLC1/MAIN/Unit/HmiRequest/Kind',
        OpcUaWriteType.int32,
        4,
      ),
      isTrue,
    );
    expect(client.writes.single.path, 'PLC1/MAIN/Unit/HmiRequest/Kind');
    expect(
      await gatewayClient.writeBatch([
        const OpcUaWrite(
          'PLC1/MAIN/Unit/HmiRequest/Kind',
          OpcUaWriteType.int32,
          5,
        ),
        const OpcUaWrite(
          'PLC1/MAIN/Unit/HmiRequest/Sequence',
          OpcUaWriteType.uint32,
          1,
        ),
      ]),
      isTrue,
    );
    expect(client.batchCalls, 1);
    await gatewayClient.close();
  });

  group('targeted reads keep what the session knows (H-30)', () {
    const root = 'PLC1/MAIN/Unit';
    const state = '$root/Status/State';
    Future<IoGatewayOpcUaClient> open(_FakeOpcUaClient fake) async {
      fake.document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'nodeCount': 1,
        'truncated': false,
        'paths': [state],
        'values': {state: 4},
      };
      client = fake;
      server = FraktalGatewayServer(fake,
          config: FraktalGatewayConfig(port: 0, readRoots: {root}));
      await server!.start();
      final gateway = await IoGatewayOpcUaClient.connect(
          Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
          headers: {'origin': 'http://localhost:7357'});
      addTearDown(gateway.close);
      await gateway.snapshot();
      return gateway;
    }

    test('a DataValue read returns the session quality and age', () async {
      final gateway = await open(_DataValueOpcUaClient());
      final envelope = await gateway.readDataValues([state]);
      expect(envelope['values'], {state: 4});
      expect(envelope['dataValues'], {
        state: {'status': 0x80000000, 'ageMs': 1234}
      });
    });

    test('a plain read returns values even from an envelope session',
        () async {
      final gateway = await open(_EnvelopeOpcUaClient());
      expect(await gateway.readValues([state]), {state: 4});
    });

    test('a path asked for twice is read once (L-14)', () async {
      // The gateway refuses a repeated index, so two controls bound to one
      // tag used to fail the whole read.
      final gateway = await open(_FakeOpcUaClient());
      expect(await gateway.readValues([state, state]), {state: 4});
      expect((await gateway.readDataValues([state, state]))['values'],
          {state: 4});
    });
  });

  test('discovery refuses paths that are not distinct strings (L-14)', () {
    expect(decodeGatewayDiscoveryPaths(['A/B', 'A/C']), ['A/B', 'A/C']);
    for (final bad in [
      ['A/B', null],
      ['A/B', 7],
      ['A/B', ''],
      ['A/B', 'A/B'],
    ]) {
      expect(() => decodeGatewayDiscoveryPaths(bad), throwsFormatException,
          reason: '$bad');
    }
  });

  test('gateway client discovers paths, installs tiers, and bulk reads',
      () async {
    const root = 'PLC1/MAIN/Unit';
    const live = '$root/Status/State';
    const slow = '$root/Safety/State';
    const onDemand = '$root/AlarmLog/Ring/Ring[1]/State';
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 3,
      'truncated': false,
      'paths': [live, slow, onDemand],
      'values': {live: 1, slow: 2, onDemand: 3},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0, readRoots: {root}),
    );
    await server!.start();
    final gatewayClient = await IoGatewayOpcUaClient.connect(
      Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
      headers: {'origin': 'http://localhost:7357'},
    );

    final snapshot = await gatewayClient.snapshot();
    expect(snapshot['paths'], [live, slow, onDemand]);
    expect(await gatewayClient.discoverPaths(), [live, slow, onDemand]);
    await gatewayClient.setSlowPaths([slow]);
    await gatewayClient.setExcludedPaths([onDemand]);
    expect(client.slowPaths, {slow});
    expect(client.excludedPaths, {onDemand});
    expect(await gatewayClient.readValues([onDemand]), {onDemand: 3});
    expect(client.readBatches.single, [onDemand]);
    await gatewayClient.refreshSlowPaths();
    expect(client.refreshSlowCalls, 1);

    final tieredSnapshot = await gatewayClient.snapshot();
    expect(tieredSnapshot['paths'], isEmpty,
        reason:
            'static discovery paths are not retransmitted after tier setup');
    await gatewayClient.close();
  });

  test('a refused tier update leaves the published tiers in place (H7)',
      () async {
    const root = 'PLC1/MAIN/Unit';
    const live = '$root/Status/State';
    const onDemand = '$root/AlarmLog/Ring/Ring[1]/State';
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 2,
      'truncated': false,
      'paths': [live, onDemand],
      'values': {live: 1, onDemand: 3},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0, readRoots: {root}),
    );
    await server!.start();
    final gatewayClient = await IoGatewayOpcUaClient.connect(
      Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
      headers: {'origin': 'http://localhost:7357'},
    );
    addTearDown(gatewayClient.close);
    await gatewayClient.discoverPaths();

    await expectLater(gatewayClient.setSlowPaths(['$root/Not/Discovered']),
        throwsA(isA<FormatException>()));
    // The refused slow set was never cached, so it cannot poison the next
    // update of the other tier.
    await gatewayClient.setExcludedPaths([onDemand]);
    expect(client.slowPaths, isEmpty);
    expect(client.excludedPaths, {onDemand});
  });

  test('configured read roots filter snapshot values and discovery', () async {
    const allowed = 'PLC1/MAIN/UnitA/Status/State';
    const denied = 'PLC1/MAIN/UnitB/Status/State';
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 2,
      'truncated': false,
      'paths': [allowed, denied],
      'values': {allowed: 1, denied: 2},
      'dataValues': {
        allowed: {'value': 1, 'statusCode': 0},
        denied: {'value': 2, 'statusCode': 0},
      },
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        readRoots: {'PLC1/MAIN/UnitA'},
      ),
    );
    await server!.start();
    final gatewayClient = await IoGatewayOpcUaClient.connect(
      Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
      headers: {'origin': 'http://localhost:7357'},
    );

    final snapshot = await gatewayClient.snapshot();
    expect(snapshot['nodeCount'], 1);
    expect(snapshot['paths'], [allowed]);
    expect(snapshot['values'], {allowed: 1});
    expect((snapshot['dataValues'] as Map).keys, [allowed]);
    expect(await gatewayClient.discoverPaths(), [allowed]);
    await expectLater(
      gatewayClient.readValues([denied]),
      throwsA(isA<FormatException>()),
    );
    expect(client.readBatches, isEmpty);
    await gatewayClient.close();
  });

  test('a pending configuration page does not block cyclic snapshots',
      () async {
    final configuration = _BlockedConfigurationClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'values': {'Press/HmiResponse/AckSequence': 0},
      };
    server = FraktalGatewayServer(configuration,
        config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    final page = gateway.readConfigurationPage('Press', 0);
    await configuration.entered.future;
    var snapshotCompleted = false;
    final snapshot = gateway.snapshot().then((value) {
      snapshotCompleted = true;
      return value;
    });
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final completedWhilePagePending = snapshotCompleted;
    configuration.release.complete();
    await page;
    expect((await snapshot)['values'], {'Press/HmiResponse/AckSequence': 0});
    expect(completedWhilePagePending, isTrue);
  });

  test(
      'configuration reads wait for prior controls without holding later writes',
      () async {
    final configuration = _BlockedConfigurationClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'values': {'Press/HmiResponse/AckSequence': 0},
      };
    server = FraktalGatewayServer(configuration,
        config: FraktalGatewayConfig(port: 0, writeRoots: {'Press'}));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    List<OpcUaWrite> command(int sequence) => [
          const OpcUaWrite('Press/HmiRequest/Kind', OpcUaWriteType.int32, 4),
          OpcUaWrite(
              'Press/HmiRequest/Sequence', OpcUaWriteType.uint32, sequence),
        ];
    final first = gateway.writeBatch(command(1));
    final page = gateway.readConfigurationPage('Press', 0);
    await configuration.entered.future;
    expect(await first, isTrue);
    expect(
        configuration.writes
            .where((row) => row.path.endsWith('/Sequence'))
            .map((row) => row.value),
        [1]);
    var secondCompleted = false;
    final second = gateway.writeBatch(command(2)).then((value) {
      secondCompleted = true;
      return value;
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final completedWhilePagePending = secondCompleted;
    configuration.release.complete();
    await page;
    expect(await second, isTrue);
    expect(completedWhilePagePending, isTrue);
    expect(
        configuration.writes
            .where((row) => row.path.endsWith('/Sequence'))
            .map((row) => row.value),
        [1, 2]);
  });

  test('gateway profiles install both tiers in one native operation', () async {
    const live = 'PLC1/MAIN/Unit/Status/State';
    const slow = 'PLC1/MAIN/Unit/Safety/State';
    const excluded = 'PLC1/MAIN/Unit/AlarmLog/State';
    final atomic = _AtomicTierClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'paths': [live, slow, excluded],
        'values': {live: 1, slow: 2, excluded: 3},
      };
    server =
        FraktalGatewayServer(atomic, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    await gateway.snapshot();
    atomic.profileCalls = 0;
    expect(gateway, isA<OpcUaReadTierBatchClient>());
    final batch = gateway as OpcUaReadTierBatchClient;
    expect(batch.readTiersAreAtomic, isTrue);
    await batch.setReadTiers([slow], [excluded]);
    expect(atomic.profileCalls, 1);
    expect(atomic.slowPaths, {slow});
    expect(atomic.excludedPaths, {excluded});
    await expectLater(
        batch.setReadTiers([slow], [slow]), throwsA(isA<FormatException>()));
    expect(atomic.profileCalls, 1);
    expect(atomic.excludedPaths, {excluded});
  });

  // Review Wave 6, after T2.0: a CIP session qualifies its read schedule in
  // its first tier update, and runs one operation at a time. When the first
  // client's upgrade made that update, the client's first command waited for
  // the whole qualification (about 6 s on Echo) and the harness timed out.
  test('the first read tiers are installed before the gateway listens',
      () async {
    final log = <String>[];
    final gated = _GatedTierClient();
    server = FraktalGatewayServer(gated,
        config: FraktalGatewayConfig(port: 0), log: log.add);
    var listening = false;
    final started = server!.start().then((_) => listening = true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(gated.profileCalls, 1,
        reason: 'the session gets its read tiers when the gateway starts');
    expect(listening, isFalse,
        reason: 'no client is served before the read schedule is set');
    gated.release.complete();
    await started;
    expect(gated.slowPaths, isEmpty);
    expect(gated.excludedPaths, isEmpty);
    expect(log, contains('[Fraktal/Gateway] stage=read-tiers '
        'clients=0 slow=0 onDemand=0 refreshSlow=false'));
    // A client's upgrade installs the same empty tiers again: no new work.
    final socket = await connect();
    addTearDown(socket.close);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(gated.profileCalls, 2);
  });

  test('a gateway whose first read tiers fail still starts and says so',
      () async {
    final log = <String>[];
    server = FraktalGatewayServer(_FailingTierClient(),
        config: FraktalGatewayConfig(port: 0), log: log.add);
    await server!.start();
    expect(
        log.where((l) => l.contains('stage=read-tier-reset-failed')).toList(),
        hasLength(1));
    final socket = await connect();
    addTearDown(socket.close);
  });

  // Review 2026-12-04 T2.2: an initialPlcReady gateway answered /readyz 200
  // although its session had just failed to take its first read tiers.
  test('a gateway whose first read tiers fail is not ready, even configured so',
      () async {
    server = FraktalGatewayServer(_FailingTierClient(),
        config: FraktalGatewayConfig(port: 0, initialPlcReady: true));
    await server!.start();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final response = await (await http
            .getUrl(Uri.parse('http://127.0.0.1:${server!.port}/readyz')))
        .close();
    final body =
        jsonDecode(await response.transform(utf8.decoder).join()) as Map;
    expect(response.statusCode, HttpStatus.serviceUnavailable);
    expect(body['status'], 'degraded');
    expect(body['plcReady'], isFalse);
    expect(body['lastOpcUaFailure'], contains('CIP read pool closed.'));
  });

  // A TwinCAT router accepts a connection when no PLC program runs.
  test('an open connection is not ready until the PLC answered a read',
      () async {
    final log = <String>[];
    client
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'values': <String, Object?>{'Press/Status/Name': 'Press'},
      }
      ..snapshotError = StateError('no PLC program');
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(
            port: 0,
            initialPlcReady: true,
            readinessProbeInterval: const Duration(milliseconds: 30)),
        log: log.add);
    await server!.start();
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<int> readiness() async {
      final response = await (await http
              .getUrl(Uri.parse('http://127.0.0.1:${server!.port}/readyz')))
          .close();
      await response.drain<void>();
      return response.statusCode;
    }

    expect(await readiness(), HttpStatus.serviceUnavailable);
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(await readiness(), HttpStatus.serviceUnavailable);
    expect(client.snapshotCalls, greaterThan(1), reason: 'it tries again');
    expect(log.where((l) => l.contains('stage=plc-not-ready')), hasLength(1));

    client.snapshotError = null;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(await readiness(), HttpStatus.ok);
    final calls = client.snapshotCalls;
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(client.snapshotCalls, calls, reason: 'ready: nothing to prove');
    await server!.close();
  });

  // Review 2026-12-04 T2.1: close() during the first tier qualification found
  // no server to close; start() then bound one and sampled a closed client.
  test('a gateway closed while its first read tiers qualify never listens',
      () async {
    final log = <String>[];
    final gated = _GatedClockedTierClient();
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();
    server = FraktalGatewayServer(gated,
        config: FraktalGatewayConfig(
            port: port,
            controllerClockInterval: const Duration(milliseconds: 10)),
        log: log.add);
    final started = server!.start();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(gated.profileCalls, 1, reason: 'the first tiers are qualifying');
    final closed = server!.close();
    gated.release.complete();
    await started;
    await closed;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(log.where((l) => l.contains('stage=listen')), isEmpty);
    expect(gated.clockReads, 0, reason: 'no clock timer on a closed client');
    // Nothing holds the port: a leaked server would refuse this bind.
    final again = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
    await again.close();
  });

  test('a start that fails to bind can be tried again', () async {
    final blocker = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = blocker.port;
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: port));
    await expectLater(server!.start(), throwsA(isA<SocketException>()));
    await blocker.close();
    // It used to stay "starting": "Gateway is already running." forever.
    await server!.start();
    expect(server!.port, port);
  });

  // Review 2026-12-04 T2.4: a snapshot without paths stamped a success on
  // /healthz just before discovery failed on it.
  test('a discovery that finds no paths stamps no success', () async {
    server = FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final socket = await connect();
    addTearDown(socket.close);
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'setReadTiers',
      'params': {'revision': 0, 'slow': <int>[], 'excluded': <int>[]},
    }));
    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['ok'], isFalse);
    expect(reply['error'], contains('did not expose any discoverable'));
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final health = jsonDecode(await (await (await http.getUrl(
                Uri.parse('http://127.0.0.1:${server!.port}/healthz')))
            .close())
        .transform(utf8.decoder)
        .join()) as Map;
    expect(health.containsKey('lastOpcUaSuccess'), isFalse);
    expect(health['lastOpcUaFailure'], contains('did not expose any'));
  });

  test('gateway timing includes queued work before native acquisition',
      () async {
    const path = 'PLC1/MAIN/Unit/Status/State';
    final delayed = _DelayedReadClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'paths': [path],
        'values': {path: 1},
        'sampleAgeMs': 5,
        'responseProcessingMs': 7,
      };
    server =
        FraktalGatewayServer(delayed, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    await gateway.discoverPaths();
    final read = gateway.readValues([path]);
    await delayed.readStarted.future;
    final snapshot = gateway.snapshot();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    delayed.readRelease.complete();
    await read;
    final document = await snapshot;
    expect(document['responseProcessingMs'], greaterThanOrEqualTo(47));
    expect(document['sampleAgeMs'], 5,
        reason: 'server queue accounting never renews a source timestamp');
    expect((document['values'] as Map)[path], 1);
  });

  test('gateway timing preserves transit after the native sample was acquired',
      () async {
    const path = 'PLC1/MAIN/Unit/Status/State';
    final delayed = _DelayedSnapshotClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'paths': [path],
        'values': {path: 1},
        'sampleAgeMs': 5,
        'responseProcessingMs': 7,
      };
    server =
        FraktalGatewayServer(delayed, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final gateway = await IoGatewayOpcUaClient.connect(
        Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'));
    addTearDown(gateway.close);
    await gateway.discoverPaths();
    delayed.delayNext = true;
    final clock = Stopwatch()..start();
    final snapshot = gateway.snapshot();
    await delayed.sampleAcquired.future;
    final beforeReadMs = clock.elapsedMicroseconds / 1000;
    await Future<void>.delayed(const Duration(milliseconds: 60));
    delayed.deliverSample.complete();
    final document = await snapshot;
    expect(document['responseProcessingMs'],
        lessThanOrEqualTo(7 + beforeReadMs + 2));
    expect(document['sampleAgeMs'], 5);
    expect(delayed.document['responseProcessingMs'], 7,
        reason: 'a gateway must not mutate its upstream snapshot');
  });

  for (final changeProfile in [false, true]) {
    test(
        'concurrent snapshots share only the same installed profile: $changeProfile',
        () async {
      const path = 'PLC1/MAIN/Unit/Status/State';
      final delayed = _DelayedSnapshotClient()
        ..document = {
          'protocol': 'fraktal.opcua.snapshot.v1',
          'paths': [path],
          'values': {path: 1},
          'sampleAgeMs': 5,
          'responseProcessingMs': 7,
        };
      server =
          FraktalGatewayServer(delayed, config: FraktalGatewayConfig(port: 0));
      await server!.start();
      final endpoint = Uri.parse('ws://127.0.0.1:${server!.port}/fraktal');
      final first = await IoGatewayOpcUaClient.connect(endpoint);
      final second = await IoGatewayOpcUaClient.connect(endpoint);
      addTearDown(first.close);
      addTearDown(second.close);
      await first.discoverPaths();
      await second.discoverPaths();
      final before = delayed.snapshotCalls;
      delayed.delayNext = true;
      final firstSample = first.snapshot();
      await delayed.sampleAcquired.future;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      if (changeProfile) await second.setReadTiers([], []);
      final secondSample = second.snapshot();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      delayed.deliverSample.complete();
      final samples = await Future.wait([firstSample, secondSample]);
      expect(delayed.snapshotCalls - before, changeProfile ? 2 : 1);
      for (final sample in samples) {
        expect(sample['sampleAgeMs'], 5);
        expect((sample['values'] as Map)[path], 1);
      }
      if (!changeProfile) {
        expect(samples[0]['responseProcessingMs'], greaterThanOrEqualTo(7));
        expect(samples[1]['responseProcessingMs'], 0,
            reason: 'a caller joining after the source boundary gets no '
                'processing allowance from before its own request');
      }
    });
  }

  test(
      'a shared snapshot failure reaches both callers without an automatic retry',
      () async {
    const path = 'PLC1/MAIN/Unit/Status/State';
    final delayed = _DelayedSnapshotClient()
      ..document = {
        'protocol': 'fraktal.opcua.snapshot.v1',
        'paths': [path],
        'values': {path: 1},
        'sampleAgeMs': 5,
        'responseProcessingMs': 7,
      };
    server =
        FraktalGatewayServer(delayed, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final endpoint = Uri.parse('ws://127.0.0.1:${server!.port}/fraktal');
    final first = await IoGatewayOpcUaClient.connect(endpoint);
    final second = await IoGatewayOpcUaClient.connect(endpoint);
    addTearDown(first.close);
    addTearDown(second.close);
    await first.discoverPaths();
    await second.discoverPaths();
    final before = delayed.snapshotCalls;
    delayed
      ..delayNext = true
      ..deliveryError = StateError('offline injected read failure');
    final firstResult =
        expectLater(first.snapshot(), throwsA(isA<OpcUaRemoteException>()));
    await delayed.sampleAcquired.future;
    final secondResult =
        expectLater(second.snapshot(), throwsA(isA<OpcUaRemoteException>()));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    delayed.deliverSample.complete();
    await Future.wait([firstResult, secondResult]);
    expect(delayed.snapshotCalls - before, 1);
    delayed
      ..delayNext = false
      ..deliveryError = null;
    expect(((await first.snapshot())['values'] as Map)[path], 1);
    expect(delayed.snapshotCalls - before, 2,
        reason: 'only a new explicit request starts the next acquisition');
  });

  test('shared PLC tiers use the intersection requested by every browser',
      () async {
    const live = 'PLC1/MAIN/Unit/Status/State';
    const slow = 'PLC1/MAIN/Unit/Safety/State';
    const onDemand = 'PLC1/MAIN/Unit/AlarmLog/Ring/Ring[1]/State';
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 3,
      'truncated': false,
      'paths': [live, slow, onDemand],
      'values': {live: 1, slow: 2, onDemand: 3},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    Future<IoGatewayOpcUaClient> connectClient() =>
        IoGatewayOpcUaClient.connect(
          Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
          headers: {'origin': 'http://localhost:7357'},
        );
    final first = await connectClient();
    final second = await connectClient();
    await first.snapshot();
    await second.snapshot();

    await first.setExcludedPaths([onDemand]);
    expect(client.excludedPaths, isEmpty,
        reason: 'an unconfigured browser still requires the full surface');
    await second.setExcludedPaths([onDemand]);
    expect(client.excludedPaths, {onDemand});

    await second.setSlowPaths([slow]);
    expect(client.slowPaths, isEmpty,
        reason: 'the first browser still requests this path at live rate');
    await first.setSlowPaths([slow]);
    expect(client.slowPaths, {slow});

    await first.close();
    await second.close();
  });

  test('shared tiers preserve slow reads when the other browser excludes them',
      () async {
    const prefix = 'PLC1/MAIN/Unit/Status/';
    final names = [
      for (final first in ['fast', 'slow', 'excluded'])
        for (final second in ['fast', 'slow', 'excluded']) '${first}_$second',
    ];
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'paths': [for (final name in names) '$prefix$name'],
      'values': {for (final name in names) '$prefix$name': 1},
    };
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final endpoint = Uri.parse('ws://127.0.0.1:${server!.port}/fraktal');
    final first = await IoGatewayOpcUaClient.connect(endpoint);
    final second = await IoGatewayOpcUaClient.connect(endpoint);
    addTearDown(first.close);
    addTearDown(second.close);
    await first.snapshot();
    await second.snapshot();
    await first.setSlowPaths([
      for (final name in names)
        if (name.startsWith('slow_')) '$prefix$name',
    ]);
    await first.setExcludedPaths([
      for (final name in names)
        if (name.startsWith('excluded_')) '$prefix$name',
    ]);
    await second.setSlowPaths([
      for (final name in names)
        if (name.endsWith('_slow')) '$prefix$name',
    ]);
    await second.setExcludedPaths([
      for (final name in names)
        if (name.endsWith('_excluded')) '$prefix$name',
    ]);
    expect(client.slowPaths, {
      '${prefix}slow_slow',
      '${prefix}slow_excluded',
      '${prefix}excluded_slow',
    });
    expect(client.excludedPaths, {'${prefix}excluded_excluded'});
    final firstValues = (await first.snapshot())['values'] as Map;
    final secondValues = (await second.snapshot())['values'] as Map;
    expect(secondValues.keys, contains('${prefix}excluded_slow'));
    expect(firstValues.keys, contains('${prefix}slow_excluded'));
    await first.close();
    await second.snapshot(); // waits for the disconnect's aggregate update
    expect(client.slowPaths, {
      '${prefix}fast_slow',
      '${prefix}slow_slow',
      '${prefix}excluded_slow',
    });
    expect(client.writes, isEmpty);
  });

  test('large forest traffic follows the surface consumed by every browser',
      () async {
    final paths = [
      for (var root = 1; root <= 20; root++)
        for (var field = 1; field <= 200; field++)
          'PLC1/MAIN/Unit$root/Module${(field - 1) ~/ 20}/Status/Field$field',
    ];
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': paths.length,
      'truncated': false,
      'paths': paths,
      'values': {for (var i = 0; i < paths.length; i++) paths[i]: i},
    };
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    Future<IoGatewayOpcUaClient> connectClient() =>
        IoGatewayOpcUaClient.connect(
          Uri.parse('ws://127.0.0.1:${server!.port}/fraktal'),
          headers: {'origin': 'http://localhost:7357'},
        );
    final browsers = await Future.wait([
      for (var i = 0; i < 4; i++) connectClient(),
    ]);
    addTearDown(() async {
      for (final browser in browsers) {
        await browser.close();
      }
    });

    final bootstrap = await Future.wait([
      for (final browser in browsers) browser.snapshot(),
    ]);
    final bootstrapBytes = utf8.encode(jsonEncode(bootstrap.first)).length;
    const consumedCount = 120;
    final excluded = paths.skip(consumedCount).toList(growable: false);
    for (final browser in browsers) {
      await browser.setExcludedPaths(excluded);
    }
    expect(client.excludedPaths.length, paths.length - consumedCount,
        reason:
            'the shared upstream may exclude only the browser intersection');

    final watch = Stopwatch()..start();
    final steady = await Future.wait([
      for (final browser in browsers) browser.snapshot(),
    ]);
    watch.stop();
    for (final snapshot in steady) {
      expect((snapshot['values'] as Map).length, consumedCount);
      expect(snapshot['paths'], isEmpty,
          reason: 'discovery strings are one-time connection data');
      expect(utf8.encode(jsonEncode(snapshot)).length,
          lessThan(bootstrapBytes ~/ 4));
    }

    final onDemand = excluded.take(600).toList(growable: false);
    expect((await browsers.first.readValues(onDemand)).length, onDemand.length);
    expect(client.readBatches, isNotEmpty);
    expect(client.readBatches, everyElement(hasLength(lessThanOrEqualTo(512))));
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)),
        reason: 'four local WebSocket clients must not starve each other');
  });

  test('native gateway client reconnects after a gateway restart', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    final port = server!.port;
    Future<OpcUaSessionClient> connectClient() => IoGatewayOpcUaClient.connect(
          Uri.parse('ws://127.0.0.1:$port/fraktal'),
          headers: {'origin': 'http://localhost:7357'},
        );
    final reconnecting = await ReconnectingOpcUaSessionClient.connect(
      factory: connectClient,
      baseBackoff: const Duration(milliseconds: 1),
      maxBackoff: const Duration(milliseconds: 1),
    );
    addTearDown(reconnecting.close);
    expect(
      (await reconnecting.snapshot())['values'],
      client.document['values'],
    );

    await server!.close();
    server = null;
    await expectLater(
      reconnecting.snapshot(),
      throwsA(isA<OpcUaTransportException>()),
    );

    client = _FakeOpcUaClient();
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: port),
    );
    await server!.start();
    await Future<void>.delayed(const Duration(milliseconds: 3));
    expect(
      (await reconnecting.snapshot())['values'],
      client.document['values'],
    );
  });

  test('mailbox batches are globally serialized without field interleaving',
      () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        allowAllRootMailboxes: true,
      ),
    );
    await server!.start();
    final first = await connect();
    final second = await connect(origin: 'http://127.0.0.1:8123');
    first.add(_batchRequest(1, 1, 4));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    second.add(_batchRequest(2, 2, 5));

    final replies = await Future.wait([
      first.first,
      second.first,
    ]);
    final decoded =
        replies.map((reply) => jsonDecode(reply as String) as Map).toList();
    expect(decoded, everyElement(containsPair('ok', true)));
    expect(decoded, everyElement(containsPair('result', true)));
    expect(client.maxConcurrentWrites, 1);
    expect(client.batchCalls, 2);
    expect(client.writes.map((write) => write.path), [
      'PLC1/MAIN/Unit/HmiRequest/Kind',
      'PLC1/MAIN/Unit/HmiRequest/Sequence',
      'PLC1/MAIN/Unit/HmiRequest/Kind',
      'PLC1/MAIN/Unit/HmiRequest/Sequence',
    ]);
    await first.close();
    await second.close();
  });

  test('duplicate mailbox sequence is refused without a second PLC write',
      () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        allowAllRootMailboxes: true,
      ),
    );
    await server!.start();
    final socket = await connect();
    socket.add(_batchRequest(1, 7, 4));
    socket.add(_batchRequest(2, 7, 5));
    final replies = (await socket.take(2).toList())
        .map((value) => jsonDecode(value as String) as Map)
        .toList();
    expect(replies[0]['result'], isTrue);
    expect(replies[1]['ok'], isTrue);
    expect(replies[1]['result'], isFalse);
    expect(client.batchCalls, 1);
    await socket.close();
  });

  group('bounds and shutdown (H49, H52)', () {
    String page(int id) => jsonEncode({
          'protocol': 'fraktal.opcua.gateway.v1',
          'id': id,
          'method': 'readConfigurationPage',
          'params': {'root': 'Press', 'model': 0},
        });

    test('an oversized frame is refused and the socket closed', () async {
      server = FraktalGatewayServer(client,
          config: FraktalGatewayConfig(port: 0));
      await server!.start();
      final socket = await connect();
      final replies = <Object?>[];
      final done = socket.listen(replies.add).asFuture<void>();
      socket.add('"${'x' * (300 * 1024)}"');
      await done.timeout(const Duration(seconds: 5));
      expect(socket.closeCode, WebSocketStatus.messageTooBig);
      expect(replies.single.toString(), contains('256 KiB'));
    });

    test('sockets past the cap are refused', () async {
      server = FraktalGatewayServer(client,
          config: FraktalGatewayConfig(port: 0));
      await server!.start();
      final open = <WebSocket>[];
      addTearDown(() async {
        for (final socket in open) {
          await socket.close();
        }
      });
      for (var i = 0; i < 64; i++) {
        open.add(await connect());
      }
      await expectLater(connect(), throwsA(isA<WebSocketException>()));
      await open.removeLast().close();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      open.add(await connect());
    });

    test('a burst of simultaneous upgrades cannot pass the cap', () async {
      server = FraktalGatewayServer(client,
          config: FraktalGatewayConfig(port: 0));
      await server!.start();
      // All 80 are in flight before any upgrade completes: the cap used to
      // be checked only before the await, so every one of them passed.
      final attempts = await Future.wait([
        for (var i = 0; i < 80; i++)
          connect().then<WebSocket?>((s) => s, onError: (Object _) => null),
      ]);
      final sockets = attempts.whereType<WebSocket>().toList();
      addTearDown(() async {
        for (final socket in sockets) {
          await socket.close();
        }
      });
      // A socket the server closed straight after its upgrade is not open.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final open = sockets.where((s) => s.closeCode == null).length;
      expect(open, lessThanOrEqualTo(64));
      expect(open, greaterThan(0));
    });

    test('a socket that floods its queue is closed', () async {
      final holding = _HoldingConfigurationClient();
      addTearDown(() {
        if (!holding.release.isCompleted) holding.release.complete();
      });
      server = FraktalGatewayServer(holding,
          config: FraktalGatewayConfig(port: 0));
      await server!.start();
      final socket = await connect();
      final done = socket.drain<void>();
      for (var i = 1; i <= 40; i++) {
        socket.add(page(i));
      }
      await done.timeout(const Duration(seconds: 5));
      expect(socket.closeCode, WebSocketStatus.policyViolation);
    });

    test('close waits for a pending configuration page, then closes the PLC',
        () async {
      final holding = _HoldingConfigurationClient();
      server = FraktalGatewayServer(holding,
          config: FraktalGatewayConfig(port: 0));
      await server!.start();
      final socket = await connect();
      unawaited(socket.drain<void>());
      socket.add(page(1));
      await holding.entered.future;
      var closed = false;
      final closing = server!.close().then((_) => closed = true);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(closed, isFalse, reason: 'the page still uses the PLC session');
      expect(holding.closed, isFalse);
      holding.release.complete();
      await closing.timeout(const Duration(seconds: 5));
      expect(holding.closed, isTrue);
      // A socket arriving after close is refused.
      await expectLater(connect(), throwsA(anything));
    });
  });

  group('origins and connection lifetime (M-31)', () {
    test('an Origin carrying credentials is refused even on loopback', () {
      final config = FraktalGatewayConfig(port: 0);
      expect(config.acceptsOrigin('http://localhost:7357'), isTrue);
      expect(config.acceptsOrigin('http://user@localhost:7357'), isFalse);
      expect(config.acceptsOrigin('http://user:secret@127.0.0.1:7357'), isFalse);
    });

    test('a native client on an IPv6 endpoint sends a valid origin', () async {
      try {
        server = FraktalGatewayServer(client,
            config: FraktalGatewayConfig(
                port: 0, address: InternetAddress.loopbackIPv6));
        await server!.start();
      } on SocketException {
        markTestSkipped('IPv6 loopback is unavailable on this host');
        return;
      }
      final gateway = await IoGatewayOpcUaClient.connect(
          Uri.parse('ws://[::1]:${server!.port}/fraktal'));
      addTearDown(gateway.close);
      expect(await gateway.snapshot(), isA<Map>());
    });

    test('a socket that arrives after the deadline is closed', () async {
      final http = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => http.close(force: true));
      final late = Completer<WebSocket>();
      http.listen((request) async {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        late.complete(await WebSocketTransformer.upgrade(request));
      });
      await expectLater(
          IoGatewayOpcUaClient.connect(
              Uri.parse('ws://127.0.0.1:${http.port}/fraktal'),
              timeout: const Duration(milliseconds: 100)),
          throwsA(isA<TimeoutException>()));
      final socket = await late.future;
      await socket.drain<void>().timeout(const Duration(seconds: 5));
      expect(socket.closeCode, isNotNull,
          reason: 'the client closed the socket it gave up on');
    });
  });

  test('a write refused for its own input leaves the PLC ready (H-28)',
      () async {
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: 0, allowAllRootMailboxes: true));
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));
    client.batchError =
        const FormatException('Unknown, duplicate or mixed command field.');
    socket.add(_batchRequest(2, 7, 4));
    final replies = (await socket.take(2).toList())
        .map((value) => jsonDecode(value as String) as Map)
        .toList();
    expect(replies[0]['ok'], isTrue);
    expect(replies[1]['ok'], isFalse);
    expect(replies[1]['error'], 'Unknown, duplicate or mixed command field.');
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final response = await (await http.getUrl(
            Uri.parse('http://127.0.0.1:${server!.port}/readyz')))
        .close();
    expect(response.statusCode, HttpStatus.ok);
    await response.drain<void>();
    await socket.close();
  });

  test('a configuration page refused for its own data leaves the PLC ready',
      () async {
    // Review Wave 5 (H-28/M-30): the refusal fell into the transport branch,
    // and /readyz went 503 for every client of the gateway.
    final refusing = _RefusedConfigurationClient();
    client = refusing;
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: 0, readRoots: {'Press'}));
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 2,
      'method': 'readConfigurationPage',
      'params': <String, Object?>{'root': 'Press', 'model': 2},
    }));
    final replies = (await socket.take(2).toList())
        .map((value) => jsonDecode(value as String) as Map)
        .toList();
    expect(replies[0]['ok'], isTrue);
    expect(replies[1]['ok'], isFalse);
    expect(replies[1]['error'], contains('Read service changed'));
    expect(refusing.pageCalls, 1);
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final response = await (await http.getUrl(
            Uri.parse('http://127.0.0.1:${server!.port}/readyz')))
        .close();
    expect(response.statusCode, HttpStatus.ok);
    await response.drain<void>();
    await socket.close();
  });

  test('a discovery that fails before a configuration page degrades readiness',
      () async {
    // Review Wave 6: the FormatException branch kept for the page's own
    // refusal also caught discovery's, so /readyz stayed 200 though the PLC
    // had exposed nothing to read.
    final failing = _UndiscoverableConfigurationClient();
    client = failing;
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: 0, readRoots: {'Press'}));
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 1,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));
    socket.add(jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': 2,
      'method': 'readConfigurationPage',
      'params': <String, Object?>{'root': 'Press', 'model': 2},
    }));
    final replies = (await socket.take(2).toList())
        .map((value) => jsonDecode(value as String) as Map)
        .toList();
    expect(replies[0]['ok'], isTrue);
    expect(replies[1]['ok'], isFalse);
    expect(replies[1]['error'], contains('Configuration page read failed'));
    expect(failing.pageCalls, 0);
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    final response = await (await http.getUrl(
            Uri.parse('http://127.0.0.1:${server!.port}/readyz')))
        .close();
    expect(response.statusCode, HttpStatus.serviceUnavailable);
    await response.drain<void>();
    await socket.close();
  });

  test(
      'a discovery that fails before tiers, a targeted read or a page query '
      'degrades readiness', () async {
    // Review Wave 6 follow-up: tiers and targeted reads caught discovery's
    // FormatException as the request's own refusal, and a page query answered
    // any discovery failure without marking it, so /readyz stayed 200.
    String request(String method, Map<String, Object?> params) => jsonEncode({
          'protocol': kFraktalGatewayProtocol,
          'id': 1,
          'method': method,
          'params': params,
        });
    final requests = {
      'setReadTiers': request('setReadTiers',
          {'revision': 0, 'slow': <int>[], 'excluded': <int>[]}),
      'readValues': request('readValues', {
        'revision': 0,
        'indices': [0]
      }),
      'page query': _queryRequest(1, 1, root: 'Press'),
    };
    final http = HttpClient();
    addTearDown(() => http.close(force: true));
    Future<int> readiness(FraktalGatewayServer gateway) async {
      final response = await (await http
              .getUrl(Uri.parse('http://127.0.0.1:${gateway.port}/readyz')))
          .close();
      await response.drain<void>();
      return response.statusCode;
    }

    for (final MapEntry(key: name, value: message) in requests.entries) {
      final failing = _UndiscoverableConfigurationClient();
      final gateway = FraktalGatewayServer(failing,
          config: FraktalGatewayConfig(
              port: 0, readRoots: {'Press'}, initialPlcReady: true));
      server = gateway;
      await gateway.start();
      expect(await readiness(gateway), HttpStatus.ok, reason: name);
      final socket = await connect();
      socket.add(message);
      final reply = jsonDecode(await socket.first as String) as Map;
      expect(reply['ok'], isFalse, reason: name);
      expect(reply['error'], contains('exposed no discoverable paths'),
          reason: name);
      expect(failing.writes, isEmpty, reason: name);
      expect(await readiness(gateway), HttpStatus.serviceUnavailable,
          reason: name);
      await socket.close();
      await gateway.close();
    }
  });

  test('ambiguous native attempts are burned and a fresh gap can recover',
      () async {
    client.batchError = StateError('fixture interrupted after commit');
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: 0, allowAllRootMailboxes: true));
    await server!.start();
    final socket = await connect();
    socket.add(_batchRequest(1, 7, 4));
    socket.add(_batchRequest(2, 7, 4));
    socket.add(_batchRequest(3, 9, 4));
    final replies = (await socket.take(3).toList())
        .map((value) => jsonDecode(value as String) as Map)
        .toList();
    expect(replies[0]['ok'], isFalse);
    expect(replies[1]['result'], isFalse);
    expect(replies[2]['result'], isTrue);
    expect(client.batchCalls, 2);
    await socket.close();
  });

  test('Sequence cannot be written outside a commit-last batch', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        allowAllRootMailboxes: true,
      ),
    );
    await server!.start();
    final socket = await connect();
    socket.add(_writeRequest(
      1,
      'PLC1/MAIN/Unit/HmiRequest/Sequence',
      'uint32',
      1,
    ));
    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['ok'], isFalse);
    expect(client.writes, isEmpty);
    await socket.close();
  });

  test('write roots and HmiRequest boundary are fail-closed', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        writeRoots: {'PLC1/MAIN/UnitA'},
      ),
    );
    await server!.start();
    final socket = await connect();
    socket.add(_writeRequest(
      1,
      'PLC1/MAIN/UnitB/HmiRequest/Kind',
      'int32',
      4,
    ));
    socket.add(_writeRequest(
      2,
      'PLC1/MAIN/UnitA/ParCfg/Timeout',
      'uint32',
      100,
    ));

    final replies = (await socket.take(2).toList())
        .map((reply) => jsonDecode(reply as String) as Map)
        .toList();
    expect(replies, everyElement(containsPair('ok', false)));
    expect(client.writes, isEmpty);
    await socket.close();
  });

  test('writes default to read-only until a root is configured', () async {
    final log = <String>[];
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
      log: log.add,
    );
    await server!.start();
    final socket = await connect();
    socket.add(_writeRequest(
      1,
      'PLC1/MAIN/Unit/HmiRequest/Kind',
      'int32',
      4,
    ));
    socket.add(_batchRequest(2, 1, 4));

    final replies = (await socket.take(2).toList())
        .map((reply) => jsonDecode(reply as String) as Map)
        .toList();
    // The refusal is named, so a client can tell a read-only viewer from a
    // transport fault, and the gateway logs each one.
    expect(replies.map((r) => (r['ok'], r['code'])),
        [(false, 'writeScope'), (false, 'writeScope')]);
    expect(log.where((l) => l.contains('stage=write-refused reason=scope root=PLC1/MAIN/Unit')),
        hasLength(2));
    expect(client.writes, isEmpty);
    await socket.close();
  });

  test('read-only viewer can fetch a configuration page and another model',
      () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 2,
      'truncated': false,
      'values': {
        'PLC1/MAIN/Unit/HmiResponse/AckSequence': 0,
        'PLC1/MAIN/Unit/HmiResponse/ConfigPage/PageCount': 1
      },
    };
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final socket = await connect();
    socket.add(_queryRequest(1, 1, model: 2));
    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['result'], isTrue);
    expect(client.batchCalls, 1);
    expect(client.writes.last.path, 'PLC1/MAIN/Unit/HmiRequest/Sequence');
    expect(
        client.writes.singleWhere((w) => w.path.endsWith('/DurationMs')).value,
        2);
    await socket.close();
  });

  test('query exception refuses every mutation and malformed query', () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 1,
      'truncated': false,
      'values': {'PLC1/MAIN/Unit/HmiResponse/AckSequence': 0},
    };
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final socket = await connect();
    var id = 0;
    for (var kind = 0; kind <= 36; kind++) {
      if (kind == 23) continue;
      final request = jsonDecode(_queryRequest(++id, id)) as Map;
      ((request['params'] as Map)['writes'] as List).first['value'] = kind;
      socket.add(jsonEncode(request));
    }
    for (final name in ['TextValue', 'Secret', 'BoolValue', 'Hidden/Kind']) {
      final request = jsonDecode(_queryRequest(++id, id)) as Map;
      final writes = (request['params'] as Map)['writes'] as List;
      writes.insert(writes.length - 1, {
        'path': 'PLC1/MAIN/Unit/HmiRequest/$name',
        'valueType': name == 'BoolValue'
            ? 'boolean'
            : name == 'Hidden/Kind'
                ? 'int32'
                : 'string',
        'value': name == 'BoolValue'
            ? true
            : name == 'Hidden/Kind'
                ? 23
                : 'nonempty',
      });
      if (name == 'Hidden/Kind') writes.first['value'] = 5;
      socket.add(jsonEncode(request));
    }
    final replies = await socket.take(id).toList();
    expect(replies.map((r) => jsonDecode(r as String) as Map),
        everyElement(containsPair('ok', false)));
    expect(client.writes, isEmpty);
    await socket.close();
  });

  test('query cannot reach an undiscovered or unreadable Unit', () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 1,
      'truncated': false,
      'values': {'PLC1/MAIN/Unit/HmiResponse/AckSequence': 0},
    };
    server = FraktalGatewayServer(client,
        config: FraktalGatewayConfig(port: 0, readRoots: {'PLC1/MAIN/Other'}));
    await server!.start();
    final socket = await connect();
    socket.add(_queryRequest(1, 1));
    socket.add(_queryRequest(2, 1, root: 'PLC1/MAIN/Undiscovered'));
    final replies = await socket.take(2).toList();
    expect(replies.map((r) => jsonDecode(r as String) as Map),
        everyElement(containsPair('ok', false)));
    expect(client.writes, isEmpty);
    await socket.close();
  });

  test('query requires page and model arguments and keeps sequence checks',
      () async {
    client.document = {
      'protocol': 'fraktal.opcua.snapshot.v1',
      'nodeCount': 1,
      'truncated': false,
      'values': {'PLC1/MAIN/Unit/HmiResponse/AckSequence': 0},
    };
    server =
        FraktalGatewayServer(client, config: FraktalGatewayConfig(port: 0));
    await server!.start();
    final socket = await connect();
    final request = jsonDecode(_queryRequest(1, 1)) as Map;
    ((request['params'] as Map)['writes'] as List).removeAt(2);
    socket.add(jsonEncode(request));
    socket.add(_queryRequest(2, 1));
    socket.add(_queryRequest(3, 1));
    final replies = (await socket.take(3).toList())
        .map((r) => jsonDecode(r as String) as Map)
        .toList();
    expect(replies[0]['ok'], isFalse);
    expect(replies[1]['result'], isTrue);
    expect(replies[2]['result'], isFalse);
    expect(client.batchCalls, 1);
    await socket.close();
  });

  test('unknown protocol is refused without touching OPC UA', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();
    final socket = await connect();
    socket.add(jsonEncode({
      'protocol': 'fraktal.opcua.gateway.v2',
      'id': 8,
      'method': 'snapshot',
      'params': <String, Object?>{},
    }));

    final reply = jsonDecode(await socket.first as String) as Map;
    expect(reply['ok'], isFalse);
    expect(client.snapshotCalls, 0);
    await socket.close();
  });

  test('non-allowlisted remote origin cannot upgrade', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(port: 0),
    );
    await server!.start();

    await expectLater(
      connect(origin: 'https://untrusted.example'),
      throwsA(isA<WebSocketException>()),
    );
  });

  test('an exact configured reverse-proxy origin can upgrade', () async {
    server = FraktalGatewayServer(
      client,
      config: FraktalGatewayConfig(
        port: 0,
        allowedOrigins: {'https://hmi.example'},
      ),
    );
    await server!.start();

    final socket = await connect(origin: 'https://hmi.example');
    expect(socket.readyState, WebSocket.open);
    await socket.close();
  });
}

String _writeRequest(
  int id,
  String path,
  String valueType,
  Object value,
) =>
    jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': id,
      'method': 'write',
      'params': {
        'path': path,
        'valueType': valueType,
        'value': value,
      },
    });

String _queryRequest(int id, int sequence,
        {int model = 0, String root = 'PLC1/MAIN/Unit'}) =>
    jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': id,
      'method': 'writeBatch',
      'params': {
        'writes': [
          {'path': '$root/HmiRequest/Kind', 'valueType': 'int32', 'value': 23},
          {
            'path': '$root/HmiRequest/IntValue',
            'valueType': 'int32',
            'value': 0
          },
          {
            'path': '$root/HmiRequest/DurationMs',
            'valueType': 'uint32',
            'value': model
          },
          {
            'path': '$root/HmiRequest/Sequence',
            'valueType': 'uint32',
            'value': sequence
          },
        ]
      },
    });

String _batchRequest(int id, int sequence, int kind) => jsonEncode({
      'protocol': kFraktalGatewayProtocol,
      'id': id,
      'method': 'writeBatch',
      'params': {
        'writes': [
          {
            'path': 'PLC1/MAIN/Unit/HmiRequest/Kind',
            'valueType': 'int32',
            'value': kind,
          },
          {
            'path': 'PLC1/MAIN/Unit/HmiRequest/Sequence',
            'valueType': 'uint32',
            'value': sequence,
          },
        ],
      },
    });

/// Holds every configuration page until released, and records close().
class _HoldingConfigurationClient extends _ConfigurationOpcUaClient {
  final entered = Completer<void>();
  final release = Completer<void>();
  bool closed = false;
  @override
  Future<Map<String, Object?>?> readConfigurationPage(
      String root, int modelOrdinal) async {
    if (!entered.isCompleted) entered.complete();
    await release.future;
    return super.readConfigurationPage(root, modelOrdinal);
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

class _BlockedConfigurationClient extends _ConfigurationOpcUaClient {
  final entered = Completer<void>();
  final release = Completer<void>();
  @override
  Future<Map<String, Object?>?> readConfigurationPage(
      String root, int modelOrdinal) async {
    entered.complete();
    await release.future;
    return super.readConfigurationPage(root, modelOrdinal);
  }
}

/// A session that knows each value's quality and age, as OPC UA and ADS do.
class _DataValueOpcUaClient extends _FakeOpcUaClient
    implements OpcUaDataValueReadClient {
  @override
  Future<Map<String, Object?>> readDataValues(List<String> paths) async => {
        'values': await readValues(paths),
        'dataValues': {
          for (final path in paths) path: {'status': 0x80000000, 'ageMs': 1234}
        },
      };
}

/// A session whose plain read is already the envelope, as CIP's is.
class _EnvelopeOpcUaClient extends _FakeOpcUaClient {
  @override
  Future<Map<String, Object?>> readValues(List<String> paths) async {
    final values = await super.readValues(paths);
    return {
      'protocol': 'fraktal.opcua.read-values.v1',
      'values': values,
      'types': {for (final path in paths) path: 'Int32'},
      'dataValues': {
        for (final path in paths) path: {'status': 0, 'ageMs': 7}
      },
    };
  }
}

class _ConfigurationOpcUaClient extends _FakeOpcUaClient
    implements
        OpcUaReadOnlyConfigurationClient,
        OpcUaPathDiscoveryClient,
        OpcUaConfigurationReadPolicyClient {
  @override
  bool get configurationContainersUseHeartbeat => true;
  int pageCalls = 0;
  final page = <String, Object?>{
    'root': 'Press',
    'model': 2,
    'entries': <Object?>[]
  };
  @override
  Future<List<String>> discoverPaths() async =>
      ['Press/HmiResponse/AckSequence'];
  @override
  Future<Map<String, Object?>?> readConfigurationPage(
      String root, int modelOrdinal) async {
    pageCalls++;
    return page;
  }
}

/// A configuration service whose published data assembles no page: the
/// request's own refusal, as the CIP worker reports it.
class _RefusedConfigurationClient extends _ConfigurationOpcUaClient {
  @override
  Future<Map<String, Object?>?> readConfigurationPage(
      String root, int modelOrdinal) async {
    pageCalls++;
    throw const FormatException('Read service changed during acquisition.');
  }
}

/// Discovery that fails with a FormatException: a PLC that exposes no paths
/// is the connection's failure, not the page request's (review Wave 6).
class _UndiscoverableConfigurationClient extends _ConfigurationOpcUaClient {
  @override
  Future<List<String>> discoverPaths() async =>
      throw const FormatException('The PLC exposed no discoverable paths.');
}

class _DiscoveryOpcUaClient extends _FakeOpcUaClient
    implements OpcUaPathDiscoveryClient {
  @override
  Future<List<String>> discoverPaths() async => ['PLC1/MAIN/Unit/Status/Name'];
}

class _AtomicTierClient extends _FakeOpcUaClient
    implements OpcUaReadTierBatchClient {
  int profileCalls = 0;
  @override
  bool get readTiersAreAtomic => true;
  @override
  Future<void> setReadTiers(
      Iterable<String> slow, Iterable<String> excluded) async {
    profileCalls++;
    slowPaths = Set.unmodifiable(slow);
    excludedPaths = Set.unmodifiable(excluded);
  }
}

/// Its first tier update waits for [release], as a CIP session's qualifying
/// update waits for its trial reads.
class _GatedTierClient extends _AtomicTierClient {
  final release = Completer<void>();
  @override
  Future<void> setReadTiers(
      Iterable<String> slow, Iterable<String> excluded) async {
    final first = profileCalls == 0;
    await super.setReadTiers(slow, excluded);
    if (first) await release.future;
  }
}

/// A gated tier client that can also read the controller's clock.
class _GatedClockedTierClient extends _GatedTierClient
    implements OpcUaControllerClockClient {
  int clockReads = 0;
  @override
  Future<ControllerClockSample?> readControllerClock() async {
    clockReads++;
    return null;
  }
}

class _FailingTierClient extends _AtomicTierClient {
  @override
  Future<void> setReadTiers(
      Iterable<String> slow, Iterable<String> excluded) async {
    profileCalls++;
    throw const OpcUaTransportException('CIP read pool closed.');
  }
}

class _DelayedReadClient extends _FakeOpcUaClient {
  final readStarted = Completer<void>();
  final readRelease = Completer<void>();
  @override
  Future<Map<String, Object?>> readValues(List<String> paths) async {
    if (!readStarted.isCompleted) readStarted.complete();
    await readRelease.future;
    return super.readValues(paths);
  }
}

class _DelayedSnapshotClient extends _FakeOpcUaClient {
  bool delayNext = false;
  Object? deliveryError;
  final sampleAcquired = Completer<void>();
  final deliverSample = Completer<void>();
  @override
  Future<Map<String, Object?>> snapshot() async {
    final sample = await super.snapshot();
    if (delayNext) {
      if (!sampleAcquired.isCompleted) sampleAcquired.complete();
      await deliverSample.future;
    }
    final error = deliveryError;
    if (error != null) throw error;
    return sample;
  }
}

class _ClockedOpcUaClient extends _FakeOpcUaClient
    implements OpcUaControllerClockClient {
  ControllerClockSample? sample;
  int reads = 0;
  @override
  Future<ControllerClockSample?> readControllerClock() async {
    reads++;
    return sample;
  }
}

class _FakeOpcUaClient
    implements
        OpcUaBatchSessionClient,
        OpcUaBulkReadClient,
        OpcUaTieredReadClient {
  Map<String, Object?> document = {
    'protocol': 'fraktal.opcua.snapshot.v1',
    'values': <String, Object?>{},
  };
  final List<_WriteCall> writes = [];
  int snapshotCalls = 0;
  int concurrentWrites = 0;
  int maxConcurrentWrites = 0;
  int batchCalls = 0;
  int refreshSlowCalls = 0;
  Object? snapshotError;
  Object? batchError;
  Set<String> slowPaths = const {};
  Set<String> excludedPaths = const {};
  final List<List<String>> readBatches = [];

  @override
  Future<Map<String, Object?>> snapshot() async {
    snapshotCalls++;
    final error = snapshotError;
    if (error != null) throw error;
    if (excludedPaths.isEmpty) return document;
    final result = Map<String, Object?>.from(document);
    final values = document['values'];
    if (values is Map) {
      result['values'] = {
        for (final entry in values.entries)
          if (!excludedPaths.contains(entry.key)) entry.key: entry.value,
      };
      result['nodeCount'] = (result['values'] as Map).length;
    }
    final dataValues = document['dataValues'];
    if (dataValues is Map) {
      result['dataValues'] = {
        for (final entry in dataValues.entries)
          if (!excludedPaths.contains(entry.key)) entry.key: entry.value,
      };
    }
    return result;
  }

  @override
  Future<bool> write(String path, OpcUaWriteType type, Object value) async {
    concurrentWrites++;
    if (concurrentWrites > maxConcurrentWrites) {
      maxConcurrentWrites = concurrentWrites;
    }
    writes.add(_WriteCall(path, type, value));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    concurrentWrites--;
    return true;
  }

  @override
  Future<bool> writeBatch(List<OpcUaWrite> values) async {
    batchCalls++;
    final error = batchError;
    batchError = null;
    if (error != null) throw error;
    for (final value in values) {
      if (!await write(value.path, value.type, value.value)) return false;
    }
    return true;
  }

  @override
  Future<Map<String, Object?>> readValues(List<String> browsePaths) async {
    readBatches.add(List.unmodifiable(browsePaths));
    final values = document['values'];
    if (values is! Map) return const {};
    return {
      for (final path in browsePaths)
        if (values.containsKey(path)) path: values[path],
    };
  }

  @override
  Future<void> setSlowPaths(Iterable<String> browsePaths) async {
    slowPaths = Set.unmodifiable(browsePaths);
  }

  @override
  Future<void> setExcludedPaths(Iterable<String> browsePaths) async {
    excludedPaths = Set.unmodifiable(browsePaths);
  }

  @override
  Future<void> refreshSlowPaths() async {
    refreshSlowCalls++;
  }

  @override
  Future<void> close() async {}
}

class _WriteCall {
  final String path;
  final OpcUaWriteType type;
  final Object value;

  const _WriteCall(this.path, this.type, this.value);
}
