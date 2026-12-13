// Follow-up to the Release 1 review of the field notes (HMI cluster):
// media collection on load, the quota kept on the same store, note levels
// that need a logged-in user, and a schema 6 bundle's omitted default policy.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';

void main() {
  group('field notes media', () {
    test('load collects media no note references', () async {
      var now = DateTime.utc(2026, 12, 8, 9);
      final store = MemoryMediaStore(clock: () => now);
      final notes = FieldNotesController(
          mediaFactory: (_) => store, clock: () => now);
      final orphan =
          await notes.media.put(Uint8List.fromList([1, 2, 3]), MediaKind.photo);
      now = now.add(MediaLimits.collectGrace + const Duration(minutes: 1));
      await notes.load();
      await pumpEventQueue();
      expect(await store.contains(orphan), isFalse);
    });

    test('a quota change keeps the store and its objects', () async {
      final notes = FieldNotesController();
      final store = notes.media;
      final sha =
          await store.put(Uint8List.fromList([4, 5, 6]), MediaKind.photo);
      notes.configure(
          panelId: '', quotaBytes: 4 * 1024 * 1024, captureEnabled: false);
      expect(identical(notes.media, store), isTrue);
      expect(notes.media.quotaBytes, 4 * 1024 * 1024);
      expect(await notes.media.contains(sha), isTrue);
      await expectLater(
          notes.media.put(Uint8List(5 * 1024 * 1024), MediaKind.video),
          throwsA(isA<MediaQuotaExceeded>()));
    });
  });

  group('note levels', () {
    ModuleContentController content() => ModuleContentController(
        localization: LocalizationController(
            enabledLanguages: {'en'}, activeLanguage: 'en'));

    test('none is refused when set', () async {
      final c = content();
      await expectLater(c.setNoteLevels(faultNotes: AccessLevel.none),
          throwsArgumentError);
      await expectLater(c.setNoteLevels(guidanceNotes: AccessLevel.none),
          throwsArgumentError);
      expect(c.faultNotesLevel, AccessLevel.technician);
    });

    test('none is refused in an imported bundle', () async {
      final source = content();
      await source.setNoteLevels(faultNotes: AccessLevel.operator);
      final bundle = jsonDecode(source.exportBundle()) as Map;
      (bundle['notePolicy'] as Map)['guidanceNotes'] = 'none';
      final target = content();
      await expectLater(target.importBundle(jsonEncode(bundle)),
          throwsA(isA<FormatException>()));
      expect(target.guidanceNotesLevel, AccessLevel.technician);
    });

    test('a schema 6 bundle without a policy restores the default levels',
        () async {
      final source = content();
      await source.setNoteLevels(faultNotes: AccessLevel.operator);
      final bundle = jsonDecode(source.exportBundle()) as Map
        ..remove('notePolicy');
      final target = content();
      await target.setNoteLevels(
          faultNotes: AccessLevel.admin, guidanceNotes: AccessLevel.engineer);
      await target.importBundle(jsonEncode(bundle));
      expect(target.faultNotesLevel, AccessLevel.technician);
      expect(target.guidanceNotesLevel, AccessLevel.technician);
    });
  });
}
