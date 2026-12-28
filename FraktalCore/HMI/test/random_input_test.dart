import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/opcua_snapshot_mapper.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/ui/curve_view.dart';

/// What a controller, a gateway or a broken link may put where a value belongs.
Object? _odd(Random random) => switch (random.nextInt(16)) {
      0 => null,
      1 => '',
      2 => 'not a number',
      3 => -1,
      4 => 0,
      5 => 1 << 31,
      6 => -(1 << 53),
      7 => 1.7976931348623157e308,
      8 => double.nan,
      9 => double.infinity,
      10 => true,
      11 => const <Object?>[],
      12 => const <String, Object?>{},
      13 => [null, 'x', 3],
      14 => '\u0000\uD800',
      _ => 255,
    };

/// Recorded publications: a small Siemens one and, where the repository carries
/// them, full Allen-Bradley ones (the public repository does not).
Map<String, Map<String, Object?>> _publications() {
  Map<Object?, Object?> read(List<int> bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map;
  final siemens =
      File('test/fixtures/tia_webapi_spike_snapshot.json').readAsBytesSync();
  final rockwell = File('test/fixtures/cip_publication_goldens.json.gz');
  return {
    'Siemens': read(siemens).cast(),
    if (rockwell.existsSync())
      for (final vector
          in read(gzip.decode(rockwell.readAsBytesSync()))['vectors'] as List)
        (vector as Map)['name'] as String: (vector['expected'] as Map).cast(),
  };
}

void main() {
  // A fixed seed: a failure repeats, and names its recording and round.
  test('no published value can stop the snapshot from being shown', () {
    for (final MapEntry(key: name, value: document)
        in _publications().entries) {
      expect(OpcUaSnapshotMapper().map(document).forest, isNotEmpty,
          reason: '$name unchanged');
      final good = (document['values'] as Map).cast<String, Object?>();
      final paths = good.keys.toList();
      final random = Random(20261228);
      for (var round = 0; round < 60; round++) {
        final values = {...good};
        final changes = 1 + random.nextInt(round.isEven ? 4 : paths.length);
        for (var i = 0; i < changes; i++) {
          final path = paths[random.nextInt(paths.length)];
          random.nextInt(8) == 0
              ? values.remove(path)
              : values[path] = _odd(random);
        }
        expect(() => OpcUaSnapshotMapper().map({...document, 'values': values}),
            returnsNormally,
            reason: '$name, round $round');
      }
    }
  });

  test('no curve record can stop the painter', () {
    const palette = CurvePalette(
        curve: Color(0xff000001),
        envelope: Color(0xff000002),
        windowPassed: Color(0xff000003),
        windowFailed: Color(0xff000004),
        frame: Color(0xff000005));
    final random = Random(20261228);
    double number() => switch (random.nextInt(8)) {
          0 => double.nan,
          1 => double.infinity,
          2 => double.negativeInfinity,
          3 => double.maxFinite,
          4 => -double.maxFinite,
          5 => 0,
          _ => random.nextDouble() * 200 - 100,
        };
    List<CurvePoint> points() => [
          for (var i = random.nextInt(12); i > 0; i--)
            CurvePoint(number(), number())
        ];
    for (var round = 0; round < 500; round++) {
      final curve = CurveFacet(loaded: true, samples: points(), windows: [
        for (var i = random.nextInt(4); i > 0; i--)
          CurveWindow(number(), number(), number(), number(),
              passed: random.nextBool())
      ], envelopes: [
        for (var i = random.nextInt(3); i > 0; i--)
          CurveEnvelope(
              upper: random.nextBool(),
              points: points(),
              cutIndex: random.nextInt(20) - 4)
      ]);
      for (final size in const [Size.zero, Size(1, 1), Size(640, 360)]) {
        final recorder = PictureRecorder();
        expect(
            () => CurvePainter(curve: curve, palette: palette)
                .paint(Canvas(recorder), size),
            returnsNormally,
            reason: 'round $round at $size');
        recorder.endRecording().dispose();
      }
    }
  });
}
