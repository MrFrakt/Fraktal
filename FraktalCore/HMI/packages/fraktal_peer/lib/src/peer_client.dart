import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'peer_auth.dart';
import 'peer_identity.dart';
import 'peer_server.dart' show requestTarget;

/// Where a peer is and whose key it must prove: its registry row.
class PeerTarget {
  final String panelId;
  final String address;
  final int port;
  final String publicKey;
  const PeerTarget({
    required this.panelId,
    required this.address,
    required this.port,
    required this.publicKey,
  });

  @override
  bool operator ==(Object other) =>
      other is PeerTarget &&
      other.panelId == panelId &&
      other.address == address &&
      other.port == port &&
      other.publicKey == publicKey;

  @override
  int get hashCode => Object.hash(panelId, address, port, publicKey);
}

/// Why a peer could not be used. Unreachable is ordinary (a panel is off);
/// untrusted means something answered there that is not that panel.
enum PeerFailure { unreachable, untrusted, refused }

class PeerException implements Exception {
  final PeerFailure failure;

  /// The peer's own code for a refusal, else a short technical note.
  final String detail;
  const PeerException(this.failure, this.detail);

  @override
  String toString() => 'PeerException(${failure.name}: $detail)';
}

class PeerAnswer {
  final int status;
  final Uint8List body;
  final HttpHeaders headers;
  const PeerAnswer(this.status, this.body, this.headers);

  Object? get json => jsonDecode(utf8.decode(body));

  String get error {
    try {
      final value = json;
      return value is Map ? '${value['error'] ?? ''}' : '';
    } on Object {
      return '';
    }
  }
}

/// Talks to one peer. The first call proves the peer through a signed `/info`
/// and pins the certificate it named; nothing else is sent before that.
class PeerClient {
  final PeerIdentity identity;
  final PeerTarget target;
  final Duration timeout;
  final int maxBodyBytes;
  final DateTime Function() now;

  _Link? _link;
  Future<Map<String, Object?>>? _proving;
  Map<String, Object?> _info = const {};
  bool _challengeMode = false;

  PeerClient(this.identity, this.target,
      {this.timeout = const Duration(seconds: 15),
      this.maxBodyBytes = 16 * 1024 * 1024,
      this.now = DateTime.now});

  void close() => _link?.http.close(force: true);

  Uri _uri(String pathAndQuery) {
    final parsed = Uri.parse(pathAndQuery);
    return Uri(
        scheme: 'https',
        host: target.address,
        port: target.port,
        path: parsed.path,
        query: parsed.hasQuery ? parsed.query : null);
  }

  /// The peer's signed description of itself. Throws unless the panel of the
  /// registry row signed it, for this call and for this TLS connection.
  Future<Map<String, Object?>> info() => _proving ??= _prove();

  Future<Map<String, Object?>> _prove() async {
    // Lets the caller file this future before it can end.
    await null;
    // A fresh connection: the certificate met now is the one to be named.
    final link = _Link();
    try {
      final nonce = toHex(randomBytes(16));
      final answer = await _guarded(() async {
        final request = await link.http
            .openUrl('GET', _uri('${PeerProtocol.infoPath}?nonce=$nonce'));
        request.followRedirects = false;
        return _read(await request.close(), maxBodyBytes);
      });
      if (answer.status != HttpStatus.ok) {
        throw PeerException(
            PeerFailure.unreachable, 'info status ${answer.status}');
      }
      final seen = link.seen;
      Map<String, Object?> body;
      try {
        body = (answer.json as Map).cast<String, Object?>();
      } on Object {
        throw const PeerException(PeerFailure.untrusted, 'info body');
      }
      final signed = seen != null &&
          await verifySignature(
              infoMessage(
                nonce: nonce,
                panelId: target.panelId,
                tlsFingerprint: seen,
                bodyHash: sha256Hex(answer.body),
              ),
              answer.headers.value(PeerProtocol.signatureHeader) ?? '',
              target.publicKey);
      if (!signed) {
        throw const PeerException(PeerFailure.untrusted, 'info signature');
      }
      link.pin = seen;
      // Exchanges still running on the old connection finish there.
      _link?.http.close();
      _link = link;
      return _info = Map.unmodifiable(body);
    } on Object {
      link.http.close(force: true);
      rethrow;
    } finally {
      _proving = null;
    }
  }

  Future<PeerAnswer> get(String pathAndQuery,
          {Map<String, String> headers = const {}}) =>
      send('GET', pathAndQuery, headers: headers);

  Future<PeerAnswer> postJson(String path, Object? value) => send('POST', path,
      body: utf8.encode(jsonEncode(value)),
      headers: const {'content-type': 'application/json; charset=utf-8'});

  /// Sends a signed request and returns the peer's signed answer, whatever its
  /// status; only a request the peer would not authenticate throws.
  ///
  /// [unsigned] is for media: the caller checks the body against its hash.
  Future<PeerAnswer> send(String method, String pathAndQuery,
      {List<int> body = const [],
      Map<String, String> headers = const {},
      bool unsigned = false,
      int? maxBytes,
      Duration? within}) async {
    var refreshed = false;
    if (_link == null) {
      await info();
      refreshed = true;
    }
    while (true) {
      final byClock = !_challengeMode;
      PeerAnswer answer;
      try {
        answer = await _sendOnce(method, pathAndQuery, body, headers,
            unsigned, maxBytes ?? maxBodyBytes, within ?? timeout);
      } on _PinMismatch {
        // The certificate changed: a restarted panel or a renewed proxy. Only a
        // new signed `/info` can name the new one.
        if (refreshed) {
          throw const PeerException(PeerFailure.untrusted, 'certificate');
        }
        await info();
        refreshed = true;
        continue;
      } on _ConnectionLost {
        // A kept connection the peer closed meanwhile, as at its restart. Sent
        // once more: every write of this protocol names its content, so one
        // that did arrive changes nothing the second time.
        if (refreshed) {
          throw const PeerException(PeerFailure.unreachable, 'connection lost');
        }
        await info();
        refreshed = true;
        continue;
      }
      final error = answer.status == HttpStatus.unauthorized ? answer.error : '';
      // No common clock: sign the peer's own challenge from here on.
      // Requests running side by side each learn it for themselves.
      if (error == PeerRefusal.timestamp.code && byClock) {
        _challengeMode = true;
        await info();
        refreshed = true;
        continue;
      }
      if (error == PeerRefusal.challenge.code && !refreshed) {
        await info();
        refreshed = true;
        continue;
      }
      if (error.isNotEmpty) throw PeerException(PeerFailure.refused, error);
      return answer;
    }
  }

  Future<PeerAnswer> _sendOnce(String method, String pathAndQuery,
      List<int> body, Map<String, String> headers, bool unsigned,
      int maxBytes, Duration within) async {
    String? challenge;
    if (_challengeMode) {
      // Each challenge serves once. Requests side by side wait for the same
      // `/info`; the first takes its challenge, the others ask again.
      while (_info['challenge'] == null) {
        final fresh = await info();
        if (fresh['challenge'] is! String) {
          throw const PeerException(PeerFailure.untrusted, 'info challenge');
        }
      }
      challenge = '${_info['challenge']}';
      _info = {..._info, 'challenge': null};
    }
    final timestamp =
        challenge == null ? '${now().toUtc().millisecondsSinceEpoch}' : null;
    final link = _link!;
    final uri = _uri(pathAndQuery);
    final nonce = toHex(randomBytes(16));
    final bodyHash = sha256Hex(body);
    final signature = await identity.sign(requestMessage(
      method: method,
      target: requestTarget(uri),
      bodyHash: bodyHash,
      freshness: challenge != null
          ? 'challenge:$challenge'
          : 'timestamp:$timestamp',
      nonce: nonce,
      sender: identity.panelId,
      receiver: target.panelId,
    ));
    final answer = await _guarded(retryLost: true, within: within, () async {
      final request = await link.http.openUrl(method, uri);
      request.followRedirects = false;
      headers.forEach(request.headers.set);
      request.headers
        ..set(PeerProtocol.panelHeader, identity.panelId)
        ..set(PeerProtocol.nonceHeader, nonce)
        ..set(PeerProtocol.bodyHashHeader, bodyHash)
        ..set(PeerProtocol.signatureHeader, signature);
      if (challenge != null) {
        request.headers.set(PeerProtocol.challengeHeader, challenge);
      } else {
        request.headers.set(PeerProtocol.timestampHeader, timestamp!);
      }
      request.contentLength = body.length;
      request.add(body);
      return _read(await request.close(), maxBytes);
    });
    if (unsigned && answer.status < 300) return answer;
    final signed = await verifySignature(
        responseMessage(
          nonce: nonce,
          status: answer.status,
          timestamp: answer.headers.value(PeerProtocol.timestampHeader) ?? '',
          sender: target.panelId,
          receiver: identity.panelId,
          bodyHash: sha256Hex(answer.body),
        ),
        answer.headers.value(PeerProtocol.signatureHeader) ?? '',
        target.publicKey);
    if (!signed) {
      throw answer.status >= 500
          ? PeerException(PeerFailure.unreachable, 'status ${answer.status}')
          : const PeerException(PeerFailure.untrusted, 'answer signature');
    }
    return answer;
  }

  Future<PeerAnswer> _read(HttpClientResponse response, int limit) async {
    final out = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (out.length + chunk.length > limit) {
        throw const PeerException(PeerFailure.untrusted, 'answer too large');
      }
      out.add(chunk);
    }
    return PeerAnswer(response.statusCode, out.takeBytes(), response.headers);
  }

  Future<T> _guarded<T>(Future<T> Function() call,
      {bool retryLost = false, Duration? within}) async {
    try {
      return await call().timeout(within ?? timeout);
    } on _PinMismatch {
      rethrow;
    } on PeerException {
      rethrow;
    } on TimeoutException {
      // The connection may be stuck: prove the peer on a new one next time.
      close();
      _link = null;
      throw const PeerException(PeerFailure.unreachable, 'timeout');
    } on HttpException {
      if (retryLost) throw const _ConnectionLost();
      throw const PeerException(PeerFailure.unreachable, 'connection lost');
    } on IOException catch (error) {
      throw PeerException(PeerFailure.unreachable, '${error.runtimeType}');
    }
  }
}

class _PinMismatch implements Exception {
  const _PinMismatch();
}

class _ConnectionLost implements Exception {
  const _ConnectionLost();
}

/// One set of connections and the certificate they are held to.
class _Link {
  /// Null until `/info` has named the peer's certificate; only `/info` is sent
  /// before that.
  String? pin;
  String? seen;

  late final HttpClient http = HttpClient(
      context: SecurityContext(withTrustedRoots: false))
    ..connectionTimeout = const Duration(seconds: 5)
    ..autoUncompress = false
    // A plant panel is reached directly, never through an office proxy.
    ..findProxy = ((_) => 'DIRECT')
    ..connectionFactory = _connect;

  Future<ConnectionTask<Socket>> _connect(
      Uri uri, String? proxyHost, int? proxyPort) async {
    final task = await SecureSocket.startConnect(uri.host, uri.port,
        context: SecurityContext(withTrustedRoots: false),
        onBadCertificate: (_) => true);
    // The certificate the peer itself presented is judged here, before any
    // request is written.
    final checked = task.socket.then<Socket>((socket) {
      final certificate = socket.peerCertificate;
      final shown = certificate == null ? null : sha256Hex(certificate.der);
      if (shown == null || (pin != null && shown != pin)) {
        socket.destroy();
        throw const _PinMismatch();
      }
      seen = shown;
      return socket;
    });
    return ConnectionTask.fromSocket(checked, task.cancel);
  }
}
