import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/localization/catalog_csv.dart';
import 'package:fraktal_hmi/localization/catalog_store.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';

void main() {
  test('CSV round-trips quotes, commas, and newlines', () {
    final csv = CatalogCsv.encode(
      scope: CatalogScope.project,
      locale: 'es',
      values: const {
        'project.test.message': 'Una línea, "dos"\ny tres',
      },
    );
    expect(
      CatalogCsv.decode(csv,
          expectedScope: CatalogScope.project, expectedLocale: 'es'),
      {'project.test.message': 'Una línea, "dos"\ny tres'},
    );
  });

  test('standard and project overrides persist independently', () async {
    final store = MemoryCatalogStore();
    final first = LocalizationController(
      store: store,
      enabledLanguages: {'es'},
      activeLanguage: 'es',
    );
    await first.importCsv(
      CatalogScope.standard,
      'es',
      CatalogCsv.encode(
        scope: CatalogScope.standard,
        locale: 'es',
        values: const {'std.common.save': 'Confirmar estándar'},
      ),
    );
    expect(first.resolve('std.common.save'), 'Confirmar estándar');
    await first.importCsv(
      CatalogScope.project,
      'es',
      CatalogCsv.encode(
        scope: CatalogScope.project,
        locale: 'es',
        values: const {'project.module.StationA.name': 'Estación A'},
      ),
    );
    expect(first.resolve('project.module.StationA.name'), 'Estación A');

    final restored = LocalizationController(
      store: store,
      enabledLanguages: {'es'},
      activeLanguage: 'es',
    );
    await restored.load();
    expect(restored.resolve('std.common.save'), 'Confirmar estándar');
    expect(restored.resolve('project.module.StationA.name'), 'Estación A');
  });

  test('the standard export imports again unchanged (C12, H12)', () async {
    final controller = LocalizationController(
      enabledLanguages: {'es'},
      activeLanguage: 'es',
    );
    // A site override for a key the HMI does not ship must survive too.
    await controller.importCsv(
      CatalogScope.standard,
      'es',
      CatalogCsv.encode(
        scope: CatalogScope.standard,
        locale: 'es',
        values: const {'std.site.extra': 'Extra del sitio'},
      ),
    );
    for (final language in ['en', 'es']) {
      for (final scope in CatalogScope.values) {
        final before = controller.exportValues(scope, language);
        await controller.importCsv(
            scope, language, controller.exportCsv(scope, language));
        expect(controller.exportValues(scope, language), before);
      }
    }
    expect(controller.exportValues(CatalogScope.standard, 'es'),
        containsPair('std.site.extra', 'Extra del sitio'));
    expect(controller.exportValues(CatalogScope.standard, 'es').keys,
        contains('fraktal.command.timeout'));
  });

  test('a literal is not remembered in the standard export (M24)', () {
    final controller = LocalizationController(
      enabledLanguages: {'en'},
      activeLanguage: 'en',
    );
    final before = controller.exportValues(CatalogScope.standard, 'en').length;
    for (var i = 0; i < 50; i++) {
      expect(controller.resolve('Elapsed $i ms'), 'Elapsed $i ms');
    }
    expect(controller.exportValues(CatalogScope.standard, 'en').length, before);
  });

  test(
      'CSV keeps CR inside quotes, accepts a BOM and bare CR, and refuses '
      'a short row (M21)', () {
    const header = 'schemaVersion,scope,locale,key,value';
    expect(
      CatalogCsv.decode(
          '\ufeff$header\r1,project,en,project.a,"x\r\ny"\r'
          '1,project,en,project.b,z',
          expectedScope: CatalogScope.project,
          expectedLocale: 'en'),
      {'project.a': 'x\r\ny', 'project.b': 'z'},
    );
    expect(
      () => CatalogCsv.decode('$header\r\n1,project,en,project.a\r\n',
          expectedScope: CatalogScope.project, expectedLocale: 'en'),
      throwsFormatException,
    );
  });

  test('CSV export neutralises spreadsheet formulas and round-trips them', () {
    const values = {
      'project.f': '=HYPERLINK("x")',
      'project.n': '-5',
      'project.q': "'quoted",
      'project.p': 'plain',
    };
    final csv = CatalogCsv.encode(
        scope: CatalogScope.project, locale: 'en', values: values);
    expect(csv, contains('"\'=HYPERLINK'));
    expect(
        CatalogCsv.decode(csv,
            expectedScope: CatalogScope.project, expectedLocale: 'en'),
        values);
  });

  test('arguments are substituted once, and load replaces and notifies (L9)',
      () async {
    final store = MemoryCatalogStore();
    await store.save({
      'schemaVersion': 1,
      'standard': {
        'en': {'std.t': '{a} and {b}', 'project.wrong': 'x', 'std.n': null},
      },
      'project': <String, Object?>{},
    });
    final controller = LocalizationController(
      store: store,
      enabledLanguages: {'en'},
      activeLanguage: 'en',
    );
    var notified = 0;
    controller.addListener(() => notified++);
    await controller.load();
    expect(notified, 1);
    expect(controller.resolve('std.t', {'a': '{b}', 'b': 'B'}), '{b} and B');
    expect(controller.resolve('std.n'), isNot('null'));
    expect(controller.exportValues(CatalogScope.standard, 'en'),
        isNot(contains('project.wrong')));
  });

  test('an audit record translates its key and keeps who and what', () {
    final controller = LocalizationController(
      store: MemoryCatalogStore(),
      enabledLanguages: {'en', 'es'},
      activeLanguage: 'es',
    );
    expect(controller.resolve('std.audit.login: maria'),
        '${controller.resolve('std.audit.login')}: maria');
    expect(controller.resolve('std.audit.operatorAction: ana [kind=14]'),
        'Acción de operador aceptada: ana [kind=14]');
    // The form TwinCAT libraries wrote before IMPLEMENTATION_NOTES §196.
    expect(controller.resolve('std.audit.hmiAccepted kind=14 user=ana'),
        'Acción de operador aceptada kind=14 user=ana');
    expect(controller.resolve('std.audit.oeeReset: Cell'),
        '${controller.resolve('std.audit.oeeReset').replaceAll('.', '')}: Cell');
  });

  test('CSV rejects wrong scope and duplicate keys', () {
    const duplicate = 'schemaVersion,scope,locale,key,value\r\n'
        '1,standard,en,std.common.save,Save\r\n'
        '1,standard,en,std.common.save,Again\r\n';
    expect(
      () => CatalogCsv.decode(duplicate,
          expectedScope: CatalogScope.standard, expectedLocale: 'en'),
      throwsFormatException,
    );
    final wrongScope = CatalogCsv.encode(
      scope: CatalogScope.project,
      locale: 'en',
      values: const {'project.key': 'Value'},
    );
    expect(
      () => CatalogCsv.decode(wrongScope,
          expectedScope: CatalogScope.standard, expectedLocale: 'en'),
      throwsFormatException,
    );
  });
}
