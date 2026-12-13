library;

import 'dart:io';
import 'dart:typed_data';

import 'package:video_player/video_player.dart';

import '../../content/media_store_base.dart';
import 'video_source.dart' show PlayableVideo;

Future<PlayableVideo?> playableVideo(
    MediaStore store, MediaRef ref, Uint8List verifiedBytes) async {
  final path = await store.filePath(ref.sha256);
  if (path == null) return null;
  return PlayableVideo(VideoPlayerController.file(File(path)), () {});
}
