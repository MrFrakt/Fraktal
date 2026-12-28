// Core §3.8b parameter sets through the repository seam. The simulator stands
// in for the PLC; the OPC UA adapter's tiering is proven separately, because
// the listing and the export lines only exist as answers read right after a
// request - they must never ride in the cyclic snapshot.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/opcua_field_tier.dart';
import 'package:fraktal_hmi/data/plc_repository.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/state/app_state.dart';
import 'package:fraktal_hmi/ui/config_sets_dialog.dart';

void main() {
  group('parameter sets through the repository', () {
    late SimRepository repo;
    setUp(() => repo = SimRepository());
    tearDown(() => repo.dispose());

    test('save, list, export, delete, import round trip', () async {
      expect(
          await repo.saveConfigSet(
              'StationA', 'commissioned', CfgKind.stationCfg),
          isTrue);
      final sets = await repo.listConfigSets('StationA');
      expect(sets, isNotNull);
      expect(sets!.single.name, 'commissioned');
      expect(sets.single.kind, CfgKind.stationCfg);
      expect(sets.single.recordCount, greaterThan(0));

      final document = await repo.exportConfigSet('StationA', 'commissioned');
      expect(document, isNotNull);
      expect(document!.split('\n').first, contains('"set":"commissioned"'));

      expect(await repo.deleteConfigSet('StationA', 'commissioned'), isTrue);
      expect(await repo.listConfigSets('StationA'), isEmpty);
      expect(await repo.deleteConfigSet('StationA', 'commissioned'), isFalse,
          reason: 'deleting what is not there is refused');

      expect(await repo.importConfigSet('StationA', document), isTrue);
      expect(
          (await repo.listConfigSets('StationA'))!.single.name, 'commissioned');
      expect(await repo.loadConfigSet('StationA', 'commissioned'), isTrue);
    });

    test('an empty set and a fifth name are refused', () async {
      // Packer C is on no line, so a line set of it would carry nothing.
      expect(await repo.saveConfigSet('PackerC', 'nothing', CfgKind.lineCfg),
          isFalse);
      expect(await repo.saveConfigSet('StationA', 'calendar', CfgKind.lineCfg),
          isTrue,
          reason: 'Station A owns the line, so it saves the line calendar');
      expect(await repo.deleteConfigSet('StationA', 'calendar'), isTrue);
      for (final name in ['a', 'b', 'c', 'd']) {
        expect(await repo.saveConfigSet('StationA', name, CfgKind.stationCfg),
            isTrue);
      }
      expect(await repo.saveConfigSet('StationA', 'e', CfgKind.stationCfg),
          isFalse,
          reason: 'the store never evicts somebody\'s set');
      expect(await repo.deleteConfigSet('StationA', 'a'), isTrue);
      expect(
          await repo.saveConfigSet('StationA', 'e', CfgKind.stationCfg), isTrue,
          reason: 'a deleted slot takes a new name');
    });

    test('a refused load names what it refused', () async {
      expect(await repo.loadConfigSet('StationA', 'missing'), isFalse);
      expect(await repo.configSetRejection('StationA'), contains('missing'));
    });

    test('a line longer than one request travels in pieces', () {
      expect(kConfigSetRequestTextMax, 255, reason: 'ST_HmiRequest.TextValue');
      expect(kConfigSetImportLineMax, 480, reason: 'the PLC document line');
      final line = List.filled(400, 'x').join();
      final pieces = configSetLinePieces(line);
      expect(pieces.map((p) => p.length), [255, 145]);
      expect(pieces.join(), line, reason: 'joined, the pieces are the line');
      expect(configSetLinePieces('{"a":1}'), ['{"a":1}']);
      expect(
          configSetLinePieces(List.filled(510, 'y').join())
              .map((p) => p.length),
          [255, 255]);
    });
  });

  group('the set answers are on-demand, never cyclic', () {
    for (final path in [
      'PLC1/MAIN/Press/ConfigSetCount',
      'PLC1/MAIN/Press/ConfigSets/ConfigSets[1]/SetName',
      'PLC1/MAIN/Press/ConfigSetDocument',
      'PLC1/MAIN/Press/ConfigSetDocumentLines',
    ]) {
      test(path,
          () => expect(OpcUaFieldTier.classify(path), FieldTier.onDemand));
    }
  });

  // A transport error must release the parameter-set dialog: it used to leave
  // _busy set, every button disabled, until the dialog was closed (H26).
  group('Dialog recovery', () {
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
  });
}

class _FailingRepository extends SimRepository {
  bool fail = true;

  @override
  Future<List<ConfigSetInfo>?> listConfigSets(String rootPath) async {
    if (fail) throw StateError('link lost');
    return super.listConfigSets(rootPath);
  }
}
