import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/line_engine.dart';
import 'package:fraktal_hmi/domain/types.dart';

void main() {
  test('a lost receipt is retried without duplicating the host event', () {
    final line = LineEngine(epoch: DateTime.utc(2027))..loseAck = true;
    for (var i = 0; i < 200; i++) {
      line.scan();
    }
    final events = line.mes.history;
    expect(events, isNotEmpty);
    expect(line.loseAck, isFalse);
    expect(
        events
            .map((tx) =>
                (tx.event.stationPath.split('.').first, tx.event.sequence))
            .toSet()
            .length,
        events.length);
  });
  for (final model in ['A3', 'B4']) {
    test('$model circulates 1,000 jobs without duplicating a process', () {
      final line = LineEngine(epoch: DateTime.utc(2027), model: model);
      int peak = 0;
      for (var i = 0;
          i < 110000 && (line.completed['Conveyor'] ?? 0) < 1000;
          i++) {
        line.scan();
        if (i % 50 == 0) {
          expect((line.frame(trace: false)['cars'] as Map).length, 8);
          final active = line.stops.values
              .where((s) => s.role == 'leakPosition' && s.chain.running)
              .length;
          if (active > peak) peak = active;
        }
      }
      expect(line.completed['Conveyor'], 1000);
      expect(peak, 3);
      final j = line.mes.unloaded.last.job;
      expect(line.results(j.serial).length, model == 'A3' ? 10 : 12);
      expect(
          line.mes.history
              .where(
                  (t) => t.job == j && t.event.kind == HostEventKind.processed)
              .length,
          5);
    });
  }
  test('interruptions retain custody, reset and drain into the next model', () {
    final l = LineEngine(epoch: DateTime.utc(2027))..armed = true;
    void run(int n) {
      for (var i = 0; i < n; i++) {
        l.scan();
      }
    }

    run(500);
    expect(l.fault, isNotNull);
    expect(l.reset(), isFalse);
    l.clearObstruction();
    expect(l.reset(), isTrue);
    l.rejectNext = true;
    l.missRead = true;
    run(550);
    expect(l.rejects['Conveyor'], 1);
    l.mes.online = false;
    run(400);
    expect(l.mes.pendingCount, greaterThan(0));
    l.mes.online = true;
    l.requestedModel = 'B4';
    run(1400);
    expect(l.model, 'B4');
    expect(l.mes.unloaded.last.job.model, 'B4');
  });
}
