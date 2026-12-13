// While the in-app keyboard serves a field, the platform's own soft keyboard
// must stay down. On Android the field asked for a text keyboard, so the system
// keyboard opened about a second after the in-app one and pushed the login
// dialog up (reported on a tablet, 2026-12-08).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fraktal_hmi/ui/on_screen_keyboard.dart';
import 'package:fraktal_hmi/ui/touch_text_field.dart';

TextInputType? _requested(WidgetTester tester, Type type) => type == TextField
    ? tester.widget<TextField>(find.byType(TextField)).keyboardType
    : tester
        .widget<TextField>(find.descendant(
            of: find.byType(TextFormField), matching: find.byType(TextField)))
        .keyboardType;

void main() {
  for (final type in [TextField, TextFormField]) {
    testWidgets('$type asks for no platform keyboard while the in-app one is on',
        (tester) async {
      final keyboard = OnScreenKeyboardController();
      addTearDown(keyboard.dispose);
      await tester.pumpWidget(MaterialApp(
        home: KeyboardScope(
          controller: keyboard,
          child: Scaffold(
            body: type == TextField
                ? const TouchTextField(keyboardType: TextInputType.number)
                : const TouchTextFormField(keyboardType: TextInputType.number),
          ),
        ),
      ));

      expect(keyboard.enabled, isTrue);
      expect(_requested(tester, type), TextInputType.none);

      // Switched off in settings, the field asks for its own keyboard again.
      keyboard.setEnabled(false);
      await tester.pump();
      expect(_requested(tester, type), TextInputType.number);

      keyboard.setEnabled(true);
      await tester.pump();
      expect(_requested(tester, type), TextInputType.none);
    });
  }

  testWidgets('a field outside any keyboard scope keeps its own keyboard type',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
          body: TouchTextField(keyboardType: TextInputType.emailAddress)),
    ));
    expect(_requested(tester, TextField), TextInputType.emailAddress);
  });
}
