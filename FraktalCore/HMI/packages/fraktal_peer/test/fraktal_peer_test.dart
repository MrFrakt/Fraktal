import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fraktal_peer/fraktal_peer.dart';
import 'package:test/test.dart';

const _a = 'aaaaaaaa-0000-4000-8000-000000000001';
const _b = 'bbbbbbbb-0000-4000-8000-000000000002';

/// One panel with a running service, and the registry both sides read.
class _Panel {
  final PeerIdentity identity;
  final PeerServer server;
  final List<PeerRequest> received;
  _Panel(this.identity, this.server, this.received);

  PeerTarget target({int? port, String? key}) => PeerTarget(
      panelId: identity.panelId,
      address: '127.0.0.1',
      port: port ?? server.port,
      publicKey: key ?? identity.publicKey);
}

Future<PeerIdentity> _identity(String id) =>
    PeerIdentity.fromSeed(id, PeerIdentity.newSeed());

Future<_Panel> _start(PeerIdentity identity, Map<String, String> registry,
    {DateTime Function() now = DateTime.now,
    int maxBodyBytes = 1 << 20,
    int port = 0}) async {
  final received = <PeerRequest>[];
  final server = await PeerServer.start(
    address: InternetAddress.loopbackIPv4,
    port: port,
    service: (certificate) => PeerService(
      identity: identity,
      guard: PeerRequestGuard(
          panelId: identity.panelId, keyOf: (id) => registry[id], now: now),
      describe: () => {'name': 'Panel', 'clusterUpdate': true},
      tlsFingerprint: () async => certificate.fingerprint,
      maxBodyBytes: maxBodyBytes,
      handler: (request) async {
        received.add(request);
        if (request.uri.path.endsWith('/media')) {
          final bytes = utf8.encode('media');
          return PeerResponse.media(Stream.value(bytes), bytes.length,
              contentType: 'image/jpeg');
        }
        if (request.uri.path.endsWith('/off')) {
          return PeerResponse.json(409, {'error': 'peer.clusterUpdateOff'});
        }
        return PeerResponse.json(200, {
          'query': request.uri.query,
          'length': request.body.length,
        });
      },
    ),
  );
  return _Panel(identity, server, received);
}

Matcher _fails(PeerFailure failure, [String? detail]) => throwsA(
    isA<PeerException>()
        .having((e) => e.failure, 'failure', failure)
        .having((e) => e.detail, 'detail', detail ?? anything));

void main() {
  late PeerIdentity me;
  late Map<String, String> registry;
  late _Panel panel;
  late PeerClient client;

  setUp(() async {
    me = await _identity(_a);
    registry = {_a: me.publicKey};
    panel = await _start(await _identity(_b), registry);
    client = PeerClient(me, panel.target());
  });
  tearDown(() async {
    client.close();
    await panel.server.close();
  });

  test('RFC 8032 test 1 and 2', () async {
    final one = await PeerIdentity.fromSeed('x',
        '9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60');
    expect(one.publicKey,
        'd75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a');
    expect(
        await one.sign(const []),
        'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155'
        '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b');
    final two = await PeerIdentity.fromSeed('x',
        '4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb');
    expect(
        await two.sign(const [0x72]),
        '92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da'
        '085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00');
    expect(
        await verifySignature(
            const [0x73], await two.sign(const [0x72]), two.publicKey),
        isFalse);
  });

  test('a signed round trip carries the query and the body', () async {
    final info = await client.info();
    expect(info['name'], 'Panel');
    expect(info['panelId'], _b);
    final read = await client.get('/fraktal/peer/v1/notes?have=a%2Fb&x=1');
    expect((read.json as Map)['query'], 'have=a%2Fb&x=1');
    final write =
        await client.postJson('/fraktal/peer/v1/notes', {'text': 'é' * 2000});
    expect((write.json as Map)['length'], greaterThan(4000));
    expect(panel.received.map((r) => r.sender), everyElement(_a));
    final media =
        await client.send('GET', '/fraktal/peer/v1/media', unsigned: true);
    expect(utf8.decode(media.body), 'media');
    final off = await client.postJson('/fraktal/peer/v1/off', {});
    expect(off.status, 409);
    expect(off.error, 'peer.clusterUpdateOff');
  });

  test('requests may run side by side', () async {
    final answers = await Future.wait([
      for (var i = 0; i < 8; i++) client.get('/fraktal/peer/v1/notes?i=$i'),
    ]);
    expect(answers.map((a) => a.status), everyElement(200));
  });

  test('a panel outside the registry is refused before its body is read',
      () async {
    registry.remove(_a);
    await expectLater(client.postJson('/fraktal/peer/v1/notes', {}),
        _fails(PeerFailure.refused, 'peer.unknownPanel'));
    expect(panel.received, isEmpty);
  });

  test('a panel with another key is refused', () async {
    registry[_a] = (await _identity(_a)).publicKey;
    await expectLater(client.get('/fraktal/peer/v1/notes'),
        _fails(PeerFailure.refused, 'peer.badSignature'));
    expect(panel.received, isEmpty);
  });

  test('a redirected address is not trusted and sees no request', () async {
    // The row's address points at another cluster member: right service,
    // wrong key.
    final other = await _start(await _identity(_b), registry);
    addTearDown(other.server.close);
    final redirected =
        PeerClient(me, panel.target(port: other.server.port));
    addTearDown(redirected.close);
    await expectLater(redirected.postJson('/fraktal/peer/v1/notes', {}),
        _fails(PeerFailure.untrusted, 'info signature'));
    expect(other.received, isEmpty);
  });

  test('a relaying man in the middle fails on the certificate it shows',
      () async {
    // It forwards /info to the real panel, but terminates TLS itself.
    final own = SelfSignedCertificate.create();
    final relay = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4, 0, own.serverContext());
    final paths = <String>[];
    relay.listen((request) async {
      paths.add(request.uri.path);
      final onward = HttpClient()..badCertificateCallback = (_, __, ___) => true;
      final sent = await onward.openUrl(request.method,
          Uri.parse('https://127.0.0.1:${panel.server.port}${request.uri}'));
      final answer = await sent.close();
      request.response.statusCode = answer.statusCode;
      final signature = answer.headers.value(PeerProtocol.signatureHeader);
      if (signature != null) {
        request.response.headers.set(PeerProtocol.signatureHeader, signature);
      }
      await request.response.addStream(answer);
      await request.response.close();
      onward.close(force: true);
    });
    addTearDown(() => relay.close(force: true));
    final victim = PeerClient(me, panel.target(port: relay.port));
    addTearDown(victim.close);
    await expectLater(victim.postJson('/fraktal/peer/v1/notes', {}),
        _fails(PeerFailure.untrusted, 'info signature'));
    expect(paths, ['/fraktal/peer/v1/info']);
  });

  test('a restarted panel shows a new certificate and is proved again',
      () async {
    await client.get('/fraktal/peer/v1/notes');
    final port = panel.server.port;
    await panel.server.close();
    panel = await _start(panel.identity, registry, port: port);
    expect((await client.get('/fraktal/peer/v1/notes')).status, 200);
  });

  test('clocks far apart fall back to challenges', () async {
    await panel.server.close();
    panel = await _start(panel.identity, registry,
        now: () => DateTime.utc(1970, 1, 2));
    final far = PeerClient(me, panel.target());
    addTearDown(far.close);
    for (var i = 0; i < 3; i++) {
      expect((await far.get('/fraktal/peer/v1/notes?i=$i')).status, 200);
    }
    expect(panel.received, hasLength(3));
  });

  test('requests side by side each sign a challenge of their own', () async {
    await panel.server.close();
    panel = await _start(panel.identity, registry,
        now: () => DateTime.utc(1970, 1, 2));
    final far = PeerClient(me, panel.target());
    addTearDown(far.close);
    // All of them learn at once that there is no common clock, and then all
    // of them want the one challenge known.
    for (var round = 0; round < 2; round++) {
      final answers = await Future.wait([
        for (var i = 0; i < 6; i++) far.get('/fraktal/peer/v1/notes?i=$i'),
      ]);
      expect(answers.map((a) => a.status), everyElement(200));
    }
    final used = [
      for (final request in panel.received)
        request.headers.value(PeerProtocol.challengeHeader),
    ];
    expect(used, hasLength(12));
    expect(used, isNot(contains('null')));
    expect(used.toSet(), hasLength(12));
  });

  test('an unreachable panel is ordinary', () async {
    await panel.server.close();
    await expectLater(client.info(), _fails(PeerFailure.unreachable));
    panel = await _start(panel.identity, registry);
  });

  test('a body above the limit is refused', () async {
    await expectLater(
        client
            .send('POST', '/fraktal/peer/v1/notes', body: Uint8List(2 << 20))
            .then((answer) => answer.status == 413
                ? throw const PeerException(PeerFailure.refused, 'too large')
                : answer),
        throwsA(isA<PeerException>()));
    expect(panel.received, isEmpty);
  });

  group('guard', () {
    late DateTime clock;
    late PeerRequestGuard guard;

    Future<PeerRequestHead> head(
        {String? timestamp,
        String? challenge,
        String? nonce,
        String receiver = _b,
        String target = '/x'}) async {
      final unsigned = PeerRequestHead(
        method: 'GET',
        target: target,
        sender: _a,
        nonce: nonce ?? toHex(randomBytes(16)),
        timestamp: challenge == null
            ? timestamp ?? '${clock.millisecondsSinceEpoch}'
            : null,
        challenge: challenge,
        bodyHash: sha256Hex(const []),
        signature: '',
      );
      return PeerRequestHead(
        method: unsigned.method,
        target: unsigned.target,
        sender: unsigned.sender,
        nonce: unsigned.nonce,
        timestamp: unsigned.timestamp,
        challenge: unsigned.challenge,
        bodyHash: unsigned.bodyHash,
        signature: await me.sign(requestMessage(
            method: unsigned.method,
            target: unsigned.target,
            bodyHash: unsigned.bodyHash,
            freshness: unsigned.freshness,
            nonce: unsigned.nonce,
            sender: unsigned.sender,
            receiver: receiver)),
      );
    }

    setUp(() {
      clock = DateTime.utc(2026, 12, 26, 12);
      guard = PeerRequestGuard(
          panelId: _b,
          keyOf: (id) => registry[id],
          now: () => clock,
          maxNoncesPerSender: 6);
    });

    test('a request is accepted once', () async {
      final request = await head();
      expect(await guard.check(request), isNull);
      expect(await guard.check(request), PeerRefusal.replay);
      clock = clock.add(const Duration(minutes: 4));
      expect(await guard.check(request), PeerRefusal.replay);
      clock = clock.add(const Duration(minutes: 2));
      expect(await guard.check(request), PeerRefusal.timestamp);
    });

    test('a request for another panel or another target is refused', () async {
      expect(await guard.check(await head(receiver: _a)),
          PeerRefusal.badSignature);
      final good = await head();
      expect(
          await guard.check(PeerRequestHead(
              method: good.method,
              target: '/y',
              sender: good.sender,
              nonce: good.nonce,
              timestamp: good.timestamp,
              challenge: null,
              bodyHash: good.bodyHash,
              signature: good.signature)),
          PeerRefusal.badSignature);
    });

    test('a challenge serves once, for a minute, and only its issuer',
        () async {
      final challenge = guard.issueChallenge();
      expect(await guard.check(await head(challenge: challenge)), isNull);
      expect(await guard.check(await head(challenge: challenge)),
          PeerRefusal.replay);
      final late = guard.issueChallenge();
      clock = clock.add(const Duration(seconds: 61));
      expect(await guard.check(await head(challenge: late)),
          PeerRefusal.challenge);
      final foreign = PeerRequestGuard(
          panelId: _b, keyOf: (_) => null, now: () => clock);
      expect(
          await guard.check(await head(challenge: foreign.issueChallenge())),
          PeerRefusal.challenge);
      expect(await guard.check(await head(challenge: 'x')),
          PeerRefusal.challenge);
    });

    test('a full nonce store refuses instead of forgetting', () async {
      for (var i = 0; i < 6; i++) {
        expect(await guard.check(await head()), isNull);
      }
      expect(await guard.check(await head()), PeerRefusal.busy);
      clock = clock.add(const Duration(minutes: 12));
      expect(await guard.check(await head()), isNull);
    });
  });

  test('the certificate parses as a standard X.509 certificate', () async {
    final certificate = SelfSignedCertificate.create();
    final programFiles = Platform.environment['ProgramFiles'] ?? '';
    ProcessResult? parsed;
    final directory = await Directory.systemTemp.createTemp('fraktal_peer_');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/c.pem')
      ..writeAsStringSync(certificate.certificatePem);
    for (final openssl in [
      'openssl',
      '$programFiles/Git/usr/bin/openssl.exe',
      '$programFiles/Git/mingw64/bin/openssl.exe',
    ]) {
      try {
        // Verifies the self-signature with the certificate as its own root.
        parsed = await Process.run(openssl, [
          'verify',
          '-check_ss_sig',
          '-CAfile',
          file.path,
          file.path,
        ]);
        break;
      } on ProcessException {
        // Not installed there.
      }
    }
    if (parsed == null) return markTestSkipped('no openssl on this host');
    expect(parsed.exitCode, 0, reason: '${parsed.stderr}');
  });
}
