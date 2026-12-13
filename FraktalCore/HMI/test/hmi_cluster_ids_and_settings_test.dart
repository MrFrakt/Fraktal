import 'dart:convert' show jsonDecode, jsonEncode;

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/ids.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/domain/connection_settings.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';

void main() {
  test('new ids are canonical, distinct version 4 UUIDs', () {
    final ids = {for (var i = 0; i < 2000; i++) newUuidV4()};
    expect(ids, hasLength(2000));
    for (final id in ids) {
      expect(isUuidV4(id), isTrue, reason: id);
    }
    expect(isUuidV4('1733500000000000'), isFalse);
    expect(isUuidV4('6F9619FF-8B86-4011-B42D-00CF4FC964FF'), isFalse,
        reason: 'only the canonical lowercase form is accepted');
  });

  test('cluster settings are off by default and absent keys read as off', () {
    const defaults = ConnectionSettings();
    expect(defaults.mediaCaptureEnabled, isFalse);
    expect(defaults.clusterUpdateEnabled, isFalse);

    final json = defaults.toJson()
      ..remove('mediaCaptureEnabled')
      ..remove('clusterUpdateEnabled');
    final older = ConnectionSettings.fromJson(json)!;
    expect(older.mediaCaptureEnabled, isFalse);
    expect(older.clusterUpdateEnabled, isFalse);
  });

  test('cluster settings round trip without a schema step', () {
    final settings = const ConnectionSettings()
        .copyWith(mediaCaptureEnabled: true, clusterUpdateEnabled: true);
    final json = settings.toJson();
    expect(json['schemaVersion'], const ConnectionSettings().toJson()['schemaVersion'],
        reason: 'additive optional keys: an older HMI keeps its settings');
    final restored =
        ConnectionSettings.fromJson(jsonDecode(jsonEncode(json)))!;
    expect(restored.mediaCaptureEnabled, isTrue);
    expect(restored.clusterUpdateEnabled, isTrue);
    expect(
        ConnectionSettings.fromJson({...json, 'mediaCaptureEnabled': 'yes'})!
            .mediaCaptureEnabled,
        isFalse,
        reason: 'only a JSON true enables capture');
  });

  test('local settings never travel in the customization bundle', () async {
    final content = ModuleContentController(
        store: MemoryContentStore(),
        localization: LocalizationController(
            enabledLanguages: {'en'}, activeLanguage: 'en'));
    await content.load();
    final bundle = content.exportBundle();
    expect(bundle, isNot(contains('mediaCaptureEnabled')));
    expect(bundle, isNot(contains('clusterUpdateEnabled')));
  });
}
