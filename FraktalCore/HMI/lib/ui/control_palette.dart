import 'package:flutter/material.dart';

import '../content/module_layout.dart';
import 'app_theme.dart';
import 'theme_chrome.dart';
import 'theme_surfaces.dart';

/// Theme-owned paint for authored controls and their previews.
class FraktalControlPalette {
  final BuildContext _context;
  final ModuleViewClass viewClass;
  final ColorScheme colors;
  final bool decorative;

  FraktalControlPalette._(
    this._context,
    this.viewClass,
    this.colors,
    this.decorative,
  );

  factory FraktalControlPalette.of(
    BuildContext context,
    ModuleViewClass viewClass,
  ) {
    final theme = Theme.of(context);
    final finish = FraktalSurfaceTheme.of(context)?.finish;
    final decorative = switch (finish) {
      SurfaceFinish.neon ||
      SurfaceFinish.glass ||
      SurfaceFinish.blueprint ||
      SurfaceFinish.copper ||
      SurfaceFinish.soft ||
      SurfaceFinish.console =>
        FraktalChromeTheme.of(context) == null &&
            !MediaQuery.disableAnimationsOf(context),
      _ => false,
    };
    return FraktalControlPalette._(
      context,
      viewClass,
      theme.colorScheme,
      decorative,
    );
  }

  Color get surface => colors.surface;
  Color get track => colors.surfaceContainerHighest;

  BorderRadius rounding(double radius) => BorderRadius.circular(
    FraktalChromeTheme.of(_context) == null ? radius : 0,
  );

  Color outlineOn(Color fill) => legibleOn(colors.outline, fill, minimum: 3);

  Color unavailableOn(Color fill) => legibleOn(colors.error, fill, minimum: 3);

  Color tokenFill(ModuleStateToken token) {
    final resolved =
        viewClass == ModuleViewClass.operating && token == ModuleStateToken.ok
        ? ModuleStateToken.neutral
        : token;
    return stateTokenColor(_context, resolved);
  }

  Color tokenStroke(ModuleStateToken token, Color fill) =>
      legibleOn(tokenFill(token), fill, minimum: 3);

  Color seriesColor(int index, Color fill) {
    const hues = [210.0, 22.0, 145.0, 275.0, 345.0, 182.0, 55.0, 310.0];
    final lightness = fill.computeLuminance() < 0.25 ? 0.72 : 0.32;
    final hue = HSLColor.fromAHSL(1, hues[index], 0.74, lightness).toColor();
    return legibleOn(hue, fill, minimum: 3);
  }

  static const seriesDashes = <List<double>>[
    [],
    [12, 4],
    [5, 3],
    [1, 3],
    [8, 3, 1, 3],
    [10, 3, 4, 3],
    [1, 2, 1, 5],
    [1, 8],
  ];

  TextStyle numberStyle(Color fill, {bool unavailable = false}) =>
      Theme.of(_context).textTheme.bodyMedium!.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
        color: legibleOn(unavailable ? colors.error : colors.onSurface, fill),
      );

  List<BoxShadow>? glow(Color? color) => decorative && color != null
      ? [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 12)]
      : null;
}
