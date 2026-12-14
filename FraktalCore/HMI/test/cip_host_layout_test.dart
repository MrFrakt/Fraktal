import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_opcua_client/src/cip_host_service.dart';
import 'package:fraktal_opcua_client/src/cip_namespace.dart';

/// Synthetic V6.11 host-service Templates, packed by the Allen-Bradley
/// binding's own test packer (see the fixture's `source`); not a recording.
Map<String, Object?> _fixture() => (jsonDecode(
        File('test/fixtures/cip_host_layout_v611.json').readAsStringSync())
    as Map)
    .cast<String, Object?>();

CipNamespace _namespace(Map<String, Object?> fixture,
        [void Function(List<Map<String, Object?>> templates)? damage]) {
  final templates = [
    for (final t in fixture['templates'] as List)
      Map<String, Object?>.from(t as Map)
        ..['members'] = [
          for (final m in (t['members'] as List))
            Map<String, Object?>.from(m as Map)
        ]
  ];
  damage?.call(templates);
  return CipNamespace.fromCapture(
      {'symbols': fixture['symbols'], 'templates': templates});
}

Map<String, Object?> _member(
        List<Map<String, Object?>> templates, String template, String name) =>
    (templates.singleWhere((t) => t['name'] == template)['members'] as List)
        .cast<Map<String, Object?>>()
        .singleWhere((m) => m['name'] == name);

void main() {
  final fixture = _fixture();
  final row = (fixture['row'] as Map).cast<String, Object?>();

  test('the packed V6.11 layout negotiates', () {
    final layout = CipHostLayout.negotiate(_namespace(fixture), row);
    expect(layout.extent, greaterThan(0));
  });

  test('a member that overlaps its neighbour is refused (M31)', () {
    expect(
      () => CipHostLayout.negotiate(
          _namespace(fixture, (templates) {
            _member(templates, 'FRK_T_HostChunkV611', 'Count')['offset'] = 2;
          }),
          row),
      throwsA(isA<FormatException>()),
    );
  });

  test('a member that runs past its structure is refused (M31)', () {
    expect(
      () => CipHostLayout.negotiate(
          _namespace(fixture, (templates) {
            final chunk =
                templates.singleWhere((t) => t['name'] == 'FRK_T_HostChunkV611');
            _member(templates, 'FRK_T_HostChunkV611', 'Kind')['offset'] =
                chunk['byteSize'];
          }),
          row),
      throwsA(isA<FormatException>()),
    );
  });

  test('a string whose DATA runs past its Template is refused (M31)', () {
    expect(
      () => CipHostLayout.negotiate(
          _namespace(fixture, (templates) {
            _member(templates, 'FRK_T_CanonicalString64HostV611', 'DATA')[
                'offset'] = 8;
          }),
          row),
      throwsA(isA<FormatException>()),
    );
  });
}
