/// The simulated demo plant's authored content ([SimRepository]): station
/// tiles, an operating dashboard per station type, a maintenance view of
/// Station A drawn on a picture of the machine, changeover guidance and two
/// manuals. It is what an ADMIN builds on a real panel, published through the
/// same content API the layout editor uses, so a first look at the demo shows
/// it without anyone writing station code (LOCALIZATION_AND_MODULE_CONTENT §7).
///
/// The app offers each item once, where the panel has nothing of its own
/// ([seedSimDemoContent]); the screenshot tool publishes
/// the same content into each capture (tool/screenshots/demo_content.dart).
/// Every binding is a tag the simulator publishes, held to that by
/// test/sim_demo_content_test.dart.
///
/// The machine picture is painted, not shipped: the repository carries no
/// binary asset for it, and every overlay is placed against the same fractions
/// the painting uses, so the two cannot drift apart.
library;

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../content/module_content_controller.dart';
import '../domain/types.dart';

const _picture = Size(1200, 700);

/// Where each element sits, as fractions of the picture (the overlay unit).
const _door = Rect.fromLTWH(0.885, 0.16, 0.07, 0.62);
const _clamp = Rect.fromLTWH(0.405, 0.38, 0.17, 0.24);
const _cylA = Rect.fromLTWH(0.315, 0.43, 0.09, 0.07);
const _cylB = Rect.fromLTWH(0.575, 0.43, 0.09, 0.07);
const _camera = Rect.fromLTWH(0.455, 0.06, 0.07, 0.11);
const _robotBase = Rect.fromLTWH(0.74, 0.48, 0.10, 0.14);
const _conveyor = Rect.fromLTWH(0.02, 0.54, 0.30, 0.07);
const _pallet = Rect.fromLTWH(0.10, 0.475, 0.13, 0.065);

Rect _px(Rect f) => Rect.fromLTWH(
    f.left * _picture.width,
    f.top * _picture.height,
    f.width * _picture.width,
    f.height * _picture.height);

/// A schematic of Station A. Run inside `tester.runAsync`.
Future<Uint8List> paintStationPicture() async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & _picture);
  final ink = Paint()
    ..color = const Color(0xFF5B6773)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3;
  Paint fill(int argb) => Paint()..color = Color(argb);

  canvas.drawRect(Offset.zero & _picture, fill(0xFFF4F6F8));
  final grid = Paint()
    ..color = const Color(0xFFE3E7EB)
    ..strokeWidth = 1;
  for (var x = 0.0; x < _picture.width; x += 40) {
    canvas.drawLine(Offset(x, 0), Offset(x, _picture.height), grid);
  }
  for (var y = 0.0; y < _picture.height; y += 40) {
    canvas.drawLine(Offset(0, y), Offset(_picture.width, y), grid);
  }

  // Machine base and guard fence.
  final base = _px(const Rect.fromLTWH(0.06, 0.62, 0.88, 0.16));
  canvas.drawRRect(RRect.fromRectAndRadius(base, const Radius.circular(10)),
      fill(0xFFCBD3DB));
  canvas.drawRRect(
      RRect.fromRectAndRadius(base, const Radius.circular(10)), ink);
  final fence = _px(const Rect.fromLTWH(0.36, 0.03, 0.60, 0.80));
  final dashed = Paint()
    ..color = const Color(0xFF9AA6B2)
    ..strokeWidth = 2;
  for (var x = fence.left; x < fence.right; x += 18) {
    canvas.drawLine(Offset(x, fence.top), Offset(x + 9, fence.top), dashed);
  }
  for (var y = fence.top; y < fence.bottom; y += 18) {
    canvas.drawLine(Offset(fence.left, y), Offset(fence.left, y + 9), dashed);
    canvas.drawLine(Offset(fence.right, y), Offset(fence.right, y + 9), dashed);
  }

  // Conveyor with rollers and a pallet.
  final conveyor = _px(_conveyor);
  canvas.drawRect(conveyor, fill(0xFFB8C2CC));
  canvas.drawRect(conveyor, ink);
  for (var x = conveyor.left + 18; x < conveyor.right; x += 36) {
    canvas.drawCircle(Offset(x, conveyor.center.dy), 11, fill(0xFF8E9AA6));
  }
  canvas.drawRect(_px(_pallet), fill(0xFFD9A35A));
  canvas.drawRect(_px(_pallet), ink);

  // Clamp fixture with its two cylinders.
  final clamp = _px(_clamp);
  canvas.drawRRect(RRect.fromRectAndRadius(clamp, const Radius.circular(6)),
      fill(0xFF9FB3C8));
  canvas.drawRRect(
      RRect.fromRectAndRadius(clamp, const Radius.circular(6)), ink);
  canvas.drawRect(
      Rect.fromCenter(
          center: clamp.center,
          width: clamp.width * 0.42,
          height: clamp.height * 0.36),
      fill(0xFFE8EDF2));
  for (final cyl in [_px(_cylA), _px(_cylB)]) {
    canvas.drawRRect(RRect.fromRectAndRadius(cyl, const Radius.circular(8)),
        fill(0xFF7F95AB));
    canvas.drawRRect(
        RRect.fromRectAndRadius(cyl, const Radius.circular(8)), ink);
  }

  // Camera looking down at the fixture.
  final camera = _px(_camera);
  canvas.drawRRect(RRect.fromRectAndRadius(camera, const Radius.circular(6)),
      fill(0xFF44505C));
  final cone = Paint()
    ..color = const Color(0x5539A0E5)
    ..style = PaintingStyle.fill;
  canvas.drawPath(
      Path()
        ..moveTo(camera.center.dx - 10, camera.bottom)
        ..lineTo(clamp.left + 30, clamp.top)
        ..lineTo(clamp.right - 30, clamp.top)
        ..lineTo(camera.center.dx + 10, camera.bottom)
        ..close(),
      cone);

  // SCARA robot: base, two links, gripper over the fixture.
  final robot = _px(_robotBase);
  canvas.drawRRect(RRect.fromRectAndRadius(robot, const Radius.circular(8)),
      fill(0xFFF0A23B));
  canvas.drawRRect(
      RRect.fromRectAndRadius(robot, const Radius.circular(8)), ink);
  final arm = Paint()
    ..color = const Color(0xFFE08A1E)
    ..strokeWidth = 22
    ..strokeCap = StrokeCap.round;
  final shoulder = Offset(robot.center.dx, robot.top - 6);
  final elbow = Offset(robot.center.dx - 40, robot.top - 150);
  final wrist = Offset(clamp.right + 30, clamp.top - 70);
  canvas.drawLine(shoulder, elbow, arm);
  canvas.drawLine(elbow, wrist, arm);
  canvas.drawCircle(elbow, 16, fill(0xFF5B6773));
  canvas.drawLine(
      wrist,
      wrist + const Offset(0, 46),
      Paint()
        ..color = const Color(0xFF5B6773)
        ..strokeWidth = 8);

  // Guard door (right side of the fence).
  canvas.drawRect(_px(_door), fill(0x14000000));

  final image = await recorder
      .endRecording()
      .toImage(_picture.width.toInt(), _picture.height.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

ModulePlacement _at(Rect f) =>
    ModulePlacement(x: f.left, y: f.top, width: f.width, height: f.height);

ModuleControlDefinition _tag(String id, String text, Rect at) =>
    ModuleControlDefinition(
        id: id,
        kind: ModuleControlKind.text,
        text: text,
        layer: 'I/O tags',
        placement: _at(at));

/// The maintenance view of Station A: the picture with live state on it.
ModuleTabDefinition cellView(String imageBase64) => ModuleTabDefinition(
      id: 'cell-view',
      title: 'project.demo.tab.cellView',
      kind: ModuleTabKind.custom,
      declaredClass: ModuleViewClass.maintenance,
      tabIcon: ModuleTabIcon.machine,
      requiredLevel: AccessLevel.operator,
      background: ModuleTabBackground(
          imageBase64: imageBase64, imageName: 'station-a.png'),
      controls: [
        ModuleControlDefinition(
          id: 'door',
          kind: ModuleControlKind.shape,
          label: 'project.demo.guardDoor',
          bindings: const ['OutImm/DoorClosed'],
          shape: ModuleShape.rounded,
          rules: const [
            ModuleStateRule(
                compare: ModuleCompare.isFalse,
                token: ModuleStateToken.error,
                blink: true,
                glyph: ModuleGlyph.lockOpen),
          ],
          defaultToken: ModuleStateToken.ok,
          defaultGlyph: ModuleGlyph.lock,
          placement: _at(_door),
        ),
        ModuleControlDefinition(
          id: 'clamp',
          kind: ModuleControlKind.shape,
          label: 'project.demo.clamp',
          bindings: const ['OutImm/ClampClosed'],
          shape: ModuleShape.rounded,
          rules: const [
            ModuleStateRule(
                compare: ModuleCompare.isTrue,
                token: ModuleStateToken.ok,
                glyph: ModuleGlyph.check),
          ],
          defaultToken: ModuleStateToken.neutral,
          placement: _at(_clamp),
        ),
        ModuleControlDefinition(
          id: 'pressure',
          kind: ModuleControlKind.level,
          label: 'project.demo.clampPressure',
          bindings: const ['OutImm/ClampPressureBar'],
          unit: 'bar',
          minimum: 0,
          maximum: 8,
          defaultToken: ModuleStateToken.info,
          placement: _at(const Rect.fromLTWH(0.585, 0.64, 0.04, 0.13)),
        ),
        ModuleControlDefinition(
          id: 'part',
          kind: ModuleControlKind.indicator,
          label: 'project.demo.partPresent',
          binding: 'OutImm/PartPresent',
          placement: _at(const Rect.fromLTWH(0.41, 0.66, 0.14, 0.06)),
        ),
        ModuleControlDefinition(
          id: 'rate',
          kind: ModuleControlKind.value,
          label: 'project.demo.partsPerHour',
          binding: 'OutImm/PartsPerHour',
          placement: _at(const Rect.fromLTWH(0.03, 0.07, 0.17, 0.08)),
        ),
        ModuleControlDefinition(
          id: 'cycle',
          kind: ModuleControlKind.value,
          label: 'project.demo.lastCycle',
          binding: 'OutImm/CycleTimeS',
          unit: 's',
          placement: _at(const Rect.fromLTWH(0.03, 0.17, 0.17, 0.08)),
        ),
        ModuleControlDefinition(
          id: 'air',
          kind: ModuleControlKind.value,
          label: 'project.demo.supplyPressure',
          binding: 'OutImm/SupplyPressureBar',
          unit: 'bar',
          placement: _at(const Rect.fromLTWH(0.03, 0.27, 0.17, 0.08)),
        ),
        _tag('tag-b41', '=A1+S1-B41',
            const Rect.fromLTWH(0.575, 0.33, 0.1, 0.05)),
        _tag('tag-b31', '=A1+S1-B31',
            const Rect.fromLTWH(0.305, 0.33, 0.1, 0.05)),
        _tag('tag-s01', '=A1+S1-S01',
            const Rect.fromLTWH(0.86, 0.80, 0.1, 0.05)),
        _tag('tag-cam', 'Camera LV-5',
            const Rect.fromLTWH(0.54, 0.08, 0.12, 0.05)),
      ],
    );

/// Changeover guidance: walks the operator through the WAIT_OPERATOR step.
ModuleTabDefinition guidance(String imageBase64) => ModuleTabDefinition(
      id: 'operator-guidance',
      title: 'std.module.tab.guidance',
      kind: ModuleTabKind.guidance,
      requiredLevel: AccessLevel.operator,
      triggerStepName: '*',
      triggerModes: kSetupGuidanceModes,
      controls: [
        const ModuleControlDefinition(
          id: 'g-text',
          kind: ModuleControlKind.text,
          label: 'project.demo.guidance.title',
          text: 'project.demo.guidance.steps',
          width: ModuleControlWidth.half,
        ),
        ModuleControlDefinition(
          id: 'g-image',
          kind: ModuleControlKind.image,
          label: 'project.demo.guidance.picture',
          imageBase64: imageBase64,
          imageName: 'station-a.png',
          width: ModuleControlWidth.half,
        ),
      ],
    );

/// Overview tile slots per station TYPE (LOCALIZATION §7.5): every station of
/// a type shows the same metrics in the same columns.
const simDemoTiles = {
  'project.moduleType.clampStation': ModuleTileProfile(metrics: [
    ModuleControlDefinition(
        id: 'm-rate',
        kind: ModuleControlKind.value,
        label: 'project.demo.tile.partsPerHour',
        binding: 'OutImm/PartsPerHour'),
    ModuleControlDefinition(
        id: 'm-cycle',
        kind: ModuleControlKind.value,
        label: 'project.demo.tile.cycle',
        binding: 'OutImm/CycleTimeS',
        unit: 's'),
    ModuleControlDefinition(
        id: 'm-clamp',
        kind: ModuleControlKind.value,
        label: 'project.demo.clamp',
        binding: 'OutImm/ClampPressureBar',
        unit: 'bar'),
  ], badges: [
    ModuleControlDefinition(
        id: 'b-door',
        kind: ModuleControlKind.shape,
        label: 'project.demo.tile.guard',
        bindings: ['OutImm/DoorClosed'],
        rules: [
          ModuleStateRule(
              compare: ModuleCompare.isFalse, token: ModuleStateToken.error)
        ],
        defaultToken: ModuleStateToken.ok),
    ModuleControlDefinition(
        id: 'b-air',
        kind: ModuleControlKind.shape,
        label: 'project.demo.tile.air',
        bindings: ['OutImm/AirOk'],
        rules: [
          ModuleStateRule(
              compare: ModuleCompare.isFalse, token: ModuleStateToken.warning)
        ],
        defaultToken: ModuleStateToken.ok),
  ]),
  'project.moduleType.transferConveyor': ModuleTileProfile(metrics: [
    ModuleControlDefinition(
        id: 'm-air',
        kind: ModuleControlKind.value,
        label: 'project.demo.tile.air',
        binding: 'OutImm/AirPressureBar',
        unit: 'bar'),
    ModuleControlDefinition(
        id: 'm-speed',
        kind: ModuleControlKind.value,
        label: 'project.demo.tile.belt',
        binding: 'OutImm/BeltSpeed',
        unit: 'm/min'),
  ], badges: [
    ModuleControlDefinition(
        id: 'b-pallet',
        kind: ModuleControlKind.shape,
        label: 'project.demo.palletAtStop',
        bindings: ['OutImm/PalletAtStop'],
        rules: [
          ModuleStateRule(
              compare: ModuleCompare.isTrue, token: ModuleStateToken.info)
        ],
        defaultToken: ModuleStateToken.off),
  ]),
  'project.moduleType.casePacker': ModuleTileProfile(metrics: [
    ModuleControlDefinition(
        id: 'm-cpm',
        kind: ModuleControlKind.value,
        label: 'project.demo.tile.cartonsPerMinute',
        binding: 'OutImm/CartonsPerMinute'),
    ModuleControlDefinition(
        id: 'm-glue',
        kind: ModuleControlKind.value,
        label: 'project.demo.tile.glue',
        binding: 'OutImm/GlueTemperatureC',
        unit: '°C'),
  ]),
};

const _overview = ModuleTabDefinition(
  id: 'overview',
  title: 'std.module.tab.overview',
  kind: ModuleTabKind.overview,
  isDefault: true,
);

ModuleControlDefinition _heading(String id, String key) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.text,
      text: key,
      settings: const ModuleControlSettings(textRole: ModuleTextRole.title),
    );

ModuleControlDefinition _value(String id, String label, String binding,
        {String unit = '',
        int? decimals,
        ModuleControlWidth width = ModuleControlWidth.quarter}) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.value,
      label: label,
      binding: binding,
      unit: unit,
      width: width,
      settings: ModuleControlSettings(
          format: ModuleControlFormat(
              kind: decimals == null
                  ? ModuleValueFormat.auto
                  : ModuleValueFormat.number,
              decimals: decimals)),
    );

ModuleControlDefinition _indicator(String id, String label, String binding,
        {String offText = '',
        ModuleStateToken onToken = ModuleStateToken.ok,
        bool invert = false}) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.indicator,
      label: label,
      binding: binding,
      width: ModuleControlWidth.quarter,
      settings: ModuleControlSettings(
          offText: offText, onToken: onToken, invert: invert),
    );

/// A gauge that turns amber and then red as it leaves its working band.
ModuleControlDefinition _gauge(String id, String label, String binding,
        {required double minimum,
        required double maximum,
        required String unit,
        required List<ModuleStateRule> rules,
        ModuleControlWidth width = ModuleControlWidth.third}) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.level,
      label: label,
      binding: binding,
      unit: unit,
      minimum: minimum,
      maximum: maximum,
      width: width,
      rules: rules,
      defaultToken: ModuleStateToken.ok,
      settings: const ModuleControlSettings(
          levelVariant: ModuleLevelVariant.gauge),
    );

ModuleControlDefinition _trend(String id, String label, List<String> bindings,
        List<String> series,
        {double? yMinimum, double? yMaximum}) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.chart,
      label: label,
      bindings: bindings,
      width: ModuleControlWidth.full,
      samplePeriodMs: 1000,
      historyPoints: 180,
      settings: ModuleControlSettings(
          seriesLabels: series, yMinimum: yMinimum, yMaximum: yMaximum),
    );

/// A button that opens a child module's tab: the view is a starting point,
/// not a dead end.
ModuleControlDefinition _open(String id, String label, String child,
        String tab) =>
    ModuleControlDefinition(
      id: id,
      kind: ModuleControlKind.button,
      label: label,
      action: ModuleActionKind.navigate,
      confirmation: ModuleActionConfirmation.none,
      width: ModuleControlWidth.third,
      settings: ModuleControlSettings(
          navigateTarget: ModuleNavigateTarget(path: child, tab: tab)),
    );

const _below = ModuleCompare.below;
const _above = ModuleCompare.above;

/// StationA: the clamp cell's process at a glance.
final _clampStationTab = ModuleTabDefinition(
  id: 'demo.process',
  title: 'project.demo.tab.process',
  kind: ModuleTabKind.custom,
  tabIcon: ModuleTabIcon.dashboard,
  declaredClass: ModuleViewClass.operating,
  controls: [
    _heading('h.output', 'project.demo.heading.output'),
    _value('pph', 'project.demo.partsPerHour', 'OutImm/PartsPerHour'),
    _value('cycle', 'project.demo.cycleTime', 'OutImm/CycleTimeS',
        unit: 's', decimals: 1),
    _value('good', 'project.demo.goodParts', 'GoodCount'),
    _value('nok', 'project.demo.nokParts', 'NokCount'),
    _heading('h.air', 'project.demo.heading.air'),
    _gauge('supply', 'project.demo.supplyPressure',
        'OutImm/SupplyPressureBar',
        minimum: 0, maximum: 8, unit: 'bar', rules: const [
      ModuleStateRule(compare: _below, constant: 4.5, token: ModuleStateToken.error),
      ModuleStateRule(compare: _below, constant: 5.5, token: ModuleStateToken.warning),
    ]),
    _gauge('clamp', 'project.demo.clampPressure', 'OutImm/ClampPressureBar',
        minimum: 0, maximum: 8, unit: 'bar', rules: const [
      ModuleStateRule(compare: _above, constant: 7, token: ModuleStateToken.warning),
    ]),
    _indicator('air', 'project.demo.airOk', 'OutImm/AirOk',
        onToken: ModuleStateToken.ok),
    _indicator('door', 'project.demo.doorClosed', 'OutImm/DoorClosed',
        onToken: ModuleStateToken.ok),
    _indicator('clamped', 'project.demo.clampClosed', 'OutImm/ClampClosed',
        onToken: ModuleStateToken.info),
    _indicator('part', 'project.demo.partPresent', 'OutImm/PartPresent',
        onToken: ModuleStateToken.info),
    _trend('trend', 'project.demo.pressureTrend',
        ['OutImm/SupplyPressureBar', 'OutImm/ClampPressureBar'],
        ['project.demo.supplyPressure', 'project.demo.clampPressure'],
        yMinimum: 0, yMaximum: 8),
    _open('toClamp', 'project.demo.openClamp', 'ClampStation', 'overview'),
    _open('toCamera', 'project.demo.openCamera', 'Camera', 'vision'),
    _open('toReader', 'project.demo.openReader', 'CodeReader', 'code-reader'),
  ],
);

/// ConveyorB: belt and air, with the pallet stop.
final _conveyorTab = ModuleTabDefinition(
  id: 'demo.line',
  title: 'project.demo.tab.line',
  kind: ModuleTabKind.custom,
  tabIcon: ModuleTabIcon.speed,
  declaredClass: ModuleViewClass.operating,
  controls: [
    _heading('h.belt', 'project.demo.heading.belt'),
    _gauge('speed', 'project.demo.beltSpeed', 'OutImm/BeltSpeed',
        minimum: 0, maximum: 30, unit: 'm/min', width: ModuleControlWidth.half,
        rules: const [
      ModuleStateRule(compare: _below, constant: 5, token: ModuleStateToken.warning),
    ]),
    _gauge('air', 'project.demo.supplyPressure', 'OutImm/AirPressureBar',
        minimum: 0, maximum: 8, unit: 'bar', width: ModuleControlWidth.half,
        rules: const [
      ModuleStateRule(compare: _below, constant: 4.5, token: ModuleStateToken.error),
      ModuleStateRule(compare: _below, constant: 5.5, token: ModuleStateToken.warning),
    ]),
    _indicator('pallet', 'project.demo.palletAtStop', 'OutImm/PalletAtStop',
        onToken: ModuleStateToken.info),
    _value('good', 'project.demo.palletsMoved', 'GoodCount'),
    _trend('trend', 'project.demo.beltTrend', ['OutImm/BeltSpeed'],
        ['project.demo.beltSpeed'], yMinimum: 0, yMaximum: 30),
    _open('toLift', 'project.demo.openLift', 'Lift', 'overview'),
  ],
);

/// PackerC: throughput and the glue that holds the cartons shut.
final _packerTab = ModuleTabDefinition(
  id: 'demo.packing',
  title: 'project.demo.tab.packing',
  kind: ModuleTabKind.custom,
  tabIcon: ModuleTabIcon.monitoring,
  declaredClass: ModuleViewClass.operating,
  controls: [
    _heading('h.output', 'project.demo.heading.output'),
    _value('cpm', 'project.demo.cartonsPerMinute', 'OutImm/CartonsPerMinute',
        decimals: 1, width: ModuleControlWidth.third),
    _value('good', 'project.demo.goodCartons', 'GoodCount',
        width: ModuleControlWidth.third),
    _value('nok', 'project.demo.nokParts', 'NokCount',
        width: ModuleControlWidth.third),
    _heading('h.glue', 'project.demo.heading.glue'),
    _gauge('glue', 'project.demo.glueTemperature', 'OutImm/GlueTemperatureC',
        minimum: 100, maximum: 200, unit: '°C', width: ModuleControlWidth.half,
        rules: const [
      ModuleStateRule(compare: _above, constant: 180, token: ModuleStateToken.error),
      ModuleStateRule(compare: _below, constant: 150, token: ModuleStateToken.warning),
    ]),
    _gauge('cpu', 'project.demo.cpuLoad', 'SystemHealth/CpuLoadPct',
        minimum: 0, maximum: 100, unit: '%', width: ModuleControlWidth.half,
        rules: const [
      ModuleStateRule(compare: _above, constant: 80, token: ModuleStateToken.warning),
    ]),
    _trend('trend', 'project.demo.packingTrend',
        ['OutImm/CartonsPerMinute', 'OutImm/GlueTemperatureC'],
        ['project.demo.cartonsPerMinute', 'project.demo.glueTemperature']),
    _open('toLabeler', 'project.demo.openLabeler', 'Labeler', 'overview'),
  ],
);

/// A one-page PDF, built by hand so nothing binary is checked in.
Uint8List manualPdf(String title) {
  final text = 'BT /F1 28 Tf 72 700 Td ($title) Tj ET\n'
      'BT /F1 14 Tf 72 660 Td (Fraktal integrated demo - operating manual) Tj ET';
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] '
        '/Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
    '<< /Length ${text.length} >>\nstream\n$text\nendstream',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
  ];
  final out = StringBuffer('%PDF-1.4\n');
  final offsets = <int>[];
  for (var i = 0; i < objects.length; i++) {
    offsets.add(out.length);
    out.write('${i + 1} 0 obj\n${objects[i]}\nendobj\n');
  }
  final xref = out.length;
  out.write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n');
  for (final offset in offsets) {
    out.write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  out.write('trailer\n<< /Size ${objects.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xref\n%%EOF\n');
  return Uint8List.fromList(latin1.encode(out.toString()));
}

/// The demo's views by content scope: each station type gets its operating
/// dashboard after the Overview; Station A's type also carries the cell view
/// and the changeover guidance on [picture] (base64 PNG).
Map<String, List<ModuleTabDefinition>> simDemoLayouts(String picture) => {
      ModuleContentController.typeScope('project.moduleType.clampStation'): [
        _overview,
        _clampStationTab,
        cellView(picture),
        guidance(picture),
      ],
      ModuleContentController.typeScope('project.moduleType.transferConveyor'):
          [_overview, _conveyorTab],
      ModuleContentController.typeScope('project.moduleType.casePacker'):
          [_overview, _packerTab],
    };

/// Station A's two manuals.
List<SimDemoManual> simDemoManuals() => [
      SimDemoManual('StationA', 'station-a-manual.pdf',
          'Station A operating manual', manualPdf('Station A - Operating manual')),
      SimDemoManual('StationA', 'clamp-maintenance.pdf',
          'Clamp fixture maintenance', manualPdf('Clamp fixture - Maintenance')),
    ];

class SimDemoManual {
  final String modulePath;
  final String fileName;
  final String title;
  final Uint8List bytes;
  const SimDemoManual(this.modulePath, this.fileName, this.title, this.bytes);
}

/// Publishes each demo item this panel has not been offered yet, and returns
/// how many it published. An item lands only where the panel has nothing of
/// its own (a scope's layout or tile, a module's manual of that name); either
/// way it is recorded, so it is offered once and one an ADMIN removed does
/// not come back. [picture] is painted only when a view needs it.
Future<int> seedSimDemoContent(ModuleContentController content,
    Future<Uint8List> Function() picture) async {
  var published = 0;
  final offered = <String>[];
  for (final entry in simDemoTiles.entries) {
    final scope = ModuleContentController.typeScope(entry.key);
    final item = 'tile:$scope';
    if (!content.demoPending(item)) continue;
    if (!content.hasTile(scope)) {
      await content.publishTile(scope, entry.value);
      published++;
    }
    offered.add(item);
  }
  final scopes = [
    for (final scope in simDemoLayouts('').keys)
      if (content.demoPending('layout:$scope')) scope,
  ];
  if (scopes.isNotEmpty) {
    final layouts = simDemoLayouts(base64Encode(await picture()));
    for (final scope in scopes) {
      if (!content.hasLayout(scope)) {
        await content.setTabs(scope, layouts[scope]!);
        published++;
      }
      offered.add('layout:$scope');
    }
  }
  for (final manual in simDemoManuals()) {
    final item = 'manual:${manual.modulePath}/${manual.fileName}';
    if (!content.demoPending(item)) continue;
    if (!content
        .documentsFor(manual.modulePath)
        .any((d) => d.fileName == manual.fileName)) {
      await content.addPdf(
          modulePath: manual.modulePath,
          fileName: manual.fileName,
          bytes: manual.bytes,
          title: manual.title,
          uploadedBy: 'admin1');
      published++;
    }
    offered.add(item);
  }
  await content.markDemoSeeded(offered);
  return published;
}

/// Publishes the whole demo into [content] as ADMIN, given the painted
/// machine picture ([paintStationPicture]), whatever the panel holds.
Future<void> publishSimDemoContent(
    ModuleContentController content, Uint8List picture) async {
  final image = base64Encode(picture);
  for (final entry in simDemoTiles.entries) {
    await content.publishTile(
        ModuleContentController.typeScope(entry.key), entry.value);
  }
  for (final entry in simDemoLayouts(image).entries) {
    await content.setTabs(entry.key, entry.value);
  }
  for (final manual in simDemoManuals()) {
    await content.addPdf(
        modulePath: manual.modulePath,
        fileName: manual.fileName,
        bytes: manual.bytes,
        title: manual.title,
        uploadedBy: 'admin1');
  }
}
