/// One text form for one content (cluster spec §5.5): object keys sorted by
/// code unit, no insignificant whitespace, numbers written the same way on
/// every platform. Its hash says whether two panels hold the same content.
library;

import 'dart:convert';

import 'package:fraktal_opcua_client/certificate_pin.dart' show sha256Hex;

String canonicalJson(Object? value) {
  final out = StringBuffer();
  _write(out, value);
  return out.toString();
}

String canonicalHash(Object? value) =>
    sha256Hex(utf8.encode(canonicalJson(value)));

void _write(StringBuffer out, Object? value) {
  switch (value) {
    case null:
      out.write('null');
    case bool():
      out.write(value);
    case num():
      out.write(_number(value));
    case String():
      out.write(jsonEncode(value));
    case List():
      out.write('[');
      for (var i = 0; i < value.length; i++) {
        if (i > 0) out.write(',');
        _write(out, value[i]);
      }
      out.write(']');
    case Map():
      final keys = value.keys.cast<String>().toList()..sort();
      out.write('{');
      for (var i = 0; i < keys.length; i++) {
        if (i > 0) out.write(',');
        out
          ..write(jsonEncode(keys[i]))
          ..write(':');
        _write(out, value[keys[i]]);
      }
      out.write('}');
    default:
      throw ArgumentError('not JSON: ${value.runtimeType}');
  }
}

/// `1.0` and `1` are one number in JavaScript and two in the VM, so an
/// integral value is always written as an integer.
String _number(num value) {
  if (!value.isFinite) throw ArgumentError('not a finite number');
  if (value == value.truncateToDouble()) {
    // BigInt spells every digit; a plain double would switch to an exponent.
    return value is int && value.abs() <= 0x1fffffffffffff
        ? '$value'
        : BigInt.from(value).toString();
  }
  return value.toString().toLowerCase().replaceAll('e+', 'e');
}
