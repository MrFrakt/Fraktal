/// HMI-local root-Unit scope. This is defense in depth: the PLC still performs
/// access and release checks, while this adapter prevents a configured HMI from
/// reading or addressing roots outside its administrator-selected assignment.
library;

import 'dart:async';
import '../domain/fieldbus.dart';
import '../domain/hmi_panel.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import 'plc_repository.dart';

class ScopedPlcRepository implements PlcRepository, PlcRepositoryWritePolicy {
  @override
  bool get readOnly => source.readOnly;
  final PlcRepository source;
  final _forest = StreamController<List<ModuleNode>>.broadcast();
  final _fieldbus = StreamController<List<BusNode>>.broadcast();
  late final StreamSubscription<List<ModuleNode>> _forestSub;
  late final StreamSubscription<List<BusNode>> _fieldbusSub;
  List<ModuleNode> _availableRoots = const [];
  List<BusNode> _availableBus = const [];
  Set<String> _allowedRoots;
  bool _configured;
  String? _moduleIoPath;

  ScopedPlcRepository(
    this.source, {
    Iterable<String> allowedRoots = const [],
    bool configured = false,
  })  : _allowedRoots = Set<String>.from(allowedRoots),
        _configured = configured {
    _forestSub = source.forest().listen((roots) {
      _availableRoots = roots;
      _publish();
    }, onError: _forest.addError);
    _fieldbusSub = source.fieldbus().listen((nodes) {
      _availableBus = nodes;
      _publishBus();
    }, onError: _fieldbus.addError);
  }

  List<ModuleNode> get availableRoots => List.unmodifiable(_availableRoots);

  void setScope(Iterable<String> rootPaths) {
    _allowedRoots = Set<String>.from(rootPaths);
    _configured = true;
    if (_moduleIoPath != null && !_allows(_moduleIoPath!)) {
      setModuleIoViewActive(null);
    }
    _publish();
    _publishBus();
  }

  // Both run from microtasks and source events, which may land after
  // dispose() closed the controller (M19).
  void _publish() {
    if (_forest.isClosed) return;
    _forest.add(_configured
        ? _availableRoots
            .where((root) => _allowedRoots.contains(root.path))
            .toList()
        : _availableRoots);
  }

  void _publishBus() {
    if (_fieldbus.isClosed) return;
    _fieldbus.add(_configured
        ? _availableBus.map(_filterBusNode).whereType<BusNode>().toList()
        : _availableBus);
  }

  BusNode? _filterBusNode(BusNode node) {
    final channels =
        node.channels.where((channel) => _allows(channel.modulePath)).toList();
    final children =
        node.children.map(_filterBusNode).whereType<BusNode>().toList();
    if (channels.isEmpty && children.isEmpty) return null;
    return BusNode(
      name: node.name,
      descriptionKey: node.descriptionKey,
      typeId: node.typeId,
      address: node.address,
      state: node.state,
      linkOk: node.linkOk,
      mappingValid: node.mappingValid,
      mappingDiagnosticKey: node.mappingDiagnosticKey,
      channels: channels,
      children: children,
    );
  }

  bool _allows(String path) =>
      !_configured ||
      _allowedRoots.any((root) => path == root || path.startsWith('$root.'));

  IoChannel? _findChannel(String path, List<BusNode> nodes) {
    for (final node in nodes) {
      for (final channel in node.channels) {
        if (channel.path == path) return channel;
      }
      final child = _findChannel(path, node.children);
      if (child != null) return child;
    }
    return null;
  }

  Future<bool> _bool(String path, Future<bool> Function() action) =>
      _allows(path) ? action() : Future.value(false);
  Future<void> _void(String path, Future<void> Function() action) =>
      _allows(path) ? action() : Future.value();

  @override
  Stream<List<ModuleNode>> forest() {
    scheduleMicrotask(_publish);
    return _forest.stream;
  }

  @override
  Stream<LinkState> linkState() => source.linkState();
  @override
  Stream<List<BusNode>> fieldbus() {
    scheduleMicrotask(_publishBus);
    return _fieldbus.stream;
  }

  @override
  Future<bool> login(String rootPath, String user, String secret) =>
      _bool(rootPath, () => source.login(rootPath, user, secret));
  @override
  Future<void> logout(String rootPath) =>
      _void(rootPath, () => source.logout(rootPath));
  @override
  Future<bool> setAccessLevel(
          String rootPath, GatedAction action, AccessLevel level) =>
      _bool(rootPath, () => source.setAccessLevel(rootPath, action, level));
  @override
  Future<bool> setSessionTimeout(String rootPath, Duration timeout) =>
      _bool(rootPath, () => source.setSessionTimeout(rootPath, timeout));
  @override
  Future<bool> setMode(String unitPath, UnitMode mode) =>
      _bool(unitPath, () => source.setMode(unitPath, mode));
  @override
  Future<bool> setModel(String rootPath, String modelCode) =>
      _bool(rootPath, () => source.setModel(rootPath, modelCode));
  @override
  Future<bool> start(String unitPath) =>
      _bool(unitPath, () => source.start(unitPath));
  @override
  Future<bool> stop(String unitPath) =>
      _bool(unitPath, () => source.stop(unitPath));
  @override
  Future<bool> controlOn(String unitPath) =>
      _bool(unitPath, () => source.controlOn(unitPath));
  @override
  Future<bool> controlOff(String unitPath) =>
      _bool(unitPath, () => source.controlOff(unitPath));
  @override
  Future<bool> operatorReset(String unitPath) =>
      _bool(unitPath, () => source.operatorReset(unitPath));
  @override
  Future<bool> lampTest(String unitPath) =>
      _bool(unitPath, () => source.lampTest(unitPath));
  @override
  Future<bool> setDecisionAnswer(String unitPath, int option) =>
      _bool(unitPath, () => source.setDecisionAnswer(unitPath, option));
  @override
  Future<bool> manualCommand(String unitPath, String targetPath, int value) =>
      !_allows(unitPath) || !_allows(targetPath)
          ? Future.value(false)
          : source.manualCommand(unitPath, targetPath, value);

  @override
  Future<bool> manualHeld(
    String unitPath,
    String targetPath,
    int value,
    bool held,
  ) => held && (!_allows(unitPath) || !_allows(targetPath))
      ? Future.value(false)
      : source.manualHeld(unitPath, targetPath, value, held);
  @override
  Future<bool> setRunStyle(String unitPath, RunStyle style) =>
      _bool(unitPath, () => source.setRunStyle(unitPath, style));
  @override
  Future<void> stepRequest(String unitPath) =>
      _void(unitPath, () => source.stepRequest(unitPath));
  @override
  Future<void> setHoldRun(String unitPath, bool held) => held
      ? _void(unitPath, () => source.setHoldRun(unitPath, true))
      : source.setHoldRun(unitPath, false);
  @override
  Future<ReleaseReport> releaseReportStart(String unitPath) => _allows(unitPath)
      ? source.releaseReportStart(unitPath)
      : Future.value(_outsideScope);
  @override
  Future<ReleaseReport> releaseReportManual(
          String unitPath, String targetPath, int commandValue) =>
      _allows(unitPath) && _allows(targetPath)
          ? source.releaseReportManual(unitPath, targetPath, commandValue)
          : Future.value(_outsideScope);
  @override
  Future<ReleaseReport> releaseReportAction(
          String unitPath, GatedAction action) =>
      _allows(unitPath)
          ? source.releaseReportAction(unitPath, action)
          : Future.value(_outsideScope);
  @override
  Future<bool> resetOee(String unitPath) =>
      _bool(unitPath, () => source.resetOee(unitPath));
  @override
  Future<bool> writeConfig(String nodePath, CfgField field, String value,
          {int modelIndex = 0}) =>
      _bool(
          nodePath,
          () => source.writeConfig(nodePath, field, value,
              modelIndex: modelIndex));
  @override
  Future<List<CfgField>?> queryModelConfig(String rootPath, int modelIndex) =>
      _allows(rootPath)
          ? source.queryModelConfig(rootPath, modelIndex)
          : Future.value(null);
  @override
  Future<bool> setClassLevel(String rootPath, String classId, AccessLevel level,
          {required bool forWrite}) =>
      _bool(
          rootPath,
          () => source.setClassLevel(rootPath, classId, level,
              forWrite: forWrite));
  @override
  Future<String> registerPanel(String rootPath, HmiPanel panel) =>
      _panel(rootPath, () => source.registerPanel(rootPath, panel));
  @override
  Future<String> removePanel(String rootPath, String panelId) =>
      _panel(rootPath, () => source.removePanel(rootPath, panelId));
  @override
  Future<String> panelHeartbeat(String rootPath, HmiPanel panel) =>
      _panel(rootPath, () => source.panelHeartbeat(rootPath, panel));

  // The registry belongs to the controller, not to one Unit: the owning root
  // may be outside this panel's assignment, so any root of the station counts.
  Future<String> _panel(String rootPath, Future<String> Function() call) =>
      _availableRoots.any((root) => root.path == rootPath)
          ? call()
          : Future.value(kPanelNoAnswer);

  @override
  Future<List<ConfigSetInfo>?> listConfigSets(String rootPath) =>
      _allows(rootPath) ? source.listConfigSets(rootPath) : Future.value(null);
  @override
  Future<bool> saveConfigSet(String rootPath, String name, CfgKind kind) =>
      _bool(rootPath, () => source.saveConfigSet(rootPath, name, kind));
  @override
  Future<bool> loadConfigSet(String rootPath, String name) =>
      _bool(rootPath, () => source.loadConfigSet(rootPath, name));
  @override
  Future<bool> deleteConfigSet(String rootPath, String name) =>
      _bool(rootPath, () => source.deleteConfigSet(rootPath, name));
  @override
  Future<String?> exportConfigSet(String rootPath, String name) =>
      _allows(rootPath)
          ? source.exportConfigSet(rootPath, name)
          : Future.value(null);
  @override
  Future<bool> createModel(String rootPath, String code,
          {int sourceModel = 0, String sourceSet = ''}) =>
      _bool(
          rootPath,
          () => source.createModel(rootPath, code,
              sourceModel: sourceModel, sourceSet: sourceSet));
  @override
  Future<String?> exportCurrentConfig(String rootPath, CfgKind kind,
          {int modelIndex = 0}) =>
      _allows(rootPath)
          ? source.exportCurrentConfig(rootPath, kind, modelIndex: modelIndex)
          : Future.value(null);
  @override
  Future<bool> importConfigSet(String rootPath, String document) =>
      _bool(rootPath, () => source.importConfigSet(rootPath, document));
  @override
  Future<bool> acknowledgeConfigRestore(String rootPath) =>
      _bool(rootPath, () => source.acknowledgeConfigRestore(rootPath));
  @override
  Future<String> configSetRejection(String rootPath) => _allows(rootPath)
      ? source.configSetRejection(rootPath)
      : Future.value('');
  @override
  Future<bool> shelveAlarm(String unitPath, String sourcePath,
          String description, Duration duration) =>
      !_allows(unitPath) || !_allows(sourcePath)
          ? Future.value(false)
          : source.shelveAlarm(unitPath, sourcePath, description, duration);
  @override
  Future<bool> unshelveAlarm(
          String unitPath, String sourcePath, String description) =>
      !_allows(unitPath) || !_allows(sourcePath)
          ? Future.value(false)
          : source.unshelveAlarm(unitPath, sourcePath, description);
  @override
  Future<bool> forceChannel(String rootPath, String channelPath,
      {required bool force, bool boolValue = false, double analogValue = 0}) {
    final channel = _findChannel(channelPath, _availableBus);
    final ownerMatches = channel != null &&
        (channel.modulePath == rootPath ||
            channel.modulePath.startsWith('$rootPath.'));
    if (!_allows(rootPath) ||
        channel == null ||
        !channel.forceable ||
        !_allows(channel.modulePath) ||
        !ownerMatches) return Future.value(false);
    return source.forceChannel(rootPath, channelPath,
        force: force, boolValue: boolValue, analogValue: analogValue);
  }

  @override
  bool get fieldbusExpected => source.fieldbusExpected;

  @override
  void setFieldbusViewActive(bool active) =>
      source.setFieldbusViewActive(active);

  @override
  void setModuleIoViewActive(String? modulePath) {
    _moduleIoPath =
        modulePath != null && _allows(modulePath) ? modulePath : null;
    source.setModuleIoViewActive(_moduleIoPath);
  }

  @override
  void setModuleDetailActive(
    String rootPath,
    bool active, {
    Set<String>? containers,
  }) {
    if (active && !_allows(rootPath)) return;
    source.setModuleDetailActive(rootPath, active, containers: containers);
  }

  static const _outsideScope = ReleaseReport(false, [
    ReleaseReason('std.release.outsideAssignment', ReleaseKind.access),
  ]);

  @override
  void dispose() {
    unawaited(_forestSub.cancel());
    unawaited(_fieldbusSub.cancel());
    source.dispose();
    unawaited(_forest.close());
    unawaited(_fieldbus.close());
  }
}
