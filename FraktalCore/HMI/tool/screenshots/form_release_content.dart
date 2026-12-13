import 'dart:convert';

import 'package:fraktal_hmi/content/module_content_controller.dart';
import 'package:fraktal_hmi/domain/types.dart';

import 'demo_content.dart' show paintStationPicture;
import 'hmi_driver.dart';

const formType = 'project.moduleType.clampStation';
const _station = 'StationA';
const _pressure = 'OutImm/ClampPressureBar';
const _supply = 'OutImm/SupplyPressureBar';
const _guard = 'OutImm/DoorClosed';
const formSmokeLabel = 'Clamp pressure (form bundle)';

const _cardGroup = 'clamp-readings';
const _levelRules = [
  ModuleStateRule(
      compare: ModuleCompare.above, constant: 7, token: ModuleStateToken.error),
  ModuleStateRule(
      compare: ModuleCompare.above,
      constant: 5,
      token: ModuleStateToken.warning),
];

const _card = ModuleTabDefinition(
  id: 'overview',
  title: 'std.module.tab.overview',
  kind: ModuleTabKind.overview,
  isDefault: true,
  cards: [
    ModuleCardPlacement(ModuleCardKind.authored, groupId: _cardGroup),
    ModuleCardPlacement(ModuleCardKind.currentStep),
  ],
  controls: [
    ModuleControlDefinition(
        id: _cardGroup, kind: ModuleControlKind.group, label: 'Clamp readings'),
    ModuleControlDefinition(
      id: 'dial',
      groupId: _cardGroup,
      kind: ModuleControlKind.level,
      label: 'Clamp pressure',
      binding: _pressure,
      minimum: 0,
      maximum: 8,
      width: ModuleControlWidth.half,
      settings: ModuleControlSettings(
          levelVariant: ModuleLevelVariant.gauge,
          ticks: 3,
          reference: 5.5,
          unitCode: EngUnit.bar),
      rules: _levelRules,
    ),
    ModuleControlDefinition(
      id: 'supply',
      groupId: _cardGroup,
      kind: ModuleControlKind.level,
      label: 'Supply pressure',
      binding: _supply,
      minimum: 0,
      maximum: 8,
      width: ModuleControlWidth.half,
      settings: ModuleControlSettings(
          orientation: ModuleLevelOrientation.vertical,
          ticks: 3,
          reference: 6,
          unitCode: EngUnit.bar),
      rules: _levelRules,
    ),
    ModuleControlDefinition(
      id: 'guard',
      groupId: _cardGroup,
      kind: ModuleControlKind.indicator,
      binding: _guard,
      label: 'Guard open',
      text: 'OPEN',
      width: ModuleControlWidth.half,
      settings: ModuleControlSettings(
          invert: true, offText: 'CLOSED', onToken: ModuleStateToken.warning),
    ),
    ModuleControlDefinition(
      id: 'open-trend',
      groupId: _cardGroup,
      kind: ModuleControlKind.button,
      action: ModuleActionKind.navigate,
      label: 'Open pressure trend',
      settings: ModuleControlSettings(
          navigateTarget: ModuleNavigateTarget(tab: 'form-trend')),
    ),
  ],
);

const _readouts = ModuleTabDefinition(
  id: 'form-readouts',
  title: 'Readouts',
  kind: ModuleTabKind.custom,
  controls: [
    ModuleControlDefinition(
        id: 'title',
        kind: ModuleControlKind.text,
        text: 'Press readouts',
        settings: ModuleControlSettings(
            textRole: ModuleTextRole.title,
            alignment: ModuleTextAlignment.center)),
    ModuleControlDefinition(
        id: 'pressure',
        kind: ModuleControlKind.value,
        label: 'Clamp pressure',
        binding: _pressure,
        width: ModuleControlWidth.half,
        settings: ModuleControlSettings(
            format: ModuleControlFormat(
                kind: ModuleValueFormat.number, decimals: 2),
            unitCode: EngUnit.bar,
            alignment: ModuleTextAlignment.end)),
    ModuleControlDefinition(
        id: 'settle',
        kind: ModuleControlKind.value,
        label: 'Clamp settle time',
        binding: 'Clamp settle time',
        width: ModuleControlWidth.half,
        settings: ModuleControlSettings(
            format: ModuleControlFormat(kind: ModuleValueFormat.duration))),
    ModuleControlDefinition(
        id: 'mode-policy',
        kind: ModuleControlKind.value,
        label: 'Mode-switch protection',
        binding: 'Mode-switch protection',
        width: ModuleControlWidth.half,
        settings: ModuleControlSettings(
            format: ModuleControlFormat(kind: ModuleValueFormat.enumLabel))),
    ModuleControlDefinition(
        id: 'event-time',
        kind: ModuleControlKind.value,
        label: 'First-out time (UTC)',
        binding: 'Status/Diagnostic/Since',
        width: ModuleControlWidth.half,
        settings: ModuleControlSettings(
            format: ModuleControlFormat(
                kind: ModuleValueFormat.instant, zone: ModuleInstantZone.utc))),
    ModuleControlDefinition(
        id: 'start',
        kind: ModuleControlKind.button,
        action: ModuleActionKind.unitStart,
        label: 'Start with clamp feedback',
        binding: 'OutImm/ClampClosed'),
  ],
);

ModuleControlDefinition _input(
        String id, String item, String label, ModuleInputVariant variant,
        {double? step, int ticks = 0}) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.textInput,
      action: ModuleActionKind.writeConfig,
      label: label,
      binding: item,
      width: ModuleControlWidth.half,
      settings:
          ModuleControlSettings(variant: variant, step: step, ticks: ticks),
    );

final _choices = ModuleTabDefinition(
  id: 'form-choices',
  title: 'Choices',
  kind: ModuleTabKind.custom,
  requiredLevel: AccessLevel.engineer,
  controls: [
    _input('checkbox', 'Require two-hand start', 'Use checkbox',
        ModuleInputVariant.checkbox),
    _input('switch', 'Require two-hand start', 'Use toggle',
        ModuleInputVariant.toggle),
    _input('dropdown', 'Mode-switch protection', 'Use dropdown',
        ModuleInputVariant.dropdown),
    _input('radio', 'Mode-switch protection', 'Use radio group',
        ModuleInputVariant.radio),
  ],
);

final _numbers = ModuleTabDefinition(
  id: 'form-numbers',
  title: 'Setpoints',
  kind: ModuleTabKind.custom,
  requiredLevel: AccessLevel.engineer,
  controls: [
    _input('field', 'MES endpoint IP', 'MES endpoint IP',
        ModuleInputVariant.field),
    _input('stepper', 'MES port', 'MES port', ModuleInputVariant.stepper,
        step: 1),
    _input('slider', 'Inspection score threshold', 'Inspection score threshold',
        ModuleInputVariant.slider,
        step: 1, ticks: 6),
  ],
);

const _trend = ModuleTabDefinition(
  id: 'form-trend',
  title: 'Pressure trend',
  kind: ModuleTabKind.custom,
  controls: [
    ModuleControlDefinition(
      id: 'trend',
      kind: ModuleControlKind.chart,
      label: 'Clamp and supply',
      bindings: [_pressure, _supply],
      samplePeriodMs: 250,
      historyPoints: 80,
      settings: ModuleControlSettings(
          seriesLabels: ['Clamp', 'Supply'],
          yMinimum: 0,
          yMaximum: 8,
          unitCode: EngUnit.bar),
    ),
  ],
);

ModuleTabDefinition _graphics(String drawing) => ModuleTabDefinition(
      id: 'form-graphics',
      title: 'Diagram',
      kind: ModuleTabKind.custom,
      declaredClass: ModuleViewClass.maintenance,
      background: ModuleTabBackground(imageBase64: drawing),
      controls: [
        const ModuleControlDefinition(
          id: 'ellipse',
          kind: ModuleControlKind.shape,
          label: 'Clamp pressure present',
          binding: _pressure,
          shape: ModuleShape.ellipse,
          placement: ModulePlacement(x: .39, y: .37, width: .20, height: .25),
          defaultToken: ModuleStateToken.info,
        ),
        const ModuleControlDefinition(
          id: 'triangle',
          kind: ModuleControlKind.shape,
          shape: ModuleShape.triangle,
          label: 'Clamp station configuration',
          action: ModuleActionKind.navigate,
          defaultToken: ModuleStateToken.info,
          placement: ModulePlacement(x: .58, y: .27, width: .08, height: .13),
          settings: ModuleControlSettings(
              pointing: ModulePointing.down,
              navigateTarget: ModuleNavigateTarget(
                  path: 'ClampStation', tab: 'configuration')),
        ),
        const ModuleControlDefinition(
          id: 'arrow',
          kind: ModuleControlKind.shape,
          shape: ModuleShape.line,
          label: 'Pallet direction',
          binding: _guard,
          defaultToken: ModuleStateToken.info,
          placement: ModulePlacement(x: .06, y: .49, width: .20, height: .05),
          settings: ModuleControlSettings(arrowheads: ModuleArrowheads.end),
        ),
        ModuleControlDefinition(
          id: 'state-image',
          kind: ModuleControlKind.image,
          label: 'Cell station overview',
          binding: _guard,
          imageBase64: drawing,
          settings: ModuleControlSettings(
            fit: ModuleBackgroundFit.contain,
            position: ModuleBackgroundPosition.topCenter,
            states: [ModuleImageState(equals: 1, imageBase64: drawing)],
          ),
        ),
      ],
    );

/// Synthetic content used by both the screenshot catalog and the release gate.
Future<void> seedFormReleaseContent(HmiDriver driver) async {
  late String drawing;
  await driver.tester.runAsync(() async {
    drawing = base64Encode(await paintStationPicture());
  });
  const capabilities = ModuleTabCapabilities(unit: true, configuration: true);
  await driver.content.publishTabs(
      ModuleContentController.typeScope(formType),
      [
        _card,
        _readouts,
        _choices,
        _numbers,
        _graphics(drawing),
        _trend,
      ],
      capabilities,
      author: 'admin1');
  await driver.content.publishTile(
      ModuleContentController.typeScope(formType),
      const ModuleTileProfile(metrics: [
        ModuleControlDefinition(
          id: 'pressure',
          kind: ModuleControlKind.value,
          binding: _pressure,
          label: formSmokeLabel,
          unit: 'bar',
        ),
      ]));
  if (driver.node(_station).typeKey != formType) {
    throw StateError(
        'The simulation no longer publishes the release fixture type');
  }
  await driver.settle();
}
