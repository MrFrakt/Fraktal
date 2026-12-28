import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

final _ed25519 = DartEd25519();
const _sha256 = DartSha256();
final _random = Random.secure();

Uint8List randomBytes(int length) =>
    Uint8List.fromList(List.generate(length, (_) => _random.nextInt(256)));

String toHex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// The bytes of a lowercase hex text of exactly [length] bytes, else null.
Uint8List? fromHex(String text, int length) {
  if (text.length != length * 2 || !RegExp(r'^[0-9a-f]*$').hasMatch(text)) {
    return null;
  }
  return Uint8List.fromList([
    for (var i = 0; i < text.length; i += 2)
      int.parse(text.substring(i, i + 2), radix: 16),
  ]);
}

String sha256Hex(List<int> bytes) => toHex(_sha256.hashSync(bytes).bytes);

/// A panel's identity: its registry id and its Ed25519 key pair.
///
/// The seed is the private key. It is kept in the platform's secret store,
/// never in a bundle, a log or an export.
class PeerIdentity {
  final String panelId;

  /// 64 lowercase hex characters: the registry row's `PeerKey`.
  final String publicKey;
  final SimpleKeyPair _keyPair;

  PeerIdentity._(this.panelId, this.publicKey, this._keyPair);

  static String newSeed() => toHex(randomBytes(32));

  static Future<PeerIdentity> fromSeed(String panelId, String seedHex) async {
    final seed = fromHex(seedHex, 32);
    if (seed == null) throw ArgumentError('not a panel key');
    final keyPair = await _ed25519.newKeyPairFromSeed(seed);
    final public = await keyPair.extractPublicKey();
    return PeerIdentity._(panelId, toHex(public.bytes), keyPair);
  }

  /// 128 lowercase hex characters.
  Future<String> sign(List<int> message) async =>
      toHex((await _ed25519.sign(message, keyPair: _keyPair)).bytes);
}

/// Whether [signatureHex] is [publicKeyHex]'s signature of [message]. Any
/// malformed input is simply not a signature.
Future<bool> verifySignature(
    List<int> message, String signatureHex, String publicKeyHex) async {
  final signature = fromHex(signatureHex, 64);
  final key = fromHex(publicKeyHex, 32);
  if (signature == null || key == null) return false;
  try {
    return await _ed25519.verify(message,
        signature: Signature(signature,
            publicKey: SimplePublicKey(key, type: KeyPairType.ed25519)));
  } on Object {
    return false;
  }
}

List<int> hmacSha256(List<int> key, List<int> message) => const DartHmac(_sha256)
    .calculateMacSync(message, secretKeyData: SecretKeyData(key), nonce: const [])
    .bytes;
