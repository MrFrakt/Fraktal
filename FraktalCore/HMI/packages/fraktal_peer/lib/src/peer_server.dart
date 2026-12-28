import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'peer_auth.dart';
import 'peer_identity.dart';
import 'self_signed_certificate.dart';

/// An authenticated request: [sender] is a registry row that proved its key.
class PeerRequest {
  final String method;
  final Uri uri;
  final String sender;
  final Uint8List body;
  final HttpHeaders headers;
  const PeerRequest(
      this.method, this.uri, this.sender, this.body, this.headers);
}

class PeerResponse {
  final int status;
  final String contentType;
  final Uint8List? body;

  /// A media body, sent as it is read and not signed: the caller names it by
  /// its SHA-256 and checks that.
  final Stream<List<int>>? stream;
  final int? streamLength;
  final Map<String, String> headers;

  PeerResponse(this.status, List<int> body,
      {this.contentType = 'application/octet-stream', this.headers = const {}})
      : body = Uint8List.fromList(body),
        stream = null,
        streamLength = null;

  PeerResponse.json(this.status, Object? value, {this.headers = const {}})
      : body = utf8.encode(jsonEncode(value)),
        contentType = 'application/json; charset=utf-8',
        stream = null,
        streamLength = null;

  const PeerResponse.media(Stream<List<int>> this.stream, int length,
      {this.status = 200, required this.contentType, this.headers = const {}})
      : streamLength = length,
        body = null;
}

typedef PeerHandler = Future<PeerResponse> Function(PeerRequest request);

/// The peer routes of one panel, independent of the socket that carries them:
/// a native panel's own TLS server or a gateway behind its site proxy.
class PeerService {
  final PeerIdentity identity;
  final PeerRequestGuard guard;

  /// What `/info` says about this panel besides its identity (§4.1): name, app
  /// version, hashes, whether it accepts updates.
  final Map<String, Object?> Function() describe;

  /// SHA-256 of the certificate a client meets, asked at every `/info`: a site
  /// proxy renews its certificate on its own schedule (§4.3).
  final Future<String> Function() tlsFingerprint;

  final PeerHandler handler;
  final int maxBodyBytes;
  final int maxActive;
  final Duration bodyTimeout;
  int _active = 0;

  PeerService({
    required this.identity,
    required this.guard,
    required this.describe,
    required this.tlsFingerprint,
    required this.handler,
    this.maxBodyBytes = 16 * 1024 * 1024,
    this.maxActive = 16,
    this.bodyTimeout = const Duration(seconds: 30),
  });

  static bool owns(Uri uri) =>
      uri.path.startsWith('${PeerProtocol.basePath}/');

  Future<void> handle(HttpRequest request) async {
    if (_active >= maxActive) {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await _close(request.response);
      return;
    }
    _active++;
    try {
      if (request.uri.path == PeerProtocol.infoPath) {
        await _info(request);
      } else {
        await _signed(request);
      }
    } on Object {
      // A caller that vanished or sent half a request; nothing to answer.
      try {
        request.response.statusCode = HttpStatus.badRequest;
      } on Object {
        // Headers already sent.
      }
      await _close(request.response);
    } finally {
      _active--;
    }
  }

  Future<void> _close(HttpResponse response) async {
    try {
      await response.close();
    } on Object {
      // The peer is gone.
    }
  }

  Future<void> _info(HttpRequest request) async {
    final nonce = request.uri.queryParameters['nonce'] ?? '';
    final response = request.response;
    if (request.method != 'GET' || fromHex(nonce, 16) == null) {
      response.statusCode = HttpStatus.badRequest;
      return _close(response);
    }
    final fingerprint = await tlsFingerprint();
    final body = utf8.encode(jsonEncode({
      ...describe(),
      'protocol': 1,
      'panelId': identity.panelId,
      'tlsFingerprint': fingerprint,
      'challenge': guard.issueChallenge(),
    }));
    response.headers
      ..contentType = ContentType.json
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..set(
          PeerProtocol.signatureHeader,
          await identity.sign(infoMessage(
            nonce: nonce,
            panelId: identity.panelId,
            tlsFingerprint: fingerprint,
            bodyHash: sha256Hex(body),
          )));
    response.contentLength = body.length;
    response.add(body);
    await _close(response);
  }

  Future<void> _signed(HttpRequest request) async {
    String header(String name) => request.headers.value(name) ?? '';
    final head = PeerRequestHead(
      method: request.method,
      target: requestTarget(request.uri),
      sender: header(PeerProtocol.panelHeader),
      nonce: header(PeerProtocol.nonceHeader),
      timestamp: request.headers.value(PeerProtocol.timestampHeader),
      challenge: request.headers.value(PeerProtocol.challengeHeader),
      bodyHash: header(PeerProtocol.bodyHashHeader),
      signature: header(PeerProtocol.signatureHeader),
    );
    // The signature covers the body's hash, so an outsider is turned away
    // before a byte of body is read.
    final refusal = await guard.check(head);
    if (refusal != null) {
      return _answer(request, head,
          PeerResponse.json(refusal.status, {'error': refusal.code}));
    }
    final body = await _body(request);
    if (body == null) {
      return _answer(request, head,
          PeerResponse.json(413, {'error': 'peer.tooLarge'}));
    }
    if (sha256Hex(body) != head.bodyHash) {
      return _answer(request, head,
          PeerResponse.json(400, {'error': 'peer.bodyHash'}));
    }
    PeerResponse response;
    try {
      response = await handler(PeerRequest(
          request.method, request.uri, head.sender, body, request.headers));
    } on Object {
      response = PeerResponse.json(500, {'error': 'peer.failed'});
    }
    await _answer(request, head, response);
  }

  Future<Uint8List?> _body(HttpRequest request) async {
    if (request.contentLength > maxBodyBytes) return null;
    final out = BytesBuilder(copy: false);
    final running = Stopwatch()..start();
    await for (final chunk in request.timeout(bodyTimeout)) {
      // A body that trickles in would hold its place among [maxActive].
      if (running.elapsed > bodyTimeout * 4) {
        throw TimeoutException('request body');
      }
      if (out.length + chunk.length > maxBodyBytes) return null;
      out.add(chunk);
    }
    return out.takeBytes();
  }

  Future<void> _answer(HttpRequest request, PeerRequestHead head,
      PeerResponse answer) async {
    final response = request.response;
    response.statusCode = answer.status;
    response.headers
      ..set(HttpHeaders.contentTypeHeader, answer.contentType)
      ..set(HttpHeaders.cacheControlHeader, 'no-store');
    answer.headers.forEach(response.headers.set);
    final stream = answer.stream;
    if (stream != null) {
      response.contentLength = answer.streamLength!;
      await response.addStream(stream);
      return _close(response);
    }
    final body = answer.body!;
    if (head.wellFormed) {
      final timestamp = '${guard.now().toUtc().millisecondsSinceEpoch}';
      response.headers
        ..set(PeerProtocol.timestampHeader, timestamp)
        ..set(
            PeerProtocol.signatureHeader,
            await identity.sign(responseMessage(
              nonce: head.nonce,
              status: answer.status,
              timestamp: timestamp,
              sender: identity.panelId,
              receiver: head.sender,
              bodyHash: sha256Hex(body),
            )));
    }
    response.contentLength = body.length;
    response.add(body);
    await _close(response);
  }
}

/// Path and raw query, the same on both ends.
String requestTarget(Uri uri) =>
    uri.hasQuery ? '${uri.path}?${uri.query}' : uri.path;

/// A native panel's own HTTPS listener for [PeerService].
class PeerServer {
  final HttpServer _server;
  final SelfSignedCertificate certificate;

  PeerServer._(this._server, this.certificate);

  int get port => _server.port;

  static Future<PeerServer> start({
    required Object address,
    required int port,
    required PeerService Function(SelfSignedCertificate certificate) service,
  }) async {
    final certificate = SelfSignedCertificate.create();
    final server = await HttpServer.bindSecure(
        address, port, certificate.serverContext());
    server
      ..autoCompress = false
      ..serverHeader = null
      ..idleTimeout = const Duration(seconds: 30);
    final routes = service(certificate);
    server.listen((request) {
      if (PeerService.owns(request.uri)) {
        unawaited(routes.handle(request));
      } else {
        request.response.statusCode = HttpStatus.notFound;
        unawaited(request.response.close().then((_) {}, onError: (_) {}));
      }
      // A failed handshake arrives here as an error; the listener goes on.
    }, onError: (Object _) {});
    return PeerServer._(server, certificate);
  }

  Future<void> close() => _server.close(force: true);
}
