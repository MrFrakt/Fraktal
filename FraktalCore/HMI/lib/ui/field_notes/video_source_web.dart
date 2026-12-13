library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:video_player/video_player.dart';
import 'package:web/web.dart' as web;

import '../../content/media_store_base.dart';
import 'video_source.dart' show PlayableVideo;

Future<PlayableVideo?> playableVideo(
    MediaStore store, MediaRef ref, Uint8List verifiedBytes) async {
  final blob = web.Blob([verifiedBytes.toJS].toJS,
      web.BlobPropertyBag(type: 'video/mp4'));
  final url = web.URL.createObjectURL(blob);
  return PlayableVideo(VideoPlayerController.networkUrl(Uri.parse(url)),
      () => web.URL.revokeObjectURL(url));
}
