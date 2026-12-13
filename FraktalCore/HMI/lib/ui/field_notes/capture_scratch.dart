/// Camera scratch files (HMI cluster spec §6.5, second review S2-M4).
///
/// The platform camera writes every capture to a file of its own choosing
/// first (`XFile.path`; on Windows that is the user's Pictures or Videos
/// folder). The HMI reads it into memory and deletes it at once, before the
/// editor opens, so the unredacted capture never outlives the editor session
/// on disk. The path is written to a small journal before the read, so a
/// crash between the two still leaves a record, and [deleteLeftoverCaptureScratch]
/// removes such files at the next start.
library;

import 'dart:typed_data';

import 'package:camera/camera.dart' show XFile;

import 'capture_scratch_stub.dart'
    if (dart.library.io) 'capture_scratch_io.dart' as platform;

/// Reads a capture into memory and deletes the platform's file.
Future<Uint8List> takeCaptureBytes(XFile file) =>
    platform.takeCaptureBytes(file);

/// Deletes capture files a crash left behind. Safe to call at every start.
Future<void> deleteLeftoverCaptureScratch() =>
    platform.deleteLeftoverCaptureScratch();
