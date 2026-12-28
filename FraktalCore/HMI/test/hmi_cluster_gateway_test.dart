// HMI cluster spec §4.4: a gateway is the cluster panel of its browsers. Two
// browsers over HTTP, one native panel over the real peer protocol.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_cluster/fraktal_cluster.dart'
    show ContentHistory, ContentOffer, MediaKind, MediaRef;
import 'package:fraktal_gateway/fraktal_gateway.dart';
import 'package:fraktal_hmi/content/bundle_merge.dart';
import 'package:fraktal_hmi/content/canonical_json.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/data/panel_key_store.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/hmi_panel.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/peer/gateway_link.dart';
import 'package:fraktal_hmi/peer/peer_runtime.dart';
import 'package:fraktal_hmi/peer/peer_runtime_io.dart';
import 'package:fraktal_hmi/state/cluster_controller.dart';
import 'package:fraktal_hmi/state/content_sync.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:fraktal_hmi/state/gateway_cluster_controller.dart';
import 'package:fraktal_hmi/state/notes_sync.dart';
import 'package:fraktal_peer/fraktal_peer.dart' 
    show
        PeerIdentity,
        PeerRequestGuard,
        PeerResponse,
        PeerServer,
        PeerService,
        SelfSignedCertificate,
        sha256Hex;

const _caps = ModuleTabCapabilities();
const _panelId = '0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d';
final _scope = FieldNoteScope.faultInstance('Press.Clamp', 2001);
const _subject = FieldNoteSubject(sourcePath: 'Press.Clamp');
final _png = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 1, 2, 3, //
]);

ModuleTabDefinition _tab(String id, String title) =>
    ModuleTabDefinition(id: id, title: title, kind: ModuleTabKind.custom);

class _Station implements ClusterStation {
  _Station(this.repo);
  final SimRepository repo;
  AccessLevel level = AccessLevel.admin;
  String user = 'office';
  @override
  bool readOnly = false;

  @override
  Future<PanelRegistry?> readRegistry() async =>
      (await repo.forest().first).last.panels;
  @override
  Future<List<ClusterSession>> readSessions() async =>
      [if (level != AccessLevel.none) (level: level, user: user)];
}

/// The site proxy's two sides: TLS towards the panels, plain to the browsers.
class _Gateway {
  late final GatewayCluster cluster;
  late final HttpServer outside;
  late final HttpServer inside;

  static Future<_Gateway> start(Directory data, _Station station,
      {int? publicPort}) async {
    final gateway = _Gateway();
    gateway.outside = await HttpServer.bindSecure(InternetAddress.anyIPv4, 0,
        SelfSignedCertificate.create().serverContext());
    gateway.inside = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    gateway.cluster = GatewayCluster(
        data: data,
        address: '127.0.0.1',
        port: publicPort ?? gateway.outside.port,
        station: station,
        log: (_) {},
        heartbeat: const Duration(milliseconds: 500));
    await gateway.cluster.start();
    _Peer.keyOfGateway = gateway.cluster.identity.publicKey;
    for (final server in [gateway.outside, gateway.inside]) {
      server.listen(
          (request) => unawaited(gateway.cluster.handle(request,
              acceptsOrigin: (origin) => origin == 'https://hmi.test')),
          onError: (Object _) {});
    }
    return gateway;
  }

  Future<void> stop() async {
    cluster.close();
    await outside.close(force: true);
    await inside.close(force: true);
  }
}

class _Link implements GatewayLink {
  _Link(this.port);
  final int port;
  final client = HttpClient();
  Map<String, String> headers = {
    'x-fraktal-cluster': '1',
    'origin': 'https://hmi.test',
  };

  @override
  Future<(int, Uint8List)> call(String method, String route,
      {Uint8List? body}) async {
    final request = await client.openUrl(
        method, Uri.parse('http://127.0.0.1:$port/fraktal/cluster/v1$route'));
    headers.forEach(request.headers.set);
    if (body != null) request.add(body);
    final answer = await request.close();
    final bytes = BytesBuilder();
    await answer.forEach(bytes.add);
    return (answer.statusCode, bytes.takeBytes());
  }
}

class _Hmi {
  _Hmi(this.repo, this.name, this.cluster) {
    content = ModuleContentController(localization: localization);
    sync = ContentSync(cluster, content, localization,
        settle: const Duration(milliseconds: 20))
      ..author = () => name;
    NotesSync(cluster, notes);
    cluster.configure(panelId: _panelId, settings: const ClusterSettings());
    feed = repo.forest().listen((forest) =>
        cluster.observe(repo, forest.last.panels, live: true));
  }
  final SimRepository repo;
  final String name;
  final ClusterController cluster;
  final localization =
      LocalizationController(enabledLanguages: {'en'}, activeLanguage: 'en');
  final notes = FieldNotesController();
  late final ModuleContentController content;
  late final ContentSync sync;
  late final StreamSubscription<Object?> feed;

  Future<String> join(String address, int port, [ReviewAsk? ask]) async {
    final refusal = await sync.whileJoining(() => cluster.switchOn(
        ClusterSettings(name: name, address: address, port: port)));
    if (refusal.isNotEmpty) return refusal;
    await pumpEventQueue();
    return await sync.reconcile(ask ?? (_) async => fail('no question'))
        ? ''
        : 'declined';
  }

  Future<void> publish(String title, {String at = 'Press'}) =>
      content.publishTabs(at, [_tab('t1', title)], _caps, author: name);
  String get titles => [
        for (final tab in content.tabsFor('Press', _caps))
          if (tab.kind == ModuleTabKind.custom) tab.title,
      ].join(',');
  String get hash => canonicalHash(content.clusterContent());

  Future<void> stop() async {
    await feed.cancel();
    sync.dispose();
    await cluster.runtime.stop();
    cluster.dispose();
  }
}

/// Another cluster panel whose answers the test gives.
class _Peer {
  _Peer(this._server);
  final PeerServer _server;
  static const id = 'bbbbbbbb-0000-4000-8000-000000000002';

  static Future<_Peer> start(_Station station,
      Future<PeerResponse> Function(String path) answer) async {
    final identity =
        await PeerIdentity.fromSeed(id, PeerIdentity.newSeed());
    // Its registry is not what is tested: it answers whoever proves a key.
    String? gatewayKey;
    final server = await PeerServer.start(
        address: InternetAddress.loopbackIPv4,
        port: 0,
        service: (certificate) => PeerService(
            identity: identity,
            guard: PeerRequestGuard(panelId: id, keyOf: (_) => gatewayKey),
            describe: () => const {},
            tlsFingerprint: () async => certificate.fingerprint,
            handler: (request) => answer(request.uri.path)));
    gatewayKey = keyOfGateway;
    expect(
        await station.repo.registerPanel(
            'StationA',
            HmiPanel(
                panelId: id,
                name: 'Far',
                address: '127.0.0.1',
                port: server.port,
                peerKey: identity.publicKey)),
        '');
    return _Peer(server);
  }

  /// The gateway under test, set by its start.
  static String? keyOfGateway;

  Future<void> close() => _server.close();
}

Future<void> _until(bool Function() done, [String? reason]) async {
  for (var i = 0; i < 400 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue, reason: reason);
}

void main() {
  late SimRepository repo;
  late _Station station;
  late Directory data;
  late _Gateway gateway;
  final hmis = <_Hmi>[];

  _Hmi browser(String name) {
    final hmi = _Hmi(
        repo,
        name,
        GatewayClusterController(_Link(gateway.inside.port),
            pollInterval: const Duration(milliseconds: 100)));
    hmis.add(hmi);
    return hmi;
  }

  Future<_Hmi> panel() async {
    final hmi = _Hmi(
        repo,
        'Front',
        ClusterController(
            runtime: NativePeerRuntime(),
            keyStore: MemoryPanelKeyStore(),
            heartbeatInterval: const Duration(milliseconds: 500)));
    hmis.add(hmi);
    await pumpEventQueue();
    return hmi;
  }

  Future<int> freePort() async {
    final socket = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    final port = socket.port;
    await socket.close();
    return port;
  }

  setUp(() async {
    repo = SimRepository();
    for (final row in (await repo.forest().first).last.panels!.rows) {
      await repo.removePanel('StationA', row.panelId);
    }
    station = _Station(repo);
    data = await Directory.systemTemp.createTemp('fraktal_gateway_cluster');
    gateway = await _Gateway.start(data, station);
  });
  tearDown(() async {
    for (final hmi in hmis) {
      await hmi.stop();
    }
    hmis.clear();
    await gateway.stop();
    repo.dispose();
    await data.delete(recursive: true);
  });

  test('a browser joins its gateway to the cluster; all hold the same',
      () async {
    final front = await panel();
    await front.publish('from front');
    expect(await front.join('127.0.0.1', await freePort()), '');

    final office = browser('Office');
    await _until(() => office.cluster.available);
    await office.publish('own', at: 'Other');
    expect(await office.join('', 0), '');
    expect(office.titles, 'from front');
    await _until(() => front.content.hasLayout('Other'), 'merge at the panel');
    final row = (await station.readRegistry())!.byId(office.cluster.memberId)!;
    expect(row.viaGateway, isTrue);
    expect(row.port, gateway.outside.port);

    // Another browser of the same gateway: its own old copy gives way.
    final second = browser('Second');
    await second.publish('stale');
    await _until(() => second.hash == front.hash, 'second follows');
    expect(second.titles, 'from front');
    expect(front.titles, 'from front');

    await second.content.setLogo(bytes: _png, fileName: 'logo.png');
    await _until(() => front.content.logo != null, 'logo at the panel');
    await _until(() => office.content.logo != null, 'logo at the browser');
    await front.publish('edited');
    await _until(() => office.titles == 'edited' && second.titles == 'edited',
        'edit at the browsers');
    await _until(() =>
        office.cluster.peers[_panelId] == PeerState.reachable, 'peer state');
  });

  test('both sides changed: the browser brings them together or asks',
      () async {
    final front = await panel();
    await front.join('127.0.0.1', await freePort());
    final office = browser('Office');
    await _until(() => office.cluster.available);
    await office.publish('start');
    await office.join('', 0);
    await _until(() => front.titles == 'start');
    front.sync.draftOpen = true;
    office.sync.draftOpen = true;
    await front.publish('front');
    await office.publish('office');
    await Future<void>.delayed(const Duration(milliseconds: 300));
    front.sync.draftOpen = false;
    office.sync.draftOpen = false;
    await _until(() => office.sync.needsReview || front.sync.needsReview);
    final asked = office.sync.needsReview ? office : front;
    expect(
        await asked.sync.reconcile((review) async {
          final open = review.resolve(const {}, const {});
          return review.resolve({
            for (final c in open.result.conflicts) c.id: MergeSide.mine
          }, const {});
        }),
        isTrue);
    await _until(() => office.hash == front.hash);
    expect(office.titles, asked == office ? 'office' : 'front');
    expect(front.sync.needsReview || office.sync.needsReview, isFalse);
  });

  test('notes and their photos go both ways', () async {
    final front = await panel();
    await front.join('127.0.0.1', await freePort());
    final office = browser('Office');
    await _until(() => office.cluster.available);
    await office.join('', 0);
    const author = NoteAuthor('tech', AccessLevel.technician);
    final photo = await office.notes.addPhoto(
        scope: _scope, subject: _subject, author: author, flattened: _photo);
    await _until(() => front.notes.entry(photo.id) != null);
    final ref = front.notes.entry(photo.id)!.current.media!;
    // Asked of the gateway: the browser itself cannot be reached.
    expect(await _eventually(() => front.notes.fetchMissing!(ref)), isNotNull);

    final text = await front.notes
        .addText(
        scope: _scope,
        subject: _subject,
        author: author,
        text: 'from the panel');
    await _until(() => office.notes.entry(text.id) != null);
  });

  test('only an ADMIN session of the right origin may write', () async {
    final office = browser('Office');
    await _until(() => office.cluster.available);
    station.level = AccessLevel.engineer;
    expect(await office.join('', 0), 'std.settings.adminOnly');
    expect((await station.readRegistry())!.rows, isEmpty,
        reason: 'the row is taken back');
    station.level = AccessLevel.admin;
    expect(await office.join('', 0), '');

    final link = _Link(gateway.inside.port);
    final body = utf8.encode(jsonEncode({'enabled': false, 'name': 'x'}));
    link.headers = {'x-fraktal-cluster': '1', 'origin': 'https://evil.test'};
    expect((await link.call('POST', '/switch', body: body)).$1, 403);
    link.headers = {'origin': 'https://hmi.test'};
    expect((await link.call('POST', '/switch', body: body)).$1, 403);
    expect((await link.call('GET', '/status')).$1, 403);
    link.headers = {'x-fraktal-cluster': '1', 'origin': 'https://hmi.test'};
    expect((await link.call('PUT', '/media/${'ab' * 32}', body: _png)).$1, 403,
        reason: 'nobody asked for it');
    station.level = AccessLevel.none;
    expect((await link.call('POST', '/switch', body: body)).$1, 403);
    expect(
        (await link.call('POST', '/content',
                body: utf8.encode(jsonEncode({'format': 1}))))
            .$1,
        403);
    expect(
        (await link.call('POST', '/notes',
                body: utf8.encode(jsonEncode({'entries': []}))))
            .$1,
        403);
  });

  Future<int> send(_Link link, String method, String route,
          [Object? json]) async =>
      (await link.call(method, route,
              body: json == null ? null : utf8.encode(jsonEncode(json))))
          .$1;

  Future<_Link> joined() async {
    final link = _Link(gateway.inside.port);
    expect(await send(link, 'POST', '/switch', {'enabled': true, 'name': 'x'}),
        200);
    return link;
  }

  Object batch(List<FieldNoteEntry> entries) => {
        'entries': [for (final entry in entries) entry.toJson()]
      };

  test('a note is written at its level, and changed by its author or an '
      'ENGINEER', () async {
    final link = await joined();
    final now = DateTime.now().toUtc();
    final guidance = FieldNoteScope.guidanceStep('Press', 'tab', 'no:10');
    final book = FieldNotesBook();
    FieldNoteEntry add(String author, FieldNoteScope scope) => book.add(
        scope: scope,
        subject: _subject,
        kind: FieldNoteEntryKind.text,
        panelId: 'p',
        author: author,
        level: AccessLevel.technician,
        nowUtc: now,
        text: 'by $author');
    FieldNoteEntry edit(String id, String author) => (FieldNotesBook(
            [book[id]!]))
        .edit(id,
            panelId: 'p',
            author: author,
            level: AccessLevel.technician,
            nowUtc: now,
            text: 'again');
    Future<int> post(List<FieldNoteEntry> entries) =>
        send(link, 'POST', '/notes', batch(entries));
    Future<Map<Object?, Object?>> held(String id) async {
      final (_, body) = await link.call('POST', '/notes/read',
          body: utf8.encode(jsonEncode({
            'ids': [id]
          })));
      return ((jsonDecode(utf8.decode(body)) as Map)['entries'] as List).single
          as Map;
    }

    // No layout and so no policy is published: TECHNICIAN, not OPERATOR.
    final note = add('ann', _scope);
    station
      ..level = AccessLevel.operator
      ..user = 'ann';
    expect(await post([note]), 403);
    station.level = AccessLevel.technician;
    expect(await post([note]), 200);

    station.user = 'eve';
    final changed = edit(note.id, 'ann');
    expect(await post([changed]), 403, reason: 'the name in it proves nothing');
    final gone = FieldNotesBook([note])
      ..delete(note.id, by: 'ann', nowUtc: now);
    expect(await post([gone[note.id]!]), 403);
    station.user = '';
    expect(await post([changed]), 403);
    // Her own new one goes in beside it, and she is told about the other.
    station.user = 'eve';
    final hers = add('eve', _scope);
    final (status, body) = await link.call('POST', '/notes',
        body: utf8.encode(jsonEncode(batch([changed, hers]))));
    expect(status, 200);
    expect(jsonDecode(utf8.decode(body)),
        {'accepted': 1, 'refused': [note.id]});
    expect((await held(note.id))['revisions'], hasLength(1));

    station.user = 'ann';
    expect(await post([changed]), 200);
    expect((await held(note.id))['revisions'], hasLength(2));
    station
      ..level = AccessLevel.engineer
      ..user = 'boss';
    expect(await post([gone[note.id]!]), 200);
    expect((await held(note.id))['deletedBy'], 'ann');

    // Each kind has its own level; the lower one opens nothing else.
    station.level = AccessLevel.admin;
    final content = {
      'notePolicy': {'faultNotes': 'engineer', 'guidanceNotes': 'operator'}
    };
    final history = ContentHistory.of(
        ContentVersion(1, canonicalHash(content), 'p', 'a', now),
        content,
        const [],
        const {},
        const {},
        now);
    expect(await send(link, 'POST', '/content', ContentOffer.json(history)),
        200);
    station.level = AccessLevel.operator;
    expect(await post([add('boss', guidance)]), 200);
    expect(await post([add('boss', _scope)]), 403);
  });

  test('a read-only gateway is not switched by a browser', () async {
    station.readOnly = true;
    final link = _Link(gateway.inside.port);
    expect(await send(link, 'POST', '/switch', {'enabled': true, 'name': 'x'}),
        403);
    expect(gateway.cluster.enabled, isFalse);
  });

  test('media: only what is named is looked for, in parts, at the level of '
      'its note', () async {
    final asked = <String>[];
    final far = await _Peer.start(station, (path) async {
      if (path.contains('/media/')) {
        asked.add(path.split('/').last);
        return PeerResponse.media(Stream.value(_png), _png.length,
            contentType: 'application/octet-stream');
      }
      return PeerResponse.json(404, {});
    });
    addTearDown(far.close);
    final link = await joined();
    final sha = sha256Hex(_png);
    expect(await send(link, 'GET', '/media/$sha'), 404);
    expect(asked, isEmpty);

    final book = FieldNotesBook();
    final note = book.add(
        scope: _scope,
        subject: _subject,
        kind: FieldNoteEntryKind.photo,
        panelId: 'p',
        author: 'ann',
        level: AccessLevel.technician,
        nowUtc: DateTime.now().toUtc(),
        media: MediaRef(
            sha256: sha,
            kind: MediaKind.photo,
            byteSize: _png.length,
            width: 1,
            height: 1));
    expect(await send(link, 'POST', '/notes', batch([note])), 200);
    station.level = AccessLevel.operator;
    expect((await link.call('PUT', '/media/$sha', body: _png)).$1, 403);
    station.level = AccessLevel.technician;
    expect((await link.call('PUT', '/media/$sha', body: _photo.jpeg)).$1, 507,
        reason: 'not what the note names');
    // Two browsers open it at once: one question.
    final both = await Future.wait(
        [link.call('GET', '/media/$sha'), link.call('GET', '/media/$sha')]);
    expect(both.map((answer) => answer.$2), everyElement(_png));
    expect(asked, [sha]);

    Future<(int, List<int>, String?)> part(String range) async {
      final request = await link.client.getUrl(Uri.parse(
          'http://127.0.0.1:${gateway.inside.port}/fraktal/cluster/v1/media/$sha'));
      link.headers.forEach(request.headers.set);
      request.headers.set('range', range);
      final answer = await request.close();
      return (
        answer.statusCode,
        await answer.expand((chunk) => chunk).toList(),
        answer.headers.value('content-range')
      );
    }

    final (status, bytes, says) = await part('bytes=2-4');
    expect((status, says), (206, 'bytes 2-4/${_png.length}'));
    expect(bytes, _png.sublist(2, 5));
    expect((await part('bytes=8-')).$2, _png.sublist(8));
    expect((await part('bytes=-3')).$2, _png.sublist(_png.length - 3));
    expect((await part('bytes=99-')).$1, 416);
    expect((await part('lines=1')).$1, 200);
    expect(
        Directory('${data.path}/media')
            .listSync()
            .where((file) => file.path.endsWith('.tmp')),
        isEmpty);
  });

  test('a browser that uploads what was asked for is believed by hash alone',
      () async {
    final link = await joined();
    final sha = sha256Hex(_png);
    final content = {'logo': {'imageRef': 'sha256-$sha'}};
    final now = DateTime.now().toUtc();
    final offer = ContentOffer.json(ContentHistory.of(
        ContentVersion(1, canonicalHash(content), 'p', 'a', now),
        content, const [], const {}, const {}, now));
    expect(await send(link, 'POST', '/content', offer), 200);
    station.level = AccessLevel.engineer;
    expect((await link.call('PUT', '/media/$sha', body: _png)).$1, 403,
        reason: 'the layout needs an ADMIN, and so does its picture');
    station.level = AccessLevel.admin;
    expect((await link.call('PUT', '/media/$sha', body: _png)).$1, 200);
    expect((await link.call('PUT', '/media/$sha', body: _png)).$1, 403,
        reason: 'asked for once');
    expect((await link.call('GET', '/media/$sha')).$2, _png);
  });

  test('no more than sixteen requests of browsers run at once', () async {
    final sockets = [
      for (var i = 0; i < GatewayCluster.maxActive; i++)
        await Socket.connect('127.0.0.1', gateway.inside.port),
    ];
    for (final socket in sockets) {
      // Half a request: its body never comes.
      socket.write('POST /fraktal/cluster/v1/notes HTTP/1.1\r\nHost: x\r\n'
          'x-fraktal-cluster: 1\r\nOrigin: https://hmi.test\r\n'
          'Content-Length: 10\r\n\r\n{');
      await socket.flush();
    }
    final link = _Link(gateway.inside.port);
    var status = 0;
    for (var i = 0; i < 50 && status != 503; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      status = await send(link, 'GET', '/status');
    }
    expect(status, 503);
    for (final socket in sockets) {
      socket.destroy();
    }
    for (var i = 0; i < 100 && status != 200; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      status = await send(link, 'GET', '/status');
    }
    expect(status, 200);
  });

  test('a clean-up during a switch-on keeps the earlier pictures', () async {
    final link = await joined();
    final sha = sha256Hex(_png);
    final content = {'logo': {'imageRef': 'sha256-$sha'}};
    final now = DateTime.now().toUtc();
    final offer = ContentOffer.json(ContentHistory.of(
        ContentVersion(1, canonicalHash(content), 'p', 'a', now),
        content, const [], const {}, const {}, now));
    await send(link, 'POST', '/content', offer);
    await link.call('PUT', '/media/$sha', body: _png);
    expect(await send(link, 'POST', '/content', offer), 200);
    final file = File('${data.path}/media/$sha');
    file.setLastModifiedSync(DateTime.now().subtract(const Duration(days: 1)));

    final waiting = <Completer<void>>[];
    final far = await _Peer.start(station, (path) async {
      if (path.endsWith('/notes')) {
        final turn = Completer<void>();
        waiting.add(turn);
        await turn.future;
      }
      return PeerResponse.json(404, {});
    });
    addTearDown(far.close);
    // A heartbeat is asking that panel when a browser switches on twice.
    await _until(() => waiting.length == 1, 'heartbeat');
    final on = [
      for (var i = 0; i < 2; i++)
        send(link, 'POST', '/switch', {'enabled': true, 'name': 'x'}),
    ];
    await _until(() => waiting.length == 2, 'switch-on');
    waiting[0].complete();
    await Future<void>.delayed(const Duration(milliseconds: 400));
    expect(file.existsSync(), isTrue);
    for (var i = 1; i < 3; i++) {
      await _until(() => waiting.length > i);
      waiting[i].complete();
    }
    // Whatever heartbeats ask from here on.
    final rest = Timer.periodic(const Duration(milliseconds: 20), (_) {
      for (final turn in waiting) {
        if (!turn.isCompleted) turn.complete();
      }
    });
    addTearDown(rest.cancel);
    expect(await Future.wait(on), [200, 200]);
    expect(await send(link, 'GET', '/content'), 200,
        reason: 'the second switch-on keeps what the first held');
    expect(file.existsSync(), isTrue);
  });

  // Opt-in, with the site proxy the installer ships:
  //   FRAKTAL_CADDY=<caddy.exe> flutter test test/hmi_cluster_gateway_test.dart
  final caddy = Platform.environment['FRAKTAL_CADDY'];
  test('panels pass the site proxy without its login, browsers do not',
      () async {
    await gateway.stop();
    final port = await freePort();
    gateway = await _Gateway.start(data, station, publicPort: port);
    final hash = await Process.run(caddy!,
        ['hash-password', '--algorithm', 'argon2id', '--plaintext', 'x' * 12]);
    // The rules under test are the installer's own.
    final script =
        await File('gateway/deploy/windows/configure_reverse_proxy.ps1')
            .readAsString();
    final matcher =
        RegExp(r'@operators not path \S+').firstMatch(script)![0]!;
    final storage = '${data.path}/caddy'.replaceAll(r'\', '/');
    final config = File('${data.path}/Caddyfile');
    await config.writeAsString('''
{
  admin off
  skip_install_trust
  auto_https disable_redirects
  storage file_system "$storage"
}
https://127.0.0.1:$port {
  tls internal
  $matcher
  basic_auth @operators argon2id {
    user ${(hash.stdout as String).trim()}
  }
  reverse_proxy 127.0.0.1:${gateway.inside.port}
}
''');
    final proxy = await Process.start(
        caddy, ['run', '--config', config.path, '--adapter', 'caddyfile']);
    final log = StringBuffer();
    proxy.stderr.transform(utf8.decoder).listen(log.write);
    try {
      final client = HttpClient()..badCertificateCallback = (_, __, ___) => true;
      Future<int> status(String path) async {
        final request =
            await client.getUrl(Uri.parse('https://127.0.0.1:$port$path'));
        return (await request.close()).statusCode;
      }

      for (var i = 0; ; i++) {
        try {
          expect(await status('/'), 401);
          break;
        } on SocketException {
          if (i == 50) fail('$log');
          await Future<void>.delayed(const Duration(milliseconds: 100));
        }
      }
      expect(await status('/fraktal/cluster/v1/status'), 401);
      // As written on the wire: HttpClient would tidy these paths up.
      for (final path in [
        '/fraktal/peer/v1/../../cluster/v1/status',
        '/fraktal/peer/v1/%2e%2e/%2e%2e/cluster/v1/status',
        '/fraktal/peer/v1/..%2f..%2fcluster/v1/status',
        '//fraktal/cluster/v1/status',
      ]) {
        final socket = await SecureSocket.connect('127.0.0.1', port,
            onBadCertificate: (_) => true);
        socket.write('GET $path HTTP/1.1\r\nHost: 127.0.0.1:$port\r\n'
            'x-fraktal-cluster: 1\r\nConnection: close\r\n\r\n');
        final answer = await utf8.decodeStream(socket);
        expect(answer, startsWith('HTTP/1.1 401'), reason: path);
        socket.destroy();
      }

      final front = await panel();
      await front.publish('from front');
      await front.join('127.0.0.1', await freePort());
      final office = browser('Office');
      await _until(() => office.cluster.available);
      expect(await office.join('', 0), '');
      expect(office.titles, 'from front');
      await _until(() =>
          front.cluster.peers[office.cluster.memberId] == PeerState.reachable);
      await office.publish('from office');
      await _until(() => front.titles == 'from office', '$log');
    } finally {
      proxy.kill();
      await proxy.exitCode;
    }
  },
      skip: caddy == null ? 'needs FRAKTAL_CADDY' : false,
      timeout: const Timeout(Duration(minutes: 2)));

  test('a restart keeps the key, the switch and the content', () async {
    final office = browser('Office');
    await _until(() => office.cluster.available);
    await office.publish('kept');
    await office.join('', 0);
    final id = gateway.cluster.identity.panelId;
    final key = gateway.cluster.identity.publicKey;
    await _until(() => File('${data.path}/cluster_content.v1.json').existsSync());
    expect(await File('${data.path}/panel.key').readAsString(),
        isNot(contains('panelId')));
    await office.stop();
    hmis.clear();
    await gateway.stop();
    // A crash between the two renames of a write leaves only the backup.
    File('${data.path}/panel.key').renameSync('${data.path}/panel.key.bak');
    gateway = await _Gateway.start(data, station);
    expect(gateway.cluster.identity.panelId, id);
    expect(gateway.cluster.identity.publicKey, key);
    expect(gateway.cluster.enabled, isTrue);
    final later = browser('Later');
    await _until(() => later.titles == 'kept');
    expect(await later.cluster.switchOff(), '');
    expect(gateway.cluster.enabled, isFalse);
    expect((await station.readRegistry())!.rows, isEmpty);
  });
}

final _photo = EncodedPhoto(
    jpeg: Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]),
    width: 4,
    height: 3,
    quality: 80,
    thumbnail: Uint8List.fromList([0xFF, 0xD8, 0xFF, 9]));

Future<T?> _eventually<T>(Future<T?> Function() ask) async {
  for (var i = 0; i < 100; i++) {
    if (await ask() case final found?) return found;
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  return null;
}
