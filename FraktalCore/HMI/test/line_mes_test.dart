import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/automatic_line.dart';
import 'package:fraktal_hmi/data/line_mes.dart';
import 'package:fraktal_hmi/data/line_transport.dart';
import 'package:fraktal_hmi/domain/types.dart';

void main() {
  const uid = 'C07';
  const meter = 'Conveyor.Meter';
  const exit = 'Conveyor.LiftOut.Entry';
  const first = 'Station800.WP1';
  const second = 'Station800.WP2';
  late LineTransport transport;
  late LineMes mes;
  late String position;
  final now = DateTime.utc(2027);

  setUp(() {
    position = meter;
    transport = LineTransport({meter: uid});
    mes = LineMes(transport, clock: () => now);
  });

  DemoJob? load([String model = 'A3']) =>
      mes.load(order: 'DEMO-08', model: model, revision: 'R2', lot: 'LOT-01');

  void moveTo(String destination) {
    for (var hop = 0; hop < AutomaticLine.slots.length; hop++) {
      final grant = transport.reserve(position)!;
      expect(transport.confirmExit(grant), isTrue);
      expect(
          transport.confirmArrival(grant,
              readUid:
                  AutomaticLine.readerStops.contains(grant.to) ? uid : null),
          isTrue);
      position = grant.to;
      if (position == destination) return;
    }
    fail('Unknown slot $destination');
  }

  test('trace both batches through one fixture, with one result per operation',
      () {
    for (final recipe in AutomaticLine.recipes.entries) {
      final job = load(recipe.key)!;
      expect(load(), isNull);
      expect(mes.begin(job, first), isFalse);
      for (final wp in [
        second,
        'Station800.WP3',
        'Station800.WP4',
        'Station900.WP1',
        'Station1000.WP3'
      ]) {
        moveTo('$wp.Dock');
        expect(mes.begin(job, wp), isTrue);
        expect(mes.begin(job, wp), isFalse);
        final records = <MeasRecord>[
          if (wp == 'Station900.WP1')
            for (var i = 1; i <= recipe.value.length; i++)
              MeasRecord('Torque $i', 1.2, 1, 1.5, 1.2, 'Nm', true),
        ];
        expect(mes.finish(job, wp, Verdict.ok, records: records), isTrue);
        records.clear();
        expect(mes.finish(job, wp, Verdict.ok), isFalse);
      }
      expect(mes.unload(job), isFalse);
      moveTo(exit);
      expect(mes.unload(job), isTrue);
      expect(mes.unload(job), isFalse);
      moveTo(meter);
    }
    while (mes.deliver()) {}
    expect(mes.unloaded.map((d) => d.verdict), [Verdict.ok, Verdict.ok]);
    expect(mes.unloaded.map((d) => d.job.serial).toSet().length, 2);
    expect(mes.history.length, 30);
    expect(
        mes.history.every(
            (t) => t.job.carrier == uid && t.event.partUid == t.job.serial),
        isTrue);
    expect(
        mes.history
            .where((t) => t.records.isNotEmpty)
            .map((t) => t.records.length),
        [3, 4]);
    expect(
        mes.eventsFor('Station900').map((e) => e.sequence), [1, 2, 3, 4, 5, 6]);
  });

  test(
      'offline delivery, lost response and a repeated request preserve the NOK once',
      () {
    mes.online = false;
    expect(load(), isNull);
    mes.online = true;
    final job = load()!;
    moveTo('$first.Dock');
    expect(mes.begin(job, first), isTrue);
    mes.online = false;
    expect(mes.finish(job, first, Verdict.nok), isFalse);
    expect(mes.finish(job, first, Verdict.nok, reason: 10101), isTrue);
    expect(mes.pendingCount, 4);
    expect(mes.deliver(), isFalse);
    expect(mes.history, isEmpty);
    moveTo('$second.Dock');
    expect(mes.begin(job, second), isFalse);
    moveTo(exit);
    expect(mes.unload(job), isTrue);
    expect(mes.unloaded.single.reason, 10101);
    mes.online = true;
    expect(mes.deliver(loseAcknowledgement: true), isFalse);
    expect(mes.pendingCount, 4);
    while (mes.deliver()) {}
    expect(mes.pendingCount, 0);
    expect(mes.history.map((t) => t.event.kind), [
      HostEventKind.partReceived,
      HostEventKind.processingStarted,
      HostEventKind.processed,
      HostEventKind.nok,
    ]);
    expect(mes.history.last.event.reasonCode, 10101);
  });

  test('a full queue blocks commit and an abort cannot turn into a pass', () {
    mes = LineMes(transport, clock: () => now, capacity: 2);
    final job = load()!;
    moveTo('$first.Dock');
    expect(mes.begin(job, first), isTrue);
    expect(mes.finish(job, first, Verdict.none, aborted: true, reason: 2022),
        isFalse);
    expect(mes.deliver(), isTrue);
    expect(mes.finish(job, first, Verdict.none, aborted: true, reason: 2022),
        isTrue);
    expect(mes.eventsFor('Station800').length, 2);
    expect(
        mes.eventsFor('Station800').last.kind, HostEventKind.processingAborted);
    moveTo('Station800.WP3.Dock');
    while (mes.deliver()) {}
    expect(mes.begin(job, 'Station800.WP3'), isFalse);
    moveTo(exit);
    expect(mes.unload(job), isTrue);
    expect(mes.unloaded.single.verdict, Verdict.none);
  });
}
