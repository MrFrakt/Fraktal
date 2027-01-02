// flutter test tool/screenshots/automatic_line_test.dart
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'hmi_driver.dart';

void main() {
  setUpAll(loadHmiFonts);
  testWidgets('Capture automatic line and operator recovery', (tester) async {
    final sim = LineRepository(epoch: demoEpoch);
    final d = HmiDriver(
        tester,
        Directory(
            Platform.environment['FRAKTAL_SHOT_DIR'] ?? 'build/line-shots'),
        pixelRatio: 1);
    try {
      await d.boot(repository: sim);
      await d.overview();
      await d.capture('overview');
      for (final theme in [
        'processGreyDark',
        'midnightConsole',
        'neonCyan',
        'glassMidnight',
        'aetherBlueprint',
        'ivoryTeal',
        'highContrastDark'
      ]) {
        await d.setTheme(theme);
        await d.capture('theme-$theme');
      }
      await d.setTheme('processGrey');
      await d.login('tech1');
      await d.open('Station800', tab: 'overview');
      await d.tapText('MES trace history');
      await d.settle();
      await d.capture('station-overview');
      await d.open('Station900', tab: 'statistics');
      await d.capture('cycle-analysis');
      await d.open('Station900.WP1.Fasten.AxisX', tab: 'overview');
      await d.capture('custom-view');
      await d.open('Station800.WP3.Dock.Reader', tab: 'overview');
      await d.capture('guidance');
      await d.fieldbus();
      await d.capture('fieldbus');
      await d.overview();
      await d.open('Station1000', tab: 'sequence');
      await d.capture('station-sequence');
      sim.scenario('jam');
      await d.until('clamp obstruction', () => sim.line.jammed);
      final wp = sim.line.faultTarget!.replaceAll('.Dock', '');
      await d.open('Station1000', tab: 'sequence');
      final row = find.text('N${wp.substring(wp.length - 1)}030');
      await tester.dragUntilVisible(
          row, find.byType(ListView).last, const Offset(0, -200));
      await Scrollable.ensureVisible(row.evaluate().single, alignment: 0.4);
      await d.advance(const Duration(milliseconds: 1200));
      await d.capture('stall-pending');
      await d.until('timeout', () => sim.line.fault != null);
      await d.capture('sequence-fault');
      await d.open(sim.line.fault!, tab: 'overview');
      await d.capture('alarm-path');
      await d.open('Station1000', tab: 'overview');
      await d.app.showReleaseReportStart('Station1000');
      await d.settle();
      await d.capture('release-why');
      d.app.clearRelease();
      sim.scenario('clear');
      await sim.operatorReset('Station1000');
      await sim.setMode('Station1000', UnitMode.manual);
      await d.settle();
      await d.open('$wp.Chamber.Clamp', tab: 'overview');
      expect(find.text('Unit not in MANUAL'), findsNothing);
      await d.capture('manual');
      await d.tapText('To Work');
      await d.settle();
      expect(d.node('$wp.Chamber.Clamp').publishedValues['OutImm/InWork'], isTrue);
    } finally {
      await d.dispose();
    }
  });
}
