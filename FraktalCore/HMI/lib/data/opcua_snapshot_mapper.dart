library;

import 'legacy_reason_codes.dart';
import 'package:fraktal_cluster/src/panel_registry_reader.dart';

import '../domain/fieldbus.dart';
import '../domain/module_node.dart';
import '../domain/types.dart';
import '../localization/reason_catalog.g.dart';
import 'opcua_browse_paths.dart';
import 'opcua_freshness.dart' show opcUaMaxDurationMicroseconds;

class OpcUaProjection {
  final List<ModuleNode> forest;
  final List<BusNode> fieldbus;
  final Map<String, String> browsePathByModulePath;
  final List<String> discardedAliases;

  const OpcUaProjection({
    required this.forest,
    required this.fieldbus,
    required this.browsePathByModulePath,
    this.discardedAliases = const [],
  });
}

/// Maps a transport-neutral flat OPC UA browse snapshot into the domain model.
/// The mapper keys off the normative Status member, never a concrete FB type.
class OpcUaSnapshotMapper {
  OpcUaProjection map(Map<String, Object?> document,
      {Map<String, List<CfgField>> configByModulePath = const {}}) {
    final rawValues = document['values'];
    if (rawValues is! Map) {
      throw const FormatException('OPC UA snapshot has no values object.');
    }
    final values = <String, Object?>{
      for (final entry in rawValues.entries) '${entry.key}': entry.value,
    };
    final rawDataValues = document['dataValues'];
    final dataValues = rawDataValues is Map
        ? <String, Object?>{
            for (final entry in rawDataValues.entries)
              '${entry.key}': entry.value,
          }
        : const <String, Object?>{};
    final candidatesByIdentity = <String, _ModuleCandidate>{};
    final discardedAliases = <String>[];
    for (final entry in values.entries) {
      if (!entry.key.endsWith('/Status/Name') || entry.value is! String) {
        continue;
      }
      final base =
          entry.key.substring(0, entry.key.length - '/Status/Name'.length);
      final type = _integer(values['$base/Status/ModuleType']);
      if (type <= ModuleType.none.index || type >= ModuleType.values.length) {
        continue;
      }
      final identity = entry.value as String;
      final browseName = base.substring(base.lastIndexOf('/') + 1);
      final localName = identity.substring(identity.lastIndexOf('.') + 1);
      // TF6100 can expose REFERENCE TO aliases whose Status still describes
      // the referenced module. Nested Status.Name is the full Fraktal path, so
      // compare its final segment with the local OPC UA browse name.
      if (browseName != localName) {
        discardedAliases.add('$base -> $identity');
        continue;
      }
      final candidate =
          _ModuleCandidate(base, identity, localName, ModuleType.values[type]);
      final existing = candidatesByIdentity[identity];
      if (existing == null) {
        candidatesByIdentity[identity] = candidate;
      } else {
        final preferred = _preferCanonical(existing, candidate);
        final alias = identical(preferred, existing) ? candidate : existing;
        candidatesByIdentity[identity] = preferred;
        discardedAliases.add('${alias.browsePath} -> $identity');
      }
    }

    for (final candidate in candidatesByIdentity.values) {
      final separator = candidate.identity.lastIndexOf('.');
      if (separator < 0) continue;
      final parentIdentity = candidate.identity.substring(0, separator);
      candidate.parent = candidatesByIdentity[parentIdentity];
      candidate.parent?.children.add(candidate);
    }

    // Loop-invariant: the candidate path set does not depend on the module being
    // projected, so it is built ONCE per snapshot instead of once per module.
    // Rebuilding it inside project() made mapping O(modules x symbols) with a
    // fresh ~15k-entry Set allocated per module — the dominant cost of a refresh
    // (~1.1s on a 15k-symbol tree), which blocked the UI isolate and with it
    // every command's ack poll. Still a Set: it must stay deduplicated across
    // values/dataValues so a path present in both is projected once.
    final candidatePaths = <String>{...values.keys, ...dataValues.keys};
    // O(1) "has children" index for the indexed-array probes (see
    // buildBrowseParentPaths): built once per snapshot, reused by every module.
    final parentPaths = buildBrowseParentPaths(values.keys);

    final browseByModule = <String, String>{};
    ModuleNode project(_ModuleCandidate candidate) {
      final path = candidate.identity;
      browseByModule[path] = candidate.browsePath;
      final base = candidate.browsePath;
      final state = _enumAt(ExecState.values,
          _integer(values['$base/Status/State']), ExecState.ready);
      final isUnit = candidate.type == ModuleType.unit;
      final modeValue =
          _integer(values['$base/ModeActivePublished'], fallback: -1);
      final runStyleValue = _integer(values['$base/RunStyle'], fallback: 0);
      final currentMode = modeValue >= 0 && modeValue < UnitMode.values.length
          ? UnitMode.values[modeValue]
          : null;
      final accessLevel = _enumAt(AccessLevel.values,
          _integer(values['$base/Access/CurrentLevel']), AccessLevel.none);
      final required = <AccessLevel>[];
      for (var i = 0; i < GatedAction.values.length; i++) {
        final raw = _arrayElement(values, '$base/Access/Policy/Required', i,
            parentPaths: parentPaths);
        required
            .add(_enumAt(AccessLevel.values, _integer(raw), AccessLevel.admin));
      }
      final commandCount = _integer(values['$base/CatalogCount'])
          .clamp(0, values.length);
      final commands = <CommandInfo>[];
      for (var i = 1; i <= commandCount; i++) {
        final prefix = _indexedPrefix(values, '$base/Catalog', i,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        commands.add(CommandInfo(
          _integer(values['$prefix/Value']),
          _string(values['$prefix/Label']),
          // E_CommandStyle: 0 = ONESHOT, 1 = HELD. Anything else is treated as
          // oneShot, which is fail-safe - a held control rendered as one-shot
          // cannot leave motion running.
          style: _integer(values['$prefix/Style']) == 1
              ? CommandStyle.held
              : CommandStyle.oneShot,
        ));
      }
      final children = candidate.children.map(project).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      final childBrowsePrefixes = [
        for (final child in candidate.children) '${child.browsePath}/',
      ];
      final publishedValues = <String, Object?>{};
      final publishedTags = <String, PublishedTagValue>{};
      final browsePrefix = '$base/';
      for (final fullPath in candidatePaths) {
        if (!fullPath.startsWith(browsePrefix)) continue;
        if (childBrowsePrefixes
            .any((childPrefix) => fullPath.startsWith(childPrefix))) {
          continue;
        }
        final tag = _publishedTag(dataValues[fullPath], values[fullPath]);
        final value = tag.value;
        if (value != null &&
            value is! bool &&
            value is! num &&
            value is! String) {
          continue;
        }
        final relative = fullPath.substring(browsePrefix.length);
        if (!_customBindable(relative)) continue;
        if (tag.usable && value != null) publishedValues[relative] = value;
        publishedTags[relative] = tag;
      }
      final supportedModes = isUnit
          ? [
              for (var i = 0; i < UnitMode.values.length; i++)
                if (_arrayElement(values, '$base/SupportedModesPublished', i,
                        parentPaths: parentPaths) ==
                    true)
                  UnitMode.values[i],
            ]
          : const <UnitMode>[];
      final supportedRunStyles = isUnit
          ? [
              for (var i = 0; i < RunStyle.values.length; i++)
                if (_arrayElement(
                        values, '$base/SupportedRunStylesPublished', i,
                        parentPaths: parentPaths) ==
                    true)
                  RunStyle.values[i],
            ]
          : const <RunStyle>[];
      final modePolicy = <UnitMode, ModePolicy>{};
      if (isUnit) {
        for (var i = 0; i < UnitMode.values.length; i++) {
          final prefix = _indexedPrefix(values, '$base/ModePolicy', i + 1,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          modePolicy[UnitMode.values[i]] = ModePolicy(
            _enumAt(ModeSwitchShield.values, _integer(values['$prefix/Shield']),
                ModeSwitchShield.confirm),
            _enumAt(ModeSwitchStyle.values, _integer(values['$prefix/Style']),
                ModeSwitchStyle.graceful),
          );
        }
      }

      final availableModels = <String>[];
      final availableModelCount = _integer(values['$base/AvailableModelCount'])
          .clamp(0, values.length);
      for (var i = 1; i <= availableModelCount; i++) {
        final prefix = _indexedPrefix(values, '$base/AvailableModels', i,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        final code = _string(values['$prefix/ModelCode']);
        if (code.isNotEmpty) availableModels.add(code);
      }

      final stepNo = _integer(values['$base/CurrentStep/StepNo']);
      StepInfo? step;
      if (isUnit && stepNo != 0) {
        final conds = <CondInfo>[];
        for (var i = 1; i <= 8; i++) {
          final prefix = _indexedPrefix(values, '$base/CurrentStep/Conds', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          final label = _string(values['$prefix/Label']);
          if (label.isNotEmpty) {
            conds.add(CondInfo(label, _boolean(values['$prefix/Ok'])));
          }
        }
        step = StepInfo(
          stepNo: stepNo,
          stepName: _string(values['$base/CurrentStep/StepName']),
          awaitingLabel: _string(values['$base/CurrentStep/AwaitingLabel']),
          timeClass: _enumAt(TimeClass.values,
              _integer(values['$base/CurrentStep/TimeClass'] ??
                  values['$base/CurrentStep/Class']), TimeClass.work),
          expected: _duration(values['$base/CurrentStep/ExpectedTime']),
          conds: conds,
          starved: _boolean(values['$base/Starved']),
          blocked: _boolean(values['$base/Blocked']),
        );
      }

      // §8.11.4 — cycle profile, trend ring, throughput markers (Units)
      CycleProfile? cycle;
      final cycleHistory = <CycleSummary>[];
      var lastCycleTime = Duration.zero;
      var minCycleTime = Duration.zero;
      MachineState? machineState;
      if (isUnit) {
        final profileBase = '$base/Profiler/LastCycle';
        final cycleNo = _integer(values['$profileBase/CycleNo']);
        if (cycleNo > 0) {
          final steps = <StepTiming>[];
          final nSteps = _integer(values['$profileBase/NSteps'])
              .clamp(0, values.length);
          for (var i = 1; i <= nSteps; i++) {
            final prefix = _indexedPrefix(values, '$profileBase/Steps', i,
                parentPaths: parentPaths);
            if (prefix == null) continue;
            steps.add(StepTiming(
              _integer(values['$prefix/StepNo']),
              _string(values['$prefix/StepName']),
              _enumAt(
                  TimeClass.values,
                  _integer(values['$prefix/TimeClass'] ??
                      values['$prefix/Class']),
                  TimeClass.work),
              _duration(values['$prefix/Duration']),
              _duration(values['$prefix/Expected']),
            ));
          }
          cycle = CycleProfile(
            cycleNo: cycleNo,
            total: _duration(values['$profileBase/Total']),
            workTime: _duration(values['$profileBase/WorkTime']),
            waitTime: _duration(values['$profileBase/WaitTime']),
            steps: steps,
          );
        }
        lastCycleTime = _duration(values['$base/Profiler/LastCycleTime']);
        minCycleTime = _duration(values['$base/Profiler/MinCycleTime']);
        final head = _integer(values['$base/Profiler/HistoryHead']);
        if (head > 0) {
          // ring -> chronological list, oldest..newest, skipping empty slots
          const ringSize = 60; // PL_Fraktal.MAX_CYCLE_HISTORY
          for (var offset = 1; offset <= ringSize; offset++) {
            final index = ((head - 1 + offset) % ringSize) + 1;
            final prefix = _indexedPrefix(
                values, '$base/Profiler/History', index,
                parentPaths: parentPaths);
            if (prefix == null) continue;
            if (_integer(values['$prefix/CycleNo']) == 0) continue;
            cycleHistory.add(CycleSummary(
              cycleNo: _integer(values['$prefix/CycleNo']),
              total: _duration(values['$prefix/Total']),
              workTime: _duration(values['$prefix/WorkTime']),
              waitTime: _duration(values['$prefix/WaitTime']),
              byClass: [
                for (var c = 0; c < TimeClass.values.length; c++)
                  _duration(_arrayElement(values, '$prefix/ByClass', c,
                      parentPaths: parentPaths)),
              ],
            ));
          }
        }
        final machineStateValue =
            _integer(values['$base/MachineState'], fallback: -1);
        machineState = machineStateValue >= 0 &&
                machineStateValue < MachineState.values.length
            ? MachineState.values[machineStateValue]
            : null;
      }
      // §3.12 derived state flags, bounded by the published count.
      final stateFlags = <StateFlag>[];
      final stateFlagCount = _integer(values['$base/StateFlagCount'])
          .clamp(0, values.length);
      for (var i = 1; i <= stateFlagCount; i++) {
        final prefix = _indexedPrefix(values, '$base/StateFlags', i,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        final key = _string(values['$prefix/Key']);
        if (key.isEmpty) continue;      // a slot the PLC never published
        stateFlags.add(StateFlag(
          key: key,
          value: _boolean(values['$prefix/Value']),
          since: _nonPlaceholderDateTime(values['$prefix/Since']),
          stale: _boolean(values['$prefix/Stale']),
        ));
      }
      // §3.13 the per-leg cursor: which row each concurrent leg is running, and
      // for how long. Indexed by branch, so it is ~10 entries however long the
      // chain is — small enough to stay in the cyclic read, which is why the chart
      // is already correct the instant its tab opens.
      final liveRows = <int, _SequenceCursor>{};
      for (var b = 0; b <= _maxParallelBranches; b++) {
        final prefix = _indexedPrefix(values, '$base/ActiveSteps', b + 1,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        final row = _integer(values['$prefix/RowIdx']);
        if (row < 1) continue;          // this leg has no active step
        liveRows[row] = _SequenceCursor(
          elapsed: _duration(values['$prefix/Elapsed']),
          timedOut: _boolean(values['$prefix/TimedOut']),
        );
      }
      // §6.9 annotations: the errors and messages currently attached to rows,
      // indexed by the row they belong to so the join below is a lookup.
      final errorNotes = <int, _SequenceNote>{};
      final messageNotes = <int, _SequenceNote>{};
      final noteCount = _integer(values['$base/SequenceAnnotationCount'])
          .clamp(0, values.length);
      for (var i = 1; i <= noteCount; i++) {
        final prefix = _indexedPrefix(values, '$base/SequenceAnnotations', i,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        final row = _integer(values['$prefix/RowIdx']);
        if (row < 1) continue;          // freed slot
        final note = _SequenceNote(
          key: _string(values['$prefix/Key']),
          sourcePath: _string(values['$prefix/SourcePath']),
        );
        if (_boolean(values['$prefix/IsError'])) {
          errorNotes[row] = note;
        } else {
          messageNotes[row] = note;
        }
      }
      // §3.13 sequence flow chart rows, bounded by the published count.
      final sequenceSteps = <SequenceStep>[];
      final sequenceCount = _integer(values['$base/SequenceStepCount'])
          .clamp(0, values.length);
      for (var i = 1; i <= sequenceCount; i++) {
        final prefix = _indexedPrefix(values, '$base/SequenceSteps', i,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        // The row arrives from three places and is joined here so nothing above
        // this line has to know: live scalars from the cyclic/on-demand read, the
        // static text from the §3.10.2 manifest (published under these SAME paths,
        // so it reads identically), and error/message text from the sparse
        // annotation table below, keyed by row index.
        final note = errorNotes[i];
        final message = messageNotes[i];
        final live = liveRows[i];
        sequenceSteps.add(SequenceStep(
          stepNo: _integer(values['$prefix/StepNo']),
          defined: values.containsKey('$prefix/StepNo') ||
              _string(values['$prefix/StepName']).isNotEmpty,
          branch: _integer(values['$prefix/Branch']),
          // Liveness comes from the cursor, not the row: a row is active exactly
          // when some leg's cursor points at it.
          active: live != null,
          elapsed: live?.elapsed ?? Duration.zero,
          timedOut: live?.timedOut ?? false,
          stepName: _string(values['$prefix/StepName']),
          awaitingLabel: _string(values['$prefix/AwaitingLabel']),
          awaitsPath: _string(values['$prefix/AwaitsPath']),
          timeClass: _enumAt(TimeClass.values,
              _integer(values['$prefix/TimeClass']), TimeClass.work),
          expected: _duration(values['$prefix/ExpectedTime']),
          visited: _boolean(values['$prefix/Visited']),
          lastDuration: _duration(values['$prefix/LastDuration']),
          // The FLAG is authoritative, not the note: an annotation table that
          // filled up costs the text, never the mark (PLC §5.6), so a marked row
          // with no note renders marked and simply has nothing extra to say.
          errorActive: _boolean(values['$prefix/ErrorActive']),
          errorSourcePath: note?.sourcePath ?? '',
          warningActive: _boolean(values['$prefix/WarningActive']),
          warningKey: message?.key ?? '',
          warningSourcePath: message?.sourcePath ?? '',
        ));
      }
      final stepStats = <StepStat>[];
      if (isUnit) {
        for (var i = 1; i <= 32; i++) {
          final prefix = _indexedPrefix(values, '$base/Profiler/StepStats', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          if (_integer(values['$prefix/Count']) == 0) continue;
          stepStats.add(StepStat(
            _integer(values['$prefix/Id']),
            _string(values['$prefix/Label']),
            _enumAt(
                TimeClass.values,
                _integer(values['$prefix/TimeClass'] ??
                    values['$prefix/Class']),
                TimeClass.work),
            _duration(values['$prefix/Avg']),
            _duration(values['$prefix/Maximum']),
          ));
        }
      }
      // §8.11.4(a) — module command timing (any tier that ran commands)
      final commandTimings = <CommandTiming>[];
      for (var i = 1; i <= 8; i++) {
        final prefix = _indexedPrefix(values, '$base/Timing/Rows', i,
            parentPaths: parentPaths);
        if (prefix == null) continue;
        if (_integer(values['$prefix/Count']) == 0) continue;
        commandTimings.add(CommandTiming(
          _integer(values['$prefix/Id']),
          _string(values['$prefix/Label']),
          _integer(values['$prefix/Count']),
          _duration(values['$prefix/Last']),
          _duration(values['$prefix/Minimum']),
          _duration(values['$prefix/Maximum']),
          _duration(values['$prefix/Avg']),
        ));
      }

      DecisionRequest? decision;
      final prompt = _string(values['$base/Decision/Prompt']);
      if (isUnit && prompt.isNotEmpty) {
        final options = <String>[];
        for (var i = 0; i < 6; i++) {
          final option = _string(_arrayElement(
              values, '$base/Decision/Options', i,
              parentPaths: parentPaths));
          if (option.isNotEmpty) options.add(option);
        }
        final plcDefault = _integer(values['$base/Decision/Default']);
        decision = DecisionRequest(
          prompt: prompt,
          options: options,
          defaultOption: plcDefault > 0 ? plcDefault - 1 : -1,
        );
      }

      // §8.3/§8.9 — hydrate the real PLC alarm surface. Active slots are
      // sparse, so scan the fixed bound instead of trusting NActive as an index.
      final activeEvents = <AlarmEvent>[];
      final ringEvents = <AlarmEvent>[];
      final hostEvents = <HostEvent>[];
      final alarmMeta = <AlarmMeta>[
        // §8.9 generated standard catalog. The manifest carries the same data so
        // non-HMI clients can discover it; this local projection also gives a
        // deterministic fallback during an older/partial server rollout.
        for (final reasonCode in generatedReasonSymbolByCode.keys)
          AlarmMeta(
            reasonCode,
            reasonActionKey(reasonCode),
            reasonConsequenceKey(reasonCode),
            priority: _enumAt(
              Severity.values,
              generatedReasonPriorityByCode[reasonCode] ?? 0,
              Severity.low,
            ),
            category: _enumAt(
              AlarmCategory.values,
              generatedReasonCategoryByCode[reasonCode] ?? 0,
              AlarmCategory.process,
            ),
            shelvable: generatedReasonShelvableByCode[reasonCode] ?? false,
          ),
      ];
      if (isUnit) {
        for (var i = 1; i <= 16; i++) {
          final prefix = _indexedPrefix(values, '$base/AlarmLog/Active', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          final event = _alarmEvent(values, prefix, active: true);
          if (event != null) activeEvents.add(event);
        }
        final ringHead = _integer(values['$base/AlarmLog/RingHead']);
        if (ringHead > 0) {
          for (var offset = 0; offset < 64; offset++) {
            final index = ((ringHead - 1 - offset + 64) % 64) + 1;
            final prefix = _indexedPrefix(values, '$base/AlarmLog/Ring', index,
                parentPaths: parentPaths);
            if (prefix == null) continue;
            final event = _alarmEvent(values, prefix, active: false);
            if (event != null) ringEvents.add(event);
          }
        }
        final hostRingHead = _integer(values['$base/HostEvents/RingHead']);
        final hostCapacity =
            _integer(values['$base/HostEvents/Capacity']).clamp(0, 1024);
        final hostCount =
            _integer(values['$base/HostEvents/Count']).clamp(0, hostCapacity);
        if (hostRingHead > 0 && hostCapacity > 0) {
          for (var offset = 0; offset < hostCount; offset++) {
            final index =
                ((hostRingHead - 1 - offset + hostCapacity) % hostCapacity) + 1;
            final prefix = _indexedPrefix(
              values,
              '$base/HostEvents/Ring',
              index,
              parentPaths: parentPaths,
            );
            if (prefix == null) continue;
            final sequence = _integer(values['$prefix/Sequence']);
            final kind = _enumAt(
              HostEventKind.values,
              _integer(values['$prefix/Kind']),
              HostEventKind.none,
            );
            if (sequence == 0 || kind == HostEventKind.none) continue;
            hostEvents.add(
              HostEvent(
                sequence: sequence,
                kind: kind,
                stationPath: _string(values['$prefix/StationPath']),
                partUid: _string(values['$prefix/PartUid']),
                subject: _string(values['$prefix/Subject']),
                value: _string(values['$prefix/Value']),
                stamp: _nonPlaceholderDateTime(values['$prefix/Stamp']),
                timeSynchronized: _boolean(values['$prefix/TimeSynchronized']),
                verdict: _enumAt(
                  Verdict.values,
                  _integer(values['$prefix/Verdict']),
                  Verdict.none,
                ),
                reasonCode: _integer(values['$prefix/ReasonCode']),
              ),
            );
          }
        }
        final metaCount = _integer(values['$base/AlarmLog/MetaCount'])
            .clamp(0, values.length);
        for (var i = 1; i <= metaCount; i++) {
          final prefix = _indexedPrefix(values, '$base/AlarmLog/Meta', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          final reasonCode = _integer(values['$prefix/ReasonCode']);
          if (reasonCode == 0) continue;
          alarmMeta.removeWhere((meta) => meta.reasonCode == reasonCode);
          alarmMeta.add(
            AlarmMeta(
              reasonCode,
              _string(values['$prefix/OperatorAction']),
              _string(values['$prefix/Consequence']),
              priority: _enumAt(
                Severity.values,
                _integer(
                  values['$prefix/Priority'],
                  fallback: generatedReasonPriorityByCode[reasonCode] ?? 0,
                ),
                _enumAt(
                  Severity.values,
                  generatedReasonPriorityByCode[reasonCode] ?? 0,
                  Severity.low,
                ),
              ),
              category: _enumAt(
                AlarmCategory.values,
                _integer(
                  values['$prefix/Category'],
                  fallback: generatedReasonCategoryByCode[reasonCode] ?? 0,
                ),
                _enumAt(
                  AlarmCategory.values,
                  generatedReasonCategoryByCode[reasonCode] ?? 0,
                  AlarmCategory.process,
                ),
              ),
              shelvable: _boolean(values['$prefix/Shelvable']),
            ),
          );
        }
      }

      PartFacet? part;
      if (isUnit) {
        final records = <MeasRecord>[];
        for (var i = 1; i <= 32; i++) {
          final prefix = _indexedPrefix(values, '$base/Part/Result/Records', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          final recordName = _string(values['$prefix/Name']);
          if (recordName.isEmpty) continue;
          records.add(MeasRecord(
            recordName,
            _number(values['$prefix/Value']),
            _number(values['$prefix/Minimum']),
            _number(values['$prefix/Maximum']),
            _number(values['$prefix/Target']),
            _string(values['$prefix/Unit']),
            _boolean(values['$prefix/InTol']),
          ));
        }
        final uid = _string(values['$base/Part/Uid']);
        final present = _boolean(values['$base/Part/Present']);
        if (present || uid.isNotEmpty || records.isNotEmpty) {
          final reasonCode = _integer(values['$base/Part/Result/ReasonCode']);
          part = PartFacet(
            uid: uid,
            present: present,
            verdict: _enumAt(Verdict.values,
                _integer(values['$base/Part/Result/Verdict']), Verdict.none),
            reason: reasonDescriptionKey(reasonCode, ''),
            records: records,
            parents: _stringArray(values, '$base/Part/Parents'),
          );
        }
      }

      SafetyFacet? safety;
      if (_boolean(values['$base/Safety/Present'])) {
        final devices = <SafetyDeviceStatus>[];
        final count = _integer(values['$base/Safety/DeviceCount']);
        for (var i = 1; i <= count && i <= 16; i++) {
          final prefix = _indexedPrefix(values, '$base/Safety/Devices', i,
              parentPaths: parentPaths);
          if (prefix == null || !_boolean(values['$prefix/Present'])) continue;
          devices.add(SafetyDeviceStatus(
            name: _string(values['$prefix/Name']),
            description: _string(values['$prefix/Description']),
            kind: _enumAt(SafetyDeviceKind.values,
                _integer(values['$prefix/Kind']), SafetyDeviceKind.other),
            state: _enumAt(SafetyState.values,
                _integer(values['$prefix/State']), SafetyState.unavailable),
            ready: _boolean(values['$prefix/Ready']),
            demandActive: _boolean(values['$prefix/DemandActive']),
            safeStateActive: _boolean(values['$prefix/SafeStateActive']),
            resetRequired: _boolean(values['$prefix/ResetRequired']),
            faultActive: _boolean(values['$prefix/FaultActive']),
            mutingActive: _boolean(values['$prefix/MutingActive']),
            bridgeActive: _boolean(values['$prefix/BridgeActive']),
            fieldbusHealthy: _boolean(values['$prefix/FieldbusHealthy']),
            affectedPowerMask: _integer(values['$prefix/AffectedPowerMask']),
          ));
        }
        safety = SafetyFacet(
          allSafe: _boolean(values['$base/Safety/AllSafe']),
          demandActive: _boolean(values['$base/Safety/DemandActive']),
          resetRequired: _boolean(values['$base/Safety/ResetRequired']),
          faultActive: _boolean(values['$base/Safety/FaultActive']),
          mutingActive: _boolean(values['$base/Safety/MutingActive']),
          bridgeActive: _boolean(values['$base/Safety/BridgeActive']),
          stopRequested: _boolean(values['$base/Safety/StopRequested']),
          devices: devices,
        );
      }

      ControlPowerFacet? controlPower;
      if (_boolean(values['$base/ControlPower/Present'])) {
        final groups = <PowerGroupStatus>[];
        final count = _integer(values['$base/ControlPower/GroupCount']);
        for (var i = 1; i <= count && i <= 8; i++) {
          final prefix = _indexedPrefix(values, '$base/ControlPower/Groups', i,
              parentPaths: parentPaths);
          if (prefix == null || !_boolean(values['$prefix/Present'])) continue;
          groups.add(PowerGroupStatus(
            name: _string(values['$prefix/Name']),
            diagnostic: reasonDescriptionKey(
              currentReasonCode(_integer(values['$prefix/Diagnostic/ReasonCode']),
                  _string(values['$prefix/Diagnostic/Description'])),
              _string(values['$prefix/Diagnostic/Description']),
            ),
            kind: _enumAt(PowerGroupKind.values,
                _integer(values['$prefix/Kind']), PowerGroupKind.control),
            state: _enumAt(PowerState.values, _integer(values['$prefix/State']),
                PowerState.off),
            requiredForControl: _boolean(values['$prefix/RequiredForControl']),
            requestedOn: _boolean(values['$prefix/RequestedOn']),
            powerOn: _boolean(values['$prefix/PowerOn']),
            safetyPermit: _boolean(values['$prefix/SafetyPermit']),
            fieldbusHealthy: _boolean(values['$prefix/FieldbusHealthy']),
            rearmRequired: _boolean(values['$prefix/RearmRequired']),
            fieldbusLossReaction: _enumAt(
                FieldbusLossReaction.values,
                _integer(values['$prefix/FieldbusLossReaction']),
                FieldbusLossReaction.controlOff),
          ));
        }
        controlPower = ControlPowerFacet(
          requestedOn: _boolean(values['$base/ControlPower/RequestedOn']),
          controlOn: _boolean(values['$base/ControlPower/ControlOn']),
          transitioning: _boolean(values['$base/ControlPower/Transitioning']),
          rearmRequired: _boolean(values['$base/ControlPower/RearmRequired']),
          diagnostic: reasonDescriptionKey(
            currentReasonCode(_integer(values['$base/ControlPower/Diagnostic/ReasonCode']),
                _string(values['$base/ControlPower/Diagnostic/Description'])),
            _string(values['$base/ControlPower/Diagnostic/Description']),
          ),
          groups: groups,
        );
      }

      Nameplate? nameplate;
      final manufacturer = _string(values['$base/Nameplate/ManufacturerName']);
      final designation = _string(values['$base/Nameplate/ProductDesignation']);
      final serial = _string(values['$base/Nameplate/SerialNumber']);
      if (manufacturer.isNotEmpty ||
          designation.isNotEmpty ||
          serial.isNotEmpty) {
        nameplate = Nameplate(
          productUri: _string(values['$base/Nameplate/ProductUri']),
          manufacturer: manufacturer,
          designation: designation,
          serial: serial,
          year: _string(values['$base/Nameplate/YearOfConstruction']),
          hwVersion: _string(values['$base/Nameplate/HardwareVersion']),
          fwVersion: _string(values['$base/Nameplate/FirmwareVersion']),
          swVersion: _string(values['$base/Nameplate/SoftwareVersion']),
          orderCode: _string(values['$base/Nameplate/OrderCode']),
          docUrl: _string(values['$base/Nameplate/DocumentationUrl']),
        );
      }

      OeeSnapshot? oee;
      if (isUnit && candidatePaths.contains('$base/Oee/OeeValid')) {
        final trend = <double>[];
        final head = _integer(values['$base/OeeTrendHead']);
        if (head > 0) {
          for (var offset = 1; offset <= 60; offset++) {
            final index = ((head - 1 + offset) % 60) + 1;
            final prefix = _indexedPrefix(values, '$base/OeeTrend', index,
                parentPaths: parentPaths);
            if (prefix == null || !_boolean(values['$prefix/OeeValid']))
              continue;
            trend.add(_number(values['$prefix/Oee']));
          }
        }
        oee = OeeSnapshot(
          availability: _number(values['$base/Oee/Availability']),
          performance: _number(values['$base/Oee/Performance']),
          quality: _number(values['$base/Oee/Quality']),
          oee: _number(values['$base/Oee/Oee']),
          availValid: _boolean(values['$base/Oee/AvailValid']),
          perfValid: _boolean(values['$base/Oee/PerfValid']),
          qualValid: _boolean(values['$base/Oee/QualValid']),
          oeeValid: _boolean(values['$base/Oee/OeeValid']),
          trend: trend,
        );
      }

      // §8.5.2 - only a Unit that references a line publishes shift state.
      ShiftFacet? shift;
      final currentShift = _integer(values['$base/CurrentShift']);
      if (isUnit && values.containsKey('$base/CurrentShift')) {
        final count = _integer(values['$base/ShiftHistoryCount'])
            .clamp(0, values.length);
        final history = <ShiftRecord>[];
        for (var i = 1; i <= count; i++) {
          final prefix = _indexedPrefix(values, '$base/ShiftHistory', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          history.add(ShiftRecord(
            shiftIndex: _integer(values['$prefix/ShiftIndex']),
            productionTarget: values.containsKey('$prefix/ProductionTarget')
                ? _integer(values['$prefix/ProductionTarget']) : null,
            startAt: _dateTime(values['$prefix/StartAt']),
            endAt: _dateTime(values['$prefix/EndAt']),
            timeSynchronized: _boolean(values['$prefix/TimeSynchronized']),
            manualReset: _boolean(values['$prefix/ManualReset']),
            good: _integer(values['$prefix/GoodCount']),
            nok: _integer(values['$prefix/NokCount']),
            rework: _integer(values['$prefix/ReworkCount']),
            oee: _number(values['$prefix/Oee']),
            oeeValid: _boolean(values['$prefix/OeeValid']),
            availability: _number(values['$prefix/Availability']),
            performance: _number(values['$prefix/Performance']),
            quality: _number(values['$prefix/Quality']),
            availValid: _boolean(values['$prefix/AvailValid']),
            perfValid: _boolean(values['$prefix/PerfValid']),
            qualValid: _boolean(values['$prefix/QualValid']),
            runTime: _duration(values['$prefix/RunMs']),
            downTime: _duration(values['$prefix/DownMs']),
            idleTime: _duration(values['$prefix/IdleMs']),
          ));
        }
        shift = ShiftFacet(
          currentShift: currentShift,
          productionTarget: values.containsKey('$base/ShiftProductionTarget')
              ? _integer(values['$base/ShiftProductionTarget']) : null,
          startedAt: _dateTime(values['$base/ShiftStartedAt']),
          endsAt: _dateTime(values['$base/ShiftEndsAt']),
          timeSynchronized: !values.containsKey('$base/ShiftTimeSynchronized') ||
              _boolean(values['$base/ShiftTimeSynchronized']),
          calendarPending: _boolean(values['$base/ShiftCalendarPending']),
          history: history,
          truncated: _boolean(values['$base/ShiftHistoryTruncated']),
        );
      }

      // §3.8d(b) - the data classes this root declared, at their policy levels.
      // A corrupt level reads as ADMIN: the editor must never show a class as
      // more open than the PLC holds it.
      final dataClasses = <DataClassPolicy>[];
      if (isUnit) {
        final classCount = _integer(values['$base/Access/ClassCount'])
            .clamp(0, values.length);
        for (var i = 1; i <= classCount; i++) {
          final prefix = _indexedPrefix(values, '$base/Access/Classes', i,
              parentPaths: parentPaths);
          if (prefix == null) continue;
          dataClasses.add(DataClassPolicy(
            classId: _string(values['$prefix/ClassId']),
            labelKey: _string(values['$prefix/LabelKey']),
            readLevel: _enumAt(AccessLevel.values,
                _integer(values['$prefix/ReadLevel']), AccessLevel.admin),
            writeLevel: _enumAt(AccessLevel.values,
                _integer(values['$prefix/WriteLevel']), AccessLevel.admin),
          ));
        }
      }

      SystemHealthFacet? systemHealth;
      if (isUnit && _boolean(values['$base/SystemHealth/Present'])) {
        systemHealth = SystemHealthFacet(
          healthy: _boolean(values['$base/SystemHealth/Healthy']),
          taskAvailable: _boolean(values['$base/SystemHealth/TaskAvailable']),
          taskCycleUs: _integer(values['$base/SystemHealth/TaskCycleUs']),
          taskJitterUs: _integer(values['$base/SystemHealth/TaskJitterUs']),
          taskOverrun: _boolean(values['$base/SystemHealth/TaskOverrun']),
          controllerAvailable:
              _boolean(values['$base/SystemHealth/ControllerAvailable']),
          cpuLoadPct: _number(values['$base/SystemHealth/CpuLoadPct']),
          memoryAvailableMb:
              _integer(values['$base/SystemHealth/MemoryAvailableMb']),
          ipcAvailable: _boolean(values['$base/SystemHealth/IpcAvailable']),
          ipcTemperatureC:
              _number(values['$base/SystemHealth/IpcTemperatureC']),
          fanAvailable: _boolean(values['$base/SystemHealth/FanAvailable']),
          fanHealthy: _boolean(values['$base/SystemHealth/FanHealthy']),
          storageAvailable:
              _boolean(values['$base/SystemHealth/StorageAvailable']),
          storageHealthPct:
              _number(values['$base/SystemHealth/StorageHealthPct']),
          fieldbusAvailable:
              _boolean(values['$base/SystemHealth/FieldbusAvailable']),
          fieldbusMasterHealthy:
              _boolean(values['$base/SystemHealth/FieldbusMasterHealthy']),
          lostFrameCount: _integer(values['$base/SystemHealth/LostFrameCount']),
          slaveErrorCount:
              _integer(values['$base/SystemHealth/SlaveErrorCount']),
          dcAvailable: _boolean(values['$base/SystemHealth/DcAvailable']),
          dcSynchronized: _boolean(values['$base/SystemHealth/DcSynchronized']),
          time: TimeQualityFacet(
            available:
                _boolean(values['$base/SystemHealth/TimeQuality/Available']),
            synchronized:
                _boolean(values['$base/SystemHealth/TimeQuality/Synchronized']),
            source: _string(values['$base/SystemHealth/TimeQuality/Source']),
            offsetUs:
                _integer(values['$base/SystemHealth/TimeQuality/OffsetUs']),
          ),
        );
      }
      SignalTowerFacet? signalTower;
      if (isUnit && candidatePaths.contains('$base/SignalTower/Red')) {
        signalTower = SignalTowerFacet(
          red: _boolean(values['$base/SignalTower/Red']),
          amber: _boolean(values['$base/SignalTower/Amber']),
          green: _boolean(values['$base/SignalTower/Green']),
          blue: _boolean(values['$base/SignalTower/Blue']),
          white: _boolean(values['$base/SignalTower/White']),
          horn: _boolean(values['$base/SignalTower/Horn']),
          testActive: _boolean(values['$base/SignalTower/TestActive']),
        );
      }

      // Modules ST_CurveRecord. SampleCount is live; the rest arrives only
      // while the Curve tab is open, so a facet can exist before its record.
      final curve = candidatePaths.contains('$base/OutImm/Curve/SampleCount')
          ? _curve(values, base, parentPaths)
          : null;

      return ModuleNode(
        path: path,
        name: candidate.name,
        displayNameKey: _string(values['$base/Status/DisplayNameKey']),
        typeKey: _string(values['$base/Status/TypeKey']),
        descriptionKey: _string(values['$base/Status/DescriptionKey']),
        type: candidate.type,
        state: state,
        held: _boolean(values['$base/Held']),
        faultActive: _boolean(values['$base/Status/FaultActive']),
        message: reasonDescriptionKey(
          currentReasonCode(_integer(values['$base/Status/Diagnostic/ReasonCode']),
              _string(values['$base/Status/Diagnostic/Description'])),
          _string(values['$base/Status/Diagnostic/Description']),
        ),
        diagnosticIoTag: _string(values['$base/Status/Diagnostic/IoTag']),
        diagnosticIoAddress:
            _string(values['$base/Status/Diagnostic/IoAddress']),
        diagnosticSince: _dateTime(values['$base/Status/Diagnostic/Since']),
        diagnosticTimeSynchronized: _boolean(
            values['$base/Status/Diagnostic/TimeSynchronized'],
            fallback: false),
        tileEnable: _boolean(values['$base/Status/TileEnable'], fallback: true),
        controlDomainId: _string(values['$base/Status/ControlDomainId']),
        children: children,
        modelCode: _string(values['$base/Model/ModelCode']),
        availableModels: availableModels,
        modelCapacity: _integer(values['$base/ModelCapacity']),
        exportCurrentConfigEnabled: _boolean(values['$base/Features/ExportCurrentConfig']),
        modeActive: isUnit ? currentMode : null,
        activeEvents: activeEvents,
        ringEvents: ringEvents,
        hostEvents: hostEvents,
        goodCount: _integer(values['$base/GoodCount']),
        nokCount: _integer(values['$base/NokCount']),
        reworkCount: _integer(values['$base/ReworkCount']),
        cycle: cycle,
        cycleHistory: cycleHistory,
        lastCycleTime: lastCycleTime,
        minCycleTime: minCycleTime,
        stepStats: stepStats,
        stateFlags: stateFlags,
        sequenceViewEnabled: _boolean(values['$base/SequenceViewEnabled']),
        sequenceSteps: sequenceSteps,
        sequenceStepCount: sequenceCount,
        currentStepElapsed: _duration(values['$base/CurrentStepElapsed']),
        currentStepTimedOut: _boolean(values['$base/CurrentStepTimedOut']),
        commandTimings: commandTimings,
        machineState: machineState,
        blocking: _boolean(values['$base/AlarmLog/Blocking']),
        access: isUnit
            ? AccessSession(
                level: accessLevel,
                user: _string(values['$base/Access/CurrentUser']),
                loginFailed: _boolean(values['$base/Access/LoginFailed']),
                required: required,
                sessionTimeout:
                    _duration(values['$base/Access/Policy/SessionTimeout']),
                classes: dataClasses,
              )
            : null,
        // §3.8b. Durability is displayed, never assumed - so it is read on
        // every root whether or not anything is wrong, and the banner decides
        // what is worth saying. A root that publishes no ConfigPersist subtree
        // maps to all-false, which reads as "nothing pending, nothing lost":
        // correct for a binding that does not claim §3.8b at all.
        configPersist: isUnit
            ? ConfigPersistStatus(
                pending: _boolean(values['$base/ConfigPersist/Pending']),
                failed: _boolean(values['$base/ConfigPersist/Failed']),
                window: _duration(values['$base/ConfigPersist/WindowMs']),
                pendingSince:
                    _dateTime(values['$base/ConfigPersist/PendingSince']),
                storePresent:
                    _boolean(values['$base/ConfigPersist/StorePresent']),
                storeKind: _enumAt(
                    ConfigStoreKind.values,
                    _integer(values['$base/ConfigPersist/StoreKind']),
                    ConfigStoreKind.localRetain),
                restoreLost:
                    _boolean(values['$base/ConfigPersist/RestoreLost']),
                restoreAcknowledged: _boolean(
                    values['$base/ConfigPersist/RestoreAcknowledged']),
                lostPath: _string(values['$base/ConfigPersist/LostPath']),
                restorePolicy: _enumAt(
                    ConfigRestorePolicy.values,
                    _integer(values['$base/ConfigPersist/RestorePolicy']),
                    ConfigRestorePolicy.defaultsAndAnnunciate),
              )
            : null,
        panels: isUnit
            ? panelRegistryOf(
                values,
                base,
                (i) => _indexedPrefix(values, '$base/Panels/Rows', i,
                    parentPaths: parentPaths))
            : null,
        commands: commands,
        decision: decision,
        part: part,
        safety: safety,
        controlPower: controlPower,
        systemHealth: systemHealth,
        signalTower: signalTower,
        curve: curve,
        config: [
          for (final field in configByModulePath[path] ?? const <CfgField>[])
            // A binding may publish the current value alongside the manifest.
            // Use that reading without waiting for a whole metadata refetch;
            // the manifest still owns visibility, permissions and validation.
            if (values['$base/${field.name}'] case final Object measured
                when field.readable &&
                    (measured is String ||
                        measured is num ||
                        measured is bool) &&
                    field.accepts(_configValueText(measured)))
              field.withValue(_configValueText(measured))
            else
              field,
        ],
        nameplate: nameplate,
        oee: oee,
        shift: shift,
        alarmMeta: alarmMeta,
        step: step,
        running: _boolean(values['$base/RunningPublished'],
            fallback: state == ExecState.busy),
        stopPending: _boolean(values['$base/StopPendingPublished']),
        runStyle: _enumAt(RunStyle.values, runStyleValue, RunStyle.continuous),
        supportedModes: supportedModes.isEmpty && currentMode != null
            ? [currentMode]
            : supportedModes,
        supportedRunStyles: supportedRunStyles.isEmpty
            ? const [RunStyle.continuous]
            : supportedRunStyles,
        modePolicy: modePolicy,
        publishedValues: publishedValues,
        publishedTags: publishedTags,
      );
    }

    final roots = candidatesByIdentity.values
        .where((candidate) =>
            candidate.parent == null &&
            !candidate.identity.contains('.') &&
            candidate.type == ModuleType.unit)
        .map((candidate) => project(candidate))
        .toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return OpcUaProjection(
      forest: roots,
      fieldbus: _mapFieldbus(values, parentPaths, dataValues),
      browsePathByModulePath: browseByModule,
      discardedAliases: discardedAliases,
    );
  }

  List<BusNode> _mapFieldbus(
      Map<String, Object?> values, Set<String> parentPaths,
      Map<String, Object?> dataValues) {
    bool usable(String path) => values[path] != null &&
        _publishedTag(dataValues[path], values[path]).usable;
    String? topology;
    for (final key in values.keys) {
      if (key.endsWith('/Topology/NodeCount')) {
        topology = key.substring(0, key.length - '/NodeCount'.length);
        break;
      }
    }
    if (topology == null) return const [];
    final count = _integer(values['$topology/NodeCount'])
        .clamp(0, values.length);
    final nodes = <int, _BusCandidate>{};
    for (var index = 1; index <= count; index++) {
      final prefix = _indexedPrefix(values, '$topology/Nodes', index,
          parentPaths: parentPaths);
      if (prefix == null) continue;
      final channels = <IoChannel>[];
      final channelCount = _integer(values['$prefix/ChannelCount'])
          .clamp(0, values.length);
      for (var channelIndex = 1; channelIndex <= channelCount; channelIndex++) {
        final channelPrefix = _indexedPrefix(
            values, '$prefix/Channels', channelIndex,
            parentPaths: parentPaths);
        if (channelPrefix == null) continue;
        channels.add(IoChannel(
          name: _string(values['$channelPrefix/Name']),
          descriptionKey: _string(values['$channelPrefix/DescriptionKey']),
          address: _string(values['$channelPrefix/Address']),
          path: _string(values['$channelPrefix/Path']),
          modulePath: _string(values['$channelPrefix/ModulePath']),
          dir: _enumAt(ChannelDir.values,
              _integer(values['$channelPrefix/Dir']), ChannelDir.input),
          kind: _enumAt(ChannelKind.values,
              _integer(values['$channelPrefix/Kind']), ChannelKind.digital),
          boolValue: _boolean(values['$channelPrefix/BoolValue']),
          analogValue: _number(values['$channelPrefix/AnalogValue']),
          unit: _string(values['$channelPrefix/Unit']),
          unitCode: _channelUnitCode(values['$channelPrefix/UnitCode']),
          forced: _boolean(values['$channelPrefix/Forced']),
          quality: _boolean(values['$channelPrefix/Quality']) &&
              usable('$channelPrefix/Quality') &&
              usable('$channelPrefix/${_integer(values['$channelPrefix/Kind']) == ChannelKind.analog.index ? 'AnalogValue' : 'BoolValue'}'),
          faultActive: _boolean(values['$channelPrefix/FaultActive']),
          diagnosticKey: _string(values['$channelPrefix/Diagnostic']),
          forceable: _boolean(values['$channelPrefix/Forceable']),
        ));
      }
      nodes[index] = _BusCandidate(
        parent: _integer(values['$prefix/ParentIdx']),
        node: BusNode(
          name: _string(values['$prefix/Name']),
          descriptionKey: _string(values['$prefix/DescriptionKey']),
          typeId: _string(values['$prefix/TypeId']),
          address: _string(values['$prefix/Address']),
          state: _enumAt(NodeState.values, _integer(values['$prefix/State']),
              NodeState.offline),
          linkOk: _boolean(values['$prefix/LinkOk']),
          mappingValid:
              _boolean(values['$topology/MappingValid'], fallback: true),
          mappingDiagnosticKey: _string(values['$topology/MappingDiagnostic']),
          channels: channels,
        ),
      );
    }

    BusNode build(int index) {
      final candidate = nodes[index]!;
      final childNodes = nodes.entries
          .where((entry) => entry.value.parent == index)
          .map((entry) => build(entry.key))
          .toList();
      final source = candidate.node;
      return BusNode(
        name: source.name,
        descriptionKey: source.descriptionKey,
        typeId: source.typeId,
        address: source.address,
        state: source.state,
        linkOk: source.linkOk,
        mappingValid: source.mappingValid,
        mappingDiagnosticKey: source.mappingDiagnosticKey,
        channels: source.channels,
        children: childNodes,
      );
    }

    return nodes.entries
        .where((entry) => entry.value.parent == 0)
        .map((entry) => build(entry.key))
        .toList();
  }
}

bool _customBindable(String relativePath) {
  final lower = relativePath.toLowerCase();
  if (lower.startsWith('hmirequest/') || lower.startsWith('access/req')) {
    return false;
  }
  final segments = lower.split('/');
  return !segments.any((segment) => const {
        'secret',
        'password',
        'pin',
        'credential',
        'token',
      }.contains(segment));
}

AlarmEvent? _alarmEvent(Map<String, Object?> values, String prefix,
    {required bool active}) {
  final state = _enumAt(
      AlarmState.values, _integer(values['$prefix/State']), AlarmState.closed);
  if (active && state == AlarmState.closed) return null;
  final publishedDescription = _string(values['$prefix/Description']);
  final reasonCode = currentReasonCode(
      _integer(values['$prefix/ReasonCode']), publishedDescription);
  final isEngineeringGate =
      generatedReasonSymbolByCode[reasonCode] == 'COMMISSIONING_GATE_ACTIVE';
  final description = isEngineeringGate && publishedDescription.isNotEmpty
      ? publishedDescription
      : reasonDescriptionKey(reasonCode, publishedDescription);
  final sourcePath = _string(values['$prefix/SourcePath']);
  if (!active && description.isEmpty && sourcePath.isEmpty) return null;
  final comeAt = _dateTime(values['$prefix/ComeAt']);
  if (comeAt == null) return null;
  final goneAt = _nonPlaceholderDateTime(values['$prefix/GoneAt']);
  final duration = _duration(values['$prefix/Duration']);
  return AlarmEvent(
    severity: _enumAt(
        Severity.values, _integer(values['$prefix/Severity']), Severity.low),
    description: description,
    sourcePath: sourcePath,
    resetClass: _enumAt(ResetClass.values,
        _integer(values['$prefix/ResetClass']), ResetClass.autoReset),
    state: state,
    comeAt: comeAt,
    goneAt: goneAt,
    duration: goneAt == null ? null : duration,
    reasonCode: reasonCode,
    shelved: _boolean(values['$prefix/Shelved']),
    ioTag: _string(values['$prefix/IoTag']),
    ioAddress: _string(values['$prefix/IoAddress']),
    comeTimeSynchronized:
        _boolean(values['$prefix/ComeTimeSynchronized'], fallback: false),
    goneTimeSynchronized:
        _boolean(values['$prefix/GoneTimeSynchronized'], fallback: false),
    resetTimeSynchronized:
        _boolean(values['$prefix/ResetTimeSynchronized'], fallback: false),
    shelfTimeSynchronized:
        _boolean(values['$prefix/ShelfTimeSynchronized'], fallback: false),
  );
}

DateTime? _nonPlaceholderDateTime(Object? value) {
  final parsed = _dateTime(value);
  return parsed == null || parsed.year <= 1970 ? null : parsed;
}

/// Public form of the transport timestamp normalizer, for the repository's
/// targeted reads (the §3.8b set listing) that do not go through the mapper.
DateTime? parsePlcDateTime(Object? value) => _dateTime(value);

DateTime? _dateTime(Object? value) => plcDateTime(value);

PublishedTagValue _publishedTag(Object? source, Object? fallbackValue) {
  if (source is! Map) return PublishedTagValue.good(fallbackValue);
  DateTime? timestamp(String name) {
    final raw = source[name];
    final microseconds = raw is int
        ? raw
        : raw is String
            ? int.tryParse(raw)
            : null;
    if (microseconds == null) return null;
    try {
      return DateTime.fromMicrosecondsSinceEpoch(microseconds, isUtc: true);
    } on Object {
      return null;
    }
  }

  final status = source['status'];
  final type = source['type'];
  return PublishedTagValue(
    value: source.containsKey('value') ? source['value'] : fallbackValue,
    typeName: type is String ? type : 'Unknown',
    // An explicitly supplied DataValue without a quality code is unknown.
    // Legacy scalar-only snapshots retain their separate Good fallback.
    statusCode: status is num && status.isFinite ? status.toInt() : 0x80000000,
    sourceTimestamp: timestamp('sourceTimestampUs'),
    serverTimestamp: timestamp('serverTimestampUs'),
  );
}

class _ModuleCandidate {
  final String browsePath;
  final String identity;
  final String name;
  final ModuleType type;
  _ModuleCandidate? parent;
  final List<_ModuleCandidate> children = [];

  _ModuleCandidate(this.browsePath, this.identity, this.name, this.type);
}

_ModuleCandidate _preferCanonical(
    _ModuleCandidate left, _ModuleCandidate right) {
  final leftDepth = '/'.allMatches(left.browsePath).length;
  final rightDepth = '/'.allMatches(right.browsePath).length;
  if (leftDepth != rightDepth) return leftDepth < rightDepth ? left : right;
  return left.browsePath.compareTo(right.browsePath) <= 0 ? left : right;
}

class _BusCandidate {
  final int parent;
  final BusNode node;
  const _BusCandidate({required this.parent, required this.node});
}

String _configValueText(Object value) =>
    value is bool ? (value ? 'TRUE' : 'FALSE') : '$value';

String _string(Object? value) => value is String ? value : '';
bool _boolean(Object? value, {bool fallback = false}) =>
    value is bool ? value : fallback;
int _integer(Object? value, {int fallback = 0}) =>
    value is num && value.isFinite ? value.toInt() : fallback;
double _number(Object? value) =>
    value is num && value.isFinite ? value.toDouble() : 0;
Duration _duration(Object? value) {
  final milliseconds = _number(value);
  const maximum =
      opcUaMaxDurationMicroseconds ~/ Duration.microsecondsPerMillisecond;
  if (milliseconds.abs() > maximum) return Duration.zero;
  return Duration(milliseconds: milliseconds.round());
}

/// A channel's published `UnitCode`, or null - the legacy `Unit` text then
/// stands - when it is absent (TC3 exports it only for a coded channel), NONE
/// (the catalog gave the unit as text, if at all; a binding that publishes the
/// whole struct sends 0) or newer than this HMI (the PLC derived the text).
EngUnit? _channelUnitCode(Object? published) =>
    published is num && published > 0 && published < EngUnit.values.length
        ? EngUnit.values[published.toInt()]
        : null;

T _enumAt<T>(List<T> values, int index, T fallback) =>
    index >= 0 && index < values.length ? values[index] : fallback;

// Consume the published extent, including TF6100's repeated array member.
// No binding-specific capacity or client-side genealogy history is needed.
List<String> _stringArray(Map<String, Object?> values, String base) {
  final direct = values[base];
  if (direct is List) {
    return direct.map(_string).where((value) => value.isNotEmpty).toList();
  }
  final member = base.substring(base.lastIndexOf('/') + 1);
  final pattern = RegExp('^${RegExp.escape(base)}'
      '(?:/${RegExp.escape(member)})?(?:\\[(\\d+)\\]|/(\\d+))\$');
  final indexed = <int, String>{};
  for (final entry in values.entries) {
    final match = pattern.firstMatch(entry.key);
    if (match == null) continue;
    indexed[int.parse(match.group(1) ?? match.group(2)!)] =
        _string(entry.value);
  }
  final indices = indexed.keys.toList()..sort();
  return [
    for (final index in indices)
      if (indexed[index]!.isNotEmpty) indexed[index]!
  ];
}

Object? _arrayElement(
    Map<String, Object?> values, String base, int zeroBasedIndex,
    {Set<String>? parentPaths}) {
  final direct = values[base];
  if (direct is List && zeroBasedIndex < direct.length) {
    return direct[zeroBasedIndex];
  }
  final zeroBased = _indexedAlternatives(base, 0).any((alternative) =>
      values.containsKey(alternative) ||
      _hasChildren(values, alternative, parentPaths));
  final index = zeroBased ? zeroBasedIndex : zeroBasedIndex + 1;
  for (final alternative in _indexedAlternatives(base, index)) {
    if (values.containsKey(alternative)) return values[alternative];
  }
  return null;
}

String? _indexedPrefix(
    Map<String, Object?> values, String base, int oneBasedIndex,
    {Set<String>? parentPaths}) {
  final zeroBased = _indexedAlternatives(base, 0)
      .any((alternative) => _hasChildren(values, alternative, parentPaths));
  final index = zeroBased ? oneBasedIndex - 1 : oneBasedIndex;
  for (final alternative in _indexedAlternatives(base, index)) {
    if (_hasChildren(values, alternative, parentPaths)) {
      return alternative;
    }
  }
  return null;
}

/// Modules `ST_CurveRecord` published as `OutImm.Curve` by the module at
/// [base]. Only `SampleCount` is live; the rest is read while the Curve tab is
/// open, so an unread record is a facet with nothing but its length.
CurveFacet _curve(
    Map<String, Object?> values, String base, Set<String> parentPaths) {
  final curve = '$base/OutImm/Curve';
  final count = _integer(values['$curve/SampleCount']).clamp(0, 256);
  if (!values.containsKey('$curve/Result/Verdict')) {
    return CurveFacet(sampleCount: count);
  }
  final samples = <CurvePoint>[];
  for (var i = 1; i <= count; i++) {
    final sample = _indexedPrefix(values, '$curve/Samples', i,
        parentPaths: parentPaths);
    if (sample == null) continue;
    samples.add(CurvePoint(
        _number(values['$sample/X']), _number(values['$sample/Y'])));
  }
  final windows = <CurveWindow>[];
  final windowCount = _integer(values['$curve/Spec/WindowCount']).clamp(0, 4);
  for (var i = 1; i <= windowCount; i++) {
    final window = _indexedPrefix(values, '$curve/Spec/Windows', i,
        parentPaths: parentPaths);
    if (window == null) continue;
    windows.add(CurveWindow(
      _number(values['$window/XMin']),
      _number(values['$window/XMax']),
      _number(values['$window/YMin']),
      _number(values['$window/YMax']),
      entryEdge: _enumAt(CurveEdge.values,
          _integer(values['$window/EntryEdge']), CurveEdge.anyEdge),
      exitEdge: _enumAt(CurveEdge.values,
          _integer(values['$window/ExitEdge']), CurveEdge.anyEdge),
      passed: _boolean(_arrayElement(values, '$curve/Result/WindowPassed',
          i - 1, parentPaths: parentPaths)),
    ));
  }
  final envelopes = <CurveEnvelope>[];
  final envelopeCount =
      _integer(values['$curve/Spec/EnvelopeCount']).clamp(0, 2);
  for (var e = 1; e <= envelopeCount; e++) {
    final envelope = _indexedPrefix(values, '$curve/Spec/Envelopes', e,
        parentPaths: parentPaths);
    if (envelope == null) continue;
    final points = <CurvePoint>[];
    final pointCount = _integer(values['$envelope/Count']).clamp(0, 32);
    for (var k = 1; k <= pointCount; k++) {
      final point = _indexedPrefix(values, '$envelope/Points', k,
          parentPaths: parentPaths);
      if (point == null) continue;
      points.add(CurvePoint(
          _number(values['$point/X']), _number(values['$point/Y'])));
    }
    envelopes.add(CurveEnvelope(
      upper: _boolean(values['$envelope/Upper']),
      points: points,
      cutIndex: _integer(_arrayElement(
          values, '$curve/Result/EnvelopeCutIdx', e - 1,
          parentPaths: parentPaths)),
    ));
  }
  return CurveFacet(
    loaded: true,
    sampleCount: count,
    truncated: _boolean(values['$curve/Truncated']),
    samples: samples,
    windows: windows,
    envelopes: envelopes,
    complete: _boolean(values['$curve/Result/Complete']),
    verdict: _enumAt(Verdict.values,
        _integer(values['$curve/Result/Verdict']), Verdict.none),
    reason: _string(values['$curve/Result/DescriptionKey']),
    judgedSamples: _integer(values['$curve/Result/Samples']),
  );
}

/// True when some key is a descendant of [path]. Uses the precomputed
/// [parentPaths] index when available and falls back to the original scan so
/// direct callers/tests keep working without threading the index through.
bool _hasChildren(
    Map<String, Object?> values, String path, Set<String>? parentPaths) {
  if (parentPaths != null) return parentPaths.contains(path);
  final prefix = '$path/';
  return values.keys.any((key) => key.startsWith(prefix));
}

List<String> _indexedAlternatives(String base, int index) {
  final separator = base.lastIndexOf('/');
  final member = separator < 0 ? base : base.substring(separator + 1);
  return [
    '$base/$index',
    '$base[$index]',
    // TF6100 inserts an ARRAY container before repeating the member browse
    // name on each element: Nodes/Nodes[1], Channels/Channels[1], and so on.
    '$base/$member/$index',
    '$base/$member[$index]',
  ];
}

/// One §6.9 error or message attached to a flow-chart row (Core `ST_SequenceAnnotation`).
/// The live half of a §3.13 row, from the per-leg cursor (`ST_SequenceCursor`).
class _SequenceCursor {
  final Duration elapsed;
  final bool timedOut;
  const _SequenceCursor({required this.elapsed, required this.timedOut});
}

class _SequenceNote {
  final String key;
  final String sourcePath;
  const _SequenceNote({required this.key, required this.sourcePath});
}

/// Mirrors `PL_Fraktal.MAX_PARALLEL_BRANCHES`: the cursor table is indexed by leg,
/// 0 (the main line) through this.
const int _maxParallelBranches = 9;
