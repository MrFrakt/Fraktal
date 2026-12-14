/// Pixel normalization shared by photo decoding, redaction and encoding.
///
/// A redaction writes RGB values. Keeping a palette or an alpha channel would
/// therefore either corrupt the palette indices or preserve hidden source
/// detail in the alpha channel. All photo pixels use one opaque RGB form
/// before any of those operations.
library;

import 'package:image/image.dart' as img;

/// Returns an independent, opaque, 8-bit RGB copy of [source].
///
/// Transparent and partially transparent pixels are composited over white.
/// Conversion to RGBA first expands palettes and grayscale-plus-alpha images,
/// and normalizes wider channel formats to eight bits.
img.Image opaqueRgbCopy(img.Image source) {
  if (source.format == img.Format.uint8 &&
      source.numChannels == 3 &&
      !source.hasPalette) {
    return img.Image.from(source, noAnimation: true);
  }
  // Already 8-bit RGBA is read in place: converting it would only clone a
  // second full-resolution buffer.
  final rgba = source.format == img.Format.uint8 &&
          source.numChannels == 4 &&
          !source.hasPalette
      ? source
      : source.convert(
          format: img.Format.uint8, numChannels: 4, noAnimation: true);
  final out = img.Image(width: source.width, height: source.height);
  for (final p in rgba) {
    final a = p.a.toInt();
    final inverse = 255 - a;
    int composite(num channel) =>
        (channel.toInt() * a + 255 * inverse + 127) ~/ 255;
    out.setPixelRgb(p.x, p.y, composite(p.r), composite(p.g), composite(p.b));
  }
  return out;
}
