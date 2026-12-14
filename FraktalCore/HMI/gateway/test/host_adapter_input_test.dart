/// The host adapter refuses malformed controller or document input as a
/// failure it reports, never as an exception that stops the process (M42,
/// M43, M48).
library;

import 'dart:io';

import 'package:fraktal_gateway/host_adapter.dart';
import 'package:fraktal_opcua_client/cip_host_service.dart';
import 'package:test/test.dart';

/// A controller that opens one SAVE job whose snapshot is shorter than its
/// published capabilities, then records the status the adapter answers.
final class ShortSnapshotPort implements CipHostPort {
  final submitted = <Map<String, Object?>>[];

  @override
  String get root => 'Press';

  @override
  Future<Map<String, Object?>> reply() async => {
        'JobSequence': 5,
        'JobService': CipHost.configSets,
        'JobPhase': CipHost.store,
        'JobOperation': save,
        'NextChunk': 1,
        'JobName': 'Night',
        'Snapshot': {
          'Kind': 1,
          'ModelOrdinal': 0,
          'Values': <Object?>[], // the capability below names ordinal 3
          'Date': 20261213,
          'Clock': 120000000,
          'Synchronized': 1,
          'Revision': 1,
        },
      };

  @override
  Future<Map<String, Object?>> submit(
      Map<String, Object?> envelope, Map<String, Object?> body) async {
    submitted.add(envelope);
    return {'Accepted': 1};
  }

  @override
  Future<CipHostFacts> facts() async => const CipHostFacts(
      'Press', 7, [CipHostCapability(3, 'station.speed', 1, 3)], [], 0);
  @override
  Future<String> keyText(int numeric) async => '';
  @override
  Future<void> wait() async {}
}

void main() {
  group('strict JSON (M42)', () {
    test('a signed unicode escape is a format error, not a RangeError', () {
      expect(() => strictJsonDecode(r'"\u-001"'), throwsFormatException);
      expect(() => strictJsonDecode(r'"\u+041"'), throwsFormatException);
      expect(strictJsonDecode(r'"\u0041"'), 'A');
    });

    test('a number that overflows to infinity is refused', () {
      expect(() => strictJsonDecode('1e400'), throwsFormatException);
      expect(strictJsonDecode('1e300'), 1e300);
    });
  });

  group('set folders (M43)', () {
    const serial = '0012ABCD';
    test('a root that is not one tag name never becomes a path', () {
      for (final root in ['..', r'a\b', 'a/b', 'CON:', '', 'a b']) {
        expect(() => directoryFor(root, serial, {'LOCALAPPDATA': 'C:/x'}),
            throwsFormatException,
            reason: root);
      }
      expect(() => directoryFor('Press', '../x', {'LOCALAPPDATA': 'C:/x'}),
          throwsFormatException);
    });

    test('the override is the folder for one root and a parent for several',
        () {
      final env = {setDirEnv: 'D:/sets'};
      expect(directoryFor('Press', serial, env).path, 'D:/sets');
      final a = directoryFor('Press', serial, env, true).path;
      final b = directoryFor('Feeder', serial, env, true).path;
      expect(a, isNot(b));
      expect(a, endsWith('$serial-Press'));
      expect(b, endsWith('$serial-Feeder'));
    });
  });

  test('a short snapshot fails its SAVE job instead of the adapter (M48)',
      () async {
    final folder = await Directory.systemTemp.createTemp('fraktal-store');
    addTearDown(() => folder.delete(recursive: true));
    final port = ShortSnapshotPort();
    final service = RootService(port, FileStore(folder), null);
    await service.step();
    expect(port.submitted, hasLength(1));
    expect(port.submitted.single['Status'], CipHost.failed);
    expect(folder.listSync(), isEmpty);
  });
}
