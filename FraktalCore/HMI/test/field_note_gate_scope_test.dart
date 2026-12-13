// A note on one commissioning gate stays on that gate: every gate is its own
// event under reason 2030 on the same module (Core §7.5).
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';

AlarmEvent event(String description, int reason) => AlarmEvent(
      severity: Severity.low,
      description: description,
      sourcePath: 'ConveyorB',
      resetClass: ResetClass.autoReset,
      state: AlarmState.active,
      comeAt: DateTime.utc(2026, 12, 9),
      reasonCode: reason,
    );

void main() {
  test('two gates on one module get two note keys; other faults keep theirs',
      () {
    final sim = event('std.engineering.gate.useSimulation', 2030);
    final force = event('std.engineering.gate.outputForcing', 2030);
    String key(AlarmEvent e) =>
        FieldNoteScope.faultInstance(e.sourcePath, e.reasonCode,
                faultNoteDetail(e))
            .key;
    expect(key(sim), isNot(key(force)));
    expect(key(sim), 'fault:2030@ConveyorB#std.engineering.gate.useSimulation');
    // An ordinary fault is one event per reason and module: unchanged key,
    // so notes written by earlier builds are still found.
    final jam = event('project.reason.cartonJam', 10101);
    expect(faultNoteDetail(jam), isEmpty);
    expect(key(jam), 'fault:10101@ConveyorB');
  });

  test('a key with a detail reads back; a stray # is refused', () {
    final scope = FieldNoteScope.faultInstance('ConveyorB', 2030, 'gate.a');
    final back = FieldNoteScope.fromJson(
        {'kind': scope.kind.name, 'key': scope.key});
    expect(back?.key, scope.key);
    final type = FieldNoteScope.faultType('project.moduleType.x', 2030, 'g');
    expect(
        FieldNoteScope.fromJson({'kind': type.kind.name, 'key': type.key})?.key,
        type.key);
    expect(() => FieldNoteScope.faultInstance('A#B', 2030), throwsArgumentError);
    expect(() => FieldNoteScope.faultInstance('A', 2030, 'x#y'),
        throwsArgumentError);
    expect(
        FieldNoteScope.fromJson({'kind': 'faultInstance', 'key': 'fault:1@A#'}),
        isNull);
  });
}
