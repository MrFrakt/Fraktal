part of 'sim_repository.dart';

/// The integrated demo. All views are projections of the same scan.
class LineRepository extends SimRepository {
  static const _hosted = bool.fromEnvironment('fraktal.simulationOnly');
  late final LineEngine line;
  final _manual = <String, bool>{};
  final _channels = <String, List<IoChannel>>{};
  LineRepository({DateTime? epoch})
      : super(epoch: epoch ?? DateTime.now().subtract(lineTick * 480));

  @override
  void _build() {
    line = LineEngine(epoch: _epoch);
    for (var i = 0; i < 480; i++) {
      line.scan();
    }
    _tick = line.tick;
    _domains
      ..clear()
      ..['Cell1'] = _Domain(
          'Cell1', '800 + 900', const ['Conveyor', 'Station800', 'Station900'])
      ..['Cell2'] = _Domain('Cell2', '1000', const ['Station1000']);
    _access.clear();
    _rings.clear();
    for (final n in AutomaticLine.roots) {
      _access[n.path] = const AccessSession();
      _rings[n.path] = [];
    }
    for (final n in [...AutomaticLine.roots, ...AutomaticLine.positions]) {
      _units[n.path] = _Unit(n.path, const [UnitMode.auto, UnitMode.manual])
        ..running = true;
    }
    if (_hosted) bridge.attach(scenario);
  }

  void scenario(String name) {
    switch (name) {
      case 'jam':
        if (line.fault == null && !line.jammed) line.armed = true;
      case 'clear':
        line.clearObstruction();
      case 'reset':
        unawaited(operatorReset('Station1000'));
      case 'start':
        unawaited(start('Station1000'));
      case 'miss':
        line.missRead = true;
      case 'reject':
        line.rejectNext = true;
      case 'ack':
        line.loseAck = true;
      case 'online':
        line.mes.online = true;
      case 'offline':
        line.mes.online = false;
      case 'A3':
      case 'B4':
        unawaited(setModel('Conveyor', name));
    }
  }

  @override
  void dispose() {
    if (_hosted) bridge.detach();
    super.dispose();
  }

  @override
  void _step() {
    _tick++;
    for (final d in _domains.values) {
      if (d.energizingUntil >= 0 && _tick >= d.energizingUntil) {
        d.energizingUntil = -1;
        d.on = true;
      }
    }
    final previous = line.fault;
    line.scan(
        stopped: _units.values.where((u) => !u.running).map((u) => u.path));
    if (previous == null && line.fault != null) {
      _run('Station1000', false);
      _raise(Severity.high, 'project.reason.cylinderTimeout', line.fault!,
          ResetClass.manualReset,
          reason: 1030, ioTag: 'Clamp.InWork');
    }
    if (_hosted) {
      bridge.send({
        ...line.frame(trace: _tick % 4 == 0),
        'manual': _manual,
        'running': _units['Station1000']!.running
      });
    }
    if (_tick % 2 == 0) {
      _publish();
      _publishBus();
    }
  }

  Iterable<_Unit> _branch(String p) =>
      _units.values.where((u) => u.path == p || u.path.startsWith('$p.'));
  void _run(String p, bool value) {
    for (final u in _branch(p)) {
      u.running = value && u.mode == UnitMode.auto;
    }
  }

  @override
  Future<bool> operatorReset(String unitPath) async {
    if (!_units.containsKey(unitPath) ||
        !_accessFor(unitPath).permits(GatedAction.alarmReset)) return false;
    if (SimRepository._rootOfPath(unitPath) == 'Station1000' &&
        line.fault != null &&
        !line.reset()) return false;
    return super.operatorReset(unitPath);
  }

  @override
  Future<bool> start(String unitPath) async {
    if (!(await releaseReportStart(unitPath)).released) return false;
    _run(unitPath, true);
    _publish();
    return true;
  }

  @override
  Future<bool> stop(String unitPath) async {
    if (!_units.containsKey(unitPath) ||
        !_accessFor(unitPath).permits(GatedAction.startStop)) return false;
    _run(unitPath, false);
    _publish();
    return true;
  }

  @override
  Future<bool> setMode(String unitPath, UnitMode mode) async {
    final unit = _units[unitPath];
    if (unit == null ||
        !unit.modes.contains(mode) ||
        !_accessFor(unitPath).permits(GatedAction.modeChange)) return false;
    for (final u in _branch(unitPath)) {
      if (u.mode != mode) {
        u.mode = mode;
        u.running = false;
        _manual.removeWhere((key, _) => key.startsWith('${u.path}.'));
      }
    }
    _publish();
    return true;
  }

  @override
  Future<bool> setModel(String rootPath, String modelCode) async {
    if (!_access.containsKey(rootPath) ||
        !AutomaticLine.recipes.containsKey(modelCode) ||
        !_accessFor(rootPath).permits(GatedAction.changeover)) return false;
    line.requestedModel = modelCode == line.model ? null : modelCode;
    _publish();
    return true;
  }

  @override
  Future<bool> manualCommand(
      String unitPath, String targetPath, int value) async {
    final target = AutomaticLine.roots
        .firstWhere((n) => n.path == SimRepository._rootOfPath(unitPath),
            orElse: () => AutomaticLine.roots.first)
        .find(targetPath);
    if (target?.typeKey != 'std.moduleType.cylinder' ||
        _owningUnit(targetPath)?.path != unitPath ||
        (value != 1 && value != 2) ||
        _blocking(SimRepository._rootOfPath(unitPath)) ||
        !(await releaseReportManual(unitPath, targetPath, value)).released)
      return false;
    _manual[targetPath] = value == 2;
    _commandBusyUntil[targetPath] = _tick + 4;
    _audit('project.command.to${value == 2 ? 'Work' : 'Home'}', targetPath);
    _publish();
    return true;
  }

  @override
  void _publish() {
    if (_ctrl.isClosed) return;
    _channels.clear();
    _ctrl.add(AutomaticLine.roots.map(_snapshot).toList());
  }

  @override
  void _publishBus() {
    if (_bus.isClosed) return;
    final nodes = [
      for (final entry in _channels.entries)
        BusNode(
            name: entry.key,
            typeId: 'SIM',
            address: entry.key,
            channels: entry.value)
    ];
    _indexChannels(nodes);
    _bus.add(nodes);
  }

  ControlPowerFacet _linePower(String p) {
    final power = _power(p);
    final robot = SimRepository._rootOfPath(p) == 'Station1000';
    return ControlPowerFacet(
        requestedOn: power.requestedOn,
        controlOn: power.controlOn,
        transitioning: power.transitioning,
        rearmRequired: power.rearmRequired,
        diagnostic: power.diagnostic,
        groups: [
          for (final g in power.groups)
            PowerGroupStatus(
                name: g.kind == PowerGroupKind.driveGroup
                    ? (robot ? 'Robot' : 'Conveyor + XY')
                    : robot
                        ? 'Chambers'
                        : g.name,
                kind: g.kind == PowerGroupKind.heater
                    ? PowerGroupKind.valveZone
                    : g.kind,
                state: g.state,
                requestedOn: g.requestedOn,
                powerOn: g.powerOn,
                safetyPermit: g.safetyPermit,
                rearmRequired: g.rearmRequired,
                diagnostic: g.diagnostic,
                fieldbusLossReaction: g.fieldbusLossReaction)
        ]);
  }

  ModuleNode _snapshot(ModuleNode n) {
    final p = n.path, root = SimRepository._rootOfPath(p);
    final u = _units[p], owner = _owningUnit(p)!;
    final domain = _domainOf(root)!;
    final on = owner.running && _units[root]!.running;
    final isRoot = p == root;
    final candidates = line.stops.values.where((s) =>
        s.path.startsWith('$p.') || p == s.path || p.startsWith('${s.path}.'));
    final s = line.stops['${owner.path}.Dock'] ??
        (root == 'Conveyor' && p.contains('.') && !p.contains('.Entry')
            ? line.stops[p.split('.').take(2).join('.')]
            : null) ??
        (root == 'Station1000' && isRoot ? line.stops[line.faultTarget] : null) ??
        (p.contains('.Handling') ? line.stops[line.robot] : null) ??
        candidates.where((v) => v.chain.running).firstOrNull ??
        candidates.where((v) => v.uid != null).firstOrNull ??
        candidates.firstOrNull;
    final chain = u == null || s?.dock != true ? null : s!.chain;
    final a = s?.action ?? '';
    final busy = on &&
        (u != null ||
            (a.isNotEmpty &&
                (s!.chain.currentStep!.awaitsPath.startsWith(p) ||
                    p.startsWith(s.chain.currentStep!.awaitsPath))) ||
            (p.contains('.Handling') && line.robot != null) ||
            p.endsWith('Drive'));
    final fault = line.fault == p || line.fault?.startsWith('$p.') == true;
    final cylinder = n.typeKey == 'std.moduleType.cylinder';
    final sensor = n.typeKey == 'std.moduleType.digitalInput';
    final reader = n.name == 'Reader';
    final camera = n.name == 'Camera';
    final holding = s?.uid != null;
    final active = _manual[p] ??
        switch (n.name) {
          'Stopper' => s?.released != true,
          'AtStop' || 'OnDeck' => holding || (s != null && line.readPending(s.path)),
          'Lift' => line.deck(owner.path + '.' + p.split('.')[1]) > .5,
          'Exit' => line.exiting(p.substring(0, p.lastIndexOf('.'))),
          'Door' => !['', 'load', 'return', 'open'].contains(a),
          'Clamp' => ['fill', 'stabilize', 'measure', 'vent'].contains(a),
          'Contactor' => a == 'test' || a == 'contact',
          'Z' => ['seat', 'lower', 'torque'].contains(a),
          'Gripper' || 'PartPresent' => p.contains('.Handling')
              ? line.robot != null
              : ['grip', 'slide', 'seat'].contains(a),
          'AtNose' => a == 'lower',
          'LidPresent' => a == 'grip',
          'Slide' => a == 'slide' || a == 'seat',
          'Escapement' => a == 'feed' || a == 'supply',
          _ => busy,
        };
    if (n.type == ModuleType.controlModule) {
      final list = _channels.putIfAbsent(root, () => []);
      list.add(_io(
          n.name,
          n.typeKey,
          '$p.Signal',
          p,
          sensor || reader ? ChannelDir.input : ChannelDir.output,
          'SIM.$root.${list.length}',
          value: reader ? holding : active));
    }
    MotionFacet? motion;
    if (n.typeKey == 'std.moduleType.axis' && s != null) {
      final targets = AutomaticLine.recipes[line.model]!;
      double coord(int i) => i < 1 || i > targets.length
          ? 0
          : (n.name == 'AxisX' ? targets[i - 1].x : targets[i - 1].y)
              .toDouble();
      final t = coord(s.index);
      final start = coord(a == 'park' ? targets.length : s.index - 1);
      final moving = a == 'position' || a == 'park';
      motion = MotionFacet(
          actualPosition: moving ? start + (t - start) * s.progress : t,
          targetPosition: t,
          moving: on && moving,
          actualVelocity: on && moving ? t - start : 0);
    }
    final job = s?.job;
    final good = isRoot ? line.completed[p] ?? 0 : s?.good ?? 0;
    final nok = isRoot ? line.rejects[p] ?? 0 : s?.nok ?? 0;
    if (u != null) {
      u.good = good;
      u.nok = nok;
    }
    return ModuleNode(
        path: p,
        name: n.name,
        type: n.type,
        typeKey: n.typeKey,
        children: n.children.map(_snapshot).toList(),
        state: fault
            ? ExecState.error
            : _cmdState(p, busy ? ExecState.busy : ExecState.ready),
        faultActive: fault,
        blocking: _blocking(root),
        message: fault
            ? 'project.reason.cylinderTimeout'
            : isRoot && line.blocked
                ? 'project.line.drain'
                : isRoot && !line.mes.online
                    ? 'project.line.offline'
                    : reader && line.readPending(s!.path)
                        ? 'project.reason.readRetry'
                        : '',
        controlDomainId: domain.id,
        controlDomainName: domain.name,
        controlDomainMembers: domain.members,
        access: isRoot ? _access[root] : null,
        activeEvents: _alarms(p),
        ringEvents: _rings[p]?.reversed.toList() ?? const [],
        hostEvents:
            isRoot ? line.mes.eventsFor(root).reversed.toList() : const [],
        modeActive: u?.mode,
        supportedModes: u?.modes ?? const [],
        modelCode: line.model,
        availableModels:
            isRoot ? AutomaticLine.recipes.keys.toList() : const [],
        goodCount: good,
        nokCount: nok,
        controlPower: u == null ? null : _linePower(p),
        step: u == null
            ? null
            : chain?.currentInfo(
                    starved: !holding, blocked: s?.released == true) ??
                const StepInfo(),
        sequenceViewEnabled: chain != null,
        sequenceSteps: chain?.rows ?? const [],
        sequenceStepCount: chain?.steps.length ?? 0,
        currentStepElapsed: chain?.currentElapsed ?? Duration.zero,
        currentStepTimedOut: chain?.currentTimedOut ?? false,
        stepStats: chain?.stats ?? const [],
        cycle: chain?.lastProfile,
        cycleHistory: chain?.history ?? const [],
        lastCycleTime: chain?.lastCycleTime ?? Duration.zero,
        minCycleTime: chain?.bestCycleTime ?? Duration.zero,
        motion: motion,
        part: u != null || reader
            ? PartFacet(
                uid: job?.serial ?? s?.uid ?? '',
                present: holding,
                verdict: job == null ? Verdict.none : s!.verdict,
                records: job == null ? const [] : line.results(job.serial),
                parents: job == null
                    ? const []
                    : [job.carrier, job.order, job.lot, job.revision])
            : null,
        commands: cylinder
            ? const [
                CommandInfo(1, 'project.command.toHome'),
                CommandInfo(2, 'project.command.toWork')
              ]
            : const [],
        stateFlags: [
          if (sensor || cylinder) _flag('$p.Signal', active)
        ],
        publishedValues: {
          if (u != null) ...{
            'OutImm/MesPending': line.mes.pendingCount,
            'OutImm/MesOnline': line.mes.online
          },
          if (sensor || cylinder) 'OutImm/InWork': active,
          if (reader) ...{
            'OutImm/LastUid': s!.lastUid,
            'OutImm/TagPresent': holding,
            'OutImm/ReadQuality': line.readPending(s.path) ? 0 : 100
          },
          if (camera) ...{
            'OutCmd/JudgeOk': s!.verdict == Verdict.ok,
            'OutCmd/ResultData': s.records.firstOrNull?.value.toString() ?? '',
            'OutImm/InspectionCount': s.good + s.nok
          },
        });
  }
}
