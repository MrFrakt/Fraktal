import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'peer_identity.dart';

/// A throwaway TLS server certificate (P-256, self-signed), made in memory at
/// each start and never stored.
///
/// It authenticates nobody: a peer accepts it because the panel's Ed25519 key
/// signs its fingerprint in `/info` (cluster spec §4.3). The curve arithmetic
/// here runs once, for this certificate, and is not used for anything a peer
/// relies on; the TLS handshake itself is the platform's.
class SelfSignedCertificate {
  final Uint8List der;
  final String certificatePem;
  final String privateKeyPem;

  SelfSignedCertificate._(this.der, this.certificatePem, this.privateKeyPem);

  /// SHA-256 of the DER certificate, lowercase hex.
  String get fingerprint => sha256Hex(der);

  SecurityContext serverContext() => SecurityContext(withTrustedRoots: false)
    ..useCertificateChainBytes(ascii.encode(certificatePem))
    ..usePrivateKeyBytes(ascii.encode(privateKeyPem));

  static SelfSignedCertificate create({String commonName = 'fraktal-panel'}) {
    final d = _scalar();
    final public = _encodePoint(_multiply(d, _g));

    final ecdsaSha256 = _sequence([
      _oid(const [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02]),
    ]);
    final keyAlgorithm = _sequence([
      _oid(const [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01]),
      _oid(const [0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07]),
    ]);
    final name = _sequence([
      _tag(0x31, [
        ..._sequence([
          _oid(const [0x55, 0x04, 0x03]),
          _tag(0x0c, utf8.encode(commonName)),
        ]),
      ]),
    ]);
    final serial = randomBytes(16)..[0] &= 0x7f;
    final body = _sequence([
      _tag(0xa0, _integer(BigInt.two)), // v3
      _integer(_toBigInt(serial) + BigInt.one),
      ecdsaSha256,
      name,
      // Fixed dates: a panel's clock may be wrong and nobody reads them.
      _sequence([
        _tag(0x17, ascii.encode('200101000000Z')),
        _tag(0x17, ascii.encode('491231235959Z')),
      ]),
      name,
      _sequence([
        keyAlgorithm,
        _tag(0x03, [0, ...public]),
      ]),
    ]);
    final der = _sequence([
      body,
      ecdsaSha256,
      _tag(0x03, [0, ..._sign(body, d)]),
    ]);
    final key = _sequence([
      _integer(BigInt.zero),
      keyAlgorithm,
      _tag(
          0x04,
          _sequence([
            _integer(BigInt.one),
            _tag(0x04, _fixed(d)),
            _tag(0xa1, _tag(0x03, [0, ...public])),
          ])),
    ]);
    return SelfSignedCertificate._(
        der, _pem('CERTIFICATE', der), _pem('PRIVATE KEY', key));
  }
}

String _pem(String label, List<int> der) {
  final text = base64Encode(der);
  final lines = [
    for (var i = 0; i < text.length; i += 64)
      text.substring(i, i + 64 > text.length ? text.length : i + 64),
  ];
  return '-----BEGIN $label-----\n${lines.join('\n')}\n-----END $label-----\n';
}

// -- DER --------------------------------------------------------------------

Uint8List _tag(int tag, List<int> content) {
  final n = content.length;
  return Uint8List.fromList([
    tag,
    if (n < 0x80) n else if (n < 0x100) ...[0x81, n] else ...[
      0x82,
      n >> 8,
      n & 0xff
    ],
    ...content,
  ]);
}

Uint8List _sequence(List<List<int>> parts) =>
    _tag(0x30, [for (final part in parts) ...part]);
Uint8List _oid(List<int> encoded) => _tag(0x06, encoded);

Uint8List _integer(BigInt value) {
  final bytes = _fixed(value);
  var start = 0;
  while (start < bytes.length - 1 && bytes[start] == 0) {
    start++;
  }
  final trimmed = bytes.sublist(start);
  return _tag(0x02, [if (trimmed.first >= 0x80) 0, ...trimmed]);
}

// -- P-256 ------------------------------------------------------------------

BigInt _hex(String text) => BigInt.parse(text, radix: 16);
final _p =
    _hex('ffffffff00000001000000000000000000000000ffffffffffffffffffffffff');
final _n =
    _hex('ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551');
final _a = _p - BigInt.from(3);
final _g = (
  _hex('6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296'),
  _hex('4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5'),
);

typedef _Point = (BigInt, BigInt);

_Point _add(_Point p, _Point q) {
  final slope = p == q
      ? (BigInt.from(3) * p.$1 * p.$1 + _a) *
          (BigInt.two * p.$2).modInverse(_p)
      : (q.$2 - p.$2) * ((q.$1 - p.$1) % _p).modInverse(_p);
  final x = (slope * slope - p.$1 - q.$1) % _p;
  return (x, (slope * (p.$1 - x) - p.$2) % _p);
}

/// [k] in 1..n-1, so no intermediate sum meets the point at infinity.
_Point _multiply(BigInt k, _Point point) {
  _Point? sum;
  var addend = point;
  for (var i = 0; i < k.bitLength; i++) {
    if ((k >> i).isOdd) sum = sum == null ? addend : _add(sum, addend);
    addend = _add(addend, addend);
  }
  return sum!;
}

BigInt _toBigInt(List<int> bytes) =>
    bytes.fold(BigInt.zero, (value, byte) => (value << 8) | BigInt.from(byte));

BigInt _scalar() {
  while (true) {
    final value = _toBigInt(randomBytes(32));
    if (value > BigInt.zero && value < _n) return value;
  }
}

Uint8List _fixed(BigInt value) {
  final out = Uint8List(32);
  for (var i = 0; i < 32; i++) {
    out[31 - i] = ((value >> (8 * i)) & BigInt.from(0xff)).toInt();
  }
  return out;
}

List<int> _encodePoint(_Point p) => [4, ..._fixed(p.$1), ..._fixed(p.$2)];

Uint8List _sign(List<int> message, BigInt d) {
  final z = _hex(sha256Hex(message));
  while (true) {
    final k = _scalar();
    final r = _multiply(k, _g).$1 % _n;
    if (r == BigInt.zero) continue;
    final s = (k.modInverse(_n) * (z + r * d)) % _n;
    if (s == BigInt.zero) continue;
    return _sequence([_integer(r), _integer(s)]);
  }
}
