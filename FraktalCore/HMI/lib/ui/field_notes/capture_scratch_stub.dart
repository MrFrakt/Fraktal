library;

import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;

/// Web: the capture is an in-memory blob; nothing reaches a disk.
Future<Uint8List> takeCaptureBytes(XFile file) => file.readAsBytes();

Future<void> deleteLeftoverCaptureScratch() async {}
