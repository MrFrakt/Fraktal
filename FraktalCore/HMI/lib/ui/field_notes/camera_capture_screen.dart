/// Photo and video capture for field notes (HMI cluster spec §6.3, §6.5).
///
/// Guardrails from the Windows spike (P0A_DEPENDENCY_REVIEW §7a), kept on
/// every platform:
///
/// - an explicit video bit rate: without one `camera_windows` cannot stop a
///   recording and leaves an empty file;
/// - audio off (Q5);
/// - recording stops by itself at the 60 s limit;
/// - the platform's capture file is read into memory and deleted at once
///   ([takeCaptureBytes]).
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

import '../../content/media_store_base.dart' show MediaLimits;
import '../../localization/localized_text.dart';
import 'capture_scratch.dart';
import 'video_recording.dart';

/// Bit rate of recorded video: 2.5 Mbit/s keeps 60 s of 720p near 19 MB,
/// well inside the 50 MiB limit.
const int kNoteVideoBitrate = 2500000;

/// Whether this platform has a camera implementation at all. Linux has none
/// in Release 1 (owner decision 2026-12-08): its panels pick photo files.
bool get cameraPlatformSupported =>
    kIsWeb ||
    switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.windows =>
        true,
      _ => false,
    };

class CapturedVideo {
  const CapturedVideo(this.mp4, this.durationMs);
  final Uint8List mp4;
  final int durationMs;
}

/// Opens the camera full screen and returns the photo's bytes (JPEG as the
/// platform wrote it, metadata and all; the editor re-encodes it).
Future<Uint8List?> capturePhoto(BuildContext context) =>
    Navigator.of(context).push<Uint8List>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const _CameraScreen(video: false)));

/// Opens the camera full screen and records up to 60 s of video.
Future<CapturedVideo?> captureVideo(BuildContext context) =>
    Navigator.of(context).push<CapturedVideo>(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const _CameraScreen(video: true)));

class _CameraScreen extends StatefulWidget {
  const _CameraScreen({required this.video});
  final bool video;

  @override
  State<_CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<_CameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;

  /// The controller a picture or a stop is in flight on. Releasing it then
  /// would dispose it under the plugin's own call, so the release is left to
  /// the call that is running (H27). Each names its controller: a call left
  /// running on a released controller must not clear the flag of the one
  /// opened after it.
  CameraController? _shootingOn;
  CameraController? _stoppingOn;

  /// Whether the app is in the foreground. A camera opened while it is not
  /// is given straight back.
  bool _inForeground = true;

  /// Bumped by every open and every release, so an open that completes
  /// after the screen went to the background (or after a newer open)
  /// disposes its own controller instead of installing it.
  int _openGeneration = 0;
  bool _opening = false;
  String? _error;
  bool _busy = false;
  bool _recording = false;

  /// The controller a recording is being started on. Leaving now hands it to
  /// the start path, which stops it, deletes its file and disposes it.
  CameraController? _startingOn;
  final Stopwatch _clock = Stopwatch();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_open());
  }

  /// The camera is a shared device: a panel that goes to the background
  /// gives it up, and takes it again when it returns (H27).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _inForeground = false;
      // An open still in flight (the OS permission prompt makes the app
      // inactive) must not install its controller in the background.
      _openGeneration++;
      if (_controller != null) {
        _release();
        setState(() {
          _controller = null;
          _busy = false;
          _recording = false;
        });
      }
    } else if (state == AppLifecycleState.resumed) {
      _inForeground = true;
      if (_controller == null && _error == null) unawaited(_open());
    }
  }

  /// One open at a time. When the one in flight was overtaken (released
  /// for the background, then resumed) it reopens once it has finished.
  Future<void> _open() async {
    if (_opening) return;
    _opening = true;
    final generation = ++_openGeneration;
    try {
      await _openCamera(generation);
    } finally {
      _opening = false;
      if (mounted &&
          _inForeground &&
          _controller == null &&
          _error == null &&
          generation != _openGeneration) {
        unawaited(_open());
      }
    }
  }

  Future<void> _openCamera(int generation) async {
    bool current() =>
        mounted && _inForeground && generation == _openGeneration;
    if (widget.video && !canRecordMp4) {
      setState(() => _error = 'std.camera.noMp4');
      return;
    }
    try {
      final cameras = await availableCameras();
      if (!current()) return;
      if (cameras.isEmpty) {
        setState(() => _error = 'std.camera.notFound');
        return;
      }
      final camera = cameras.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first);
      final controller = CameraController(
        camera,
        ResolutionPreset.high, // 720p
        enableAudio: false,
        videoBitrate: kNoteVideoBitrate,
      );
      try {
        await controller.initialize();
      } on Object {
        // A camera that fails to open still holds the device (H27).
        unawaited(controller.dispose());
        rethrow;
      }
      if (!current()) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on Object catch (error) {
      if (current()) setState(() => _error = '$error');
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _release();
    super.dispose();
  }

  /// Gives the controller up: whatever runs on it finishes the job, and a
  /// recording in progress is stopped and its file thrown away.
  void _release() {
    _tick?.cancel();
    final controller = _controller;
    if (controller != null) {
      if (identical(_startingOn, controller) ||
          identical(_shootingOn, controller) ||
          identical(_stoppingOn, controller)) {
        // The call in flight disposes it once it completes.
      } else if (_recording) {
        _recording = false;
        // Leaving mid-recording: stop and throw the file away.
        unawaited(controller
            .stopVideoRecording()
            .then(takeCaptureBytes)
            .then((_) {}, onError: (Object _) {})
            .whenComplete(controller.dispose));
      } else {
        unawaited(controller.dispose());
      }
    }
  }

  /// The controller in hand is no longer the screen's (left, or released
  /// for the background): the call that used it disposes it.
  bool _abandoned(CameraController controller) =>
      !mounted || !identical(_controller, controller);

  Future<void> _shoot() async {
    final controller = _controller;
    if (controller == null || _busy) return;
    setState(() => _busy = true);
    _shootingOn = controller;
    try {
      final file = await controller.takePicture();
      _shootingOn = null;
      if (_abandoned(controller)) {
        unawaited(controller.dispose());
        unawaited(takeCaptureBytes(file).then((_) {}, onError: (Object _) {}));
        return;
      }
      final bytes = await takeCaptureBytes(file);
      if (mounted) Navigator.of(context).pop(bytes);
    } on Object catch (error) {
      if (identical(_shootingOn, controller)) {
        _shootingOn = null;
        if (_abandoned(controller)) unawaited(controller.dispose());
      }
      // An abandoned capture's failure belongs to no camera on screen.
      if (!_abandoned(controller)) {
        setState(() {
          _busy = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _startRecording() async {
    final controller = _controller;
    if (controller == null || _busy) return;
    setState(() => _busy = true);
    try {
      _startingOn = controller;
      try {
        await startMp4Recording(controller.startVideoRecording);
      } finally {
        if (identical(_startingOn, controller)) _startingOn = null;
      }
      if (_abandoned(controller)) {
        // Left while the recording started: throw it away, as dispose would.
        unawaited(controller
            .stopVideoRecording()
            .then(takeCaptureBytes)
            .then((_) {}, onError: (Object _) {})
            .whenComplete(controller.dispose));
        return;
      }
      _clock
        ..reset()
        ..start();
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        if (_clock.elapsedMilliseconds >= MediaLimits.maxVideoDurationMs) {
          unawaited(_stopRecording());
        } else {
          setState(() {});
        }
      });
      setState(() {
        _recording = true;
        _busy = false;
      });
    } on Object catch (error) {
      // dispose left the controller to this path while the start ran.
      if (_abandoned(controller)) {
        unawaited(controller.dispose());
      } else {
        setState(() {
          _busy = false;
          _error = '$error';
        });
      }
    }
  }

  Future<void> _stopRecording() async {
    final controller = _controller;
    if (controller == null || !_recording || _busy) return;
    _tick?.cancel();
    setState(() => _busy = true);
    _stoppingOn = controller;
    try {
      final file = await controller.stopVideoRecording();
      _stoppingOn = null;
      if (_abandoned(controller)) {
        unawaited(controller.dispose());
        unawaited(takeCaptureBytes(file).then((_) {}, onError: (Object _) {}));
        return;
      }
      _clock.stop();
      _recording = false;
      final bytes = await takeCaptureBytes(file);
      if (!mounted) return;
      if (bytes.length > MediaLimits.maxVideoBytes) {
        setState(() {
          _busy = false;
          _error = context.tr('std.notes.videoTooLarge',
              {'limit': MediaLimits.maxVideoBytes ~/ (1024 * 1024)});
        });
        return;
      }
      Navigator.of(context).pop(CapturedVideo(bytes,
          _clock.elapsedMilliseconds.clamp(0, MediaLimits.maxVideoDurationMs)));
    } on Object catch (error) {
      if (identical(_stoppingOn, controller)) {
        _stoppingOn = null;
        if (_abandoned(controller)) unawaited(controller.dispose());
      }
      if (!_abandoned(controller)) {
        setState(() {
          _busy = false;
          _recording = false;
          _error = '$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final remaining = Duration(
        milliseconds:
            MediaLimits.maxVideoDurationMs - _clock.elapsedMilliseconds);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: LText(widget.video ? 'std.notes.recordVideo' : 'std.notes.takePhoto'),
        leading: IconButton(
          key: const Key('camera.close'),
          tooltip: context.tr('std.common.cancel'),
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(children: [
        Expanded(
          child: Center(
            child: _error != null
                ? Padding(
                    padding: const EdgeInsets.all(24),
                    child: LText(_error!,
                        style: const TextStyle(color: Colors.white)))
                : controller == null
                    ? const CircularProgressIndicator()
                    // CameraPreview sizes itself, inverting the sensor's
                    // landscape ratio when the device is in portrait; an
                    // outer box at the raw ratio would distort that.
                    : CameraPreview(controller),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (widget.video)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _recording
                      ? '${remaining.inSeconds.clamp(0, 60)} s'
                      : context.tr('std.notes.videoLimit',
                          {'s': MediaLimits.maxVideoDurationMs ~/ 1000}),
                  style: const TextStyle(color: Colors.white, fontSize: 18),
                ),
              ),
            SizedBox(
              width: 88,
              height: 88,
              child: FilledButton(
                key: const Key('camera.shutter'),
                style: FilledButton.styleFrom(
                  shape: const CircleBorder(),
                  backgroundColor:
                      widget.video ? const Color(0xFFC62828) : Colors.white,
                  foregroundColor:
                      widget.video ? Colors.white : Colors.black,
                ),
                onPressed: controller == null || _busy
                    ? null
                    : widget.video
                        ? (_recording ? _stopRecording : _startRecording)
                        : _shoot,
                child: Icon(
                    widget.video
                        ? (_recording ? Icons.stop : Icons.fiber_manual_record)
                        : Icons.camera_alt,
                    size: 40),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}
