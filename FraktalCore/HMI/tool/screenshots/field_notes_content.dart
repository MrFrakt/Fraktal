/// Field-note staging for the screenshot catalog (HMI cluster P2-P4): a
/// synthetic test scene to stand in for a camera photo, and the notes a
/// technician would have left on the demo.
///
/// The photo is drawn, never captured: catalog pictures show a test scene
/// only, and raw camera media stays out of the repository.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/photo_annotations.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/state/field_notes_controller.dart';
import 'package:fraktal_hmi/ui/field_notes/fault_notes.dart';
import 'package:fraktal_hmi/ui/image_editor/photo_edit_save.dart';
import 'package:fraktal_hmi/ui/image_editor/photo_editor_screen.dart';
import 'package:image/image.dart' as img;

import 'hmi_driver.dart';

const jamSource = 'StationA.ClampStation.CylB';
const _tech = NoteAuthor('tech1', AccessLevel.technician);
const _engineer = NoteAuthor('eng1', AccessLevel.engineer);

/// A drawn stand-in for a photo of a clamp cylinder: a grey panel, a
/// cylinder body and rod, a valve with two fittings and a label plate whose
/// text is the part a technician would redact.
img.Image testScene({int width = 960, int height = 640}) {
  final scene = img.Image(width: width, height: height);
  img.fill(scene, color: img.ColorRgb8(176, 182, 188));
  for (var y = 0; y < height; y += 40) {
    img.drawLine(scene,
        x1: 0, y1: y, x2: width, y2: y, color: img.ColorRgb8(160, 166, 172));
  }
  // Cylinder body, rod and clevis.
  img.fillRect(scene,
      x1: 140, y1: 250, x2: 560, y2: 370, color: img.ColorRgb8(90, 96, 104));
  img.fillRect(scene,
      x1: 150, y1: 262, x2: 550, y2: 290, color: img.ColorRgb8(130, 138, 146));
  img.fillRect(scene,
      x1: 560, y1: 296, x2: 760, y2: 324, color: img.ColorRgb8(214, 218, 222));
  img.fillCircle(scene,
      x: 780, y: 310, radius: 34, color: img.ColorRgb8(60, 64, 70));
  // Valve and fittings.
  img.fillRect(scene,
      x1: 220, y1: 150, x2: 400, y2: 230, color: img.ColorRgb8(30, 90, 160));
  img.fillCircle(scene,
      x: 250, y: 240, radius: 14, color: img.ColorRgb8(210, 160, 40));
  img.fillCircle(scene,
      x: 370, y: 240, radius: 14, color: img.ColorRgb8(210, 160, 40));
  // Label plate with serial-number stripes.
  img.fillRect(scene,
      x1: 620, y1: 430, x2: 880, y2: 560, color: img.ColorRgb8(240, 240, 236));
  for (var y = 450; y < 545; y += 22) {
    img.fillRect(scene,
        x1: 640, y1: y, x2: 860, y2: y + 9, color: img.ColorRgb8(40, 40, 40));
  }
  return scene;
}

/// The markings a technician drew on [testScene], as fractions of it. No
/// text label: the headless renderer has no font for a painter that names
/// none, so a label would print as boxes that no panel shows.
AnnotationLayer jamMarkings() => AnnotationLayer([
      AnnotationShape(
        kind: AnnotationKind.arrow,
        color: AnnotationColor.red,
        width: AnnotationWidth.thick,
        points: const [AnnotationPoint(0.92, 0.12), AnnotationPoint(0.78, 0.42)],
      ),
      AnnotationShape(
        kind: AnnotationKind.ellipse,
        color: AnnotationColor.yellow,
        width: AnnotationWidth.medium,
        points: const [AnnotationPoint(0.55, 0.36), AnnotationPoint(0.88, 0.62)],
      ),
    ]);

/// Opens the photo editor over the shell on [testScene] with [jamMarkings]
/// already drawn, and waits for its preview. The route is left open for the
/// capture.
Future<void> openEditorOnScene(HmiDriver d) async {
  final context = d.tester.element(find.byType(Navigator).first);
  unawaited(openPhotoEditor(context,
      source: testScene(), layer: jamMarkings()));
  for (var i = 0; i < 40; i++) {
    await d.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)));
    await d.tester.pump();
    if (find.byType(RawImage).evaluate().isNotEmpty) break;
  }
  await d.tester.pump(const Duration(milliseconds: 400));
}

/// Notes left on the clamp jam: an instance note with a marked-up photo, a
/// type note every cylinder of this type shows, and an engineer's follow-up.
Future<void> seedJamNotes(HmiDriver d) async {
  final app = d.app;
  final reason = d
      .node(jamSource)
      .activeEvents
      .firstWhere((e) => e.sourcePath == jamSource)
      .reasonCode;
  final subject = faultSubject(app, jamSource);
  late EditedPhoto photo;
  await d.tester.runAsync(() async {
    photo = await saveEditedPhoto(source: testScene(), layer: jamMarkings());
  });
  await _drive(
      d,
      app.notes.addPhoto(
          scope: FieldNoteScope.faultInstance(jamSource, reason),
          subject: subject,
          author: _tech,
          flattened: photo.flattened,
          base: photo.base,
          drawing: photo.layer,
          text: 'Rod is scored at the front bearing; it drags on the way out. '
              'Cleaned and greased as a stop-gap.'));
  final typeKey = faultTypeKey(app, jamSource);
  if (FieldNoteScope.typeScopeAvailable(typeKey, reason)) {
    await _drive(
        d,
        app.notes.addText(
            scope: FieldNoteScope.faultType(typeKey, reason),
            subject: subject,
            author: _engineer,
            text: 'On every cylinder of this type: check the flow-control '
                'screw first. A closed throttle shows the same timeout.'));
  }
  await _drive(
      d,
      app.notes.addText(
          scope: FieldNoteScope.faultInstance(jamSource, reason),
          subject: subject,
          author: _engineer,
          text: 'Replacement rod seal ordered, fit at the next planned stop.'));
  await d.settle();
}

/// A note on the step the changeover guidance is waiting on.
Future<void> seedGuidanceNote(HmiDriver d, String unit, int stepNo) async {
  await _drive(
      d,
      d.app.notes.addText(
          scope: FieldNoteScope.guidanceStep(
              unit, 'operator-guidance', FieldNoteScope.stepNoKey(stepNo)),
          subject: faultSubject(d.app, unit),
          author: _tech,
          text: 'Use the 4 mm hex key from the tool board; the lower finger '
              'screw is behind the sensor bracket.'));
  await d.settle();
}

/// Completes a notes write started in the test's fake zone. Its futures are
/// scheduled there, while hashing and encoding run on the real event loop, so
/// neither a plain await nor runAsync alone can finish it: alternate the two.
Future<T> _drive<T>(HmiDriver d, Future<T> work) async {
  var done = false;
  late T result;
  Object? error;
  unawaited(work.then((v) {
    result = v;
    done = true;
  }, onError: (Object e) {
    error = e;
    done = true;
  }));
  for (var i = 0; i < 500 && !done; i++) {
    await d.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)));
    await d.tester.pump();
  }
  if (error != null) throw error!;
  if (!done) throw StateError('field-note write did not complete');
  return result;
}
