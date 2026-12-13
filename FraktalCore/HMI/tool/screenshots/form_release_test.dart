// Creates or imports the synthetic v5 fixture shared by both editions.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';

import 'form_release_content.dart';
import 'hmi_driver.dart';

void main() {
  testWidgets('qualify the portable form profile', (tester) async {
    final environment = Platform.environment;
    final input = environment['FRAKTAL_FORM_PROFILE_IN'];
    final out = Directory(
        environment['FRAKTAL_FORM_PROFILE_OUT'] ?? 'build/form-release');
    final driver = HmiDriver(tester, out);
    try {
      await driver.boot();
      late String source;
      if (input == null) {
        await seedFormReleaseContent(driver);
        source = driver.content.exportBundle();
      } else {
        await tester
            .runAsync(() async => source = await File(input).readAsString());
        await driver.content
            .importBundle(source, availableModulePaths: const ['StationA']);
      }

      final bundle = jsonDecode(source) as Map;
      expect(bundle['schemaVersion'], 5);
      expect(bundle['assets'], hasLength(1),
          reason: 'base, overlay and state reuse the asset');
      await driver.overview();
      expect(find.text(formSmokeLabel), findsOneWidget);
      await driver.open('StationA', tab: 'overview');
      expect(find.text('Clamp readings'), findsOneWidget);
      await driver.tapText('Open pressure trend');
      expect(find.text('Clamp and supply'), findsOneWidget);

      final exported = driver.content.exportBundle();
      expect(jsonDecode(exported), bundle);
      await tester.runAsync(() async {
        await out.create(recursive: true);
        await File('${out.path}/profile.json').writeAsString(exported);
        const connection = ConnectionSettings(
          transport: ConnectionTransport.simulation,
          endpoint: 'simulation://local',
          everConnected: true,
          selectedUnitPaths: ['StationA'],
          unitSelectionComplete: true,
          enabledLanguageCodes: ['en'],
          languageSelectionComplete: true,
          appearanceSetupComplete: true,
        );
        await File('${out.path}/connection.json')
            .writeAsString(jsonEncode(connection.toJson()));
      });
    } finally {
      await driver.dispose();
    }
  });
}
