/// What the top bar shows at its left, and the ADMIN setting that changes it.
///
/// In order: the panel's own logo image (an ADMIN uploads it in Settings and it
/// travels in the customization bundle), else the site's title from the
/// language catalogue (std.app.title), else the Fraktal logo. A logo image
/// that cannot be shown falls back down the same order. The title is always
/// the accessible label, so a screen reader names the panel whichever picture
/// is shown.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../content/module_content_controller.dart';
import '../localization/localized_text.dart';
import 'embedded_image.dart';
import 'fraktal_logo.dart';

class TopBarBrand extends StatelessWidget {
  final ModuleContentController content;

  const TopBarBrand({super.key, required this.content});

  @override
  Widget build(BuildContext context) {
    final localization = LocalizationScope.of(context);
    final title = localization.resolve('std.app.title');
    // A blank title names nothing: shown, it would leave an invisible overview
    // button, so the logo stays and is labelled with the brand instead.
    final blank = title.trim().isEmpty;
    final label = blank ? 'Fraktal' : title;
    final named = !blank && localization.isCustomized('std.app.title');
    return ListenableBuilder(
      listenable: content,
      builder: (context, _) {
        final Widget fallback = named
            ? const LText('std.app.title',
                maxLines: 1, overflow: TextOverflow.ellipsis)
            : FraktalLogo(semanticLabel: label);
        final logo = content.logo;
        if (logo == null) return fallback;
        return SiteLogo(
            imageBase64: logo.imageBase64,
            semanticLabel: label,
            fallback: fallback);
      },
    );
  }
}

/// A site's logo image, sized for the bar it sits in: as tall as the title
/// font allows and never wider than eight times that, so a wide banner cannot
/// push the bar's actions off screen. An image that cannot be decoded shows
/// [fallback], the next thing the top bar would show without it.
class SiteLogo extends StatelessWidget {
  final String imageBase64;
  final String? semanticLabel;
  final Widget fallback;

  const SiteLogo({
    super.key,
    required this.imageBase64,
    required this.fallback,
    this.semanticLabel,
  });

  @override
  Widget build(BuildContext context) {
    final height = (DefaultTextStyle.of(context).style.fontSize ?? 22) * 1.6;
    final maxWidth = height * 8;
    final provider = embeddedImage(imageBase64,
        maxWidth: (maxWidth * MediaQuery.devicePixelRatioOf(context)).round());
    if (provider == null) return fallback;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: height, maxWidth: maxWidth),
      // The label belongs to the image itself: Image drops its own semantics
      // when it shows the error widget, so the fallback is announced once and
      // as what it is (a title is text, not an image).
      child: Image(
        key: const Key('site-logo-image'),
        image: provider,
        height: height,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        semanticLabel: semanticLabel,
        errorBuilder: (_, __, ___) => fallback,
      ),
    );
  }
}

/// TRUE when [bytes] decode to an image. A file can carry a valid PNG, JPEG or
/// WebP signature and still be truncated or corrupt; checking it before it is
/// saved tells the administrator now, not when the bar silently keeps the
/// Fraktal logo. It decodes a small frame: a file of under 1 MiB can still
/// declare a huge canvas, and a full-size frame would allocate all of it.
Future<bool> isDecodableImage(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 64);
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      return true;
    } finally {
      codec.dispose();
    }
  } catch (_) {
    return false;
  }
}

/// Settings, ADMIN only: choose or remove the panel's top-bar logo. The
/// actions sit under the explanation rather than beside it, so the text keeps
/// its width on a phone and with the large control preset.
class TopBarLogoSetting extends StatelessWidget {
  final ModuleContentController content;

  const TopBarLogoSetting({super.key, required this.content});

  Future<void> _choose(BuildContext context) async {
    final invalid = context.tr('std.settings.logoInvalid');
    final failed = context.tr('std.settings.logoSaveFailed');
    final noPicker = context.tr('std.settings.logoPickFailed');
    final messenger = ScaffoldMessenger.maybeOf(context);
    void tell(String message) =>
        messenger?.showSnackBar(SnackBar(content: Text(message)));
    final FilePickerResult? picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
        withData: true,
      );
    } catch (_) {
      // A desktop without its file-dialog helper throws here.
      tell(noPicker);
      return;
    }
    final file = picked?.files.singleOrNull;
    final bytes = file?.bytes;
    if (file == null || bytes == null) return;
    if (!HmiLogo.isSupportedImage(bytes) || !await isDecodableImage(bytes)) {
      tell(invalid);
      return;
    }
    try {
      await content.setLogo(bytes: bytes, fileName: file.name);
    } catch (_) {
      tell(failed);
    }
  }

  Future<void> _remove(BuildContext context) async {
    final failed = context.tr('std.settings.logoSaveFailed');
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await content.clearLogo();
    } catch (_) {
      messenger?.showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: content,
      builder: (context, _) {
        final logo = content.logo;
        final preview = logo == null
            ? null
            : embeddedImage(logo.imageBase64, maxWidth: 336);
        return ListTile(
          key: const Key('edit-top-bar-logo'),
          leading: preview == null
              ? const Icon(Icons.image_outlined)
              : SizedBox(
                  width: 112,
                  height: 40,
                  child: Image(
                    image: preview,
                    fit: BoxFit.contain,
                    // An imported bundle can carry an image that does not
                    // decode; the bar shows its fallback, the preview says so.
                    errorBuilder: (_, __, ___) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
          title: const LText('std.settings.logo'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LText(logo == null
                  ? 'std.settings.logoHelp'
                  : 'std.settings.logoSetHelp'),
              const SizedBox(height: 4),
              Wrap(spacing: 8, runSpacing: 4, children: [
                TextButton(
                  key: const Key('top-bar-logo-choose'),
                  onPressed: () => _choose(context),
                  child: const LText('std.settings.logoChoose'),
                ),
                if (logo != null)
                  TextButton(
                    key: const Key('top-bar-logo-remove'),
                    onPressed: () => _remove(context),
                    child: const LText('std.settings.logoRemove'),
                  ),
              ]),
            ],
          ),
        );
      },
    );
  }
}
