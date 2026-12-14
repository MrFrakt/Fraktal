// Review of PR 53: overlapping saves and their rollbacks, the write queue's
// re-entry, and the annotation bound shared by writer and reader.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/content/photo_annotations.dart';
import 'package:fraktal_hmi/content/write_queue.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/catalog_store.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';

/// A store whose saves wait for the test and then succeed or fail in turn.
class _GatedStore implements CatalogStore, ContentStore {
  _GatedStore(this.outcomes);

  final List<bool> outcomes;
  final gates = <Completer<void>>[];
  Map<String, Object?> disk = {};

  @override
  Future<Map<String, Object?>> load() async => disk;

  @override
  Future<void> save(Map<String, Object?> value) async {
    final gate = Completer<void>();
    gates.add(gate);
    await gate.future;
    if (!outcomes.removeAt(0)) throw StateError('disk full');
    disk = value;
  }
}

Map<String, Object?> _profile(String text) => {
      'schemaVersion': 1,
      'standard': {
        'en': {'std.example': text},
      },
      'project': <String, Object?>{},
    };

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  test('a nested run queues behind the operation that started it', () async {
    final queue = WriteQueue();
    final order = <String>[];
    Future<void>? inner;
    final outer = queue.run(() async {
      expect(queue.busy, isTrue);
      inner = queue.run(() async => order.add('inner'));
      await _settle();
      order.add('outer');
    });
    await outer;
    await inner;
    expect(order, ['outer', 'inner']);
    expect(queue.busy, isFalse);
  });

  test('a failed catalogue import cannot roll back over a later success',
      () async {
    final store = _GatedStore([false, true]);
    final controller = LocalizationController(
        store: store, enabledLanguages: {'en'}, activeLanguage: 'en');
    final a = controller.importPortableOverrides(_profile('A'));
    final b = controller.importPortableOverrides(_profile('B'));
    await _settle();
    store.gates.single.complete(); // A fails
    await expectLater(a, throwsStateError);
    await _settle();
    store.gates.last.complete(); // B succeeds
    await b;
    expect(controller.resolve('std.example'), 'B');
    expect(store.disk, _profile('B'));
  });

  test('two failed catalogue imports leave the durable state', () async {
    final store = _GatedStore([true, false, false]);
    final controller = LocalizationController(
        store: store, enabledLanguages: {'en'}, activeLanguage: 'en');
    final first = controller.importPortableOverrides(_profile('durable'));
    await _settle();
    store.gates.last.complete();
    await first;
    final a = controller.importPortableOverrides(_profile('A'));
    final b = controller.importPortableOverrides(_profile('B'));
    await _settle();
    store.gates.last.complete();
    await expectLater(a, throwsStateError);
    await _settle();
    store.gates.last.complete();
    await expectLater(b, throwsStateError);
    expect(controller.resolve('std.example'), 'durable');
  });

  test('two failed content commits leave the durable state', () async {
    final store = _GatedStore([false, false]);
    final controller = ModuleContentController(
        store: store, localization: LocalizationController());
    final before = controller.faultNotesLevel;
    final a = controller.setNoteLevels(faultNotes: AccessLevel.engineer);
    final b = controller.setNoteLevels(faultNotes: AccessLevel.admin);
    await _settle();
    store.gates.last.complete();
    await expectLater(a, throwsStateError);
    await _settle();
    store.gates.last.complete();
    await expectLater(b, throwsStateError);
    expect(controller.faultNotesLevel, before);
  });

  test('a layer over the encoded bound is invalid before it is written', () {
    final layer = AnnotationLayer([
      for (var s = 0; s < 20; s++)
        AnnotationShape(
          kind: AnnotationKind.pen,
          color: AnnotationColor.red,
          points: [
            for (var i = 0; i < AnnotationLimits.maxPointsPerStroke; i++)
              AnnotationPoint(i / 2000 + 0.0000001, 0.123456789),
          ],
        ),
    ]);
    expect(layer.shapes.every((shape) => shape.isValid), isTrue);
    expect(layer.isValid, isFalse);
    expect(layer.encode, throwsArgumentError);
  });
}
