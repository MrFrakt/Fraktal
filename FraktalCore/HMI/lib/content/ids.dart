/// Identifiers for items several panels create independently (cluster spec
/// §5.7): tabs, controls, documents, layout revisions, field-note entries.
///
/// A microsecond timestamp is unique on one panel only; two panels creating an
/// item in the same microsecond, or a panel whose clock was set back, collide.
/// A random (version 4) UUID does not, and needs no package: [Random.secure] is
/// the platform's cryptographic generator on every target.
library;

import 'dart:math';

final Random _random = Random.secure();

/// A new RFC 9562 version 4 UUID in its canonical lowercase form,
/// `xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx`.
String newUuidV4() {
  final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 10
  final hex = [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')]
      .join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
      '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}

final RegExp _uuidV4 = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

/// Whether [value] is a canonical lowercase version 4 UUID.
bool isUuidV4(String value) => _uuidV4.hasMatch(value);
