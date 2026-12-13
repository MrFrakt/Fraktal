// P2 image editor (HMI cluster spec Â§6.5): the drawing layer, destructive
// redaction, the editor's undo/crop/rotate bookkeeping and the save
// pipeline.
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/field_notes.dart';
import 'package:fraktal_hmi/content/media_store_base.dart';
import 'package:fraktal_hmi/content/photo_annotations.dart';
import 'package:fraktal_hmi/content/photo_encode.dart';
import 'package:fraktal_hmi/content/photo_redaction.dart';
import 'package:fraktal_hmi/domain/types.dart' show AccessLevel;
import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/ui/image_editor/annotation_painter.dart';
import 'package:fraktal_hmi/ui/image_editor/photo_edit_save.dart';
import 'package:fraktal_hmi/ui/image_editor/photo_editor_controller.dart';
import 'package:fraktal_hmi/ui/image_editor/photo_editor_screen.dart';
import 'package:image/image.dart' as img;

/// A one-pixel black and white checkerboard: any pixel that survives a
/// redaction shows as full contrast against its neighbour.
img.Image checker(int width, int height) {
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    final v = (p.x + p.y).isEven ? 255 : 0;
    p
      ..r = v
      ..g = v
      ..b = v;
  }
  return image;
}

/// Largest brightness step between horizontal neighbours inside a rectangle.
int maxContrast(img.Image image, int x0, int y0, int x1, int y1) {
  var worst = 0;
  for (var y = y0; y < y1; y++) {
    for (var x = x0; x + 1 < x1; x++) {
      final a = image.getPixel(x, y).r.toInt();
      final b = image.getPixel(x + 1, y).r.toInt();
      final d = (a - b).abs();
      if (d > worst) worst = d;
    }
  }
  return worst;
}

/// A brush pass covering the left half of the picture.
RedactOp leftHalf(RedactionKind kind) => RedactOp(kind, [
      for (var y = 0.0; y <= 1.0; y += 0.05)
        for (var x = 0.0; x <= 0.4; x += 0.05) AnnotationPoint(x, y),
    ], 0.08);

bool hasApp1(Uint8List jpeg) {
  var i = 2;
  while (i + 4 <= jpeg.length && jpeg[i] == 0xff) {
    final marker = jpeg[i + 1];
    if (marker == 0xda) return false;
    if (marker == 0xe1) return true;
    i += 2 + ((jpeg[i + 2] << 8) | jpeg[i + 3]);
  }
  return false;
}

final AnnotationShape arrow = AnnotationShape(
  kind: AnnotationKind.arrow,
  color: AnnotationColor.yellow,
  width: AnnotationWidth.thick,
  points: [const AnnotationPoint(0.1, 0.2), const AnnotationPoint(0.6, 0.7)],
);

MediaRef photoRef(String hashChar) => MediaRef(
      sha256: hashChar * 64,
      kind: MediaKind.photo,
      byteSize: 1000,
      width: 64,
      height: 48,
    );

void main() {
  group('annotation layer', () {
    test('round-trips through its stored form', () {
      final layer = AnnotationLayer([
        arrow,
        AnnotationShape(
          kind: AnnotationKind.text,
          color: AnnotationColor.white,
          points: [const AnnotationPoint(0.3, 0.3)],
          text: 'Sensor B12 loose',
        ),
        AnnotationShape(
          kind: AnnotationKind.pen,
          color: AnnotationColor.red,
          width: AnnotationWidth.thin,
          points: [
            const AnnotationPoint(0, 0),
            const AnnotationPoint(0.12345678, 0.5),
            const AnnotationPoint(1, 1),
          ],
        ),
      ]);
      final back = AnnotationLayer.decode(layer.encode())!;
      expect(back.shapes, hasLength(3));
      expect(back.shapes[0].kind, AnnotationKind.arrow);
      expect(back.shapes[0].color, AnnotationColor.yellow);
      expect(back.shapes[0].width, AnnotationWidth.thick);
      expect(back.shapes[1].text, 'Sensor B12 loose');
      expect(back.shapes[2].points[1].x, closeTo(0.1235, 1e-9));
      expect(back.encode(), layer.encode());
    });

    test('malformed or out-of-bounds layers read as nothing', () {
      expect(AnnotationLayer.decode('not json'), isNull);
      expect(AnnotationLayer.decode('{"schemaVersion":99,"shapes":[]}'),
          isNull);
      expect(
          AnnotationLayer.decode('{"schemaVersion":1,"shapes":'
              '[{"kind":"arrow","color":"red","width":"thin",'
              '"points":[0.1,0.1,2.0,0.5]}]}'),
          isNull);
      final tooMany = AnnotationLayer(
          List.filled(AnnotationLimits.maxShapes + 1, arrow));
      expect(tooMany.isValid, isFalse);
      expect(tooMany.encode, throwsArgumentError);
    });

    test('an arrow needs two points and a label needs text', () {
      expect(
          AnnotationShape(
              kind: AnnotationKind.arrow,
              color: AnnotationColor.red,
              points: [const AnnotationPoint(0.5, 0.5)]).isValid,
          isFalse);
      expect(
          AnnotationShape(
              kind: AnnotationKind.text,
              color: AnnotationColor.red,
              points: [const AnnotationPoint(0.5, 0.5)],
              text: '   ').isValid,
          isFalse);
    });
  });

  group('editor bookkeeping', () {
    test('undo and redo walk the history; a new step drops the redo', () {
      final c = PhotoEditorController();
      expect(c.addShape(arrow), isTrue);
      expect(c.addRedaction(leftHalf(RedactionKind.blur)), isTrue);
      expect(c.layer.shapes, hasLength(1));
      expect(c.rasterOps, hasLength(1));
      c.undo();
      expect(c.rasterOps, isEmpty);
      expect(c.canRedo, isTrue);
      c.redo();
      expect(c.rasterOps, hasLength(1));
      c.undo();
      c.addShape(arrow);
      expect(c.canRedo, isFalse);
      expect(c.layer.shapes, hasLength(2));
    });

    test('a crop and a turn move the drawing with the picture', () {
      final c = PhotoEditorController()..addShape(arrow);
      expect(c.crop(const CropOp(0.1, 0.2, 0.6, 0.7)), isTrue);
      final cropped = c.layer.shapes.single.points;
      expect(cropped[0].x, closeTo(0, 1e-9));
      expect(cropped[0].y, closeTo(0, 1e-9));
      expect(cropped[1].x, closeTo(1, 1e-9));
      expect(cropped[1].y, closeTo(1, 1e-9));
      c.rotateClockwise();
      final turned = c.layer.shapes.single.points;
      // (x, y) -> (1 - y, x)
      expect((turned[0].x, turned[0].y), (1.0, 0.0));
      expect((turned[1].x, turned[1].y), (0.0, 1.0));
      expect(c.rasterOps.last, isA<RotateOp>());
    });

    test('a crop smaller than the minimum is refused', () {
      final c = PhotoEditorController();
      expect(c.crop(const CropOp(0.1, 0.1, 0.12, 0.9)), isFalse);
      expect(c.canUndo, isFalse);
    });

    test('a re-opened photo offers only the drawing tools', () {
      final c = PhotoEditorController(
          layer: AnnotationLayer([arrow]), redactionLocked: true);
      expect(c.availableTools, isNot(contains(PhotoEditorTool.crop)));
      expect(c.availableTools, isNot(contains(PhotoEditorTool.blur)));
      expect(c.availableTools, isNot(contains(PhotoEditorTool.pixelate)));
      expect(c.addRedaction(leftHalf(RedactionKind.pixelate)), isFalse);
      expect(c.rotateClockwise(), isFalse);
      expect(c.crop(const CropOp(0, 0, 0.5, 0.5)), isFalse);
      c.selectTool(PhotoEditorTool.blur);
      expect(c.tool, PhotoEditorTool.pen);
      expect(c.layer.shapes, hasLength(1));
    });
  });

  group('destructive redaction', () {
    for (final kind in RedactionKind.values) {
      test('${kind.name} leaves no source detail under the brush', () {
        final source = checker(400, 300);
        final out = applyRasterOps(source, [leftHalf(kind)]);
        // Under the brush the checkerboard is gone...
        expect(maxContrast(out, 0, 0, 120, 300), lessThan(16));
        // ...outside it the picture is untouched...
        expect(maxContrast(out, 300, 0, 400, 300), 255);
        // ...and the source object itself was not modified.
        expect(maxContrast(source, 0, 0, 120, 300), 255);
      });
    }

    test('crop and turn change the geometry in order', () {
      final out = applyRasterOps(checker(400, 300), [
        const CropOp(0, 0, 0.5, 1),
        const RotateOp(),
      ]);
      expect((out.width, out.height), (300, 200));
    });
  });

  group('save pipeline', () {
    testWidgets('the saved base holds only redacted pixels and no EXIF',
        (tester) async {
      await tester.runAsync(() async {
        final source = checker(640, 480);
        source.exif.imageIfd.make = 'PhoneMaker';
        final saved = await saveEditedPhoto(
          source: source,
          rasterOps: [leftHalf(RedactionKind.pixelate)],
          layer: AnnotationLayer([arrow]),
        );
        for (final jpeg in [saved.base.jpeg, saved.flattened.jpeg]) {
          expect(hasApp1(jpeg), isFalse);
          expect(jpeg.length, lessThanOrEqualTo(MediaLimits.maxPhotoBytes));
        }
        final base = img.decodeJpg(saved.base.jpeg)!;
        expect((base.width, base.height), (640, 480));
        // JPEG adds ringing, never a full-contrast checkerboard.
        expect(maxContrast(base, 0, 0, 190, 480), lessThan(48));
        expect(
            (saved.flattened.width, saved.flattened.height), (640, 480));
        expect(saved.flattened.jpeg, isNot(equals(saved.base.jpeg)));
        expect(saved.annotated, isTrue);
      });
    });

    testWidgets('with nothing drawn the two files are one', (tester) async {
      await tester.runAsync(() async {
        final saved = await saveEditedPhoto(
            source: checker(64, 48), layer: AnnotationLayer.empty);
        expect(identical(saved.flattened, saved.base), isTrue);
      });
    });

    testWidgets('a re-edit redraws over the stored base and cannot redact',
        (tester) async {
      await tester.runAsync(() async {
        final first = await saveEditedPhoto(
            source: checker(64, 48), layer: AnnotationLayer.empty);
        await expectLater(
          saveEditedPhoto(
            existingBase: first.base,
            rasterOps: [const RotateOp()],
            layer: AnnotationLayer.empty,
          ),
          throwsArgumentError,
        );
        final again = await saveEditedPhoto(
            existingBase: first.base, layer: AnnotationLayer([arrow]));
        expect(identical(again.base, first.base), isTrue);
        expect(again.flattened.jpeg, isNot(equals(first.base.jpeg)));
      });
    });
  });

  // Per-tool rendering on one fixed grey photo. The repository carries no
  // golden images (rasterisation differs by host and CI runs Linux), so each
  // tool is checked by where it paints: inside its shape and not elsewhere.
  group('each tool draws where it was placed', () {
    Future<img.Image> render(AnnotationShape shape) async {
      final grey = Uint8List(200 * 100 * 4);
      for (var i = 0; i < grey.length; i += 4) {
        grey[i] = grey[i + 1] = grey[i + 2] = 128;
        grey[i + 3] = 255;
      }
      final done = Completer<ui.Image>();
      ui.decodeImageFromPixels(
          grey, 200, 100, ui.PixelFormat.rgba8888, done.complete);
      final base = await done.future;
      final out = await renderAnnotated(base, AnnotationLayer([shape]));
      final data = (await out.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      base.dispose();
      out.dispose();
      return img.Image.fromBytes(
          width: 200,
          height: 100,
          bytes: data.buffer,
          numChannels: 4,
          order: img.ChannelOrder.rgba);
    }

    bool painted(img.Image i, int x, int y) {
      final p = i.getPixel(x, y);
      return p.r != 128 || p.g != 128 || p.b != 128;
    }

    const a = AnnotationPoint(0.2, 0.2), b = AnnotationPoint(0.8, 0.8);
    final cases = <String, (AnnotationShape, List<(int, int)>)>{
      'pen': (
        AnnotationShape(
            kind: AnnotationKind.pen,
            color: AnnotationColor.red,
            width: AnnotationWidth.thick,
            points: const [a, AnnotationPoint(0.5, 0.5), b]),
        [(100, 50)]
      ),
      'arrow': (
        AnnotationShape(
            kind: AnnotationKind.arrow,
            color: AnnotationColor.red,
            width: AnnotationWidth.thick,
            points: const [a, b]),
        [(100, 50), (160, 80)]
      ),
      'rectangle': (
        AnnotationShape(
            kind: AnnotationKind.rectangle,
            color: AnnotationColor.blue,
            width: AnnotationWidth.thick,
            points: const [a, b]),
        [(40, 50), (160, 50)]
      ),
      'ellipse': (
        AnnotationShape(
            kind: AnnotationKind.ellipse,
            color: AnnotationColor.green,
            width: AnnotationWidth.thick,
            points: const [a, b]),
        [(100, 20), (100, 80)]
      ),
      'text': (
        AnnotationShape(
            kind: AnnotationKind.text,
            color: AnnotationColor.yellow,
            points: const [AnnotationPoint(0.1, 0.4)],
            text: 'B12'),
        [(24, 44)]
      ),
    };
    for (final entry in cases.entries) {
      testWidgets(entry.key, (tester) async {
        await tester.runAsync(() async {
          final out = await render(entry.value.$1);
          for (final (x, y) in entry.value.$2) {
            expect(painted(out, x, y), isTrue, reason: 'at ($x, $y)');
          }
          // A corner far from every shape stays the photo.
          expect(painted(out, 198, 2), isFalse);
        });
      });
    }
  });

  group('note revisions keep the editable drawing', () {
    FieldNoteRevision revision({MediaRef? base, AnnotationLayer? drawing}) =>
        FieldNoteRevision(
          revision: 1,
          editedAtUtc: DateTime.utc(2026, 12, 8, 10),
          panelId: 'panel-a',
          author: 'tech',
          level: AccessLevel.technician,
          media: photoRef('a'),
          baseMedia: base,
          drawing: drawing,
        );

    test('round-trips the base and the drawing', () {
      final r =
          revision(base: photoRef('b'), drawing: AnnotationLayer([arrow]));
      expect(r.isValid, isTrue);
      final back = FieldNoteRevision.fromJson(r.toJson())!;
      expect(back.baseMedia!.sha256, 'b' * 64);
      expect(back.drawing!.encode(), r.drawing!.encode());
    });

    test('a drawing without its base is refused', () {
      expect(revision(drawing: AnnotationLayer([arrow])).isValid, isFalse);
      final json = revision(base: photoRef('b'), drawing: AnnotationLayer([arrow]))
          .toJson()
        ..remove('baseMedia');
      expect(FieldNoteRevision.fromJson(json), isNull);
    });
  });

  group('editor screen', () {
    Future<void> open(WidgetTester tester, {bool locked = false}) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      EncodedPhoto? base;
      if (locked) {
        await tester.runAsync(() async {
          base = (await saveEditedPhoto(
                  source: checker(64, 48), layer: AnnotationLayer.empty))
              .base;
        });
      }
      await tester.pumpWidget(LocalizationScope(
        controller: LocalizationController(
            enabledLanguages: {'en'}, activeLanguage: 'en'),
        child: MaterialApp(
          home: PhotoEditorScreen(
            source: locked ? null : checker(64, 48),
            existingBase: base,
            layer: locked ? AnnotationLayer([arrow]) : null,
          ),
        ),
      ));
      // The preview is computed off the UI isolate.
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump();
        if (find.byType(RawImage).evaluate().isNotEmpty) break;
      }
      expect(find.byType(RawImage), findsOneWidget);
    }

    testWidgets('offers every tool on a new capture', (tester) async {
      await open(tester);
      for (final t in PhotoEditorTool.values) {
        expect(find.byKey(Key('photoEditor.tool.${t.name}')), findsOneWidget);
      }
      expect(find.byKey(const Key('photoEditor.rotate')), findsOneWidget);
      expect(find.textContaining('permanent'), findsOneWidget);
    });

    testWidgets('a pen stroke can be undone', (tester) async {
      await open(tester);
      final canvas = find.byKey(const Key('photoEditor.canvas'));
      await tester.drag(canvas, const Offset(120, 60));
      await tester.pump();
      final undo = find.byKey(const Key('photoEditor.undo'));
      expect(tester.widget<IconButton>(undo).onPressed, isNotNull);
      await tester.tap(undo);
      await tester.pump();
      expect(tester.widget<IconButton>(undo).onPressed, isNull);
    });

    testWidgets('the select tool drags a drawn item and deletes it',
        (tester) async {
      await open(tester);
      final canvas = find.byKey(const Key('photoEditor.canvas'));
      await tester.tap(find.byKey(const Key('photoEditor.tool.rectangle')));
      await tester.pump();
      final centre = tester.getCenter(canvas);
      await tester.dragFrom(centre, const Offset(120, 80));
      await tester.pump();
      expect(find.byKey(const Key('photoEditor.deleteSelected')), findsNothing);
      await tester.tap(find.byKey(const Key('photoEditor.tool.select')));
      await tester.pump();
      await tester.dragFrom(centre + const Offset(60, 40), const Offset(-100, 0));
      await tester.pump();
      expect(find.byKey(const Key('photoEditor.deleteSelected')), findsOneWidget);
      await tester.tap(find.byKey(const Key('photoEditor.deleteSelected')));
      await tester.pump();
      expect(find.byKey(const Key('photoEditor.deleteSelected')), findsNothing);
      // Delete, move and draw are three undoable steps.
      final undo = find.byKey(const Key('photoEditor.undo'));
      for (var i = 0; i < 3; i++) {
        expect(tester.widget<IconButton>(undo).onPressed, isNotNull);
        await tester.tap(undo);
        await tester.pump();
      }
      expect(tester.widget<IconButton>(undo).onPressed, isNull);
    });

    testWidgets('a re-opened photo hides crop, turn and redaction',
        (tester) async {
      await open(tester, locked: true);
      expect(find.byKey(const Key('photoEditor.tool.crop')), findsNothing);
      expect(find.byKey(const Key('photoEditor.tool.blur')), findsNothing);
      expect(find.byKey(const Key('photoEditor.rotate')), findsNothing);
      expect(find.byKey(const Key('photoEditor.tool.pen')), findsOneWidget);
    });
  });
}
