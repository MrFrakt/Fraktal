/// Saving an edited photo (HMI cluster spec §6.5).
///
/// Two JPEGs leave the editor and nothing else:
///
/// - the **base**: the capture with every crop, turn and redaction baked
///   into its pixels. It is what the annotation layer is drawn over when the
///   photo is re-opened. The unredacted capture is never encoded, so no saved
///   file can hold it.
/// - the **flattened** photo: the base with the annotation layer drawn in,
///   for viewers, peers and exports. It is rendered from the encoded base, so
///   it shows exactly the pixels that were stored.
///
/// With an empty layer the two are the same bytes and so the same media
/// object.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:image/image.dart' as img;

import '../../content/photo_annotations.dart';
import '../../content/photo_encode.dart';
import '../../content/photo_redaction.dart';
import 'annotation_painter.dart';

class EditedPhoto {
  const EditedPhoto({
    required this.base,
    required this.flattened,
    required this.layer,
  });

  final EncodedPhoto base;
  final EncodedPhoto flattened;
  final AnnotationLayer layer;

  bool get annotated => !layer.isEmpty;
}

/// Bakes [rasterOps] into [source] and encodes the result. Runs off the UI
/// isolate.
Future<EncodedPhoto> encodeRedactedBase(
        img.Image source, List<RasterOp> rasterOps) =>
    compute(_redactAndEncode, (source, rasterOps));

EncodedPhoto _redactAndEncode((img.Image, List<RasterOp>) args) =>
    encodeImageLadder(applyRasterOps(args.$1, args.$2));

EncodedPhoto _encodeRgba((Uint8List, int, int) args) => encodeImageLadder(
      img.Image.fromBytes(
        width: args.$2,
        height: args.$3,
        bytes: args.$1.buffer,
        bytesOffset: args.$1.offsetInBytes,
        numChannels: 4,
        order: img.ChannelOrder.rgba,
      ),
    );

/// Saves an editing session. [source] is the decoded capture
/// ([decodePhotoForEditingSync]); pass [existingBase] instead when an already
/// saved photo was re-opened, so its stored base is kept byte for byte and
/// only the drawing is rendered again.
Future<EditedPhoto> saveEditedPhoto({
  img.Image? source,
  EncodedPhoto? existingBase,
  List<RasterOp> rasterOps = const [],
  required AnnotationLayer layer,
}) async {
  if ((source == null) == (existingBase == null)) {
    throw ArgumentError('pass either source or existingBase');
  }
  if (existingBase != null && rasterOps.isNotEmpty) {
    throw ArgumentError('a saved base is not redacted again');
  }
  // Refuse a layer the note reader would drop before anything is encoded.
  layer.encode();
  final base = existingBase ?? await encodeRedactedBase(source!, rasterOps);
  if (layer.isEmpty) {
    return EditedPhoto(base: base, flattened: base, layer: layer);
  }
  final flattened = await flattenAnnotations(base.jpeg, layer);
  return EditedPhoto(base: base, flattened: flattened, layer: layer);
}

/// Draws [layer] over the stored [baseJpeg] and encodes the result.
Future<EncodedPhoto> flattenAnnotations(
    Uint8List baseJpeg, AnnotationLayer layer) async {
  final codec = await ui.instantiateImageCodec(baseJpeg);
  final ui.Image base;
  try {
    base = (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
  final ui.Image drawn;
  try {
    drawn = await renderAnnotated(base, layer);
  } finally {
    base.dispose();
  }
  try {
    final data = await drawn.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw const PhotoEncodeError('could not read pixels');
    return await compute(_encodeRgba,
        (data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            drawn.width, drawn.height));
  } finally {
    drawn.dispose();
  }
}
