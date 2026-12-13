/// Where a stored video is played from: the media store's own file on a
/// native panel, an object URL on Web (so seeking works, cluster spec §6.4).
library;

import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:video_player/video_player.dart';

import '../../content/media_store_base.dart';
import 'video_source_stub.dart'
    if (dart.library.io) 'video_source_io.dart'
    if (dart.library.js_interop) 'video_source_web.dart' as platform;

class PlayableVideo {
  PlayableVideo(this.controller, this._release);
  final VideoPlayerController controller;
  final void Function() _release;

  Future<void> dispose() async {
    await controller.dispose();
    _release();
  }
}

/// Whether this platform has a video player. Linux has none in Release 1
/// (owner decision 2026-12-08): its panels save the video to a file.
bool get videoPlaybackSupported =>
    kIsWeb ||
    switch (defaultTargetPlatform) {
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.macOS ||
      TargetPlatform.windows =>
        true,
      _ => false,
    };

/// A player for [ref], whose [verifiedBytes] were read (and hash-checked)
/// from [store]. Null when the store keeps no file to play from.
Future<PlayableVideo?> playableVideo(
        MediaStore store, MediaRef ref, Uint8List verifiedBytes) =>
    platform.playableVideo(store, ref, verifiedBytes);
