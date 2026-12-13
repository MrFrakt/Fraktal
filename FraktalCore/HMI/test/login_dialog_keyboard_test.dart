import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/data/connection_settings_store.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/ui/connection_bootstrap.dart';

/// A landscape tablet with the system keyboard open leaves the login dialog a
/// strip of screen. The dialog must scroll rather than squeeze its fields out
/// (reported on an Android tablet, 2026-12-08).
void main() {
  testWidgets('login dialog stays usable above an open on-screen keyboard',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);

    final store = MemoryConnectionSettingsStore(const ConnectionSettings(
      endpoint: 'ads://192.168.0.49.1.1:851',
      everConnected: true,
      selectedUnitPaths: ['StationA'],
      unitSelectionComplete: true,
      enabledLanguageCodes: ['en'],
      activeLanguageCode: 'en',
      languageSelectionComplete: true,
      appearanceSetupComplete: true,
      floatingKeyboard: false,
    ));
    final localization =
        LocalizationController(enabledLanguages: {'en'}, activeLanguage: 'en');
    await tester.pumpWidget(ConnectionBootstrap(
      store: store,
      localization: localization,
      content: ModuleContentController(localization: localization),
      repositoryFactory: (_) => SimRepository(),
    ));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    // Wide layouts show a labelled button, narrow ones an icon button.
    await tester.tap(find.byIcon(Icons.login).first);
    await tester.pump();
    // The system keyboard takes about two thirds of a landscape tablet.
    tester.view.viewInsets = const FakeViewPadding(bottom: 540);
    await tester.pumpAndSettle();

    for (final key in ['login-user', 'login-pin', 'login-submit']) {
      final field = find.byKey(Key(key));
      await tester.ensureVisible(field);
      await tester.pumpAndSettle();
      expect(tester.getRect(field).height, greaterThan(30),
          reason: '$key keeps its size');
      expect(tester.getRect(field).bottom, lessThanOrEqualTo(800 - 540),
          reason: '$key can be brought above the keyboard');
    }
    await tester.enterText(find.byKey(const Key('login-user')), 'admin1');
    await tester.enterText(find.byKey(const Key('login-pin')), '2468');
    expect(tester.takeException(), isNull);
  });
}
