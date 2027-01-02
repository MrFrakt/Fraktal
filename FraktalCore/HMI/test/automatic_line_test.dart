import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/automatic_line.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';

void main() {
  test('web inventory exactly mirrors the published hierarchy in order', () {
    final roots = AutomaticLine.roots;
    expect(roots.map((node) => node.path),
        ['Conveyor', 'Station800', 'Station900', 'Station1000']);
    expect(AutomaticLine.positions.map((wp) => wp.path), [
      for (var i = 1; i <= 4; i++) 'Station800.WP$i',
      'Station900.WP1',
      for (var i = 1; i <= 3; i++) 'Station1000.WP$i',
    ]);
    final manifest = AutomaticLine.manifest();
    expect(jsonEncode(manifest), jsonEncode(AutomaticLine.manifest()));
    final modules = manifest['modules'] as List<Map<String, String>>;
    final seen = <String, ModuleNode>{};
    for (final row in modules) {
      final path = row['path']!;
      final parent = row['parent'];
      final node = (parent == null ? roots : seen[parent]!.children)
          .singleWhere((n) => n.path == path);
      expect(seen, isNot(contains(path)));
      expect(row['tier'], node.type.name);
      expect(row['typeKey'], node.typeKey);
      expect(node.typeKey, isNotEmpty);
      if (parent != null) {
        expect(path, '$parent.${node.name}');
        // The demo teaches one structure: only a station is a Unit.
        expect(node.isUnit, isFalse, reason: path);
      }
      if (node.type == ModuleType.controlModule) expect(node.children, isEmpty);
      seen[path] = node;
    }
    expect(
        seen.length,
        roots.length +
            seen.values
                .fold<int>(0, (count, node) => count + node.children.length));
  });

  test('every WP has a tagged stop and only transport gates lack RFID', () {
    final conveyor = AutomaticLine.roots.first;
    expect(
        AutomaticLine.readerStops,
        unorderedEquals(
            AutomaticLine.positions.map((wp) => '${wp.path}.Dock')));
    expect(AutomaticLine.slots.toSet().length, AutomaticLine.slots.length);
    for (final slot in AutomaticLine.slots) {
      expect(AutomaticLine.roots.any((r) => r.find(slot) != null), isTrue);
    }
    for (final wp in AutomaticLine.positions) {
      final dock = wp.find('${wp.path}.Dock')!;
      expect(dock.children.map((c) => c.name), ['Stopper', 'AtStop', 'Reader']);
      expect(dock.children.last.typeKey, 'project.moduleType.rfidReader');
    }
    for (final gate in ['LiftIn.Entry', 'LiftOut.Entry', 'Meter']) {
      expect(conveyor.find('Conveyor.$gate')!.children.map((n) => n.name),
          ['Stopper', 'AtStop']);
    }
    for (final lift in ['LiftIn', 'LiftOut']) {
      expect(conveyor.find('Conveyor.$lift')!.children.map((n) => n.name),
          ['Entry', 'Lift', 'OnDeck', 'Exit']);
    }
  });

  test('every work position is an equipment module of its station', () {
    for (final root in AutomaticLine.roots) {
      expect(root.type, ModuleType.unit);
    }
    for (final wp in AutomaticLine.positions) {
      expect(wp.type, ModuleType.equipmentModule, reason: wp.path);
      expect(wp.children.every((n) => n.type == ModuleType.equipmentModule),
          isTrue);
    }
    expect(AutomaticLine.positionsOf('Station1000').length, 3);
    expect(AutomaticLine.positionsOf('Conveyor'), isEmpty);
  });

  test('one robot handles three distinct two-cylinder chambers', () {
    final station = AutomaticLine.roots.last;
    expect(station.find('Station1000.Handling.Robot')!.typeKey,
        'std.moduleType.robot');
    for (var index = 1; index <= 3; index++) {
      final chamber = station.find('Station1000.WP$index.Chamber')!;
      expect(
          chamber.children.map((c) => c.name), ['Door', 'Clamp', 'LeakTester']);
    }
  });

  test('ordered targets are distinct and preserve the part frame in JSON', () {
    expect(AutomaticLine.manifest()['targetsMm'], {
      'A3': [
        [-42, -24],
        [42, -24],
        [0, 28]
      ],
      'B4': [
        [-46, -28],
        [46, 28],
        [46, -28],
        [-46, 28]
      ],
    });
    for (final targets in AutomaticLine.recipes.values) {
      expect(targets.toSet().length, targets.length);
    }
  });
}
