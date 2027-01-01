// The camera screen holds a shared device, so every open it starts must end
// with exactly one camera held while it is in the foreground and none while
// it is not - whatever lifecycle changes arrive while an open is in flight.
//
// A fake CameraPlatform holds each initialize until the test releases it.
// That is the window where the OS permission prompt (inactive, then resumed)
// or a switch to the background lands on a real panel.
import 'dart:async';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:fraktal_hmi/localization/localization_controller.dart';
import 'package:fraktal_hmi/localization/localized_text.dart';
import 'package:fraktal_hmi/ui/field_notes/camera_capture_screen.dart';
import 'package:fraktal_hmi/ui/field_notes/video_recording.dart';

class _FakeCamera extends CameraPlatform {
  int _next = 0;
  final created = <int>[];
  final disposed = <int>[];
  final pending = <Completer<void>>[];
  final _initialized = StreamController<CameraInitializedEvent>.broadcast();

  int get live => created.length - disposed.length;

  @override
  Future<List<CameraDescription>> availableCameras() async => const [
        CameraDescription(
          name: 'back',
          lensDirection: CameraLensDirection.back,
          sensorOrientation: 0,
        ),
      ];

  @override
  Future<int> createCameraWithSettings(
      CameraDescription cameraDescription, MediaSettings? mediaSettings) async {
    final id = ++_next;
    created.add(id);
    return id;
  }

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      _initialized.stream.where((e) => e.cameraId == cameraId);

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) => _errors.stream;
  final _errors = StreamController<CameraErrorEvent>.broadcast();

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<void> initializeCamera(int cameraId,
      {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {
    final gate = Completer<void>();
    pending.add(gate);
    await gate.future;
    _initialized.add(CameraInitializedEvent(cameraId, 1280, 720,
        ExposureMode.auto, false, FocusMode.auto, false));
  }

  /// Lets every held initialize finish.
  void release() {
    for (final gate in pending) {
      if (!gate.isCompleted) gate.complete();
    }
  }

  @override
  Future<void> dispose(int cameraId) async => disposed.add(cameraId);

  @override
  Widget buildPreview(int cameraId) => const SizedBox.expand();
}

Future<_FakeCamera> _openScreen(WidgetTester tester) async {
  final camera = _FakeCamera();
  CameraPlatform.instance = camera;
  addTearDown(() => tester.binding
      .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
  await tester.pumpWidget(LocalizationScope(
    controller: LocalizationController(
        enabledLanguages: {'en'}, activeLanguage: 'en'),
    child: MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => capturePhoto(context),
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(camera.pending, isNotEmpty, reason: 'the first open is in flight');
  return camera;
}

Future<void> _lifecycle(WidgetTester tester, AppLifecycleState state) async {
  tester.binding.handleAppLifecycleStateChanged(state);
  await tester.pump();
}

Future<void> _settle(WidgetTester tester, _FakeCamera camera) async {
  for (var i = 0; i < 5; i++) {
    camera.release();
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets(
      'a permission prompt during the first open leaves one camera, not two',
      (tester) async {
    final camera = await _openScreen(tester);

    // The OS prompt: inactive, then resumed, while initialize is held.
    await _lifecycle(tester, AppLifecycleState.inactive);
    await _lifecycle(tester, AppLifecycleState.resumed);
    await _settle(tester, camera);

    expect(camera.live, 1,
        reason: 'created ${camera.created}, disposed ${camera.disposed}');
  });

  testWidgets('an open that completes in the background gives the camera back',
      (tester) async {
    final camera = await _openScreen(tester);

    await _lifecycle(tester, AppLifecycleState.inactive);
    await _lifecycle(tester, AppLifecycleState.hidden);
    await _lifecycle(tester, AppLifecycleState.paused);
    await _settle(tester, camera);

    expect(camera.live, 0,
        reason: 'created ${camera.created}, disposed ${camera.disposed}');

    // Back in the foreground it opens again, once.
    await _lifecycle(tester, AppLifecycleState.hidden);
    await _lifecycle(tester, AppLifecycleState.inactive);
    await _lifecycle(tester, AppLifecycleState.resumed);
    await _settle(tester, camera);
    expect(camera.live, 1,
        reason: 'created ${camera.created}, disposed ${camera.disposed}');
  });

  testWidgets('a browser without MP4 says so and leaves the camera alone',
      (tester) async {
    final camera = _FakeCamera();
    CameraPlatform.instance = camera;
    debugCanRecordMp4 = false;
    addTearDown(() => debugCanRecordMp4 = null);
    await tester.pumpWidget(LocalizationScope(
      controller: LocalizationController(
          enabledLanguages: {'en'}, activeLanguage: 'en'),
      child: MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => captureVideo(context),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.textContaining('cannot record MP4 video'), findsOneWidget);
    expect(camera.created, isEmpty);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('camera.shutter')))
            .onPressed,
        isNull);
  });
}
