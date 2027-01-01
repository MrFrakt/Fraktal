import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_sequence.dart';

void main() {
  const tick = Duration(milliseconds: 250);
  const steps = [
    SimStepDef(10, 'read'),
    SimStepDef(20, 'process'),
    SimStepDef(30, 'release'),
  ];

  test('a retry keeps both visits and a transit pass skips processing', () {
    var retry = true;
    var hold = true;
    final chain = SimChain(
      steps: steps,
      duration: (_, __) => tick,
      holds: (_) => hold,
      nextStep: (step, cycle) {
        if (step.stepNo != 10) return null;
        if (cycle == 1) return 30;
        if (!retry) return null;
        retry = false;
        return 10;
      },
    )..restart();

    chain.advance(tick);
    expect(retry, isTrue);
    hold = false;
    chain.advance(tick);
    expect(chain.currentStep!.stepNo, 10);
    chain.advance(tick);
    chain.advance(tick);
    expect(chain.advance(tick), isTrue);
    final first = chain.lastProfile!;
    expect(first.steps.map((s) => s.stepNo), [10, 10, 20, 30]);
    expect(first.total, tick * 5);
    expect(chain.stats.first.avg, const Duration(milliseconds: 375));
    chain.advance(tick);
    expect(chain.currentStep!.stepNo, 30);
    expect(chain.advance(tick, stopAtCycleEnd: true), isTrue);
    expect(chain.running, isFalse);
    expect(chain.lastProfile!.steps.map((s) => s.stepNo), [10, 30]);
    expect(chain.lastProfile!.total, tick * 2);
    expect(first.steps.length, 4);
  });

  test('an invalid jump cannot commit work or silently advance', () {
    var calls = 0;
    final chain = SimChain(
      steps: steps,
      duration: (_, __) => tick,
      nextStep: (_, __) => 99,
      onComplete: (_, __, ___) => calls++,
    )..restart();
    expect(() => chain.advance(tick), throwsStateError);
    expect(chain.currentStep!.stepNo, 10);
    expect(calls, 0);
    expect(chain.history, isEmpty);
    expect(
        () => SimChain(
            steps: [steps.first, steps.first], duration: (_, __) => tick),
        throwsArgumentError);
  });

  test('a scripted retry loop cannot grow the trace indefinitely', () {
    final chain = SimChain(
      steps: steps,
      duration: (_, __) => tick,
      nextStep: (_, __) => 10,
    )..restart();
    for (var i = 0; i < SimChain.maxCycleVisits; i++) {
      expect(chain.advance(tick), isFalse);
    }
    expect(() => chain.advance(tick), throwsStateError);
    chain.restart();
    expect(chain.advance(tick), isFalse);
  });
}
