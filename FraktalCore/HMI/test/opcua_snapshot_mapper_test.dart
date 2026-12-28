import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/data/opcua_session_client.dart';
import 'package:fraktal_hmi/data/opcua_snapshot_mapper.dart';
import 'package:fraktal_hmi/domain/module_node.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/localization/reason_catalog.g.dart';

void main() {
  test('live config values supersede cached values within declared capability',
      () {
    const preset = CfgField(
        'ParCfg/Preset', CfgKind.parCfg, CfgType.number, '10',
        writeKey: 'preset',
        writeRevision: 2,
        writable: true,
        minimum: 0,
        maximum: 1000,
        writeLevel: AccessLevel.engineer,
        modelScoped: true);
    const hidden = CfgField(
        'StationCfg/Secret', CfgKind.stationCfg, CfgType.text, '',
        readable: false);
    for (final measured in [21, null, 'invalid', 1001]) {
      final config = OpcUaSnapshotMapper()
          .map({
            'values': {
              'PLC1/Unit/Status/Name': 'Unit',
              'PLC1/Unit/Status/ModuleType': ModuleType.unit.index,
              if (measured != null) 'PLC1/Unit/ParCfg/Preset': measured,
              'PLC1/Unit/StationCfg/Secret': 'private',
            },
          }, configByModulePath: {
            'Unit': [preset, hidden]
          })
          .forest
          .single
          .config;
      expect(config.first.value, measured == 21 ? '21' : '10');
      expect(config.first.writeRevision, 2);
      expect(config.first.maximum, 1000);
      expect(config.first.writeLevel, AccessLevel.engineer);
      expect(config.first.modelScoped, isTrue);
      expect(config.last.value, '');
      expect(config.last.readable, isFalse);
    }
  });

  test('shelf updates preserve the active alarm and PLC blocking', () {
    for (final shelved in [true, false]) {
      final unit = OpcUaSnapshotMapper()
          .map({
            'values': {
              'Unit/Status/Name': 'Unit',
              'Unit/Status/ModuleType': ModuleType.unit.index,
              'Unit/AlarmLog/Blocking': true,
              'Unit/AlarmLog/Active[1]/ReasonCode': 2005,
              'Unit/AlarmLog/Active[1]/Description': 'std.reason.2005',
              'Unit/AlarmLog/Active[1]/SourcePath': 'Unit',
              'Unit/AlarmLog/Active[1]/State': AlarmState.waitReset.index,
              'Unit/AlarmLog/Active[1]/ResetClass':
                  ResetClass.manualReset.index,
              'Unit/AlarmLog/Active[1]/ComeAt': '2026-10-03T00:00:00.000Z',
              'Unit/AlarmLog/Active[1]/Shelved': shelved,
            },
          })
          .forest
          .single;
      expect(unit.blocking, isTrue);
      expect(unit.activeEvents, hasLength(1));
      expect(unit.activeEvents.single.shelved, shelved);
      expect(unit.activeEvents.single.state, AlarmState.waitReset);
    }
  });

  test('commissioning-gate events keep the description that names each gate',
      () {
    final gate = generatedReasonSymbolByCode.entries
        .singleWhere((e) => e.value == 'COMMISSIONING_GATE_ACTIVE')
        .key;
    Map<String, Object> event(int slot, String key) => {
          'Unit/AlarmLog/Active[$slot]/ReasonCode': gate,
          'Unit/AlarmLog/Active[$slot]/Description': key,
          'Unit/AlarmLog/Active[$slot]/SourcePath': 'Unit',
          'Unit/AlarmLog/Active[$slot]/Severity': Severity.low.index,
          'Unit/AlarmLog/Active[$slot]/State': AlarmState.active.index,
          'Unit/AlarmLog/Active[$slot]/ResetClass': ResetClass.autoReset.index,
          'Unit/AlarmLog/Active[$slot]/ComeAt': '2026-11-17T00:00:00.000Z',
        };
    final unit = OpcUaSnapshotMapper()
        .map({
          'values': {
            'Unit/Status/Name': 'Unit',
            'Unit/Status/ModuleType': ModuleType.unit.index,
            ...event(1, 'std.engineering.simulation'),
            ...event(2, 'std.engineering.outputForcing'),
          },
        })
        .forest
        .single;
    expect(unit.activeEvents.map((e) => e.description), [
      'std.engineering.simulation',
      'std.engineering.outputForcing',
    ]);
  });

  test('discovers a generic Unit and nested CM from Status contract members',
      () {
    final projection = OpcUaSnapshotMapper().map({
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': {
        'PLC1/MAIN/PneumaticPress/Status/Name': 'PneumaticPress',
        'PLC1/MAIN/PneumaticPress/Status/ModuleType': 1,
        'PLC1/MAIN/PneumaticPress/Status/State': 1,
        'PLC1/MAIN/PneumaticPress/Status/FaultActive': false,
        'PLC1/MAIN/PneumaticPress/Status/TileEnable': true,
        'PLC1/MAIN/PneumaticPress/ModeActivePublished': 0,
        'PLC1/MAIN/PneumaticPress/RunningPublished': true,
        'PLC1/MAIN/PneumaticPress/SupportedModesPublished': [
          true,
          true,
          true,
          true,
          false,
          false,
          false
        ],
        'PLC1/MAIN/PneumaticPress/AvailableModelCount': 3,
        'PLC1/MAIN/PneumaticPress/AvailableModels/1/ModelCode': 'ALUMINUM',
        'PLC1/MAIN/PneumaticPress/AvailableModels/2/ModelCode': 'PLASTIC',
        'PLC1/MAIN/PneumaticPress/AvailableModels/3/ModelCode': 'STEEL',
        'PLC1/MAIN/PneumaticPress/CurrentStep/StepNo': 880,
        'PLC1/MAIN/PneumaticPress/CurrentStep/StepName':
            'project.step.pressChangeoverAwaitConfirmation',
        'PLC1/MAIN/PneumaticPress/CurrentStep/TimeClass': 3,
        'PLC1/MAIN/PneumaticPress/CurrentStep/ExpectedTime': 0,
        'PLC1/MAIN/PneumaticPress/CurrentStep/Conds/1/Label':
            'project.condition.pressChangeoverConfirmation',
        'PLC1/MAIN/PneumaticPress/CurrentStep/Conds/1/Ok': false,
        'PLC1/MAIN/PneumaticPress/Decision/Prompt':
            'project.decision.pressChangeoverConfirm',
        'PLC1/MAIN/PneumaticPress/Decision/Options': [
          'project.decision.confirmChangeover',
          'project.decision.repeatChangeoverPosition',
          '',
          '',
          '',
          ''
        ],
        'PLC1/MAIN/PneumaticPress/Decision/Default': 0,
        'PLC1/MAIN/PneumaticPress/SupportedRunStylesPublished': [
          true,
          true,
          false
        ],
        'PLC1/MAIN/PneumaticPress/Access/CurrentLevel': 3,
        'PLC1/MAIN/PneumaticPress/Access/CurrentUser': 'engineer',
        'PLC1/MAIN/PneumaticPress/Access/Policy/Required':
            List<int>.filled(11, 0),
        'PLC1/MAIN/PneumaticPress/OutImm/Temperature': 42.5,
        'PLC1/MAIN/PneumaticPress/HmiRequest/Secret': 'must-not-bind',
        'PLC1/MAIN/PneumaticPress/PressRam/Status/Name':
            'PneumaticPress.PressRam',
        'PLC1/MAIN/PneumaticPress/PressRam/Status/ModuleType': 3,
        'PLC1/MAIN/PneumaticPress/PressRam/Status/State': 0,
        'PLC1/MAIN/PneumaticPress/PressRam/Status/TileEnable': true,
        'PLC1/MAIN/PneumaticPress/PressRam/OutImm/Closed': true,
      },
    });

    expect(projection.forest, hasLength(1));
    final root = projection.forest.single;
    expect(root.path, 'PneumaticPress');
    expect(root.type, ModuleType.unit);
    expect(root.modeActive, UnitMode.auto);
    expect(root.running, isTrue);
    expect(root.supportedModes,
        [UnitMode.auto, UnitMode.manual, UnitMode.home, UnitMode.changeover]);
    expect(root.availableModels, ['ALUMINUM', 'PLASTIC', 'STEEL']);
    expect(root.step?.stepNo, 880);
    expect(root.step?.timeClass, TimeClass.waitOperator);
    expect(root.step?.conds.single.ok, isFalse);
    expect(root.decision?.prompt, 'project.decision.pressChangeoverConfirm');
    expect(root.decision?.options, hasLength(2));
    expect(root.supportedRunStyles, [RunStyle.continuous, RunStyle.singleStep]);
    expect(root.access?.level, AccessLevel.engineer);
    expect(root.valueAt('OutImm/Temperature'), 42.5);
    expect(root.publishedValues, isNot(contains('PressRam/OutImm/Closed')));
    expect(root.publishedValues, isNot(contains('HmiRequest/Secret')));
    expect(root.children.single.path, 'PneumaticPress.PressRam');
    expect(root.children.single.valueAt('OutImm/Closed'), isTrue);
    expect(projection.browsePathByModulePath['PneumaticPress.PressRam'],
        'PLC1/MAIN/PneumaticPress/PressRam');
  });

  test('rejects arbitrary OPC UA trees without the Fraktal Status contract',
      () {
    final projection = OpcUaSnapshotMapper().map({
      'values': {'Objects/Server/ServerStatus/State': 0},
    });
    expect(projection.forest, isEmpty);
  });

  test('maps a curve record: its length always, the record once it is read',
      () {
    const unit = {
      'PLC1/MAIN/Packer/Status/Name': 'Packer',
      'PLC1/MAIN/Packer/Status/ModuleType': 1,
      'PLC1/MAIN/Packer/Sealer/Status/Name': 'Packer.Sealer',
      'PLC1/MAIN/Packer/Sealer/Status/ModuleType': 3,
      'PLC1/MAIN/Packer/Sealer/OutImm/Curve/SampleCount': 3,
    };
    ModuleNode sealer(Map<String, Object?> values) => OpcUaSnapshotMapper()
        .map({'values': values})
        .forest
        .single
        .children
        .single;

    // The tab is closed: only the live length arrived.
    final pending = sealer(unit).curve!;
    expect(pending.loaded, isFalse);
    expect(pending.sampleCount, 3);
    expect(pending.samples, isEmpty);

    const base = 'PLC1/MAIN/Packer/Sealer/OutImm/Curve';
    final curve = sealer({
      ...unit,
      '$base/Truncated': false,
      for (var i = 1; i <= 3; i++) ...{
        '$base/Samples[$i]/X': i * 1.0,
        '$base/Samples[$i]/Y': i * 10.0,
      },
      '$base/Spec/WindowCount': 1,
      '$base/Spec/Windows[1]/XMin': 1.5,
      '$base/Spec/Windows[1]/XMax': 2.5,
      '$base/Spec/Windows[1]/YMin': 15.0,
      '$base/Spec/Windows[1]/YMax': 25.0,
      '$base/Spec/Windows[1]/EntryEdge': 1,
      '$base/Spec/Windows[1]/ExitEdge': 2,
      '$base/Spec/EnvelopeCount': 1,
      '$base/Spec/Envelopes[1]/Count': 2,
      '$base/Spec/Envelopes[1]/Upper': true,
      '$base/Spec/Envelopes[1]/Points[1]/X': 0.0,
      '$base/Spec/Envelopes[1]/Points[1]/Y': 25.0,
      '$base/Spec/Envelopes[1]/Points[2]/X': 3.0,
      '$base/Spec/Envelopes[1]/Points[2]/Y': 25.0,
      '$base/Result/Complete': true,
      '$base/Result/Verdict': 2,
      '$base/Result/DescriptionKey': 'std.error.curveEnvelopeViolated',
      '$base/Result/WindowPassed': [true, false, false, false],
      '$base/Result/EnvelopeCutIdx[1]': 3,
      '$base/Result/EnvelopeCutIdx[2]': 0,
      '$base/Result/Samples': 3,
    }).curve!;
    expect(curve.loaded, isTrue);
    expect(curve.samples.map((s) => s.y), [10.0, 20.0, 30.0]);
    expect(curve.windows.single.entryEdge, CurveEdge.left);
    expect(curve.windows.single.exitEdge, CurveEdge.right);
    expect(curve.windows.single.passed, isTrue);
    expect(curve.envelopes.single.upper, isTrue);
    expect(curve.envelopes.single.points, hasLength(2));
    expect(curve.envelopes.single.cutIndex, 3);
    expect(curve.verdict, Verdict.nok);
    expect(curve.reason, 'std.error.curveEnvelopeViolated');
    expect(curve.judgedSamples, 3);

    // A module that publishes no record has no facet.
    expect(
        sealer(Map.of(unit)
              ..remove('PLC1/MAIN/Packer/Sealer/OutImm/Curve/SampleCount'))
            .curve,
        isNull);
  });

  test('maps system health, time quality, and signal tower generically', () {
    final projection = OpcUaSnapshotMapper().map({
      'values': {
        'PLC1/MAIN/Unit/Status/Name': 'Unit',
        'PLC1/MAIN/Unit/Status/ModuleType': ModuleType.unit.index,
        'PLC1/MAIN/Unit/SystemHealth/Present': true,
        'PLC1/MAIN/Unit/SystemHealth/Healthy': false,
        'PLC1/MAIN/Unit/SystemHealth/TaskAvailable': true,
        'PLC1/MAIN/Unit/SystemHealth/TaskCycleUs': 1100,
        'PLC1/MAIN/Unit/SystemHealth/TaskJitterUs': 100,
        'PLC1/MAIN/Unit/SystemHealth/ControllerAvailable': true,
        'PLC1/MAIN/Unit/SystemHealth/CpuLoadPct': 32.5,
        'PLC1/MAIN/Unit/SystemHealth/MemoryAvailableMb': 1024,
        'PLC1/MAIN/Unit/Held': true,
        'PLC1/MAIN/Unit/SystemHealth/FanAvailable': true,
        'PLC1/MAIN/Unit/SystemHealth/StorageAvailable': false,
        'PLC1/MAIN/Unit/SystemHealth/FieldbusAvailable': true,
        'PLC1/MAIN/Unit/SystemHealth/FieldbusMasterHealthy': true,
        'PLC1/MAIN/Unit/SystemHealth/TimeQuality/Available': true,
        'PLC1/MAIN/Unit/SystemHealth/TimeQuality/Synchronized': false,
        'PLC1/MAIN/Unit/SystemHealth/TimeQuality/Source': 'PTP',
        'PLC1/MAIN/Unit/SystemHealth/TimeQuality/OffsetUs': 2500,
        'PLC1/MAIN/Unit/SignalTower/Red': false,
        'PLC1/MAIN/Unit/SignalTower/Amber': true,
        'PLC1/MAIN/Unit/SignalTower/Green': false,
        'PLC1/MAIN/Unit/SignalTower/Blue': true,
        'PLC1/MAIN/Unit/SignalTower/White': false,
        'PLC1/MAIN/Unit/SignalTower/Horn': false,
        'PLC1/MAIN/Unit/SignalTower/TestActive': false,
      }
    });

    final unit = projection.forest.single;
    expect(unit.systemHealth?.healthy, isFalse);
    expect(unit.systemHealth?.taskCycleUs, 1100);
    expect(unit.systemHealth?.fanAvailable, isTrue);
    expect(unit.systemHealth?.storageAvailable, isFalse);
    expect(unit.held, isTrue);
    expect(unit.stateLabel, 'HELD');
    expect(unit.systemHealth?.cpuLoadPct, 32.5);
    expect(unit.systemHealth?.time.source, 'PTP');
    expect(unit.systemHealth?.time.synchronized, isFalse);
    expect(unit.signalTower?.amber, isTrue);
    expect(unit.signalTower?.blue, isTrue);
  });

  test('hydrates live alarms, time quality, OEE, nameplate and safety facets',
      () {
    const base = 'PLC1/MAIN/Unit';
    final projection = OpcUaSnapshotMapper().map({
      'values': {
        '$base/Status/Name': 'Unit',
        '$base/Status/ModuleType': ModuleType.unit.index,
        '$base/Status/Diagnostic/Description': 'std.error.test',
        '$base/Status/Diagnostic/Since': 1784613600,
        '$base/Status/Diagnostic/TimeSynchronized': false,
        '$base/AlarmLog/Blocking': true,
        '$base/AlarmLog/Active/Active[1]/ReasonCode': 17,
        '$base/AlarmLog/Active/Active[1]/Description':
            'std.system.timeSyncLost',
        '$base/AlarmLog/Active/Active[1]/SourcePath': 'Unit.SystemHealth',
        '$base/AlarmLog/Active/Active[1]/Severity': Severity.low.index,
        '$base/AlarmLog/Active/Active[1]/ResetClass':
            ResetClass.autoReset.index,
        '$base/AlarmLog/Active/Active[1]/State': AlarmState.active.index,
        '$base/AlarmLog/Active/Active[1]/ComeAt': 1784613600,
        '$base/AlarmLog/Active/Active[1]/ComeTimeSynchronized': false,
        '$base/AlarmLog/RingHead': 1,
        '$base/AlarmLog/Ring/Ring[1]/ReasonCode': 2003,
        '$base/AlarmLog/Ring/Ring[1]/Description': 'std.error.interlock',
        '$base/AlarmLog/Ring/Ring[1]/SourcePath': 'Unit.Clamp',
        '$base/AlarmLog/Ring/Ring[1]/Severity': Severity.medium.index,
        '$base/AlarmLog/Ring/Ring[1]/ResetClass': ResetClass.autoReset.index,
        '$base/AlarmLog/Ring/Ring[1]/State': AlarmState.closed.index,
        // OPC UA DateTime: 100-ns ticks from 1601 (the ADS case above is DT
        // seconds from 1970). Both transports normalize to UTC DateTime.
        '$base/AlarmLog/Ring/Ring[1]/ComeAt': 134290871000000000,
        '$base/AlarmLog/Ring/Ring[1]/GoneAt': 134290871100000000,
        '$base/AlarmLog/Ring/Ring[1]/Duration': 10000,
        '$base/AlarmLog/Ring/Ring[1]/ComeTimeSynchronized': true,
        '$base/AlarmLog/Ring/Ring[1]/GoneTimeSynchronized': true,
        '$base/AlarmLog/MetaCount': 1,
        '$base/AlarmLog/Meta/Meta[1]/ReasonCode': 2003,
        '$base/AlarmLog/Meta/Meta[1]/OperatorAction': 'std.action.inspect',
        '$base/AlarmLog/Meta/Meta[1]/Consequence': 'std.consequence.stop',
        '$base/AlarmLog/Meta/Meta[1]/Priority': Severity.medium.index,
        '$base/AlarmLog/Meta/Meta[1]/Category': AlarmCategory.process.index,
        '$base/AlarmLog/Meta/Meta[1]/Shelvable': true,
        '$base/HostEvents/RingHead': 1,
        '$base/HostEvents/Count': 1,
        '$base/HostEvents/Capacity': 32,
        '$base/HostEvents/Ring/Ring[1]/Sequence': 7,
        '$base/HostEvents/Ring/Ring[1]/Kind': HostEventKind.nok.index,
        '$base/HostEvents/Ring/Ring[1]/StationPath': 'Unit',
        '$base/HostEvents/Ring/Ring[1]/PartUid': 'PART-42',
        '$base/HostEvents/Ring/Ring[1]/Stamp': 1784613610,
        '$base/HostEvents/Ring/Ring[1]/TimeSynchronized': true,
        '$base/HostEvents/Ring/Ring[1]/Verdict': Verdict.nok.index,
        '$base/HostEvents/Ring/Ring[1]/ReasonCode': 2003,
        '$base/Oee/Availability': .9,
        '$base/Oee/Performance': .8,
        '$base/Oee/Quality': .99,
        '$base/Oee/Oee': .7128,
        '$base/Oee/AvailValid': true,
        '$base/Oee/PerfValid': true,
        '$base/Oee/QualValid': true,
        '$base/Oee/OeeValid': true,
        '$base/Nameplate/ManufacturerName': 'Fraktal',
        '$base/Nameplate/ProductDesignation': 'Test Cell',
        '$base/Nameplate/SerialNumber': 'SN-1',
        '$base/Safety/Present': true,
        '$base/Safety/AllSafe': true,
        '$base/Safety/DeviceCount': 1,
        '$base/Safety/Devices/Devices[1]/Present': true,
        '$base/Safety/Devices/Devices[1]/Name': 'EStop',
        '$base/Safety/Devices/Devices[1]/Kind': SafetyDeviceKind.estop.index,
        '$base/Safety/Devices/Devices[1]/State': SafetyState.ready.index,
        '$base/Safety/Devices/Devices[1]/Ready': true,
        '$base/Safety/Devices/Devices[1]/FieldbusHealthy': true,
      }
    });

    final unit = projection.forest.single;
    expect(unit.diagnosticSince?.isUtc, isTrue);
    expect(unit.diagnosticTimeSynchronized, isFalse);
    expect(unit.activeEvents.single.reasonCode, 17);
    expect(unit.activeEvents.single.timestampsSynchronized, isFalse);
    expect(unit.ringEvents.single.duration, const Duration(seconds: 10));
    expect(unit.ringEvents.single.timestampsSynchronized, isTrue);
    final interlockMeta =
        unit.alarmMeta.singleWhere((meta) => meta.reasonCode == 2003);
    // Derived, not counted by hand. The mapper builds this from the §8.9
    // generated catalogue, so a reason added to
    // Specification/reason_rationalization.json grows it - and a literal
    // here goes stale silently. It did: this read 61 while the catalogue
    // had grown to 77, and the failure was filed against a Flutter
    // version delta for two days.
    expect(unit.alarmMeta, hasLength(generatedReasonSymbolByCode.length));
    expect(interlockMeta.shelvable, isTrue);
    expect(interlockMeta.priority, Severity.medium);
    expect(interlockMeta.category, AlarmCategory.process);
    expect(unit.hostEvents.single.kind, HostEventKind.nok);
    expect(unit.hostEvents.single.partUid, 'PART-42');
    expect(unit.hostEvents.single.reasonCode, 2003);
    expect(unit.hostEvents.single.timeSynchronized, isTrue);
    expect(unit.oee?.oee, closeTo(.7128, .00001));
    expect(unit.nameplate?.serial, 'SN-1');
    expect(unit.safety?.devices.single.kind, SafetyDeviceKind.estop);
  });

  test('retains DataValue quality and timestamps for custom controls', () {
    final projection = OpcUaSnapshotMapper().map({
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': {
        'PLC1/MAIN/Unit/Status/Name': 'Unit',
        'PLC1/MAIN/Unit/Status/ModuleType': ModuleType.unit.index,
        'PLC1/MAIN/Unit/OutImm/GoodPressure': 4.2,
      },
      'dataValues': {
        'PLC1/MAIN/Unit/OutImm/GoodPressure': {
          'status': 0,
          'type': 'Double',
          'value': 4.2,
          'sourceTimestampUs': '1784613600123456',
        },
        'PLC1/MAIN/Unit/OutImm/BadPressure': {
          'status': 0x80000000,
          'type': 'Double',
          'value': 9.9,
          'sourceTimestampUs': '1784613600223456',
        },
      },
    });

    final unit = projection.forest.single;
    final good = unit.tagAt('OutImm/GoodPressure');
    final bad = unit.tagAt('OutImm/BadPressure');
    expect(good?.quality, PublishedTagQuality.good);
    expect(good?.value, 4.2);
    expect(good?.sourceTimestamp?.isUtc, isTrue);
    expect(bad?.quality, PublishedTagQuality.bad);
    expect(bad?.value, 9.9);
    expect(bad?.usable, isFalse);
    expect(unit.valueAt('OutImm/BadPressure'), isNull,
        reason: 'Bad values must not leak into the legacy scalar surface.');
  });

  test('keeps the direct root and discards TF6100 reference aliases', () {
    final projection = OpcUaSnapshotMapper().map({
      'values': {
        'PLC1/MAIN/PneumaticPress/Status/Name': 'PneumaticPress',
        'PLC1/MAIN/PneumaticPress/Status/ModuleType': ModuleType.unit.index,
        'PLC1/MAIN/PneumaticPress/ModeActivePublished': UnitMode.auto.index,
        'PLC1/MAIN/PneumaticPress/PressRam/Status/Name':
            'PneumaticPress.PressRam',
        'PLC1/MAIN/PneumaticPress/PressRam/Status/ModuleType':
            ModuleType.controlModule.index,
        // REFERENCE TO alias: browse name and Fraktal identity disagree.
        'PLC1/MAIN/RecipeCatalog/UnitRef/Status/Name': 'PneumaticPress',
        'PLC1/MAIN/RecipeCatalog/UnitRef/Status/ModuleType':
            ModuleType.unit.index,
        // A same-named owner alias still loses to the shallower direct root.
        'PLC1/MAIN/IoDriver/PneumaticPress/Status/Name': 'PneumaticPress',
        'PLC1/MAIN/IoDriver/PneumaticPress/Status/ModuleType':
            ModuleType.unit.index,
      },
    });

    expect(projection.forest, hasLength(1));
    expect(projection.forest.single.path, 'PneumaticPress');
    expect(projection.forest.single.children.single.path,
        'PneumaticPress.PressRam');
    expect(projection.browsePathByModulePath['PneumaticPress'],
        'PLC1/MAIN/PneumaticPress');
    expect(projection.discardedAliases, hasLength(2));
  });

  test('maps TF6100 named containers for fieldbus arrays', () {
    final projection = OpcUaSnapshotMapper().map({
      'protocol': 'fraktal.opcua.snapshot.v1',
      'values': {
        'PLC1/GVL_PressFieldbus/Topology/NodeCount': 2,
        'PLC1/GVL_PressFieldbus/Topology/MappingValid': true,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/ParentIdx': 0,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Name': 'EtherCAT',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/TypeId': 'MASTER',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Address': '0',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/State': 4,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/LinkOk': true,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/ChannelCount': 1,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Channels/Channels[1]/Name':
            '_101B202A',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Channels/Channels[1]/Address':
            'EL1809 Ch5',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Channels/Channels[1]/Path':
            'PneumaticPress.IO._101B202A',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Channels/Channels[1]/ModulePath':
            'PneumaticPress.PressRam',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Channels/Channels[1]/Dir':
            0,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[1]/Channels/Channels[1]/Kind':
            0,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/ParentIdx': 1,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/Name': 'EL1809',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/TypeId': 'EL1809',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/Address': '1001',
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/State': 4,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/LinkOk': true,
        'PLC1/GVL_PressFieldbus/Topology/Nodes/Nodes[2]/ChannelCount': 0,
      },
    });

    expect(projection.fieldbus, hasLength(1));
    final master = projection.fieldbus.single;
    expect(master.name, 'EtherCAT');
    expect(master.channels.single.name, '_101B202A');
    expect(master.channels.single.address, 'EL1809 Ch5');
    expect(master.children.single.name, 'EL1809');
  });

  test('zero-based catalog arrays retain every command without an index shift',
      () {
    const base = 'PLC1/MAIN/ZeroBased';
    final unit = OpcUaSnapshotMapper()
        .map({
          'values': {
            '$base/Status/Name': 'ZeroBased',
            '$base/Status/ModuleType': ModuleType.unit.index,
            '$base/CatalogCount': 2,
            '$base/Catalog/Catalog[0]/Value': 10,
            '$base/Catalog/Catalog[0]/Label': 'std.cmd.open',
            '$base/Catalog/Catalog[1]/Value': 11,
            '$base/Catalog/Catalog[1]/Label': 'std.cmd.close',
          },
        })
        .forest
        .single;
    expect(unit.commands.map((command) => command.value), [10, 11]);
    expect(unit.commands.map((command) => command.label),
        ['std.cmd.open', 'std.cmd.close']);
  });

  test('non-finite values, statuses, durations and timestamps never throw', () {
    const base = 'PLC1/MAIN/NonFinite';
    final unit = OpcUaSnapshotMapper()
        .map({
          'values': {
            '$base/Status/Name': 'NonFinite',
            '$base/Status/ModuleType': ModuleType.unit.index,
            '$base/Status/State': double.nan,
            '$base/Status/Diagnostic/Since': double.infinity,
            '$base/Profiler/LastCycleTime': double.nan,
            '$base/Profiler/MinCycleTime': double.infinity,
            '$base/SystemHealth/Present': true,
            '$base/SystemHealth/TaskCycleUs': double.infinity,
            '$base/SystemHealth/CpuLoadPct': double.nan,
            '$base/OutImm/Pressure': double.nan,
            '$base/OutImm/OtherPressure': double.infinity,
          },
          'dataValues': {
            '$base/OutImm/Pressure': {
              'status': double.nan,
              'value': double.nan,
              'sourceTimestampUs': 'not-a-number',
            },
            '$base/OutImm/OtherPressure': {
              'status': double.infinity,
              'value': double.infinity,
              'sourceTimestampUs': '999999999999999999999999999999',
            },
          },
        })
        .forest
        .single;
    expect(unit.lastCycleTime, Duration.zero);
    expect(unit.systemHealth?.taskCycleUs, 0);
    expect(unit.systemHealth?.cpuLoadPct, 0);
    expect(unit.tagAt('OutImm/Pressure')?.quality, PublishedTagQuality.bad);
    expect(unit.tagAt('OutImm/Pressure')?.sourceTimestamp, isNull);
    expect(unit.tagAt('OutImm/OtherPressure')?.sourceTimestamp, isNull);
  });

  test('corrupt huge dynamic counts remain bounded by the actual sample', () {
    const base = 'PLC1/MAIN/CorruptCounts';
    final unit = OpcUaSnapshotMapper()
        .map({
          'values': {
            '$base/Status/Name': 'CorruptCounts',
            '$base/Status/ModuleType': ModuleType.unit.index,
            '$base/CatalogCount': 0x7fffffff,
            '$base/AvailableModelCount': 0x7fffffff,
            '$base/StateFlagCount': 0x7fffffff,
            '$base/SequenceStepCount': 0x7fffffff,
            '$base/SequenceAnnotationCount': 0x7fffffff,
            '$base/AlarmLog/MetaCount': 0x7fffffff,
            '$base/Profiler/LastCycle/CycleNo': 1,
            '$base/Profiler/LastCycle/NSteps': 0x7fffffff,
            '$base/Profiler/StepStatsCount': 0x7fffffff,
            '$base/Profiler/CommandTimingCount': 0x7fffffff,
            '$base/Safety/DeviceCount': 0x7fffffff,
          },
        })
        .forest
        .single;
    expect(unit.commands, isEmpty);
    expect(unit.availableModels, isEmpty);
    expect(unit.sequenceSteps, isEmpty);
    expect(unit.cycle?.steps, isEmpty);
  });

  test('any one hostile value in a real station never throws or hangs', () {
    final station = jsonDecode(
        File('test/fixtures/tia_webapi_spike_snapshot.json')
            .readAsStringSync()) as Map<String, dynamic>;
    final values = station['values'] as Map<String, dynamic>;
    expect(OpcUaSnapshotMapper().map(station).forest, isNotEmpty);
    const hostile = <Object?>[
      double.nan, double.infinity, double.negativeInfinity, //
      0x7fffffff, -0x80000000, 1e308, -1, null, '', 'text', true, //
      <Object?>[], <String, Object?>{},
    ];
    final clock = Stopwatch()..start();
    // One leaf per array element is the same reader: keep the first of each.
    final readers = <String, String>{
      for (final path in values.keys.toList().reversed)
        path.replaceAll(RegExp(r'\[\d+\]|/\d+(?=/|$)'), '[]'): path,
    };
    for (final path in readers.values) {
      for (final value in hostile) {
        expect(
            () => OpcUaSnapshotMapper().map({
                  ...station,
                  'values': {...values, path: value}
                }),
            returnsNormally,
            reason: '$path = $value');
      }
    }
    for (final value in hostile) {
      expect(
          () => OpcUaSnapshotMapper().map({
                ...station,
                'values': {
                  for (final entry in values.entries)
                    entry.key: entry.key.endsWith('/Status/ModuleType') ||
                            entry.key.endsWith('/Status/Name')
                        ? entry.value
                        : value
                }
              }),
          returnsNormally,
          reason: 'every value = $value');
    }
    expect(clock.elapsed, lessThan(const Duration(seconds: 60)));
  });

  test('live Boolean configuration overlays use canonical IEC text', () {
    const field = CfgField(
      'ParCfg/Enabled',
      CfgKind.parCfg,
      CfgType.boolean,
      'FALSE',
      writeKey: 'enabled',
      writeRevision: 1,
      writable: true,
    );
    for (final measured in [true, false]) {
      final config = OpcUaSnapshotMapper()
          .map({
            'values': {
              'PLC1/Unit/Status/Name': 'Unit',
              'PLC1/Unit/Status/ModuleType': ModuleType.unit.index,
              'PLC1/Unit/ParCfg/Enabled': measured,
            },
          }, configByModulePath: {
            'Unit': [field]
          })
          .forest
          .single
          .config;
      expect(config.single.value, measured ? 'TRUE' : 'FALSE');
    }
  });

  group('Siemens Web API values', () {
    final document = jsonDecode(
      File('test/fixtures/tia_webapi_spike_snapshot.json').readAsStringSync(),
    ) as Map<String, Object?>;

    test('the Web API snapshot is complete and carries Good quality', () {
      expect(() => validateCompleteOpcUaSnapshot(document), returnsNormally);
      final dataValues = document['dataValues'] as Map;
      expect(dataValues, isNotEmpty);
      expect(dataValues.values.every((v) => (v as Map)['status'] == 0), isTrue);
    });

    test('the unchanged mapper rebuilds the S7 forest from Status alone', () {
      final projection = OpcUaSnapshotMapper().map(document);
      expect(projection.forest, hasLength(1));
      final unit = projection.forest.single;
      expect(unit.path, 'SpikeUnit');
      expect(unit.type, ModuleType.unit);
      expect([for (final child in unit.children) child.path],
          ['SpikeUnit.CylA', 'SpikeUnit.CylB']);
      expect(
          unit.children
              .every((child) => child.type == ModuleType.controlModule),
          isTrue);
      expect(projection.browsePathByModulePath['SpikeUnit.CylB'],
          'PLC1/SpikeUnit/CylB');
      expect(projection.discardedAliases, isEmpty);
    });
  });
}

/// The fixture is a real snapshot served by the gateway's Web API session
/// client from the Fraktal/TIA S2 spike on a CPU 1214C V4.7.3 (2026-10-08,
/// `tool/probe_gateway_ws.dart`). It proves the UNCHANGED mapper rebuilds the
/// module tree from what the licence-free Siemens transport emits — paths,
/// quoting and array spelling included — not only from TwinCAT namespaces.
