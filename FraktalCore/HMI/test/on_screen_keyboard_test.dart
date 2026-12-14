// The on-screen keyboard must never take focus away from the field it feeds.
//
// Regression: every key was a plain `InkWell`, which is focusable by default.
// On a real touch panel (and in a browser) tapping a key moved focus off the
// text field, which fired `TouchTextField._focusChanged` -> `controller.hide()`
// -> the active field was detached before `insert()` could run. The operator saw
// the keyboard vanish on the first key press with nothing typed.
//
// The guard is structural — no key may be able to request focus — because the
// symptom depends on real focus traversal that a synthesized `tester.tap` does
// not fully reproduce.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fraktal_hmi/ui/on_screen_keyboard.dart';
import 'package:fraktal_hmi/ui/touch_keyboard.dart';
import 'package:fraktal_hmi/ui/touch_text_field.dart';

Future<OnScreenKeyboardController> _mount(
  WidgetTester tester,
  TextEditingController controller, {
  TextInputType? type,
}) async {
  final keyboard = OnScreenKeyboardController();
  await tester.pumpWidget(MaterialApp(
    home: KeyboardScope(
      controller: keyboard,
      child: Scaffold(
        body: Column(children: [
          TouchTextField(controller: controller, keyboardType: type),
          AnimatedBuilder(
            animation: keyboard,
            builder: (_, __) => OnScreenKeyboardPanel(controller: keyboard),
          ),
        ]),
      ),
    ),
  ));
  await tester.pump();
  await tester.tap(find.byType(TextField));
  await tester.pumpAndSettle();
  return keyboard;
}

void main() {
  testWidgets('no key can request focus (alpha pad)', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await _mount(tester, controller);

    final keys = tester.widgetList<InkWell>(find.descendant(
        of: find.byType(OnScreenKeyboardPanel),
        matching: find.byType(InkWell)));
    expect(keys, isNotEmpty, reason: 'the panel rendered no keys');
    expect(keys.where((k) => k.canRequestFocus), isEmpty,
        reason: 'a focusable key steals focus from the field and dismisses '
            'the keyboard before the character is inserted');
  });

  testWidgets('no key can request focus (numeric pad)', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await _mount(tester, controller, type: TextInputType.number);

    final keys = tester.widgetList<InkWell>(find.descendant(
        of: find.byType(OnScreenKeyboardPanel),
        matching: find.byType(InkWell)));
    expect(keys, isNotEmpty);
    expect(keys.where((k) => k.canRequestFocus), isEmpty);
  });

  testWidgets('a key press types into the field and keeps it focused',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final keyboard = await _mount(tester, controller);

    await tester.tap(find.text('Q').first);
    await tester.pumpAndSettle();
    expect(controller.text, 'Q');
    // The field must still be attached: the NEXT key press has to land too.
    expect(keyboard.hasField, isTrue,
        reason: 'the keyboard detached after one key — the field lost focus');

    await tester.tap(find.text('w').first); // shift auto-releases after one
    await tester.pumpAndSettle();
    expect(controller.text, 'Qw', reason: 'the second key press was lost');
    // Every platform: on Windows/Linux/macOS a pointer-down OUTSIDE a text
    // field unfocuses it (EditableText's tap-outside default), and the default
    // Android test platform never exercised that - so this passed while the
    // Windows panel closed on the first key and typed nothing.
  }, variant: TargetPlatformVariant.all());

  testWidgets('a focused field that is disposed detaches from the keyboard',
      (tester) async {
    // A dialog closed from its own submit key disposes the field while it
    // still has focus; it never reports losing focus, so without the detach
    // the panel kept feeding a disposed controller.
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final keyboard = await _mount(tester, controller);
    expect(keyboard.hasField, isTrue);

    await tester.pumpWidget(
        KeyboardScope(controller: keyboard, child: const SizedBox.shrink()));
    await tester.pump();
    expect(keyboard.hasField, isFalse);
  });

  testWidgets('a focused field given a new controller moves the keyboard to it',
      (tester) async {
    // didUpdateWidget runs during build. Re-attaching there synchronously
    // notified the keyboard's listeners mid-build ("setState() called during
    // build"); it must be deferred, and still land on the new controller.
    final first = TextEditingController();
    final second = TextEditingController();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final keyboard = OnScreenKeyboardController();
    final focus = FocusNode();
    addTearDown(focus.dispose);
    // Only the field's own subtree rebuilds on the swap, as in the app: the
    // keyboard panel is outside it, so marking the panel dirty from inside
    // that build is the error.
    var current = first;
    late StateSetter swap;
    await tester.pumpWidget(MaterialApp(
      home: KeyboardScope(
        controller: keyboard,
        child: Scaffold(
          body: Column(children: [
            StatefulBuilder(builder: (context, setState) {
              swap = setState;
              return TouchTextField(controller: current, focusNode: focus);
            }),
            AnimatedBuilder(
              animation: keyboard,
              builder: (_, __) => OnScreenKeyboardPanel(controller: keyboard),
            ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    expect(keyboard.hasField, isTrue);

    swap(() => current = second);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(keyboard.hasField, isTrue);

    await tester.tap(find.text('Q').first);
    await tester.pumpAndSettle();
    expect(second.text, 'Q', reason: 'the keyboard still fed the old field');
    expect(first.text, isEmpty);
  });

  testWidgets('detaching another field leaves the active one attached',
      (tester) async {
    final controller = TextEditingController();
    final other = TextEditingController();
    addTearDown(controller.dispose);
    addTearDown(other.dispose);
    final keyboard = await _mount(tester, controller);
    keyboard.detach(other);
    await tester.pump();
    expect(keyboard.hasField, isTrue);
  });

  testWidgets('backspace edits at the cursor without dismissing',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    final keyboard =
        await _mount(tester, controller, type: TextInputType.number);

    for (final digit in ['1', '2', '3']) {
      await tester.tap(find.text(digit).first);
      await tester.pumpAndSettle();
    }
    expect(controller.text, '123');
    await tester.tap(find.byIcon(Icons.backspace_outlined).first);
    await tester.pumpAndSettle();
    expect(controller.text, '12');
    expect(keyboard.hasField, isTrue);
  });

  testWidgets('a signed decimal field gets the numeric pad with a sign key',
      (tester) async {
    final controller = TextEditingController(text: '5');
    addTearDown(controller.dispose);
    await _mount(tester, controller,
        type:
            const TextInputType.numberWithOptions(signed: true, decimal: true));
    expect(find.text('±'), findsOneWidget);
    await tester.tap(find.text('±'));
    await tester.pumpAndSettle();
    expect(controller.text, '-5');
  });

  testWidgets('an on-screen key reaches onChanged and respects maxLength',
      (tester) async {
    final keyboard = OnScreenKeyboardController();
    final seen = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: KeyboardScope(
        controller: keyboard,
        child: Scaffold(
          body: Column(children: [
            TouchTextField(maxLength: 2, onChanged: seen.add),
            AnimatedBuilder(
              animation: keyboard,
              builder: (_, __) => OnScreenKeyboardPanel(controller: keyboard),
            ),
          ]),
        ),
      ),
    ));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      keyboard.insert('a');
    }
    expect(seen, ['a', 'aa']);
  });

  testWidgets('a TouchTextFormField may carry a GlobalKey', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Form(child: TouchTextFormField(key: key))),
    ));
    expect(tester.takeException(), isNull);
    expect(find.byKey(key), findsOneWidget);
  });

  test('backspace over a selection past the text end is clamped (L6)', () {
    // A controller not mounted in a field can hold a selection beyond a
    // shortened text; EditableText itself refuses that state.
    final controller = TextEditingController(text: 'abc');
    addTearDown(controller.dispose);
    final keyboard = OnScreenKeyboardController()
      ..attach(controller, TextInputType.text);
    controller.value = const TextEditingValue(
        text: 'ab', selection: TextSelection(baseOffset: 1, extentOffset: 3));
    keyboard.backspace();
    expect(controller.text, 'a');
  });
}
