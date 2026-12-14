import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/module_layout.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/ui/language_settings.dart';
import 'package:fraktal_hmi/ui/module_layout_editor.dart';

Widget _app(LocalizationController localization, Widget child) =>
    LocalizationScope(
        controller: localization, child: MaterialApp(home: child));

LocalizationController _english() =>
    LocalizationController(enabledLanguages: {'en'}, activeLanguage: 'en');

void main() {
  testWidgets('unchecking the active first language keeps the form valid (H30)',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final localization = _english();
    await tester.pumpWidget(_app(
        localization,
        FirstLanguageSelection(
          controller: localization,
          initialEnabled: const {'en', 'es'},
          initialActive: 'es',
          onContinue: (_, __) {},
        )));
    await tester.tap(find.text('es'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
        tester
            .widget<DropdownButton<String>>(find.byType(DropdownButton<String>))
            .value,
        'en');
  });

  group('layout editor numbers (H31)', () {
    const node = ModuleNode(
      path: 'Press.Guard',
      name: 'Guard',
      type: ModuleType.equipmentModule,
      publishedValues: {'OutImm/Pressure': 1.0},
    );
    // A layout written before the check, carrying a non-finite constant.
    const level = ModuleControlDefinition(
      id: 'p1',
      kind: ModuleControlKind.shape,
      label: 'Pressure',
      bindings: ['OutImm/Pressure'],
      rules: [
        ModuleStateRule(
            bindingIndex: 0,
            compare: ModuleCompare.above,
            constant: double.infinity,
            token: ModuleStateToken.error),
      ],
      placement: ModulePlacement(x: 0.1, y: 0.2, width: 0.2, height: 0.4),
    );

    Future<ModuleControlDefinition? Function()> open(
        WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      ModuleControlDefinition? result;
      await tester.pumpWidget(_app(
          _english(),
          Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () async {
                  result = await showModuleControlEditor(context,
                      node: node, existing: level);
                },
                child: const Text('Open editor'),
              ),
            ),
          )));
      await tester.tap(find.text('Open editor'));
      await tester.pumpAndSettle();
      return () => result;
    }

    testWidgets('a stored infinity opens as 0 instead of throwing',
        (tester) async {
      await open(tester);
      expect(tester.takeException(), isNull);
      expect(find.widgetWithText(TextFormField, '0'), findsWidgets);
    });

    testWidgets('NaN is refused as a rule constant', (tester) async {
      final result = await open(tester);
      final constant = find.widgetWithText(TextFormField, 'Value');
      await tester.enterText(constant, 'NaN');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result(), isNull, reason: 'the editor stays open');
    });
  });
}
