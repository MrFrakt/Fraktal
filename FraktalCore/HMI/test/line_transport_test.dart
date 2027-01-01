import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/automatic_line.dart';
import 'package:fraktal_hmi/data/line_transport.dart';

void main() {
  const meter = 'Conveyor.Meter';
  const wp1 = 'Station800.WP1.Dock';
  const wp2 = 'Station800.WP2.Dock';

  test('two carriers cannot overtake or release on stale feedback', () {
    final line = LineTransport({wp1: 'C07', meter: 'C08'});
    expect(line.reserve(meter), isNull);
    final first = line.reserve(wp1)!;
    expect(first.to, wp2);
    expect(line.reserve(wp1), first);
    expect(line.occupant(wp1), 'C07');
    expect(line.confirmArrival(first, readUid: 'C07'), isFalse);
    expect(line.cancel(first), isTrue);
    final retry = line.reserve(wp1)!;
    expect(line.confirmExit(first), isFalse);
    expect(line.confirmExit(retry), isTrue);
    expect(line.confirmExit(retry), isFalse);
    expect(line.cancel(retry), isFalse);
    final second = line.reserve(meter)!;
    expect(line.confirmExit(second), isTrue);
    expect(line.confirmArrival(second, readUid: 'C08'), isTrue);
    expect(line.confirmArrival(retry), isFalse);
    expect(line.confirmArrival(retry, readUid: 'C08'), isFalse);
    expect(line.travelling, [retry]);
    expect(line.available(wp2), isFalse);
    expect(line.reserve(wp1), isNull);
    expect(line.confirmArrival(retry, readUid: 'C07'), isTrue);
    expect(line.confirmArrival(retry, readUid: 'C07'), isFalse);
    expect(line.travelling, isEmpty);
    expect(line.occupant(wp1), 'C08');
    expect(line.occupant(wp2), 'C07');
  });

  test('reject unknown positions, duplicate UIDs and a full loop', () {
    expect(AutomaticLine.slots.length, 14);
    expect(() => LineTransport({'Missing': 'C01'}), throwsArgumentError);
    expect(() => LineTransport({wp1: 'C01', wp2: 'C01'}), throwsArgumentError);
    expect(
        () =>
            LineTransport({for (final slot in AutomaticLine.slots) slot: slot}),
        throwsArgumentError);
  });

  test('circulation preserves each pill at nominal and maximum occupancy', () {
    final route = AutomaticLine.slots;
    for (final count in [1, 4, 8, 13]) {
      final uids = [for (var i = 0; i < count; i++) 'C$i'];
      final line =
          LineTransport({for (var i = 0; i < count; i++) route[i]: uids[i]});
      final returns = <String>{};
      for (var tick = 0; tick < route.length * count; tick++) {
        final grants =
            route.map(line.reserve).whereType<CarrierTransfer>().toList();
        expect(grants, isNotEmpty);
        for (final grant in grants) {
          expect(line.confirmExit(grant), isTrue);
          expect(
              line.confirmArrival(grant,
                  readUid: grant.to.endsWith('.Dock') ? grant.uid : null),
              isTrue);
          if (grant.to == route.first) returns.add(grant.uid);
        }
        expect(route.map(line.occupant).whereType<String>(),
            unorderedEquals(uids));
      }
      expect(returns, unorderedEquals(uids));
    }
  });
}
