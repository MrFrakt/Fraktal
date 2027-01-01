library;

import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;
import 'package:web/web.dart' as web;

/// Web: the capture is an in-memory blob; nothing reaches a disk. The browser
/// keeps the blob for as long as its address is valid, so release it once read.
Future<Uint8List> takeCaptureBytes(XFile file) async {
  try {
    return await file.readAsBytes();
  } finally {
    if (file.path.startsWith('blob:')) web.URL.revokeObjectURL(file.path);
  }
}

Future<void> deleteLeftoverCaptureScratch() async {}
