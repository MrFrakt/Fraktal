// The top bar shows the Fraktal logo until a site names its panel through the
// language catalog (std.app.title), which then also names the window.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/main.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/app_theme.dart';
import 'package:fraktal_hmi/ui/fraktal_logo.dart';

Map<String, Object?> _titleOverride(String text) => {
      'schemaVersion': 1,
      'standard': {
        'en': {'std.app.title': text},
      },
      'project': <String, Object?>{},
    };

Future<AppState> _pumpShell(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final app = AppState(SimRepository());
  app.localization.configure(enabled: const ['en'], active: 'en');
  await tester.pumpWidget(FraktalHmiApp(app: app));
  await tester.pump(const Duration(seconds: 2));
  return app;
}

void main() {
  test('the wordmark is the brand outline: FRAKTAL from x 52 to 203.73', () {
    final bounds = FraktalLogoPainter.wordmarkPath.getBounds();
    expect(bounds.left, closeTo(52, 0.01));
    expect(bounds.top, closeTo(4, 0.01));
    expect(bounds.right, closeTo(203.73, 0.01));
    expect(bounds.bottom, closeTo(28, 0.01));
  });

  test('an SVG command the artwork does not use is refused, not skipped', () {
    expect(() => parseSvgPath('M0 0C1 1 2 2 3 3'), throwsFormatException);
    expect(() => parseSvgPath('M0 0l1 1'), throwsFormatException);
  });

  testWidgets('the top bar shows the Fraktal logo, labelled with the app title',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await _pumpShell(tester);
    final title = find.byKey(const Key('shell-title'));
    expect(
        find.descendant(of: title, matching: find.byType(FraktalLogo)),
        findsOneWidget);
    expect(find.bySemanticsLabel('Fraktal HMI'), findsOneWidget);
    expect(tester.takeException(), isNull);
    semantics.dispose();
    app.dispose();
  });

  // A phone in portrait at the largest preset is where the bar is tightest: the
  // logo scales down beside the actions instead of overflowing them.
  for (final scale in ControlScale.values) {
    testWidgets('the logo fits a 390 px wide bar (${scale.name})',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppState(SimRepository());
      app.controlScale = scale;
      await tester.pumpWidget(FraktalHmiApp(app: app));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      final logo = tester.getRect(find.byType(FraktalLogo));
      expect(logo.width, greaterThan(0));
      expect(logo.right, lessThanOrEqualTo(390));
      app.dispose();
    });
  }

  testWidgets('a site title from the catalog replaces the logo and names the '
      'window', (tester) async {
    final app = await _pumpShell(tester);
    await app.localization
        .importPortableOverrides(_titleOverride('Press line 3'));
    await tester.pump();
    final title = find.byKey(const Key('shell-title'));
    expect(find.descendant(of: title, matching: find.text('Press line 3')),
        findsOneWidget);
    expect(find.byType(FraktalLogo), findsNothing);
    expect(tester.widget<MaterialApp>(find.byType(MaterialApp)).title,
        'Press line 3');
    app.dispose();
  });

  testWidgets('a catalog row that repeats the shipped title keeps the logo',
      (tester) async {
    final app = await _pumpShell(tester);
    await app.localization
        .importPortableOverrides(_titleOverride('Fraktal HMI'));
    await tester.pump();
    expect(app.localization.isCustomized('std.app.title'), isFalse);
    expect(find.byType(FraktalLogo), findsOneWidget);
    app.dispose();
  });
}
