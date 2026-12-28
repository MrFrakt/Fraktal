import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'peer_identity.dart';

/// Header names and paths of protocol version 1 (cluster spec §4.1, §4.3).
abstract final class PeerProtocol {
  static const basePath = '/fraktal/peer/v1';
  static const infoPath = '$basePath/info';

  static const panelHeader = 'fraktal-peer';
  static const nonceHeader = 'fraktal-nonce';
  static const timestampHeader = 'fraktal-timestamp';
  static const challengeHeader = 'fraktal-challenge';
  static const bodyHashHeader = 'fraktal-body-sha256';
  static const signatureHeader = 'fraktal-signature';

  static const defaultWindow = Duration(minutes: 5);
  static const challengeLife = Duration(seconds: 60);
}

/// Every reason a request is not accepted. [code] travels in the answer.
enum PeerRefusal {
  malformed('peer.malformed', 400),
  unknownPanel('peer.unknownPanel', 401),
  badSignature('peer.badSignature', 401),

  /// The clocks differ too much: the caller retries with a challenge.
  timestamp('peer.timestamp', 401),
  challenge('peer.challenge', 401),
  replay('peer.replay', 401),
  busy('peer.busy', 429);

  const PeerRefusal(this.code, this.status);
  final String code;
  final int status;
}

/// Length-prefixed fields under a purpose, so no two messages of any kind can
/// share their signed bytes.
Uint8List _message(String purpose, List<String> fields) {
  final out = BytesBuilder();
  for (final field in ['fraktal-peer-v1/$purpose', ...fields]) {
    final bytes = utf8.encode(field);
    out.add((ByteData(4)..setUint32(0, bytes.length)).buffer.asUint8List());
    out.add(bytes);
  }
  return out.toBytes();
}

Uint8List requestMessage({
  required String method,
  required String target,
  required String bodyHash,
  required String freshness,
  required String nonce,
  required String sender,
  required String receiver,
}) =>
    _message('request',
        [method, target, bodyHash, freshness, nonce, sender, receiver]);

Uint8List responseMessage({
  required String nonce,
  required int status,
  required String timestamp,
  required String sender,
  required String receiver,
  required String bodyHash,
}) =>
    _message('response',
        [nonce, '$status', timestamp, sender, receiver, bodyHash]);

Uint8List infoMessage({
  required String nonce,
  required String panelId,
  required String tlsFingerprint,
  required String bodyHash,
}) =>
    _message('info', [nonce, panelId, tlsFingerprint, bodyHash]);

/// What a request says about itself, before anything is believed.
class PeerRequestHead {
  final String method;

  /// Path and raw query exactly as sent.
  final String target;
  final String sender;
  final String nonce;
  final String? timestamp;
  final String? challenge;
  final String bodyHash;
  final String signature;

  const PeerRequestHead({
    required this.method,
    required this.target,
    required this.sender,
    required this.nonce,
    required this.timestamp,
    required this.challenge,
    required this.bodyHash,
    required this.signature,
  });

  /// Which kind of freshness is claimed is signed with its value, so one can
  /// never stand in for the other.
  String get freshness =>
      challenge != null ? 'challenge:$challenge' : 'timestamp:$timestamp';

  bool get wellFormed =>
      sender.isNotEmpty &&
      sender.length <= 36 &&
      fromHex(nonce, 16) != null &&
      fromHex(bodyHash, 32) != null &&
      fromHex(signature, 64) != null &&
      (timestamp == null) != (challenge == null);
}

/// The receiving side's check (cluster spec §4.3). Nothing is remembered about
/// a request until its signature has proved a registered panel sent it, so an
/// outsider can neither fill the nonce store nor use up a challenge.
class PeerRequestGuard {
  final String panelId;

  /// The registry row's key for a panel id; null = not in the cluster.
  final String? Function(String panelId) keyOf;
  final Duration window;
  final DateTime Function() now;
  final int maxNoncesPerSender;

  final _challengeSecret = randomBytes(32);
  final _seen = <String, LinkedHashMap<String, DateTime>>{};

  PeerRequestGuard({
    required this.panelId,
    required this.keyOf,
    this.window = PeerProtocol.defaultWindow,
    this.now = DateTime.now,
    this.maxNoncesPerSender = 4096,
  });

  /// A challenge names its own issue time under this service's secret: issuing
  /// one stores nothing.
  String issueChallenge() {
    final issued = now().toUtc().millisecondsSinceEpoch;
    final text = '${toHex(randomBytes(16))}.$issued';
    return '$text.${_challengeTag(text)}';
  }

  String _challengeTag(String text) =>
      toHex(hmacSha256(_challengeSecret, utf8.encode(text)));

  bool _challengeValid(String challenge) {
    final parts = challenge.split('.');
    if (parts.length != 3) return false;
    final issued = int.tryParse(parts[1]);
    if (issued == null) return false;
    // Both tags are hashed again before the comparison, so its timing says
    // nothing about the expected value.
    final expected = _challengeTag('${parts[0]}.${parts[1]}');
    if (sha256Hex(utf8.encode(expected)) != sha256Hex(utf8.encode(parts[2]))) {
      return false;
    }
    final age = now().toUtc().millisecondsSinceEpoch - issued;
    return age >= 0 && age <= PeerProtocol.challengeLife.inMilliseconds;
  }

  /// Null = accepted. The body still has to match [PeerRequestHead.bodyHash].
  Future<PeerRefusal?> check(PeerRequestHead head) async {
    if (!head.wellFormed) return PeerRefusal.malformed;
    final key = keyOf(head.sender);
    if (key == null || head.sender == panelId) return PeerRefusal.unknownPanel;
    final signed = await verifySignature(
        requestMessage(
          method: head.method,
          target: head.target,
          bodyHash: head.bodyHash,
          freshness: head.freshness,
          nonce: head.nonce,
          sender: head.sender,
          receiver: panelId,
        ),
        head.signature,
        key);
    if (!signed) return PeerRefusal.badSignature;

    final at = now().toUtc();
    final challenge = head.challenge;
    if (challenge != null) {
      if (!_challengeValid(challenge)) return PeerRefusal.challenge;
    } else {
      final sent = int.tryParse(head.timestamp!);
      if (sent == null ||
          (at.millisecondsSinceEpoch - sent).abs() > window.inMilliseconds) {
        return PeerRefusal.timestamp;
      }
    }

    // A timestamp up to one window ahead stays valid for two windows.
    final life = window * 2 + PeerProtocol.challengeLife;
    final seen = _seen.putIfAbsent(head.sender, LinkedHashMap.new);
    while (seen.isNotEmpty && at.difference(seen.values.first).abs() > life) {
      seen.remove(seen.keys.first);
    }
    final marks = [
      'n:${head.nonce}',
      if (challenge != null) 'c:$challenge',
    ];
    if (marks.any(seen.containsKey)) return PeerRefusal.replay;
    // Forgetting a nonce early would reopen its replay, so a full store
    // refuses instead.
    if (seen.length + marks.length > maxNoncesPerSender) {
      return PeerRefusal.busy;
    }
    for (final mark in marks) {
      seen[mark] = at;
    }
    return null;
  }
}
