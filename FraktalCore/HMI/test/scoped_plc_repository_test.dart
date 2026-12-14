import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/scoped_plc_repository.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/fieldbus.dart';
import 'package:fraktal_hmi/domain/types.dart';

void main() {
  test('configured root scope filters reads and rejects writes outside it',
      () async {
    final scoped = ScopedPlcRepository(
      SimRepository(),
      allowedRoots: const ['StationA'],
      configured: true,
    );
    addTearDown(scoped.dispose);

    final roots = await scoped.forest().firstWhere((items) => items.isNotEmpty);
    expect(roots.map((root) => root.path), ['StationA']);

    final bus = await scoped.fieldbus().firstWhere((items) => items.isNotEmpty);
    final channelPaths = <String>[];
    void walk(List<BusNode> nodes) {
      for (final node in nodes) {
        channelPaths.addAll(node.channels.map((channel) => channel.path));
        walk(node.children);
      }
    }

    walk(bus);
    expect(channelPaths, isNotEmpty);
    expect(channelPaths.every((path) => path.startsWith('StationA.')), isTrue);
    expect(await scoped.start('ConveyorB'), isFalse);
    expect((await scoped.releaseReportStart('ConveyorB')).released, isFalse);
    expect(await scoped.login('ConveyorB', 'admin1', '2468'), isFalse);
  });

  test('forcing uses the channel ModulePath owner and manual-mode gate',
      () async {
    final scoped = ScopedPlcRepository(
      SimRepository(),
      allowedRoots: const ['StationA'],
      configured: true,
    );
    addTearDown(scoped.dispose);

    final bus = await scoped.fieldbus().firstWhere((items) => items.isNotEmpty);
    IoChannel? output;
    IoChannel? readOnlyOutput;
    void walk(List<BusNode> nodes) {
      for (final node in nodes) {
        for (final channel in node.channels) {
          if (output == null &&
              channel.dir == ChannelDir.output &&
              channel.forceable) {
            output = channel;
          }
          if (readOnlyOutput == null &&
              channel.dir == ChannelDir.output &&
              !channel.forceable) {
            readOnlyOutput = channel;
          }
        }
        walk(node.children);
      }
    }

    walk(bus);
    expect(output, isNotNull);
    expect(readOnlyOutput, isNotNull);
    expect(output!.modulePath, startsWith('StationA'));
    expect(await scoped.login('StationA', 'tech1', '4711'), isTrue);
    expect(await scoped.forceChannel('StationA', output!.path, force: true),
        isFalse,
        reason: 'AUTO mode must not permit channel forcing');
    expect(await scoped.setMode('StationA', UnitMode.manual), isTrue);
    expect(await scoped.forceChannel('StationA', output!.path, force: true),
        isTrue);
    expect(
        await scoped.forceChannel('StationA', readOnlyOutput!.path,
            force: true),
        isFalse,
        reason: 'output direction alone must not grant force capability');
    expect(
        await scoped.forceChannel('StationA', 'StationA.Unknown.Output',
            force: true),
        isFalse);
  });

  test('streams requested just before dispose publish nothing after it (M19)',
      () async {
    final scoped = ScopedPlcRepository(
      SimRepository(),
      allowedRoots: const ['StationA'],
      configured: true,
    );
    // Each call schedules a publish; disposing before the microtasks run
    // used to add to closed controllers and throw StateError.
    scoped.forest();
    scoped.fieldbus();
    scoped.linkState();
    scoped.dispose();
    await Future<void>.delayed(Duration.zero);
  });
  test(
      'hold presses are scoped but releases and detail deactivation survive scope changes',
      () async {
    final source = _ScopeRecordingRepository();
    final scoped = ScopedPlcRepository(
      source,
      allowedRoots: const ['StationA'],
      configured: true,
    );
    addTearDown(scoped.dispose);

    expect(await scoped.manualHeld('StationA', 'ConveyorB.Clamp', 11, true),
        isFalse);
    expect(source.manualHolds, isEmpty);
    expect(await scoped.manualHeld('StationA', 'StationA.Clamp', 11, true),
        isTrue);
    await scoped.setHoldRun('StationA', true);
    scoped.setModuleDetailActive('StationA', true, containers: {'History'});

    scoped.setScope(['ConveyorB']);
    await scoped.setHoldRun('StationA', false);
    expect(await scoped.manualHeld('StationA', 'StationA.Clamp', 11, false),
        isTrue);
    scoped.setModuleDetailActive('StationA', true);
    scoped.setModuleDetailActive('StationA', false);

    expect(source.holdRuns, [('StationA', true), ('StationA', false)]);
    expect(source.manualHolds, [
      ('StationA', 'StationA.Clamp', 11, true),
      ('StationA', 'StationA.Clamp', 11, false),
    ]);
    expect(source.detailActivations, [('StationA', true), ('StationA', false)]);
  });

  test('simulation honours a manual release after permission loss', () async {
    final repository = SimRepository();
    addTearDown(repository.dispose);
    await repository.logout('StationA');
    expect(await repository.manualHeld('StationA', 'StationA.Ram', 11, false),
        isTrue);
  });

  test('simulation honours a hold-to-run release after permission loss',
      () async {
    final repository = SimRepository();
    addTearDown(repository.dispose);
    // The demo's own seeded operator account.
    expect(await repository.login('StationA', 'op1', '1111'), isTrue);
    await repository.setHoldRun('StationA', true);
    expect(repository.holdRunLatched('StationA'), isTrue);

    await repository.logout('StationA');
    await repository.setHoldRun('StationA', false);

    expect(repository.holdRunLatched('StationA'), isFalse);
  });
}

class _ScopeRecordingRepository extends SimRepository {
  final holdRuns = <(String, bool)>[];
  final manualHolds = <(String, String, int, bool)>[];
  final detailActivations = <(String, bool)>[];

  @override
  Future<void> setHoldRun(String unitPath, bool held) async {
    holdRuns.add((unitPath, held));
  }

  @override
  Future<bool> manualHeld(
      String unitPath, String targetPath, int value, bool held) async {
    manualHolds.add((unitPath, targetPath, value, held));
    return true;
  }

  @override
  void setModuleDetailActive(String rootPath, bool active,
      {Set<String>? containers}) {
    detailActivations.add((rootPath, active));
  }
}
