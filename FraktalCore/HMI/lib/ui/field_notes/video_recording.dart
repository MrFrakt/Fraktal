/// Field-note videos are H.264 MP4 (cluster spec §6.4), so that every panel can
/// play them. The native cameras write that format themselves. A browser may
/// offer other formats, and the camera plugin would take WebM first.
library;

import 'package:flutter/foundation.dart' show visibleForTesting;

import 'video_recording_stub.dart'
    if (dart.library.js_interop) 'video_recording_web.dart' as platform;

@visibleForTesting
bool? debugCanRecordMp4;

/// Whether this platform records H.264 MP4. Firefox, for one, does not.
bool get canRecordMp4 => debugCanRecordMp4 ?? platform.canRecordMp4;

/// Runs [start], which starts a recording, so that it records MP4.
Future<void> startMp4Recording(Future<void> Function() start) =>
    platform.startMp4Recording(start);
