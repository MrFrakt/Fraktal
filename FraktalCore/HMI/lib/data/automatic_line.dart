/// Static equipment shared by the automatic-line simulator and the 3D viewer.
/// All paths originate in the module tree. Geometry and scan state live outside
/// this definition so the same layout can be inspected without running a timer.
library;

import '../domain/module_node.dart';
import '../domain/types.dart';

typedef ScrewTarget = ({int x, int y});

abstract final class AutomaticLine {
  static const schemaVersion = 1;
  static const legacyRoots = {'StationA', 'ConveyorB', 'PackerC'};

  /// Ordered millimetres in the nest frame, +X downstream and +Y to the rear.
  static const recipes = <String, List<ScrewTarget>>{
    'A3': [(x: -42, y: -24), (x: 42, y: -24), (x: 0, y: 28)],
    'B4': [
      (x: -46, y: -28),
      (x: 46, y: 28),
      (x: 46, y: -28),
      (x: -46, y: 28),
    ],
  };

  static const _cylinder = 'std.moduleType.cylinder';
  static const _sensor = 'std.moduleType.digitalInput';
  static const _axis = 'std.moduleType.axis';

  static ModuleNode _node(String path, ModuleType tier, String typeKey,
          [List<ModuleNode> children = const []]) =>
      ModuleNode(
        path: path,
        name: path.split('.').last,
        type: tier,
        typeKey: typeKey,
        children: List.unmodifiable(children),
      );

  static ModuleNode _device(String path, String typeKey) =>
      _node(path, ModuleType.controlModule, typeKey);

  static ModuleNode _equipment(
          String path, String role, List<ModuleNode> children) =>
      _node(path, ModuleType.equipmentModule, 'project.moduleType.$role',
          children);

  static ModuleNode _unit(
          String path, String role, List<ModuleNode> children) =>
      _node(path, ModuleType.unit, 'project.moduleType.$role', children);

  static ModuleNode _stop(String path, {bool reader = false}) =>
      _equipment(path, 'carrierStop', [
        _device('$path.Stopper', _cylinder),
        _device('$path.AtStop', _sensor),
        if (reader) _device('$path.Reader', 'project.moduleType.rfidReader'),
      ]);

  static ModuleNode _lift(String path) => _equipment(path, 'lift', [
        _stop('$path.Entry'),
        _device('$path.Lift', _cylinder),
        _device('$path.OnDeck', _sensor),
        _device('$path.Exit', _sensor),
      ]);

  /// A work position does one finite job on one carrier inside its station's
  /// sequence, so it is an EM (Core §3.5). Mode, start and stop belong to the
  /// station, which is the only Unit here.
  static ModuleNode _position(String path, String role, ModuleNode process) =>
      _equipment(path, role, [_stop('$path.Dock', reader: true), process]);

  static ModuleNode _electrical(String path) {
    final test = '$path.Electrical';
    return _position(
        path,
        'electricalPosition',
        _equipment(test, 'electrical', [
          _device('$test.Contactor', _cylinder),
          _device('$test.Tester', 'project.moduleType.electricalTester'),
        ]));
  }

  static ModuleNode _testAndAssemble(String path) {
    final inspect = '$path.WP3.Inspection';
    final lid = '$path.WP4.LidAssembly';
    return _unit(path, 'testAndAssembly', [
      for (var i = 1; i <= 2; i++) _electrical('$path.WP$i'),
      _position(
          '$path.WP3',
          'visionPosition',
          _equipment(inspect, 'inspection', [
            _device('$inspect.Camera', 'std.moduleType.visionCamera'),
            _device('$inspect.Light', 'project.moduleType.light'),
          ])),
      _position(
          '$path.WP4',
          'lidPosition',
          _equipment(lid, 'lidAssembly', [
            _device('$lid.Bowl', 'project.moduleType.vibratoryBowl'),
            for (final name in ['Escapement', 'Slide', 'Z', 'Gripper'])
              _device('$lid.$name', _cylinder),
            _device('$lid.LidPresent', _sensor),
          ])),
    ]);
  }

  static ModuleNode _fastening(String path) {
    final tool = '$path.WP1.Fasten';
    final feed = '$tool.Feed';
    return _unit(path, 'fasteningStation', [
      _position(
          '$path.WP1',
          'fasteningPosition',
          _equipment(tool, 'fasten', [
            _device('$tool.AxisX', _axis),
            _device('$tool.AxisY', _axis),
            _device('$tool.Z', _cylinder),
            _device('$tool.Spindle', 'project.moduleType.spindle'),
            _equipment(feed, 'tubeFeeder', [
              _device('$feed.Escapement', _cylinder),
              _device('$feed.AirPulse', 'project.moduleType.valve'),
              _device('$feed.AtNose', _sensor),
            ]),
          ])),
    ]);
  }

  static ModuleNode _leak(String path) {
    final chamber = '$path.Chamber';
    return _position(
        path,
        'leakPosition',
        _equipment(chamber, 'leakChamber', [
          _device('$chamber.Door', _cylinder),
          _device('$chamber.Clamp', _cylinder),
          _device('$chamber.LeakTester', 'project.moduleType.leakTester'),
        ]));
  }

  static ModuleNode _transport(String path) => _unit(path, 'transferConveyor', [
        _device('$path.UpperDrive', 'project.moduleType.motor'),
        _device('$path.ReturnDrive', 'project.moduleType.motor'),
        _lift('$path.LiftIn'),
        _lift('$path.LiftOut'),
        _stop('$path.Meter'),
      ]);

  static ModuleNode _leakStation(String path) => _unit(path, 'leakStation', [
        _equipment('$path.Handling', 'handling', [
          _device('$path.Handling.Robot', 'std.moduleType.robot'),
          _device('$path.Handling.Gripper', _cylinder),
          _device('$path.Handling.PartPresent', _sensor),
        ]),
        for (var i = 1; i <= 3; i++) _leak('$path.WP$i'),
      ]);

  static final roots = List<ModuleNode>.unmodifiable([
    _transport('Conveyor'),
    _testAndAssemble('Station800'),
    _fastening('Station900'),
    _leakStation('Station1000'),
  ]);

  static final positions = List<ModuleNode>.unmodifiable(roots
      .expand((root) => root.children)
      .where((node) => node.typeKey.endsWith('Position')));

  static List<ModuleNode> positionsOf(String root) => [
        for (final wp in positions)
          if (wp.path.startsWith('$root.')) wp,
      ];

  static final readerStops = Set<String>.unmodifiable({
    for (final wp in positions)
      for (final child in wp.children)
        if (child.children
            .any((n) => n.typeKey == 'project.moduleType.rfidReader'))
          child.path,
  });

  /// Travel order around the single lane, starting on the rising deck.
  /// A travelling fixture reserves its destination, never an extra slot.
  static final slots = List<String>.unmodifiable([
    'Conveyor.LiftIn',
    'Conveyor.Meter',
    for (final wp in positions) '${wp.path}.Dock',
    'Conveyor.LiftOut.Entry',
    'Conveyor.LiftOut',
    'Conveyor.ReturnDrive',
    'Conveyor.LiftIn.Entry',
  ]);

  /// Stable parent-before-child order for the web build. No live values,
  /// sessions, stored panel settings or user data belong in this document.
  static Map<String, Object> manifest() {
    final modules = <Map<String, String>>[];
    void append(ModuleNode node, [String? parent]) {
      modules.add({
        'path': node.path,
        if (parent != null) 'parent': parent,
        'tier': node.type.name,
        'typeKey': node.typeKey,
      });
      for (final child in node.children) {
        append(child, node.path);
      }
    }

    roots.forEach(append);
    return {
      'schemaVersion': schemaVersion,
      'modules': modules,
      'slots': slots,
      'targetsMm': {
        for (final entry in recipes.entries)
          entry.key: [
            for (final p in entry.value) [p.x, p.y],
          ],
      },
    };
  }
}
