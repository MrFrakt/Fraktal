import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/localization/catalog_csv.dart';
import 'package:fraktal_hmi/localization/catalog_store.dart';
import 'package:fraktal_hmi/localization/default_catalogs.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/ui/language_settings.dart';

/// Every shipped language carries every operator text. Without this check a new
/// key reads in English on a Spanish panel and nothing says so.
void main() {
  // A language is named in its own language, and an empty text needs none.
  bool needsNoTranslation(MapEntry<String, String> e) =>
      e.key.startsWith('std.languageName.') || e.value.isEmpty;

  final placeholder = RegExp(r'\{[^{}]+\}');
  List<String?> placeholders(String text) =>
      placeholder.allMatches(text).map((m) => m[0]).toList()..sort();

  for (final (name, english, spanish) in [
    ('standard', standardEnglish, standardSpanish),
    ('project', projectEnglish, projectSpanish),
  ]) {
    test('the $name Spanish catalog has a text for every key', () {
      expect([
        for (final e in english.entries)
          if (!needsNoTranslation(e) && (spanish[e.key] ?? '').isEmpty) e.key,
      ], isEmpty);
    });

    test('the $name Spanish catalog has no key without an English text', () {
      expect(spanish.keys.where((k) => !english.containsKey(k)), isEmpty);
    });

    test('the $name Spanish texts keep the placeholders', () {
      expect([
        for (final e in spanish.entries)
          if (english[e.key] case final source?
              when placeholders(source).join() != placeholders(e.value).join())
            e.key,
      ], isEmpty);
    });
  }

  test('no text carries a letter that was lost when its file was saved', () {
    final lost = RegExp(r'[A-Za-zÀ-ÿ0-9]\?[a-z0-9]|\uFFFD');
    expect([
      for (final texts in [
        standardEnglish,
        standardSpanish,
        projectEnglish,
        projectSpanish,
      ])
        for (final e in texts.entries)
          if (lost.hasMatch(e.value)) '${e.key}: ${e.value}',
    ], isEmpty);
  });

  test('a site text stored under its English sentence still applies', () async {
    final controller = LocalizationController(
        store: MemoryCatalogStore(), enabledLanguages: {'es'}, activeLanguage: 'es');
    final sentence = controller.resolve('std.mode.select');
    // FNV-1a of 'Select mode', the key an export gave the sentence itself.
    var hash = 0x811c9dc5;
    for (final code in 'Select mode'.codeUnits) {
      hash = ((hash ^ code) * 0x01000193) & 0xffffffff;
    }
    await controller.importCsv(
      CatalogScope.standard,
      'es',
      CatalogCsv.encode(scope: CatalogScope.standard, locale: 'es', values: {
        'std.auto.${hash.toRadixString(16).padLeft(8, '0')}': 'Elegir modo',
      }),
    );
    expect(sentence, 'Seleccionar modo');
    expect(controller.resolve('std.mode.select'), 'Elegir modo');
  });

  test('a language without texts is offered only after a catalog import',
      () async {
    final store = MemoryCatalogStore();
    final controller = LocalizationController(store: store)
      ..configure(enabled: ['es', 'de'], active: 'de');
    expect(controller.enabledLanguages, {'es'});
    expect(controller.activeLanguage, 'es');

    await controller.importCsv(
      CatalogScope.standard,
      'de',
      CatalogCsv.encode(
        scope: CatalogScope.standard,
        locale: 'de',
        values: const {'std.common.save': 'Speichern'},
      ),
    );
    expect(controller.enabledLanguages, {'es', 'de'});
    controller.setActiveLanguage('de');
    expect(controller.resolve('std.common.save'), 'Speichern');

    // The next start finds the catalog again without the choice being saved.
    final restarted = LocalizationController(store: store);
    await restarted.load();
    restarted.configure(enabled: ['es'], active: 'de');
    expect(restarted.activeLanguage, 'de');
  });

  LocalizationController withGerman() => LocalizationController(
      store: MemoryCatalogStore(), enabledLanguages: {'es'}, activeLanguage: 'es');
  Future<void> importGerman(LocalizationController controller) =>
      controller.importCsv(
        CatalogScope.standard,
        'de',
        CatalogCsv.encode(
          scope: CatalogScope.standard,
          locale: 'de',
          values: const {'std.common.save': 'Speichern'},
        ),
      );

  test('removing the catalog of the active language switches to another one',
      () async {
    final controller = withGerman();
    await importGerman(controller);
    controller.setActiveLanguage('de');
    await controller.importPortableOverrides(
        const {'schemaVersion': 1, 'standard': {}, 'project': {}});
    expect(controller.activeLanguage, 'es');
  });

  testWidgets('an imported language is shown as chosen and cannot be unchecked',
      (tester) async {
    final controller = withGerman();
    await importGerman(controller);
    await tester.pumpWidget(LocalizationScope(
      controller: controller,
      child: MaterialApp(
        home: FirstLanguageSelection(
          controller: controller,
          initialEnabled: const {'es'},
          initialActive: 'es',
          onContinue: (_, __) {},
        ),
      ),
    ));
    final german = tester
        .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
        .singleWhere((tile) => (tile.subtitle! as LText).data == 'de');
    expect(german.value, isTrue);
    expect(german.onChanged, isNull);
  });
}
