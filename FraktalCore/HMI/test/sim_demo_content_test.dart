// The simulated demo plant's authored content (lib/data/sim_demo_content.dart):
// every tag it binds is one the simulator really publishes, every button opens
// a module and tab that exist, every text is translated, and seeding never
// touches an ADMIN's own work.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/data/sim_demo_content.dart';
import 'package:fraktal_hmi/data/sim_repository.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/default_catalogs.dart';
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/ui/custom_module_tabs.dart'
    show moduleTabCapabilities;

// Any bytes do for the picture here: nothing decodes it.
final _picture = Uint8List.fromList(List.filled(16, 7));

void main() {
  late List<ModuleNode> forest;
  late SimRepository repository;

  setUp(() async {
    repository = SimRepository();
    forest = await repository.forest().first;
  });
  tearDown(() => repository.dispose());

  final layouts = simDemoLayouts('AAAA');

  List<ModuleNode> ofType(String typeKey) {
    final out = <ModuleNode>[];
    void walk(ModuleNode n) {
      if (n.typeKey == typeKey) out.add(n);
      n.children.forEach(walk);
    }

    forest.forEach(walk);
    return out;
  }

  String typeOf(String scope) => scope.substring('type:'.length);

  test('every demo layout and tile lands on a simulated station', () {
    for (final scope in layouts.keys) {
      expect(ofType(typeOf(scope)), isNotEmpty, reason: scope);
    }
    for (final type in simDemoTiles.keys) {
      expect(ofType(type), isNotEmpty, reason: type);
    }
  });

  test('every bound tag is published by the simulator', () {
    void check(String typeKey, Iterable<ModuleControlDefinition> controls,
        String where) {
      for (final node in ofType(typeKey)) {
        final tags = node.hmiTags;
        for (final control in controls) {
          for (final binding in control.linkedBindings) {
            expect(tags.containsKey(binding), isTrue,
                reason: '${node.path} $where/${control.id}: $binding');
          }
        }
      }
    }

    for (final entry in layouts.entries) {
      for (final tab in entry.value) {
        check(typeOf(entry.key), tab.controls, tab.id);
      }
    }
    for (final entry in simDemoTiles.entries) {
      check(entry.key, [...entry.value.metrics, ...entry.value.badges], 'tile');
    }
  });

  test('every navigation button opens a module and tab that exist', () {
    final content =
        ModuleContentController(localization: LocalizationController());
    addTearDown(content.dispose);
    var buttons = 0;
    for (final entry in layouts.entries) {
      for (final node in ofType(typeOf(entry.key))) {
        for (final tab in entry.value) {
          for (final control in tab.controls
              .where((c) => c.action == ModuleActionKind.navigate)) {
            buttons++;
            final target = control.settings.navigateTarget!;
            final destination = node.find('${node.path}.${target.path}');
            expect(destination, isNotNull, reason: target.path);
            final tabs = content.tabsFor(
                destination!.path, moduleTabCapabilities(destination),
                typeKey: destination.typeKey);
            expect(tabs.map((t) => t.id), contains(target.tab),
                reason: '${destination.path} ${target.tab}');
          }
        }
      }
    }
    expect(buttons, greaterThan(0));
  });

  test('every demo text is translated in English and Spanish', () {
    final keys = <String>{};
    void add(String text) {
      if (text.startsWith('project.demo.')) keys.add(text);
    }

    for (final tabs in layouts.values) {
      for (final tab in tabs) {
        add(tab.title);
        for (final control in tab.controls) {
          add(control.label);
          add(control.text);
          control.settings.seriesLabels.forEach(add);
        }
      }
    }
    for (final tile in simDemoTiles.values) {
      for (final control in [...tile.metrics, ...tile.badges]) {
        add(control.label);
      }
    }
    expect(keys.length, greaterThan(20));
    for (final key in keys) {
      expect(projectEnglish, contains(key));
      expect(projectSpanish, contains(key));
    }
  });

  test("seeding offers each item once, and never over an ADMIN's work",
      () async {
    final content =
        ModuleContentController(localization: LocalizationController());
    addTearDown(content.dispose);
    var painted = 0;
    Future<Uint8List> paint() async {
      painted++;
      return _picture;
    }

    expect(await seedSimDemoContent(content, paint), greaterThan(4));
    expect(painted, 1);
    final station = forest.firstWhere((n) => n.path == 'StationA');
    final tabs = content.tabsFor(station.path, moduleTabCapabilities(station),
        typeKey: station.typeKey);
    expect(tabs.first.id, 'overview', reason: 'Overview still opens first');
    expect(tabs.map((t) => t.id), containsAll(['demo.process', 'cell-view']));
    expect(content.tileFor('StationA', typeKey: station.typeKey), isNotNull);
    expect(content.documentsFor('StationA'), hasLength(2));

    // An ADMIN removed a demo view: it does not come back, and nothing else
    // is published twice.
    final scope = ModuleContentController.typeScope(station.typeKey);
    await content.setTabs(scope, [tabs.first]);
    expect(await seedSimDemoContent(content, paint), 0);
    expect(painted, 1, reason: 'nothing pending needs the picture');
    expect(
        content
            .tabsFor(station.path, moduleTabCapabilities(station),
                typeKey: station.typeKey)
            .map((t) => t.id),
        isNot(contains('demo.process')));

    // A panel with a layout of its own for one station still gets the
    // demo for the others, and keeps its own.
    final other =
        ModuleContentController(localization: LocalizationController());
    addTearDown(other.dispose);
    await other.setTabs(scope, [tabs.first]);
    expect(await seedSimDemoContent(other, paint), greaterThan(0));
    expect(
        other
            .tabsFor(station.path, moduleTabCapabilities(station),
                typeKey: station.typeKey)
            .map((t) => t.id),
        isNot(contains('demo.process')));
    final packer = forest.firstWhere((n) => n.path == 'PackerC');
    expect(
        other
            .tabsFor(packer.path, moduleTabCapabilities(packer),
                typeKey: packer.typeKey)
            .map((t) => t.id),
        contains('demo.packing'));
  });

  group('Packer', () {
    test('simulation publishes Packer C and its packing cell and nested Unit',
        () async {
      final repository = SimRepository();
      addTearDown(repository.dispose);
      final forest = await repository.forest().first;
      expect(forest.map((node) => node.path),
          ['StationA', 'ConveyorB', 'PackerC']);

      final packer = forest.singleWhere((node) => node.path == 'PackerC');
      expect(packer.type, ModuleType.unit);
      expect(packer.controlDomainId, 'Cell2');
      expect(packer.controlDomainName, 'Cell 2 (packing)');
      expect(packer.controlDomainMembers, ['PackerC']);
      final labeler =
          packer.children.singleWhere((node) => node.path == 'PackerC.Labeler');
      expect(labeler.type, ModuleType.unit);
      expect(
          labeler.children.map((node) => node.path),
          containsAll(
              ['PackerC.Labeler.Printer', 'PackerC.Labeler.Applicator']));

      final localization = LocalizationController(
          enabledLanguages: {'en'}, activeLanguage: 'en');
      addTearDown(localization.dispose);
      expect(localization.resolve(packer.displayNameKey), 'Packer C');
    });
  });
}
