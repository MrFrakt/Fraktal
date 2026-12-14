// A transport error must release the parameter-set dialog: it used to leave
// _busy set, every button disabled, until the dialog was closed (H26).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/config_sets_dialog.dart';

class _FailingRepository extends SimRepository {
  bool fail = true;

  @override
  Future<List<ConfigSetInfo>?> listConfigSets(String rootPath) async {
    if (fail) throw StateError('link lost');
    return super.listConfigSets(rootPath);
  }
}

void main() {
  testWidgets('a failed request releases the dialog', (tester) async {
    final repo = _FailingRepository();
    final app = AppState(repo);
    await tester.pumpWidget(LocalizationScope(
      controller: LocalizationController(
          enabledLanguages: {'en'}, activeLanguage: 'en'),
      child: MaterialApp(
        home: Scaffold(
          body: ConfigSetsDialog(app: app, rootPath: 'StationA'),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
    expect(find.text('The request did not reach the PLC'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing,
        reason: 'the dialog is no longer busy');
    await tester.pumpWidget(const SizedBox());
    app.dispose();
  });
}
