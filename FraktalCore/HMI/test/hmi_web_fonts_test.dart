// The fonts of the Web HMI, in a real browser:
//   flutter test --platform chrome test/hmi_web_fonts_test.dart
// Where that never loads (Windows, P0A_DEPENDENCY_REVIEW), build it as a page
// and read the results in the browser's console:
//   flutter build web --profile --no-web-resources-cdn -t test/hmi_web_fonts_test.dart
// The VM suite skips it.
@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/ui/app_theme.dart';

double _width(String text, TextStyle style) => (TextPainter(
        text: TextSpan(text: text, style: style.copyWith(fontSize: 20)),
        textDirection: TextDirection.ltr)
      ..layout())
    .width;

void main() {
  // A browser build has only the fonts it brings. A family that is not among
  // them, such as Windows' Segoe UI, falls back to Roboto without a word.
  test('fixed-width text has a fixed width', () {
    const style = TextStyle(fontFamily: kMonoFont);
    expect(_width('iiiiiiiiii', style), closeTo(_width('WWWWWWWWWW', style), 0.1));
  });

  test('every theme shows its text in a font that the build brings', () {
    const text = 'The quick brown fox 0123456789';
    final roboto = _width(text, const TextStyle(fontFamily: 'Roboto'));
    final mono = _width(text, const TextStyle(fontFamily: kMonoFont));
    expect(mono, greaterThan(roboto + 1));
    for (final spec in kThemes) {
      final style = spec
          .toThemeData()
          .textTheme
          .bodyMedium!
          .copyWith(letterSpacing: 0, fontWeight: FontWeight.w400);
      expect(_width(text, style),
          closeTo((spec.surfaces?.luminous ?? false) ? mono : roboto, 0.1),
          reason: spec.nameKey);
      expect(style.fontFamilyFallback, contains('FraktalSymbols'),
          reason: spec.nameKey);
    }
  });
}
