/// Material 3 theme palette and surface materials for the HMI.
/// (HMI_CONTRACT 'Tree & theming'); selection is level-gated in AppState.setTheme.
///
/// **Event/state colours are fixed semantics across ALL themes and never change
/// with the selected theme** (HMI_CONTRACT, Core §8.1): HIGH=error, MEDIUM=amber,
/// LOW=info blue; READY=grey, BUSY=green, DONE=blue, ERROR=error, ABORTED=amber.
/// A theme only sets the chrome (palette, typography and materials). See severityColor /
/// stateColor below — they intentionally ignore the theme.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'theme_surfaces.dart';
import 'theme_chrome.dart';
import '../content/module_layout.dart' show ModuleStateToken;
import '../domain/module_node.dart';
import '../domain/types.dart';

/// Touch-first scrolling on EVERY platform and in EVERY app surface.
///
/// Flutter's desktop default only lets a *touch* device drag-scroll; on Windows
/// and Linux a list otherwise needs a mouse wheel or a scrollbar drag, which a
/// panel with no mouse or keyboard does not have. This enables drag-scroll from
/// every pointer kind, so lists behave the way they do on mobile.
///
/// **Every `MaterialApp` in this app must set `scrollBehavior: kTouchScroll`** —
/// the connection wizard runs in its own `MaterialApp`, separate from the
/// operator shell, and a list there is just as touch-only as one in the shell.
class TouchScrollBehavior extends MaterialScrollBehavior {
  const TouchScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.unknown,
      };
}

/// The single shared instance — use this rather than constructing your own.
const kTouchScroll = TouchScrollBehavior();

/// Operator-selectable control size. A panel's pixel density varies enormously
/// (a 1080p 10" desk monitor vs a 1080p 21" cabinet panel), so the same 48 px
/// target is comfortable on one and fiddly on the other — and gloves make it
/// worse. `compact` is the shipped Material baseline (48 px, unchanged); the
/// larger presets follow the common industrial guidance of roughly 15 mm and
/// 19 mm physical targets on a typical panel.
enum ControlScale { compact, medium, large }

/// Resolved dimensions for a [ControlScale]. Anything an operator or technician
/// must press is derived from these — never from a bare pixel literal.
class UiMetrics {
  /// Minimum square tap target (Material's floor is 48).
  final double touchTarget;

  /// Icon glyph size inside a tapped control.
  final double iconSize;

  /// Prominent run/stop glyph in the command rail.
  final double primaryIconSize;

  /// Width of the right-hand command rail.
  final double railWidth;

  /// Height of the top app bar. Must clear [touchTarget] plus breathing room,
  /// or the larger presets clip their own action buttons (Material's default
  /// toolbar is 56, which is already tight for a 48 px target).
  final double appBarHeight;

  /// Height of one navigation-tree row.
  final double treeRowHeight;

  /// Reserved height of the on-screen keyboard (numeric / alpha).
  final double keyboardNumericHeight;
  final double keyboardAlphaHeight;

  /// Multiplier applied to text so labels track the controls they sit in.
  final double textScale;

  const UiMetrics({
    required this.touchTarget,
    required this.iconSize,
    required this.primaryIconSize,
    required this.railWidth,
    required this.appBarHeight,
    required this.treeRowHeight,
    required this.keyboardNumericHeight,
    required this.keyboardAlphaHeight,
    required this.textScale,
  });

  static const _byScale = <ControlScale, UiMetrics>{
    // Baseline — identical to what the HMI shipped before presets existed.
    ControlScale.compact: UiMetrics(
      touchTarget: 48,
      iconSize: 20,
      primaryIconSize: 30,
      railWidth: 72,
      appBarHeight: 64,
      treeRowHeight: 40,
      keyboardNumericHeight: 250,
      keyboardAlphaHeight: 300,
      textScale: 1.0,
    ),
    ControlScale.medium: UiMetrics(
      touchTarget: 62,
      iconSize: 26,
      primaryIconSize: 38,
      railWidth: 92,
      appBarHeight: 84,
      treeRowHeight: 52,
      keyboardNumericHeight: 310,
      keyboardAlphaHeight: 360,
      textScale: 1.10,
    ),
    ControlScale.large: UiMetrics(
      touchTarget: 76,
      iconSize: 32,
      primaryIconSize: 46,
      railWidth: 112,
      appBarHeight: 104,
      treeRowHeight: 64,
      keyboardNumericHeight: 370,
      keyboardAlphaHeight: 430,
      textScale: 1.20,
    ),
  };

  static UiMetrics of(ControlScale scale) => _byScale[scale]!;

  /// Material toggle glyphs have no theme size; scale their baseline with the
  /// same target as buttons, reserving the enlarged bounds in the layout.
  double get toggleScale => touchTarget / kMinInteractiveDimension;
}

/// Exposes the active [UiMetrics] to the widget tree, so a control can size
/// itself without every widget having to be handed the AppState.
class ControlScaleScope extends InheritedWidget {
  final UiMetrics metrics;
  const ControlScaleScope({
    super.key,
    required this.metrics,
    required super.child,
  });

  /// Falls back to the compact baseline when no scope is mounted (tests and
  /// any embedded host that renders a widget in isolation).
  static UiMetrics of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ControlScaleScope>()
          ?.metrics ??
      UiMetrics.of(ControlScale.compact);

  @override
  bool updateShouldNotify(ControlScaleScope oldWidget) =>
      metrics != oldWidget.metrics;
}

/// Scales both the glyph and hit region of Material's fixed-size toggles.
/// FittedBox reserves the painted size as well as transforming hit testing;
/// a paint-only Transform would leave neighbouring controls too close.
class PresetToggle extends StatelessWidget {
  final Widget child;
  const PresetToggle({super.key, required this.child});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: ControlScaleScope.of(context).touchTarget,
    child: FittedBox(child: child),
  );
}

/// Filtering updates the chart immediately. Avoid the checkmark drawer's
/// animated width, which otherwise lays out the chart every animation frame.
final kFilterChipAnimationStyle = ChipAnimationStyle(
  selectAnimation: AnimationStyle.noAnimation,
  avatarDrawerAnimation: AnimationStyle.noAnimation,
  enableAnimation: AnimationStyle.noAnimation,
  deleteDrawerAnimation: AnimationStyle.noAnimation,
);

/// Gives filter/choice/action/input chips the preset's painted and tap size.
/// Keep read-only status badges compact so overview tile contents still fit.
class PresetChip extends StatelessWidget {
  final Widget child;
  const PresetChip({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final m = ControlScaleScope.of(context);
    final scaled = m.toggleScale == 1 ? child : ChipTheme(
      data: ChipTheme.of(context).copyWith(
        // Material's painted chip baseline is 32 dp and its tap floor is 48.
        // Label padding grows the body and the redirected hit area together.
        labelPadding: EdgeInsets.symmetric(
          horizontal: 8 * m.toggleScale,
          vertical: (m.touchTarget - 32) / 2,
        ),
        iconTheme: IconThemeData(size: 18 * m.toggleScale),
        avatarBoxConstraints: BoxConstraints.tightFor(
          width: 18 * m.toggleScale,
          height: 18 * m.toggleScale,
        ),
      ),
      child: child,
    );
    // Selection/ink animations repaint only this control, rather than the
    // chart and the rest of the live dashboard on every animation frame.
    return RepaintBoundary(child: scaled);
  }
}

/// SwitchListTile does not expose a glyph scale. Keep its whole-row toggle,
/// merged semantics and single keyboard focus, with a sized Material switch.
class PresetSwitchListTile extends StatelessWidget {
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Widget title;
  final Widget? subtitle;
  final EdgeInsetsGeometry? contentPadding;
  const PresetSwitchListTile({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.subtitle,
    this.contentPadding,
  });

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding:
            contentPadding ??
            ListTileTheme.of(context).contentPadding ??
            const EdgeInsets.symmetric(horizontal: 16),
        // ListTile caps its leading/trailing slot at 56 dp, regardless of
        // minTileHeight. Lay out the toggle beside it so 62/76 dp fits.
        child: Row(
          children: [
            Expanded(
              child: ListTile(
                title: title,
                subtitle: subtitle,
                contentPadding: EdgeInsets.zero,
                enabled: onChanged != null,
              ),
            ),
            const SizedBox(width: 16),
            ExcludeFocus(
              child: PresetToggle(
                child: Switch(
                  value: value,
                  onChanged: onChanged,
                  materialTapTargetSize: MaterialTapTargetSize.padded,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The picker's collections; stored selections remain indices into kThemes.
/// The fixed-width font. A browser build has only the fonts it brings, and a
/// family that is not among them silently becomes Roboto.
const String kMonoFont = kIsWeb ? 'RobotoMono' : 'monospace';

enum ThemeGroup { standard, modern, inspired }

/// One selectable theme: a localised display-key, a Material seed, a brightness,
/// and (for OLED) a true-black surface override.
class FraktalThemeSpec {
  final String nameKey;
  final Color seed;
  final Brightness brightness;
  final bool trueBlack;

  /// Maximum-contrast variant (WCAG-oriented): Material widens the tonal spread
  /// and we add explicit outlines so controls stay separable on a washed-out
  /// panel or in direct sunlight.
  final bool highContrast;
  final FraktalSurfaceTheme? surfaces;

  /// Follows the high-performance HMI convention (ANSI/ISA-101): a neutral
  /// grey canvas, desaturated chrome, and colour left to abnormal states. A
  /// claim, so it is declared, not inferred from a palette.
  final bool isa101;

  /// A deeper shade of the HIGH/error red, for a canvas too grey for the seed's
  /// own red to stay AA on a tinted alarm banner. Same semantic, darker shade.
  final Color? alarmShade;
  final FraktalChromeTheme? chrome;

  const FraktalThemeSpec(this.nameKey, this.seed, this.brightness,
      {this.trueBlack = false,
      this.highContrast = false,
      this.surfaces,
      this.isa101 = false,
      this.alarmShade,
      this.chrome});

  ThemeGroup get group => chrome != null
      ? ThemeGroup.inspired
      : standard ? ThemeGroup.standard : ThemeGroup.modern;

  /// Standard (orthodox): flat colour, no decorative material - the look
  /// industrial HMIs conventionally ship. Modern: glow, glass, grid, paper or
  /// reflection. Derived from the finish, so it cannot disagree with it.
  bool get standard =>
      surfaces == null || surfaces!.finish == SurfaceFinish.flat;

  ThemeData toThemeData([ControlScale scale = ControlScale.compact]) {
    var scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      contrastLevel: highContrast ? 1.0 : 0.0,
    );
    if (alarmShade != null) {
      scheme = scheme.copyWith(
        error: alarmShade,
        onError: _betterOf(Colors.black, Colors.white, alarmShade!),
      );
    }
    final skin = surfaces;
    if (skin != null) {
      // Decorative palettes own chrome only. Error roles and every status helper
      // below retain the standard's red / amber / blue / green vocabulary.
      final dark = brightness == Brightness.dark;
      final ink = scheme.onSurface;
      scheme = scheme.copyWith(
        primary: dark ? skin.accent : scheme.primary,
        onPrimary: dark
            ? _betterOf(Colors.black, Colors.white, skin.accent)
            : scheme.onPrimary,
        surface: skin.canvas,
        surfaceDim: skin.canvas,
        surfaceBright: skin.panel,
        surfaceContainerLowest: skin.canvas,
        surfaceContainerLow: skin.panel,
        surfaceContainer: Color.lerp(skin.panel, skin.canvas, 0.25),
        surfaceContainerHigh: Color.lerp(skin.panel, skin.canvas, 0.50),
        surfaceContainerHighest: Color.lerp(skin.panel, skin.canvas, 0.75),
        onSurfaceVariant: Color.lerp(ink, skin.panel, 0.22),
        outline: Color.lerp(ink, skin.panel, 0.40),
        outlineVariant: Color.lerp(ink, skin.panel, 0.75),
      );
    }
    if (chrome != null) {
      scheme = scheme.copyWith(
        primary: seed, onPrimary: Colors.white,
        primaryContainer: const Color(0xFFE0EDF3),
        onPrimaryContainer: const Color(0xFF003E60),
        secondary: seed, onSecondary: Colors.white,
        secondaryContainer: const Color(0xFFDDECF2),
        onSecondaryContainer: const Color(0xFF172126),
        onSurface: const Color(0xFF171C20),
        onSurfaceVariant: const Color(0xFF424B50),
        outline: const Color(0xFF757E84),
        outlineVariant: const Color(0xFFB8BDC0),
      );
    }
    var theme = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      // A browser build has no system fonts: without this, Flutter downloads a
      // font for each character that Roboto lacks.
      fontFamilyFallback: kIsWeb ? const ['FraktalSymbols'] : null,
    );
    if (skin?.luminous ?? false) {
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: kMonoFont),
      );
    }
    if (trueBlack) {
      theme = theme.copyWith(
        scaffoldBackgroundColor: Colors.black,
        canvasColor: Colors.black,
        colorScheme: scheme.copyWith(
          surface: Colors.black,
          surfaceContainerLowest: Colors.black,
          surfaceContainerLow: const Color(0xFF0A0A0A),
          surfaceContainer: const Color(0xFF121212),
        ),
      );
    }
    if (highContrast) {
      // A visible edge on every card/field matters more than the fill colour
      // when the panel is glare-washed.
      theme = theme.copyWith(
        cardTheme: CardThemeData(
          shape: RoundedRectangleBorder(
            side: BorderSide(color: theme.colorScheme.outline),
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          border: const OutlineInputBorder(),
          enabledBorder: OutlineInputBorder(
            borderSide: BorderSide(color: theme.colorScheme.outline),
          ),
        ),
        dividerTheme: DividerThemeData(color: theme.colorScheme.outline),
      );
    }
    theme = _applyScale(theme, UiMetrics.of(scale));
    if (skin != null) theme = applySurfaceTheme(theme, skin);
    return chrome == null ? theme : applyChromeTheme(theme, chrome!);
  }
}

/// Grows every Material control an operator can press. Done once here rather
/// than at each call site, so a new screen inherits the preset for free.
ThemeData _applyScale(ThemeData theme, UiMetrics m) {
  final target = Size(m.touchTarget, m.touchTarget);
  final hPad = m.touchTarget * 0.34;
  // One corner radius for every pressable control, and CAPPED on purpose.
  // Material 3 shapes buttons, chips and segments with a StadiumBorder, whose
  // radius is half the height — so a control does not just get bigger on a
  // larger preset, it gets rounder, until a 76 px button is a lozenge with a
  // 38 px cap around a single word. Growing the target should change how easy
  // it is to hit, not what shape it is.
  final radius = (m.touchTarget * 0.18).clamp(10.0, 16.0);
  final pressableShape = WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)));
  // IMPORTANT: scale text by copying the theme's OWN TextStyle, never by building
  // a bare `TextStyle(fontSize: …)`. A bare style carries no colour, so the label
  // falls back to whatever ambient DefaultTextStyle applies — which on a light
  // surface can resolve to white-on-white. That is exactly how the high-contrast
  // themes lost their Chip and Tab labels.
  TextStyle? scaled(TextStyle? base, double size, {FontWeight? weight}) =>
      (base ?? const TextStyle())
          .copyWith(fontSize: size * m.textScale, fontWeight: weight);
  ButtonStyle buttonStyle() => ButtonStyle(
        minimumSize:
            WidgetStatePropertyAll(Size(m.touchTarget * 1.4, m.touchTarget)),
        padding: WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: hPad, vertical: 0)),
        iconSize: WidgetStatePropertyAll(m.iconSize),
        shape: pressableShape,
        textStyle: WidgetStatePropertyAll(
            scaled(theme.textTheme.labelLarge, 14, weight: FontWeight.w500)),
      );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      labelMedium: scaled(theme.textTheme.labelMedium, 12),
      labelSmall: scaled(theme.textTheme.labelSmall, 11),
    ),
    // The toolbar has to grow with its own actions, or the larger presets clip
    // the buttons they just enlarged. actionsIconTheme covers the bar's icons;
    // iconButtonTheme below gives them their tap target.
    appBarTheme: AppBarThemeData(
      toolbarHeight: m.appBarHeight,
      actionsIconTheme: IconThemeData(size: m.iconSize),
      iconTheme: IconThemeData(size: m.iconSize),
      titleTextStyle: theme.textTheme.titleLarge
          ?.copyWith(fontSize: 22 * m.textScale)
          .copyWith(color: theme.colorScheme.onSurface),
    ),
    filledButtonTheme: FilledButtonThemeData(style: buttonStyle()),
    elevatedButtonTheme: ElevatedButtonThemeData(style: buttonStyle()),
    outlinedButtonTheme: OutlinedButtonThemeData(style: buttonStyle()),
    textButtonTheme: TextButtonThemeData(style: buttonStyle()),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        minimumSize: WidgetStatePropertyAll(target),
        iconSize: WidgetStatePropertyAll(m.iconSize),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        // Height alone does not make a segment easier to hit — the Modules /
        // Fieldbus selector is wide-and-short, so the horizontal padding has to
        // grow too, otherwise a larger preset only stretches it vertically.
        minimumSize:
            WidgetStatePropertyAll(Size(m.touchTarget * 1.6, m.touchTarget)),
        // Same capped radius as every other pressable control: the
        // Modules/Fieldbus selector is where the stadium default was most
        // obvious, being the widest and tallest of them.
        shape: pressableShape,
        // Height comes from visualDensity. SegmentedButton rebuilds each segment
        // through `segmentStyleFor`, which copies a FIXED property list —
        // `minimumSize` is not in it, and the padding is recomputed for any
        // segment carrying an icon. visualDensity IS forwarded, and each unit
        // adds 4 dp, so this is the one lever that actually moves the height.
        visualDensity: VisualDensity(
          horizontal: 0,
          vertical: ((m.touchTarget - 48) / 4).clamp(0.0, 4.0),
        ),
        iconSize: WidgetStatePropertyAll(m.iconSize),
        // A SELECTED segment is filled with secondaryContainer, an UNselected
        // one sits on the surface — exactly the split the chipTheme below
        // already resolves per state. A flat WidgetStatePropertyAll gave both
        // the SAME colour, which is invisible wherever the two fills differ in
        // lightness: on high-contrast LIGHT, Material widens the tonal spread
        // until secondaryContainer inverts to a DARK fill (44485c) while the
        // label stayed near-black — 1.05:1, the "Modules/Fieldbus" selector
        // simply disappeared. Resolve per state so each fill gets its `on-`.
        textStyle: WidgetStateTextStyle.resolveWith((states) {
          final base =
              scaled(theme.textTheme.labelLarge, 14) ?? const TextStyle();
          return base.copyWith(
            color: states.contains(WidgetState.selected)
                ? theme.colorScheme.onSecondaryContainer
                : theme.colorScheme.onSurface,
          );
        }),
        // The glyph beside that label needs the same pairing — iconColor is a
        // separate property and does not follow textStyle.
        iconColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? theme.colorScheme.onSecondaryContainer
                : theme.colorScheme.onSurface),
        foregroundColor: WidgetStateProperty.resolveWith((states) =>
            states.contains(WidgetState.selected)
                ? theme.colorScheme.onSecondaryContainer
                : theme.colorScheme.onSurface),
      ),
    ),
    chipTheme: ChipThemeData(
      padding: EdgeInsets.symmetric(
          horizontal: 8 * m.textScale, vertical: 6 * m.textScale),
      // A SELECTED chip (FilterChip/ChoiceChip) is filled with
      // secondaryContainer, an UNselected one sits on the surface, and each
      // needs its paired `on-` colour.
      //
      // The selected half belongs in `secondaryLabelStyle` below, NOT in a
      // WidgetStateTextStyle here. `ChipThemeData.labelStyle` is a plain
      // `TextStyle?`, so a WidgetStateTextStyle assigned to it is consumed
      // unresolved - and an unresolved one reports `color == null`. The chip
      // then had no ink of its own and fell through to the ambient
      // DefaultTextStyle, which on a black card is black on black. It read as
      // correct in review and in a test that resolved the style by hand; only
      // the painted widget showed nothing at all.
      labelStyle: (scaled(theme.textTheme.labelLarge, 13) ?? const TextStyle())
          .copyWith(color: theme.colorScheme.onSurfaceVariant),
      secondaryLabelStyle: scaled(theme.textTheme.labelLarge, 13)
          ?.copyWith(color: theme.colorScheme.onSecondaryContainer),
    ),
    listTileTheme: ListTileThemeData(
      minVerticalPadding: 6 * m.textScale,
      minTileHeight: m.touchTarget,
    ),
    switchTheme: const SwitchThemeData(),
    checkboxTheme: theme.checkboxTheme.copyWith(
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashRadius: m.touchTarget / 2,
    ),
    radioTheme: theme.radioTheme.copyWith(
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashRadius: m.touchTarget / 2,
    ),
    sliderTheme: theme.sliderTheme.copyWith(
      overlayShape: RoundSliderOverlayShape(overlayRadius: m.touchTarget / 2),
      padding: EdgeInsets.all(m.touchTarget / 2),
    ),
    tabBarTheme: TabBarThemeData(
      labelStyle:
          scaled(theme.textTheme.titleSmall, 14, weight: FontWeight.w600),
      unselectedLabelStyle: scaled(theme.textTheme.titleSmall, 14),
    ),
  );
}

/// Theme indices are the persisted `themeIndex`. Original light variants
/// first (0..5), then dark (6..11), then the two maximum-contrast variants
/// (12..13), then later families. A new installation starts on Process Grey
/// (`kDefaultThemeIndex`); index 0, Light Blue, is what older settings keep.
/// **Append only** — the index is persisted, so inserting would silently
/// change every stored selection.
const kThemes = <FraktalThemeSpec>[
  // — light —
  FraktalThemeSpec('std.theme.lightBlue', Color(0xFF3D6DEB), Brightness.light),
  FraktalThemeSpec('std.theme.cyan', Color(0xFF0093AB), Brightness.light),
  FraktalThemeSpec('std.theme.teal', Color(0xFF00796B), Brightness.light),
  FraktalThemeSpec('std.theme.indigo', Color(0xFF3F51B5), Brightness.light),
  FraktalThemeSpec('std.theme.slate', Color(0xFF546E7A), Brightness.light),
  FraktalThemeSpec('std.theme.amber', Color(0xFF8A6D00), Brightness.light),
  // — dark —
  FraktalThemeSpec('std.theme.darkBlue', Color(0xFF3D6DEB), Brightness.dark),
  FraktalThemeSpec('std.theme.darkCyan', Color(0xFF0093AB), Brightness.dark),
  FraktalThemeSpec('std.theme.darkTeal', Color(0xFF00796B), Brightness.dark),
  FraktalThemeSpec('std.theme.graphite', Color(0xFF455A64), Brightness.dark),
  FraktalThemeSpec('std.theme.darkSlate', Color(0xFF607D8B), Brightness.dark),
  FraktalThemeSpec('std.theme.oledBlack', Color(0xFF1565C0), Brightness.dark,
      trueBlack: true),
  // — maximum contrast (glare, sunlight, low-vision) —
  FraktalThemeSpec(
      'std.theme.highContrastLight', Color(0xFF00308F), Brightness.light,
      highContrast: true),
  FraktalThemeSpec(
      'std.theme.highContrastDark', Color(0xFF4FC3F7), Brightness.dark,
      trueBlack: true, highContrast: true),
  // — neon —
  FraktalThemeSpec('std.theme.neonCyan', Color(0xFF45E5F5), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.neon,
        canvas: Color(0xFF080F1D),
        panel: Color(0xFF101D2E),
        accent: Color(0xFF45E5F5),
        glint: Color(0xFFAE8EFF),
        radius: 12,
      )),
  FraktalThemeSpec('std.theme.neonViolet', Color(0xFFC4A1FF), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.neon,
        canvas: Color(0xFF110D20),
        panel: Color(0xFF1C162F),
        accent: Color(0xFFC4A1FF),
        glint: Color(0xFF69E0F0),
        radius: 12,
      )),
  // — liquid glass, light and dark —
  FraktalThemeSpec('std.theme.glassPearl', Color(0xFF4864AC), Brightness.light,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.glass,
        canvas: Color(0xFFF1F4FC),
        panel: Color(0xFFF6F8FE),
        accent: Color(0xFF8FB8E8),
        glint: Color(0xFFB4A3DB),
        radius: 20,
      )),
  FraktalThemeSpec(
      'std.theme.glassMidnight', Color(0xFF9FBFFF), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.glass,
        canvas: Color(0xFF0B1325),
        panel: Color(0xFF142138),
        accent: Color(0xFF9FBFFF),
        glint: Color(0xFFBDA5ED),
        radius: 20,
      )),
  // — attachment studies, in attachment order —
  FraktalThemeSpec(
      'std.theme.aetherBlueprint', Color(0xFF73E4DB), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.blueprint,
        canvas: Color(0xFF0C2029),
        panel: Color(0xFF142D36),
        accent: Color(0xFF73E4DB),
        glint: Color(0xFFD3BB89),
        radius: 8,
      )),
  FraktalThemeSpec(
      'std.theme.vitalProtocol', Color(0xFF4ADCCB), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.neon,
        canvas: Color(0xFF0A1520),
        panel: Color(0xFF112430),
        accent: Color(0xFF4ADCCB),
        glint: Color(0xFFF28C99),
        radius: 6,
      )),
  FraktalThemeSpec('std.theme.copperPatina', Color(0xFFF0B49A), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.copper,
        canvas: Color(0xFF142421),
        panel: Color(0xFF1B302C),
        accent: Color(0xFFF0B49A),
        glint: Color(0xFFF3B297),
        radius: 8,
      )),
  FraktalThemeSpec('std.theme.foldedSand', Color(0xFF92502C), Brightness.light,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.paper,
        canvas: Color(0xFFF8F2E8),
        panel: Color(0xFFFAF5EC),
        accent: Color(0xFF92502C),
        glint: Color(0xFFBF8057),
        radius: 8,
      )),
  FraktalThemeSpec('std.theme.ivoryTeal', Color(0xFF006668), Brightness.light,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.soft,
        canvas: Color(0xFFF6F3E8),
        panel: Color(0xFFFAF7EC),
        accent: Color(0xFF006668),
        glint: Color(0xFFC3AD85),
        radius: 16,
      )),
  FraktalThemeSpec(
      'std.theme.cloudLavender', Color(0xFF7050B6), Brightness.light,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.soft,
        canvas: Color(0xFFF6F3FC),
        panel: Color(0xFFFAF8FF),
        accent: Color(0xFF7050B6),
        glint: Color(0xFFA6CFBE),
        radius: 18,
      )),
  // The repeated dashboard reference gets a mint-led companion palette.
  FraktalThemeSpec('std.theme.cloudMint', Color(0xFF286C60), Brightness.light,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.soft,
        canvas: Color(0xFFF1F7F3),
        panel: Color(0xFFF6FCF8),
        accent: Color(0xFF286C60),
        glint: Color(0xFFBFA9E4),
        radius: 18,
      )),
  // Dark glass over a coral-to-teal sunset wash (the gradient tile study).
  FraktalThemeSpec('std.theme.coralDusk', Color(0xFFF4A391), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.glass,
        canvas: Color(0xFF14282A),
        panel: Color(0xFF1E3234),
        accent: Color(0xFFF4A391),
        glint: Color(0xFF6FD3C7),
        // Deep enough that text set straight on the page still reads (AA).
        wash: Color(0xFF5E3531),
        radius: 14,
      )),
  // The dark operations dashboards: slate panels, teal accent, no outlines.
  FraktalThemeSpec(
      'std.theme.midnightConsole', Color(0xFF3CCBDA), Brightness.dark,
      surfaces: FraktalSurfaceTheme(
        finish: SurfaceFinish.console,
        canvas: Color(0xFF121925),
        panel: Color(0xFF1C2433),
        accent: Color(0xFF3CCBDA),
        glint: Color(0xFF6D8BF7),
        radius: 10,
      )),
  // High-performance HMI grey (ANSI/ISA-101): neutral canvas, steel accent.
  // Appended for index stability; the picker lists them first.
  FraktalThemeSpec('std.theme.processGrey', Color(0xFF3E5F80), Brightness.light,
      isa101: true,
      alarmShade: Color(0xFFA51515),
      surfaces: FraktalSurfaceTheme(
        // Light enough that the fixed amber/blue status text stays AA on a
        // tinted banner - the semantics are fixed, so the grey had to move.
        canvas: Color(0xFFE8EAEC),
        panel: Color(0xFFF3F4F5),
        accent: Color(0xFF3E5F80),
        glint: Color(0xFF9AA2AB),
        radius: 6,
      )),
  FraktalThemeSpec(
      'std.theme.processGreyDark', Color(0xFF8DAED3), Brightness.dark,
      isa101: true,
      surfaces: FraktalSurfaceTheme(
        canvas: Color(0xFF212427),
        panel: Color(0xFF2B2F33),
        accent: Color(0xFF8DAED3),
        glint: Color(0xFF6B737C),
        radius: 6,
      )),
  // Reference-inspired themes are appended so existing selections never move.
  FraktalThemeSpec('std.theme.industrialStrip', Color(0xFF005C8F), Brightness.light,
      chrome: kIndustrialStripChrome,
      alarmShade: Color(0xFFA51515),
      surfaces: FraktalSurfaceTheme(
        canvas: Color(0xFFEEEEEE), panel: Color(0xFFFFFFFF),
        accent: Color(0xFF005C8F), glint: Color(0xFFB8BDC0), radius: 0,
      )),
];

/// The picker's order: the standard (orthodox) themes first - ISA-101 aligned
/// ones leading - then modern and industry-inspired collections. Only the
/// ORDER shown; a selection is
/// still stored as its [kThemes] index, which must never move.
List<int> get kThemeDisplayOrder {
  final indices = List<int>.generate(kThemes.length, (i) => i);
  int rank(int i) => kThemes[i].group == ThemeGroup.inspired
      ? 3 : kThemes[i].isa101
      ? 0
      : kThemes[i].standard
          ? 1
          : 2;
  return indices..sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      return byRank != 0 ? byRank : a.compareTo(b);
    });
}

/// Localised display keys for the picker (kept for any legacy consumer).
List<String> get kThemeNames => [for (final t in kThemes) t.nameKey];

/// The theme for a selection, built once and then reused.
///
/// The app rebuilds `MaterialApp` on every PLC snapshot, and a freshly built
/// [ThemeData] never compares equal to the last one (its extensions are not
/// value types). Every `AnimatedTheme` in the tree - the app's own and the
/// ones inside each tooltip and button - then restarted its 200 ms tween on
/// every snapshot, nested tweens cascading, so a panel at the field's 2 Hz
/// snapshot rate repainted continuously while nothing visible had changed.
ThemeData themeAt(int i, [ControlScale scale = ControlScale.compact]) {
  final index = i.clamp(0, kThemes.length - 1);
  return _themeCache.putIfAbsent(
      (index, scale), () => kThemes[index].toThemeData(scale));
}

final _themeCache = <(int, ControlScale), ThemeData>{};

/// Fixed severity colours — theme-aware only for HIGH (uses error). MEDIUM/LOW
/// are the [warningColor]/[infoColor] semantics, brightness-adapted so an amber
/// or blue icon stays AA on a dark card (the single-shade constants measured
/// ~2-3:1 there).
Color severityColor(BuildContext ctx, Severity k) {
  switch (k) {
    case Severity.high:
      return Theme.of(ctx).colorScheme.error;
    case Severity.medium:
      return warningColor(ctx);
    case Severity.low:
      return infoColor(ctx);
  }
}

/// Fixed semantic GREEN: success / clear / linked / BUSY·DONE-ok. Same hue in
/// every theme; the SHADE adapts to brightness. The light shade (green-800) is
/// the only one that pairs AA with white text on a fill, so it is the fill
/// colour too — but as a FOREGROUND (icon, dot, border) on a dark card it
/// measured ~2:1 and the indicator vanished. Use this for foregrounds; use
/// [kOkFill] (or the constant) for a fill that carries white text.
Color okColor(BuildContext ctx) => Theme.of(ctx).brightness == Brightness.dark
    ? const Color(0xFF66BB6A) // green-400: ~7:1 on a dark card
    : const Color(0xFF2E7D32); // green-800: AA on light + with white text

/// A fill in the success hue that keeps white text legible. Always the dark
/// shade: a light green fill under white text is ~1.7:1.
const Color kOkFill = Color(0xFF2E7D32);

/// Fixed semantic AMBER: warning / held / degraded / MEDIUM. Brightness-adapted
/// for foreground use; [kWarningFill] for white-on-fill.
Color warningColor(BuildContext ctx) =>
    Theme.of(ctx).brightness == Brightness.dark
        ? const Color(0xFFFFB300) // amber-600: ~10:1 on a dark card
        : const Color(0xFFB26A00); // amber-800
/// Darker than [warningColor]'s light-theme shade, and it has to be: amber-800
/// measures 4.24:1 under the white text a filled chip or bar carries, which is
/// below AA. The glyph shade stays where it is - a dot needs 3:1, not 4.5.
const Color kWarningFill = Color(0xFFAB6600);

/// Fixed semantic BLUE: info / LOW / DONE. Brightness-adapted for foreground.
Color infoColor(BuildContext ctx) => Theme.of(ctx).brightness == Brightness.dark
    ? const Color(0xFF60A5FA) // blue-400: ~7:1 on a dark card
    : const Color(0xFF1565C0); // blue-800
const Color kInfoFill = Color(0xFF1565C0);

/// A severity colour safe for BODY TEXT, not just an icon or a dot.
///
/// [severityColor] is tuned for glyphs, which WCAG lets sit at 3:1. The same
/// amber used as a sentence on a tinted banner measured 3.4:1 — legible-ish in
/// an office, marginal on a glare-washed panel. Text callers use this instead:
/// it darkens/lightens only the shades that need it, so the hue stays the
/// fixed §8.1 semantic and nothing else about the palette changes.
Color severityTextColor(BuildContext ctx, Severity k) {
  final dark = Theme.of(ctx).brightness == Brightness.dark;
  switch (k) {
    case Severity.high:
      return Theme.of(ctx).colorScheme.error;
    case Severity.medium:
      // amber-900 on light (4.9:1 on the 8% tint); the light shade already
      // clears 4.5:1 on dark surfaces.
      return dark ? const Color(0xFFFFB300) : const Color(0xFF8A5200);
    case Severity.low:
      return dark ? const Color(0xFF60A5FA) : const Color(0xFF0D4C94);
  }
}

/// Fixed accent for deliberate OPERATOR ACTION surfaces — manual commands,
/// operator decisions, hold-to-run. Blue, never red: red/pink reads as a fault
/// on a machine panel, and these are normal actions, not errors. Held here (not
/// taken from the theme's `tertiary` role) because Material derives tertiary
/// from the seed, which lands pink for several of the twelve themes.
const Color kOperatorActionColor = Color(0xFF1565C0);

/// Tinted container for the same surfaces; alpha keeps it legible on both
/// light and dark themes without a second constant per brightness.
Color operatorActionContainer(BuildContext ctx) =>
    kOperatorActionColor.withValues(
        alpha: Theme.of(ctx).brightness == Brightness.dark ? 0.22 : 0.10);

/// The foreground that belongs with a filled surface.
///
/// **Any widget that paints one of the `*Container` roles must wrap its content
/// in this** (or set the colour itself). `Card` and `Container` only paint a
/// fill — they do not restyle their descendants — so text inside keeps
/// inheriting `onSurface`. That is fine on the normal themes by luck and drops
/// to ~1.8:1 on the high-contrast ones, where the container roles are dark
/// fills. This regressed three separate times: the tree's selected row, the
/// severity filter chips, and the panels below.
/// The colour to draw ON [fill].
///
/// For the scheme's own container roles this returns Material's paired `on-`
/// colour. For any OTHER fill — a fixed status pastel, a tinted state colour —
/// it picks black or white by luminance, because a themed foreground says
/// nothing about a colour the theme did not choose. Without this, fixed pastels
/// under a dark theme's white text measured 1.3:1.
Color foregroundOn(BuildContext context, Color fill) {
  final scheme = Theme.of(context).colorScheme;
  return switch (fill) {
    _ when fill == scheme.primaryContainer => scheme.onPrimaryContainer,
    _ when fill == scheme.secondaryContainer => scheme.onSecondaryContainer,
    _ when fill == scheme.tertiaryContainer => scheme.onTertiaryContainer,
    _ when fill == scheme.errorContainer => scheme.onErrorContainer,
    _ when fill == scheme.surface => scheme.onSurface,
    // Unknown fill: actually COMPUTE which of black/white wins, rather than
    // guessing from a luminance threshold. A fixed 0.4 cut sent white onto
    // mid-tone fills where black is the better pairing — the info-blue `+N`
    // alarm chip measured 2.54:1 that way, while black on the same fill is
    // 5.9:1. WCAG's own crossover is ~0.179, but deriving it is cheap and
    // cannot drift.
    // A translucent tint is judged as the operator sees it, over the surface:
    // its own luminance is that of the full-strength hue, which put white text
    // on the pale-blue Manual commands card.
    _ => _betterOf(
        Colors.black, Colors.white, Color.alphaBlend(fill, scheme.surface)),
  };
}

/// [preferred] where it reads at [minimum] on [fill], else the better of black
/// and white. For a status hue drawn on a TINT of itself - a severity-tinted
/// tree row - where the hue that carries the meaning can land at 3:1: the tint
/// and the row's border still say which severity, and the label stays legible.
Color legibleOn(Color preferred, Color fill, {double minimum = 4.5}) =>
    _contrastRatio(preferred, fill) >= minimum
        ? preferred
        : _betterOf(Colors.black, Colors.white, fill);

/// Whichever of [a]/[b] contrasts more strongly with [on].
Color _betterOf(Color a, Color b, Color on) =>
    _contrastRatio(a, on) >= _contrastRatio(b, on) ? a : b;

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Widget onContainer(BuildContext context, Color container, Widget child) {
  final foreground = foregroundOn(context, container);
  return DefaultTextStyle.merge(
    style: TextStyle(color: foreground),
    child: IconTheme.merge(
      data: IconThemeData(color: foreground),
      child: child,
    ),
  );
}

Color stateColor(BuildContext ctx, ExecState s) {
  switch (s) {
    case ExecState.ready:
      return Theme.of(ctx).colorScheme.onSurfaceVariant;
    case ExecState.busy:
      return okColor(ctx);
    case ExecState.done:
      return infoColor(ctx);
    case ExecState.error:
      return Theme.of(ctx).colorScheme.error;
    case ExecState.aborted:
      return warningColor(ctx);
  }
}

/// The state dot of a module: filled, or a ring while it is held (Core §6.1).
BoxDecoration moduleStateDot(BuildContext ctx, ModuleNode node) {
  final color = stateColor(ctx, node.state);
  return node.held
      ? BoxDecoration(
          border: Border.all(color: color, width: 2.5), shape: BoxShape.circle)
      : BoxDecoration(color: color, shape: BoxShape.circle);
}

/// The GLYPH colour (3:1 on the surface) of an authored overlay state. Built on
/// the same semantic helpers as every status in the HMI, so a door drawn red
/// on a machine picture is the same red as the alarm that faulted it.
Color stateTokenColor(BuildContext ctx, ModuleStateToken token) =>
    switch (token) {
      ModuleStateToken.ok => okColor(ctx),
      ModuleStateToken.warning => warningColor(ctx),
      ModuleStateToken.error => Theme.of(ctx).colorScheme.error,
      ModuleStateToken.info => infoColor(ctx),
      ModuleStateToken.neutral => Theme.of(ctx).colorScheme.onSurfaceVariant,
      // Dimmer than neutral, but still a 3:1 glyph: an "off" door must stay
      // visible as a door.
      ModuleStateToken.off => Theme.of(ctx).colorScheme.outline,
    };
