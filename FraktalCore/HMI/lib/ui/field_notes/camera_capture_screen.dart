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

class _CameraScreenState extends State<_CameraScreen> {
  CameraController? _controller;
  String? _error;
  bool _busy = false;
  bool _recording = false;

  /// A recording is being started. Leaving now hands the controller to the
  /// start path, which stops it, deletes its file and disposes it.
  bool _starting = false;
  final Stopwatch _clock = Stopwatch();
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  Future<void> _open() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() => _error = 'No camera found on this panel.');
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
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    final controller = _controller;
    if (controller != null) {
      if (_starting) {
        // _startRecording finishes the job once the start completes.
      } else if (_recording) {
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
    super.dispose();
  }

  Future<void> _shoot() async {
    final controller = _controller;
    if (controller == null || _busy) return;
    setState(() => _busy = true);
    try {
      final file = await controller.takePicture();
      final bytes = await takeCaptureBytes(file);
      if (mounted) Navigator.of(context).pop(bytes);
    } on Object catch (error) {
      if (mounted) {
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
      _starting = true;
      try {
        await controller.startVideoRecording();
      } finally {
        _starting = false;
      }
      if (!mounted) {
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
      if (!mounted) unawaited(controller.dispose());
      if (mounted) {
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
    try {
      final file = await controller.stopVideoRecording();
      _clock.stop();
      _recording = false;
      final bytes = await takeCaptureBytes(file);
      if (!mounted) return;
      if (bytes.length > MediaLimits.maxVideoBytes) {
        setState(() {
          _busy = false;
          _error = context.tr('The video is larger than {limit} MiB.',
              {'limit': MediaLimits.maxVideoBytes ~/ (1024 * 1024)});
        });
        return;
      }
      Navigator.of(context).pop(CapturedVideo(bytes,
          _clock.elapsedMilliseconds.clamp(0, MediaLimits.maxVideoDurationMs)));
    } on Object catch (error) {
      if (mounted) {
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
        title: LText(widget.video ? 'Record video' : 'Take photo'),
        leading: IconButton(
          key: const Key('camera.close'),
          tooltip: context.tr('Cancel'),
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
                      : context.tr('Up to {s} s, no sound',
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
