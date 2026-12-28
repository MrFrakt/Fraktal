/// The gateway as the cluster panel of the browsers it serves (cluster spec
/// §4.4).
///
/// A browser cannot be called and cannot prove a key, so the gateway holds the
/// panel's identity, its field notes, the customization and the media, and
/// talks to the other panels. It never decides anything about the content: it
/// only moves forward along the shared history. When two sides changed, it
/// tells the sender so, and the sender, a panel or a browser with an ADMIN in
/// front of it, brings them together.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fraktal_cluster/fraktal_cluster_io.dart';
import 'package:fraktal_opcua_client/user_seal.dart';
import 'package:fraktal_peer/fraktal_peer.dart'
    show PeerIdentity, PeerProtocol, PeerRequestGuard, PeerService, sha256Hex;

import 'cluster_blobs.dart';

typedef ClusterLog = void Function(String message);

/// One operator logged in at the controller. [user] is '' where only a level
/// is known.
typedef ClusterSession = ({AccessLevel level, String user});

/// What the controller says that the cluster depends on.
abstract class ClusterStation {
  /// The panel registry, or null when the station publishes none.
  Future<PanelRegistry?> readRegistry();

  /// Who is logged in at the controller now, one per root Unit at most.
  Future<List<ClusterSession>> readSessions();

  /// This gateway passes no commands on. Its place in the cluster is a row an
  /// engineer fixed (§3.6), not a browser's to switch.
  bool get readOnly;
}

/// SHA-256 of the certificate a client meets at [host]:[port] now: the site
/// proxy renews it on its own schedule.
Future<String> servedFingerprint(String host, int port) async {
  final socket = await SecureSocket.connect(host, port,
      onBadCertificate: (_) => true, timeout: const Duration(seconds: 5));
  try {
    return sha256Hex(socket.peerCertificate!.der);
  } finally {
    socket.destroy();
  }
}

class _Notes implements NotesHolder {
  final File file;
  FieldNotesBook book = FieldNotesBook();
  final WriteQueue _queue = WriteQueue();
  _Notes(this.file);

  @override
  Map<String, String> syncIndex() => notesIndexOf(book, DateTime.now());
  @override
  String get syncHash => canonicalHash(syncIndex());
  @override
  FieldNoteEntry? entry(String id) => book[id];

  @override
  Future<int> mergeRemote(List<FieldNoteEntry> entries) =>
      _queue.run(() async {
        final fresh = notesNewTo(book, entries, DateTime.now());
        if (fresh.isEmpty) return 0;
        // Stored before it is shown: what a sender was told is kept, is kept.
        final next = FieldNotesBook(book.entries)..merge(FieldNotesBook(fresh));
        await writeFileAtomically(file, jsonEncode(next.toJson()));
        book = next;
        return fresh.length;
      });

  /// Merges those of [entries] that [allowed] lets through, judged against
  /// the note held here at that moment (null = a new one). Returns what
  /// changed, as it is now, and what was turned away.
  Future<({List<FieldNoteEntry> changed, List<String> refused})> mergeAllowed(
          List<FieldNoteEntry> entries,
          bool Function(FieldNoteEntry? held, FieldNoteEntry entry) allowed) =>
      _queue.run(() async {
        final accepted = <FieldNoteEntry>[];
        final refused = <String>[];
        for (final entry in notesNewTo(book, entries, DateTime.now())) {
          allowed(book[entry.id], entry)
              ? accepted.add(entry)
              : refused.add(entry.id);
        }
        if (accepted.isNotEmpty) {
          final next = FieldNotesBook(book.entries)
            ..merge(FieldNotesBook(accepted));
          await writeFileAtomically(file, jsonEncode(next.toJson()));
          book = next;
        }
        return (
          changed: [
            for (final id in {for (final entry in accepted) entry.id})
              if (book[id] case final entry?) entry,
          ],
          refused: refused,
        );
      });
}

class GatewayCluster {
  static const basePath = '/fraktal/cluster/v1';

  /// A page of another site cannot send this without being asked first, and
  /// the gateway refuses that question.
  static const requestHeader = 'x-fraktal-cluster';

  /// Every image, document or video fits below it.
  static const maxUploadBytes = 64 * 1024 * 1024;
  static const maxMessageBytes = 16 * 1024 * 1024;

  /// Requests of browsers served at once, as many as of panels.
  static const maxActive = 16;

  final Directory data;

  /// Where the other panels reach this one: the site proxy's address.
  final String address;
  final int port;
  final ClusterStation station;
  final ClusterLog log;
  final Duration heartbeat;
  final Future<String> Function() tlsFingerprint;

  final PeerConnections _peers = PeerConnections();
  final ClusterBlobs _blobs;
  final _Notes _notes;
  late final NotesExchange _notesExchange = NotesExchange(_notes, _request);
  final WriteQueue _content = WriteQueue();
  final Map<String, PeerState> _states = {};

  late final PeerIdentity identity;
  late final PeerService _service;
  ContentHistory? _history;

  /// What was held before a switch-on that is still asking the cluster.
  ContentHistory? _earlier;
  final WriteQueue _switches = WriteQueue();
  PanelRegistry? _registry;
  String _name = '';
  bool _switchedOn = false;
  Timer? _timer;
  bool _closed = false;

  GatewayCluster({
    required this.data,
    required this.address,
    required this.port,
    required this.station,
    required this.log,
    this.heartbeat = const Duration(seconds: 60),
    Future<String> Function()? tlsFingerprint,
  })  : tlsFingerprint =
            tlsFingerprint ?? (() => servedFingerprint(address, port)),
        _blobs = ClusterBlobs(_child(data, 'media')),
        _notes = _Notes(_file(data, 'field_notes.v1.json'));

  static Directory _child(Directory parent, String name) =>
      Directory('${parent.path}${Platform.pathSeparator}$name');
  static File _file(Directory parent, String name) =>
      File('${parent.path}${Platform.pathSeparator}$name');

  File get _contentFile => _file(data, 'cluster_content.v1.json');
  File get _settingsFile => _file(data, 'cluster.json');

  HmiPanel? get _row => _registry?.byId(identity.panelId);

  /// Switched on by an ADMIN in a browser, or by the engineer who entered this
  /// gateway's key as a fixed row (§3.6), as a read-only gateway needs.
  bool get enabled =>
      _switchedOn ||
      switch (_row) {
        final row? => row.isStatic && row.peerKey == identity.publicKey,
        null => false,
      };

  // --- life ------------------------------------------------------------------

  Future<void> start() async {
    await data.create(recursive: true);
    final settings = await _readJson(_settingsFile);
    var panelId = settings['panelId'];
    if (panelId is! String || !isUuidV4(panelId)) panelId = newUuidV4();
    _name = settings['name'] is String ? settings['name']! as String : '';
    _switchedOn = settings['enabled'] == true;
    identity = await PeerIdentity.fromSeed(panelId, await _loadOrCreateKey());
    if (settings['panelId'] != panelId) await _saveSettings(panelId);
    _peers.identity = identity;
    _service = PeerService(
      identity: identity,
      guard: PeerRequestGuard(
          panelId: identity.panelId,
          keyOf: (id) => _registry?.byId(id)?.peerKey),
      describe: () => {
        'name': _name,
        'clusterUpdate': enabled,
        'contentHash': _history?.version.hash ?? '',
        'notesHash': _notes.syncHash,
      },
      tlsFingerprint: tlsFingerprint,
      handler: peerHandlerOf(_servePeer),
    );
    _history = ContentHistory.fromJson(await _readJson(_contentFile));
    _notes.book = FieldNotesBook.fromJson(await _readJson(_notes.file))
      ..purge(nowUtc: DateTime.now().toUtc());
    // The key an engineer enters for a read-only station.
    log('[Fraktal/Cluster] stage=ready panelId=${identity.panelId} '
        'peerKey=${identity.publicKey} address=$address port=$port '
        'enabled=$_switchedOn');
    unawaited(_beat());
    _timer = Timer.periodic(heartbeat, (_) => unawaited(_beat()));
  }

  void close() {
    _closed = true;
    _timer?.cancel();
    _peers.closeAll();
  }

  static Future<Map<String, Object?>> _readJson(File file) async {
    for (final candidate in [file, atomicBackupFile(file)]) {
      try {
        final value = jsonDecode(await candidate.readAsString());
        if (value is Map) return value.cast<String, Object?>();
      } on Object {
        // The generation before it, or nothing.
      }
    }
    return {};
  }

  Future<void> _saveSettings([String? panelId]) => writeFileAtomically(
      _settingsFile,
      jsonEncode({
        'panelId': panelId ?? identity.panelId,
        'name': _name,
        'enabled': _switchedOn,
      }));

  static const _keyPurpose = 'Fraktal.Gateway.panel-key.v1';

  /// The private key: sealed for the gateway's Windows user, elsewhere a file
  /// only its user may read. A key that is there but does not open is an
  /// error, never silently replaced: the station trusts the old one.
  Future<String> _loadOrCreateKey() async {
    final file = _file(data, 'panel.key');
    // The backup is there alone when a crash fell between the two renames.
    for (final candidate in [file, atomicBackupFile(file)]) {
      if (!await candidate.exists()) continue;
      final stored = await candidate.readAsString();
      if (!UserSeal.available) return stored.trim();
      final open = UserSeal.unprotect(base64Decode(stored), _keyPurpose);
      if (open == null) {
        throw const FormatException(
            'The panel key was sealed by another Windows user.');
      }
      return utf8.decode(open);
    }
    final key = PeerIdentity.newSeed();
    if (UserSeal.available) {
      final sealed = UserSeal.protect(utf8.encode(key), _keyPurpose);
      if (sealed == null) throw StateError('The panel key cannot be sealed.');
      await writeFileAtomically(file, base64Encode(sealed));
      return key;
    }
    // Closed to others before the key is in it, and under its own name only
    // once it is whole: a crash never leaves half a key.
    final fresh = _file(data, 'panel.key.new');
    if (await fresh.exists()) await fresh.delete();
    try {
      await fresh.create(exclusive: true);
      final mode = await Process.run('chmod', ['600', fresh.path]);
      if (mode.exitCode != 0) {
        throw StateError('The panel key cannot be protected.');
      }
      await fresh.writeAsString(key, flush: true);
      await fresh.rename(file.path);
    } on Object {
      if (await fresh.exists()) await fresh.delete();
      rethrow;
    }
    return key;
  }

  // --- the other panels ------------------------------------------------------

  List<HmiPanel> get _others => [
        for (final row in _registry?.rows ?? const <HmiPanel>[])
          if (row.panelId != identity.panelId &&
              PanelRequest.isKey(row.peerKey))
            row,
      ]..sort((a, b) => a.panelId.compareTo(b.panelId));

  Future<ClusterReply> _request(HmiPanel peer, String method, String target,
      {Object? json}) async {
    try {
      final answer = await _peers.request(peer, method, target, json: json);
      _states[peer.panelId] = PeerState.reachable;
      return answer;
    } on PeerUnavailable catch (error) {
      _states[peer.panelId] = error.state;
      rethrow;
    }
  }

  Future<void> _forEach(Future<void> Function(HmiPanel peer) action) async {
    await Future.wait([
      for (final peer in _others)
        action(peer).then<void>((_) {}, onError: (Object error) {
          if (error is! ClusterException) {
            log('[Fraktal/Cluster] stage=exchange-failed '
                'peer=${peer.panelId} error=${error.runtimeType}');
          }
        }),
    ]);
  }

  Future<void> _readRegistry() async {
    try {
      final registry = await station.readRegistry();
      if (registry != null) {
        _registry = registry;
        _peers.retain({for (final row in _others) row.panelId});
      }
    } on Object catch (error) {
      // Peers already known stay trusted, as on a panel without its link.
      log('[Fraktal/Cluster] stage=registry-read-failed '
          'error=${error.runtimeType}');
    }
  }

  bool _beating = false;
  Future<void> _beat() async {
    if (_beating || _closed) return;
    _beating = true;
    try {
      await _readRegistry();
      if (!enabled) return;
      await _syncAll();
      await _blobs.collect(_referenced());
    } finally {
      _beating = false;
    }
  }

  /// Every object the notes and the customization held here name. While a
  /// switch-on asks the cluster, the earlier customization still counts: it
  /// comes back when nobody answers.
  Set<String> _referenced() => {
        ..._notes.book.referencedMedia(),
        for (final history in [_history, _earlier])
          if (history != null)
            for (final content in history.contents.values)
              ...contentMediaOf(content).keys,
      };

  Future<void> _syncAll() => _forEach((peer) async {
        await _notesExchange.syncWith(peer);
        await _pull(peer);
      });

  Future<void> _pull(HmiPanel peer) async {
    final have = _history?.version.id ?? '';
    final answer = await _request(peer, 'GET', '/content?have=$have');
    final json = answer.json;
    if (answer.status == 200 && json is Map && json['content'] != null) {
      await _content.run(() => _take(json, from: peer));
    }
  }

  void _pushContent() {
    final history = _history;
    if (history == null) return;
    unawaited(_forEach((peer) => _request(peer, 'POST', '/content',
        json: ContentOffer.json(history))));
  }

  final Map<String, Future<Uint8List?>> _finding = {};

  /// Browsers that open the same picture share one search for it.
  Future<Uint8List?> _findOnce(String sha) =>
      _finding[sha] ??= _find(sha, maxUploadBytes)
          .whenComplete(() => unawaited(_finding.remove(sha)));

  /// One object from the first panel that has it, kept here.
  Future<Uint8List?> _find(String sha, int maxBytes,
      {Iterable<HmiPanel>? from}) async {
    for (final peer in from ?? _others) {
      try {
        final bytes = await _peers.fetchMedia(peer, sha, maxBytes: maxBytes);
        if (bytes == null || sha256Hex(bytes) != sha) continue;
        await _blobs.put(sha, bytes);
        return bytes;
      } on ClusterException {
        continue;
      }
    }
    return null;
  }

  // --- the customization -----------------------------------------------------

  /// Takes [offer] when it continues what is held here. The words are those
  /// panels answer each other with; `ahead` also says "bring these together
  /// yourself and send the result".
  Future<Map<String, Object?>> _take(Map<Object?, Object?> json,
      {HmiPanel? from}) async {
    if (json['format'] != kClusterContentFormat) {
      return {'result': 'otherVersion'};
    }
    final ContentOffer offer;
    try {
      offer = ContentOffer.fromJson(json);
      if (canonicalHash(offer.content) != offer.version.hash) {
        return {'result': 'failed'};
      }
    } on Object {
      return {'result': 'failed'};
    }
    final now = DateTime.now();
    final mine = _history;
    final ContentHistory next;
    if (mine == null) {
      next = ContentHistory.adopted(offer, now);
    } else if (mine.version.id == offer.version.id) {
      return {'result': 'same'};
    } else if (mine.known.contains(offer.version.id)) {
      return {'result': 'ahead'};
    } else if (mine.version.hash == offer.version.hash) {
      final newer = offer.version.seq > mine.version.seq;
      await _keep(mine.joined(
          offer, newer ? offer.version : mine.version, mine.content, now));
      return {'result': 'same'};
    } else if (offer.known.contains(mine.version.id)) {
      next = mine.joined(offer, offer.version, offer.content, now);
    } else {
      return {'result': 'ahead'};
    }
    final missing = <String>[];
    for (final MapEntry(key: sha, value: limit)
        in contentMediaOf(offer.content).entries) {
      if (await _blobs.contains(sha)) continue;
      if (from == null || await _find(sha, limit, from: [from]) == null) {
        missing.add(sha);
      }
    }
    if (missing.isNotEmpty) {
      // A browser sends them and asks again; a panel could not deliver.
      return {'result': from == null ? 'waiting' : 'failed', 'missing': missing};
    }
    await _keep(next);
    return {'result': 'applied'};
  }

  Future<void> _keep(ContentHistory next) async {
    await writeFileAtomically(_contentFile, jsonEncode(next.toJson()));
    _history = next;
  }

  ClusterReply _contentReply(ClusterRequest request) {
    final history = _history;
    if (history == null) return const ClusterReply(503, null);
    return ClusterReply(
        200,
        request.uri.queryParameters['have'] == history.version.id
            ? {
                'format': kClusterContentFormat,
                'version': history.version.toJson(),
              }
            : ContentOffer.json(history));
  }

  // --- requests of other panels ----------------------------------------------

  Future<ClusterReply> _servePeer(ClusterRequest request) async {
    if (!enabled) {
      return const ClusterReply(409, {'error': 'peer.clusterUpdateOff'});
    }
    final route = request.uri.path.substring(PeerProtocol.basePath.length);
    if (route.startsWith('/media/') && request.method == 'GET') {
      final media = await _blobs.open(route.substring('/media/'.length));
      return media == null
          ? const ClusterReply(404, {'error': 'peer.noMedia'})
          : ClusterReply.stream(media);
    }
    if (route.startsWith('/notes')) return _notesExchange.serve(request);
    if (route != '/content') {
      return const ClusterReply(404, {'error': 'peer.unknownRoute'});
    }
    if (request.method == 'GET') return _contentReply(request);
    final peer =
        _others.where((row) => row.panelId == request.sender).firstOrNull;
    final json = _json(request.body);
    if (request.method != 'POST' || peer == null || json == null) {
      return const ClusterReply(400, {'error': 'peer.malformed'});
    }
    return ClusterReply(
        200, await _content.run(() => _take(json, from: peer)));
  }

  static Map<Object?, Object?>? _json(List<int> body) {
    try {
      final value = jsonDecode(utf8.decode(body));
      return value is Map ? value : null;
    } on FormatException {
      return null;
    }
  }

  // --- requests of this gateway's browsers -----------------------------------

  bool owns(Uri uri) =>
      PeerService.owns(uri) || uri.path.startsWith('$basePath/');

  int _active = 0;

  /// [acceptsOrigin] is the rule of the gateway's own socket.
  Future<void> handle(HttpRequest request,
      {required bool Function(String? origin) acceptsOrigin}) async {
    if (PeerService.owns(request.uri)) return _service.handle(request);
    if (_active >= maxActive) {
      return _answer(request, const ClusterReply(503, {'error': 'peer.busy'}));
    }
    _active++;
    try {
      final ClusterReply reply;
      if (request.headers.value(requestHeader) == null ||
          request.method != 'GET' &&
              !acceptsOrigin(request.headers.value('origin'))) {
        reply = const ClusterReply(403, {'error': 'cluster.origin'});
      } else {
        reply = await _guarded(request);
      }
      await _answer(request, reply);
    } finally {
      _active--;
    }
  }

  Future<void> _answer(HttpRequest request, ClusterReply reply) async {
    final response = request.response;
    response.headers
      ..set('X-Content-Type-Options', 'nosniff')
      ..set(HttpHeaders.cacheControlHeader, 'no-store');
    final media = reply.media;
    if (media == null) {
      final bytes = utf8.encode(jsonEncode(reply.json));
      response
        ..statusCode = reply.status
        ..contentLength = bytes.length;
      response.headers.set(HttpHeaders.contentTypeHeader, 'application/json');
      response.add(bytes);
      return response.close();
    }
    response.headers
      ..set(HttpHeaders.contentTypeHeader, 'application/octet-stream')
      ..set(HttpHeaders.acceptRangesHeader, 'bytes');
    var (start, end) = (0, media.length);
    switch (_range(request.headers.value(HttpHeaders.rangeHeader), end)) {
      case (final int from, final int to) when from < to:
        (start, end) = (from, to);
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(HttpHeaders.contentRangeHeader,
            'bytes $start-${end - 1}/${media.length}');
      case (_, _):
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers
            .set(HttpHeaders.contentRangeHeader, 'bytes */${media.length}');
        response.contentLength = 0;
        return response.close();
      case null:
        response.statusCode = reply.status;
    }
    response.contentLength = end - start;
    await response.addStream(media.open(start, end));
    await response.close();
  }

  static final _oneRange = RegExp(r'^bytes=(\d{0,15})-(\d{0,15})$');

  /// Start and end (not included) of the one range asked for; null = send
  /// everything, as for several ranges or a header that is none. An empty
  /// range cannot be satisfied.
  static (int, int)? _range(String? header, int length) {
    final match = header == null ? null : _oneRange.firstMatch(header.trim());
    if (match == null) return null;
    final first = int.tryParse(match[1]!), last = int.tryParse(match[2]!);
    if (first == null) {
      // The last so many bytes.
      if (last == null) return null;
      return (last > length ? 0 : length - last, length);
    }
    if (last != null && last < first) return null;
    final end = last == null || last >= length ? length : last + 1;
    return (first, first < length ? end : first);
  }

  static Future<Uint8List?> _body(HttpRequest request, int limit) async {
    if (request.contentLength > limit) return null;
    final out = BytesBuilder(copy: false);
    await for (final chunk in request.timeout(const Duration(seconds: 60))) {
      if (out.length + chunk.length > limit) return null;
      out.add(chunk);
    }
    return out.takeBytes();
  }

  /// Objects an accepted change named and this gateway does not hold yet: the
  /// only ones a browser may send, for as long as an unreferenced object is
  /// kept, and at the level the change itself needed.
  final Map<String, ({AccessLevel level, DateTime until})> _wanted = {};
  static const _wantedFor = Duration(hours: 1);
  static const _maxWanted = 4096;

  void _want(String sha, AccessLevel level) {
    final now = DateTime.now();
    _wanted.removeWhere((_, wanted) => !wanted.until.isAfter(now));
    // Filed anew: the oldest is always the first.
    _wanted.remove(sha);
    while (_wanted.length >= _maxWanted) {
      _wanted.remove(_wanted.keys.first);
    }
    _wanted[sha] = (level: level, until: now.add(_wantedFor));
  }

  /// A full disk or the like is an answer too, not a request left open.
  Future<ClusterReply> _guarded(HttpRequest request) async {
    try {
      if (request.method == 'PUT') return await _upload(request);
      final body = await _body(request, maxMessageBytes);
      return body == null
          ? const ClusterReply(413, {'error': 'peer.tooLarge'})
          : await _serveBrowser(
              ClusterRequest(request.method, request.uri, 'browser', body));
    } on Object catch (error) {
      log('[Fraktal/Cluster] stage=request-failed '
          'route=${request.uri.path} error=${error.runtimeType}');
      return const ClusterReply(500, {'error': 'cluster.failed'});
    }
  }

  static const _mediaRoute = '$basePath/media/';

  /// Everything is checked before the first byte is taken.
  Future<ClusterReply> _upload(HttpRequest request) async {
    if (!enabled) {
      return const ClusterReply(409, {'error': 'peer.clusterUpdateOff'});
    }
    final path = request.uri.path;
    final sha =
        path.startsWith(_mediaRoute) ? path.substring(_mediaRoute.length) : '';
    if (!ClusterBlobs.isHash(sha)) {
      return const ClusterReply(400, {'error': 'peer.malformed'});
    }
    final wanted = _wanted[sha];
    if (wanted == null || !wanted.until.isAfter(DateTime.now())) {
      return const ClusterReply(403, {'error': 'cluster.notAsked'});
    }
    if (!_may(await _sessions(), wanted.level)) return _tooLow;
    switch (await _blobs.receive(
        sha, request.timeout(const Duration(seconds: 60)),
        announced: request.contentLength, maxBytes: maxUploadBytes)) {
      case BlobUpload.stored:
        _wanted.remove(sha);
        return const ClusterReply(200, {'stored': true});
      case BlobUpload.tooLarge:
        return const ClusterReply(413, {'error': 'peer.tooLarge'});
      case BlobUpload.refused:
        return const ClusterReply(507, {'stored': false});
    }
  }

  static const _tooLow = ClusterReply(403, {'error': 'cluster.level'});

  Future<ClusterReply> _serveBrowser(ClusterRequest request) async {
    final route = request.uri.path.substring(basePath.length);
    switch ((request.method, route)) {
      case ('GET', '/status'):
        return ClusterReply(200, _status());
      case ('POST', '/switch'):
        final json = _json(request.body);
        final on = json?['enabled'], name = json?['name'];
        if (on is! bool || name is! String || on && !PanelRequest.isName(name)) {
          return const ClusterReply(400, {'error': 'peer.malformed'});
        }
        if (station.readOnly) {
          return const ClusterReply(403, {'error': 'cluster.readOnly'});
        }
        if (!_may(await _sessions(), AccessLevel.admin)) return _tooLow;
        // One at a time: a second one would take the first one's empty
        // hands for what was held before.
        await _switches.run(() => _switch(on, name));
        return ClusterReply(200, _status());
    }
    if (!enabled) {
      return const ClusterReply(409, {'error': 'peer.clusterUpdateOff'});
    }
    if (route.startsWith('/media/')) {
      final sha = route.substring('/media/'.length);
      if (!ClusterBlobs.isHash(sha)) {
        return const ClusterReply(400, {'error': 'peer.malformed'});
      }
      if (request.method != 'GET') return const ClusterReply(405, null);
      if (await _blobs.open(sha) case final held?) {
        return ClusterReply.stream(held);
      }
      // The other panels are asked only for what the cluster's notes and
      // layouts name, never for whatever a browser makes up.
      final found =
          _referenced().contains(sha) ? await _findOnce(sha) : null;
      return found == null
          ? const ClusterReply(404, {'error': 'peer.noMedia'})
          : ClusterReply.media(found);
    }
    if (route == '/content') {
      if (request.method == 'GET') return _contentReply(request);
      final json = _json(request.body);
      if (request.method != 'POST' || json == null) {
        return const ClusterReply(400, {'error': 'peer.malformed'});
      }
      if (!_may(await _sessions(), AccessLevel.admin)) return _tooLow;
      final answer = await _content.run(() => _take(json));
      if (answer['missing'] case final List<String> missing) {
        for (final sha in missing) {
          _want(sha, AccessLevel.admin);
        }
      }
      if (answer['result'] == 'applied') _pushContent();
      return ClusterReply(200, answer);
    }
    if (route == '/notes' && request.method == 'POST') {
      return _takeNotes(request);
    }
    if (route == '/notes' || route == '/notes/read') {
      return _notesExchange.serve(request);
    }
    return const ClusterReply(404, {'error': 'peer.unknownRoute'});
  }

  Map<String, Object?> _status() => {
        'panelId': identity.panelId,
        'peerKey': identity.publicKey,
        'name': _name,
        'address': address,
        'port': port,
        'enabled': enabled,
        'peers': {
          for (final peer in _others)
            peer.panelId:
                (_states[peer.panelId] ?? PeerState.checking).name,
        },
      };

  Future<List<ClusterSession>> _sessions() async {
    try {
      return await station.readSessions();
    } on Object catch (error) {
      log('[Fraktal/Cluster] stage=level-read-failed '
          'error=${error.runtimeType}');
      return const [];
    }
  }

  static bool _may(List<ClusterSession> sessions, AccessLevel needed) =>
      sessions.any((session) => session.level.index >= needed.index);

  /// The level the cluster asks for a note of [kind]; what the HMI itself
  /// falls back to (§6.2) where no valid one is published.
  AccessLevel _noteLevel(FieldNoteScopeKind kind) {
    final policy = _history?.content['notePolicy'];
    final name = policy is Map
        ? policy[kind == FieldNoteScopeKind.guidanceStep
            ? 'guidanceNotes'
            : 'faultNotes']
        : null;
    return AccessLevel.values
            .where((level) => level != AccessLevel.none && level.name == name)
            .firstOrNull ??
        AccessLevel.technician;
  }

  /// §6.2: a new note needs its kind's level. Somebody else's note is changed
  /// or deleted by an ENGINEER, one's own by its author.
  bool _mayNote(List<ClusterSession> sessions, FieldNoteEntry? held,
      FieldNoteEntry entry) {
    final levels = [
      _noteLevel(entry.scope.kind),
      if (held != null) _noteLevel(held.scope.kind),
    ];
    final needed = levels.reduce((a, b) => a.index >= b.index ? a : b);
    return sessions.any((session) =>
        session.level.index >= needed.index &&
        (held == null ||
            session.level.index >= AccessLevel.engineer.index ||
            session.user.isNotEmpty && session.user == held.createdBy));
  }

  Future<ClusterReply> _takeNotes(ClusterRequest request) async {
    final json = _json(request.body);
    if (json == null) {
      return const ClusterReply(400, {'error': 'peer.malformed'});
    }
    final sessions = await _sessions();
    if (!FieldNoteScopeKind.values
        .any((kind) => _may(sessions, _noteLevel(kind)))) {
      return _tooLow;
    }
    final (:changed, :refused) = await _notes.mergeAllowed(
        NotesExchange.entriesOf(json['entries']),
        (held, entry) => _mayNote(sessions, held, entry));
    if (changed.isEmpty && refused.isNotEmpty) return _tooLow;
    final missing = <String>{};
    for (final entry in changed) {
      for (final sha in entry.mediaHashes) {
        if (await _blobs.contains(sha)) continue;
        missing.add(sha);
        _want(sha, _noteLevel(entry.scope.kind));
      }
    }
    if (changed.isNotEmpty) {
      unawaited(_forEach((peer) => _notesExchange.send(peer, changed)));
    }
    return ClusterReply(200, {
      'accepted': changed.length,
      if (refused.isNotEmpty) 'refused': refused,
      if (missing.isNotEmpty) 'missing': missing.toList(),
    });
  }

  Future<void> _switch(bool on, String name) async {
    if (on) _name = name;
    _switchedOn = on;
    await _saveSettings();
    log('[Fraktal/Cluster] stage=switched enabled=$on');
    if (!on) {
      _states.clear();
      return;
    }
    await _readRegistry();
    // The cluster's present state comes before what was held here in an
    // earlier time; the browser that switched on compares with that.
    _earlier = _history;
    _history = null;
    try {
      await _syncAll()
          .timeout(const Duration(seconds: 20), onTimeout: () {});
    } finally {
      _history ??= _earlier;
      _earlier = null;
    }
  }
}
