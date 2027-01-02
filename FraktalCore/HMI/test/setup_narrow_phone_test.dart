// The commissioning pages on a narrow phone: every choice can be read whole,
// in every shipped language and control size.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/default_catalogs.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/ui/access_setup.dart';
import 'package:fraktal_hmi/ui/app_theme.dart';
import 'package:fraktal_hmi/ui/appearance_setup.dart';

import '../tool/screenshots/hmi_driver.dart' show loadHmiFonts;

// The last one is the narrowest screen that gets the wide arrangement.
const _widths = [320.0, 360.0, 411.0, 600.0];

Future<void> _show(WidgetTester tester, double width, String language,
    ControlScale scale, Widget page) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  final localization = LocalizationController(
      enabledLanguages: {language}, activeLanguage: language);
  addTearDown(localization.dispose);
  await tester.pumpWidget(LocalizationScope(
    controller: localization,
    child: MaterialApp(
        key: UniqueKey(), theme: themeAt(kDefaultThemeIndex, scale), home: page),
  ));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  setUpAll(loadHmiFonts);

  for (final language in shippedLanguages) {
    for (final scale in ControlScale.values) {
      testWidgets('control sizes stay on one line: $language ${scale.name}',
          (tester) async {
        for (final width in _widths) {
          await _show(
              tester,
              width,
              language,
              scale,
              AppearanceSetupScreen(
                  initialThemeIndex: kDefaultThemeIndex,
                  initialControlScale: scale,
                  onContinue: (_) {}));
          final labels = find.descendant(
              of: find.byType(SegmentedButton<ControlScale>),
              matching: find.byType(LText));
          expect(labels, findsNWidgets(3));
          for (final label in labels.evaluate()) {
            final text = tester.renderObject<RenderParagraph>(find.descendant(
                of: find.byWidget(label.widget),
                matching: find.byType(RichText)));
            expect(text.size.width,
                greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
                reason: '"${text.text.toPlainText()}" at $width');
          }
        }
      });

      testWidgets('the chosen level stays in its field: $language ${scale.name}',
          (tester) async {
        for (final width in _widths) {
          await _show(
              tester,
              width,
              language,
              scale,
              AccessSetupScreen(
                  initialThemeMinLevel: AccessLevel.none,
                  initialCloseAppMinLevel: AccessLevel.admin,
                  initialManualMinLevel: AccessLevel.none,
                  initialAlarmResetMinLevel: AccessLevel.none,
                  onContinue: (_) {}));
          for (final key in ['manual-min-level', 'close-min-level']) {
            final field = find.byKey(Key(key));
            final box = tester.getRect(field);
            final text = find.descendant(
                of: find.descendant(
                    of: field, matching: find.byType(IndexedStack)),
                matching: find.byType(RichText));
            for (final element in text.evaluate()) {
              final render = element.renderObject! as RenderParagraph;
              final at = render.localToGlobal(Offset.zero) & render.size;
              expect(box.contains(at.topLeft) && box.contains(at.bottomRight),
                  isTrue,
                  reason: '"${render.text.toPlainText()}" at $width: '
                      '$at outside $box');
              expect(render.didExceedMaxLines, isFalse);
            }
          }
        }
      });
    }
  }
}
