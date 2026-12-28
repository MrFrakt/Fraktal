import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/content_store.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/ui/control_graphics.dart';

const group =
    ModuleControlDefinition(id: 'faceplate', kind: ModuleControlKind.group);
const child = ModuleControlDefinition(
  id: 'reading',
  kind: ModuleControlKind.value,
  groupId: 'faceplate',
  binding: 'OutImm/Reading',
);
const overview = ModuleTabDefinition(
  id: 'overview',
  title: 'Overview',
  kind: ModuleTabKind.overview,
  controls: [group, child],
  cards: [ModuleCardPlacement(ModuleCardKind.authored, groupId: 'faceplate')],
);
const caps = ModuleTabCapabilities();
const png =
    'iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAYAAAD0In+KAAAADklEQVR4nGMQUDD4D8IACYMCv8+jTkgAAAAASUVORK5CYII=';

ModuleContentController controller() => ModuleContentController(
      store: MemoryContentStore(),
      localization: LocalizationController(
          enabledLanguages: {'en'}, activeLanguage: 'en'),
    );

void main() {
  test('authored cards are told apart by their own id, not by kind and tab',
      () async {
    final second = group.copyWith(id: 'second');
    final tab = overview.copyWith(controls: [
      group,
      child,
      second,
    ], cards: const [
      ModuleCardPlacement(ModuleCardKind.authored, groupId: 'faceplate'),
      ModuleCardPlacement(ModuleCardKind.authored, groupId: 'second'),
    ]);
    final restored = ModuleTabDefinition.fromJson(
        jsonDecode(jsonEncode(tab.toJson())) as Map<String, dynamic>)!;
    expect(restored.cards.map((card) => card.groupId), ['faceplate', 'second']);

    // One card twice is still one card, and publishing it twice is refused.
    final doubled =
        tab.copyWith(cards: [...tab.cards, tab.cards.first]);
    expect(
        ModuleTabDefinition.fromJson(
                jsonDecode(jsonEncode(doubled.toJson()))
                    as Map<String, dynamic>)!
            .cards,
        hasLength(2));
    final content = controller();
    await expectLater(
        content.publishTabs('Station', [doubled], caps, author: 'admin'),
        throwsFormatException);
    content.dispose();
  });

  test('publishing validates group membership and card tab limits', () async {
    final content = controller();
    Future<void> publish(ModuleTabDefinition tab) =>
        content.publishTabs('Station', [tab], caps, author: 'admin');

    Future<void> refuses(ModuleTabDefinition tab, String message) =>
        expectLater(
          publish(tab),
          throwsA(isA<FormatException>().having(
              (error) => error.message.toString(),
              'location or localization key',
              contains(message))),
        );

    await refuses(
        overview.copyWith(controls: [
          group,
          child.copyWith(groupId: 'missing'),
        ]),
        '/overview/controls/1/groupId');
    await refuses(
        overview.copyWith(controls: [
          group,
          group.copyWith(id: 'nested', groupId: group.id),
        ]),
        '/overview/controls/1/groupId');
    await refuses(
        overview.copyWith(controls: [
          group,
          child.copyWith(detachFromGroup: true),
        ]),
        '/overview/controls/1/groupId');
    await refuses(
        overview.copyWith(cards: const [
          ModuleCardPlacement(ModuleCardKind.authored, groupId: 'missing'),
        ]),
        '/overview/cards/0/groupId');
    await refuses(
        overview.copyWith(controls: [
          group,
          for (var i = 0; i < 17; i++) child.copyWith(id: 'reading-$i'),
        ]),
        '/overview/controls/17/groupId');
    await refuses(
        overview.copyWith(
          controls: [
            for (var i = 0; i < 9; i++) group.copyWith(id: 'group-$i')
          ],
          cards: [
            for (var i = 0; i < 9; i++)
              ModuleCardPlacement(ModuleCardKind.authored, groupId: 'group-$i')
          ],
        ),
        '/overview/cards');
    await refuses(
        overview.copyWith(controls: [
          group,
          child.copyWith(
              kind: ModuleControlKind.image,
              bindings: const [],
              binding: '',
              imageBase64: png),
        ]),
        'std.module.editor.operatingNoImagery');
    await refuses(
        overview.copyWith(readBudget: 1, controls: [
          group,
          child,
          child.copyWith(id: 'other', bindings: ['OutImm/Other']),
        ]),
        'std.module.editor.overBudget');
    expect(content.hasLayout('Station'), isFalse);
    await publish(overview);
    expect(content.hasLayout('Station'), isTrue);
    content.dispose();
  });

  test('state images deduplicate with base images and preserve settings',
      () async {
    final content = controller();
    const image = ModuleControlDefinition(
      id: 'flag',
      kind: ModuleControlKind.image,
      binding: 'OutImm/StationState',
      imageBase64: png,
      settings: ModuleControlSettings(
        fit: ModuleBackgroundFit.cover,
        position: ModuleBackgroundPosition.bottomRight,
        states: [ModuleImageState(equals: -1, imageBase64: png)],
      ),
    );
    const shape = ModuleControlDefinition(
      id: 'arrow',
      kind: ModuleControlKind.shape,
      shape: ModuleShape.line,
      settings: ModuleControlSettings(
          lineDirection: ModuleLineDirection.diagonalUp,
          arrowheads: ModuleArrowheads.both),
    );
    await content.setTabs('Station', [
      overview,
      const ModuleTabDefinition(
        id: 'maintenance',
        title: 'Maintenance',
        kind: ModuleTabKind.custom,
        controls: [image, shape],
      ),
    ]);
    final bundle = jsonDecode(content.exportBundle()) as Map<String, dynamic>;
    expect(bundle['schemaVersion'], 5);
    final assets = bundle['assets'] as Map;
    expect(assets.values, [png]);
    final tabs = (bundle['layouts'] as Map)['Station'] as List;
    final encodedImage = ((tabs.last as Map)['controls'] as List).first as Map;
    expect(encodedImage['imageRef'], assets.keys.single);
    expect(encodedImage['states'], [
      {'equals': -1, 'imageRef': assets.keys.single},
    ]);
    final restored = controller();
    await restored.importBundle(jsonEncode(bundle));
    final imported = restored
        .tabsFor('Station', caps)
        .firstWhere((tab) => tab.id == 'maintenance');
    expect(imported.controls.map((control) => control.toJson()),
        [image.toJson(), shape.toJson()]);
    final cards = ((tabs.first as Map)['cards'] as List);
    cards.add(cards.single);
    await expectLater(
        restored.importBundle(jsonEncode(bundle)),
        throwsA(isA<FormatException>().having(
            (error) => error.message.toString(),
            'location',
            contains('/cards/1/groupId'))));
    content.dispose();
    restored.dispose();
  });

  test('PLC ranges use finite increasing metadata or the stored fallback', () {
    const level = ModuleControlDefinition(
      id: 'temperature',
      kind: ModuleControlKind.level,
      minimum: -10,
      maximum: 60,
      settings: ModuleControlSettings(
          levelVariant: ModuleLevelVariant.gauge,
          reference: 20,
          ticks: 8,
          rangeFromPlc: true),
    );
    const tag = PublishedTagValue(value: 20, minimum: 0, maximum: 200);
    expect(controlLevelRange(level, tag, null), (minimum: 0.0, maximum: 200.0));
    expect(
        controlLevelRange(level,
            const PublishedTagValue(value: 20, minimum: 200, maximum: 0), null),
        (minimum: -10.0, maximum: 60.0));
    expect(
        level
            .copyWith(settings: const ModuleControlSettings(reference: 100))
            .invalidSetting,
        '/reference');
    expect(ModuleControlDefinition.fromJson(level.toJson())?.toJson(),
        level.toJson());
  });
}
