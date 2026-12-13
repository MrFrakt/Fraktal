import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_opcua_client/src/cip_manifest.dart';
import 'package:fraktal_opcua_client/src/cip_namespace.dart';
import 'package:fraktal_opcua_client/src/cip_publication.dart';
import 'package:fraktal_opcua_client/src/cip_template.dart';

Map<String, Object?> copy(Map value) =>
    Map<String, Object?>.from(jsonDecode(jsonEncode(value)) as Map);
Uint8List unhex(String hex) => Uint8List.fromList([
  for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)
]);

void main() {
  final fixture = jsonDecode(utf8.decode(gzip.decode(
      File('test/fixtures/cip_native_manifest_v613.json.gz').readAsBytesSync()))) as Map;
  test('IEEE CRC-32 agrees with independent standard vectors', () {
    expect(cipCrc32(utf8.encode('123456789')), 'CBF43926');
    expect(cipCrc32([]), '00000000');
    expect(cipCrc32([0]), 'D202EF8D');
    expect(cipCrc32(utf8.encode('The quick brown fox jumps over the lazy dog')), '414FA339');
  });
  for (final vector in fixture['vectors'] as List) {
    final capture = (vector as Map)['capture'] as Map;
    final image = capture['nativeManifest'] as Map;
    final handle = image['handle'] as int;
    final raw = unhex(image['rawHex'] as String);
    final decoder = CipTemplateDecoder.fromCapture(List<Object?>.from(capture['templates'] as List));
    final header = decoder.templates[handle]!;
    test('V6.13 verifies image and publishes ${vector['roots']}', () {
      expect(fixture['synthetic'], true);
      expect(fixture['nativeCapture'], false);
      final manifest = CipManifest.fromImage(raw, handle, decoder);
      expect(manifest.document, capture['manifest']);
      expect(manifest.rows('readServices'), isEmpty);
      expect(manifest.rows('hostServiceBindings'), isEmpty);
      expect(manifest.rows('commandOperations'), hasLength(39));
      final publication = CipPublication(CipNamespace.fromCapture(capture), manifest);
      expect(publication.roots.length, (vector['roots'] as List).length);
      expect(() => CipManifest.fromNormalized(copy(capture['manifest'] as Map)), throwsFormatException);
      expect(() => CipManifest.fromPhysical(copy(decoder.decode(handle, raw) as Map)), throwsFormatException);
    });
    test('D7 excludes derived bytes and verifies the revision independently ${vector['roots']}', () {
      final digest = cipNativeDigest(raw, handle, decoder.templates);
      final revision = header.members.singleWhere((m) => m.name == 'ConfigRevision');
      final hash = header.members.singleWhere((m) => m.name == 'ContentHash');
      final changed = Uint8List.fromList(raw);
      changed[revision.offset] ^= 1;
      expect(cipNativeDigest(changed, handle, decoder.templates), digest);
      expect(() => CipManifest.fromImage(changed, handle, decoder), throwsFormatException);
      changed[hash.offset + 20] ^= 1; // unused hash storage is excluded too
      expect(cipNativeDigest(changed, handle, decoder.templates), digest);
      // D8: a fragment revision bumped after sealing keeps the seal true.
      final fragment = header.members.singleWhere((m) => m.name == 'FragmentRevision');
      final bumped = Uint8List.fromList(raw)..[fragment.offset] ^= 1;
      expect(cipNativeDigest(bumped, handle, decoder.templates), digest);
      final corrupt = Uint8List.fromList(raw)..[raw.length - 1] ^= 1;
      expect(cipNativeDigest(corrupt, handle, decoder.templates), isNot(digest));
      expect(() => CipManifest.fromImage(corrupt, handle, decoder), throwsFormatException);
      expect(() => cipNativeDigest(raw.sublist(1), handle, decoder.templates), throwsFormatException);
    });
    test('fixed capacity tables reject unconsumed nonempty rows ${vector['roots']}', () {
      final record = copy(decoder.decode(handle, raw) as Map);
      final count = record['TypeAnnotationsCount'] as int;
      ((record['TypeAnnotations'] as List)[count] as Map)['TypeName'] = 'Leftover';
      expect(() => CipManifest.fromPhysical(record,
          imageDigest: cipNativeDigest(raw, handle, decoder.templates)), throwsFormatException);
    });
  }
  test('H-29: a V6.13 record publishes no host-service bindings', () {
    // Owner decision 2026-12-02: V6.13 keeps LegacyContentHash empty, and the
    // host services key their revision and cursor on it.
    final capture = ((fixture['vectors'] as List).first as Map)['capture'] as Map;
    final hosts = ((jsonDecode(File('test/fixtures/cip_host_services_v611.json')
            .readAsStringSync()) as Map)['normalized'] as Map)['hostServiceBindings'] as List;
    final document = copy(capture['manifest'] as Map);
    document['hostServiceBindings'] = [hosts.first];
    expect(
        () => CipManifest.fromNormalized(document,
            imageDigest: document['contentHash'] as String),
        throwsA(isA<FormatException>().having(
            (e) => e.message, 'message', contains('no host-service bindings'))));
    // Pin: the same record without the row is read.
    final plain = copy(capture['manifest'] as Map);
    expect(
        CipManifest.fromNormalized(plain, imageDigest: plain['contentHash'] as String)
            .rows('hostServiceBindings'),
        isEmpty);
  });
}
