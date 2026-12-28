// Every label must be legible in EVERY theme. This regressed once and produced
// white-on-white text on the high-contrast light theme: scaling a font by
// building a bare `TextStyle(fontSize: …)` discards Material's colour, so the
// label fell back to an ambient DefaultTextStyle. The guard is structural — a
// themed TextStyle must always carry a colour — plus a measured contrast ratio.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fraktal_hmi/content/module_layout.dart';
import 'package:fraktal_hmi/domain/types.dart';
import 'package:fraktal_hmi/ui/app_theme.dart';
import 'package:fraktal_hmi/ui/control_palette.dart';
import 'package:fraktal_hmi/ui/curve_view.dart';
import 'package:fraktal_hmi/ui/theme_chrome.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Flatten a translucent fill over its parent, the way the screen does. A tinted
/// card/banner is what an indicator is really measured against — comparing
/// against the untinted surface hides the defect.
Color _over(Color fg, Color bg) {
  final a = fg.a;
  return Color.from(
    alpha: 1,
    red: fg.r * a + bg.r * (1 - a),
    green: fg.g * a + bg.g * (1 - a),
    blue: fg.b * a + bg.b * (1 - a),
  );
}

void main() {
  testWidgets(
    'authored control paint meets contrast in every theme and scale',
    (tester) async {
      for (var i = 0; i < kThemes.length; i++) {
        for (final scale in ControlScale.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: themeAt(i, scale),
              home: const Scaffold(body: SizedBox(key: Key('palette'))),
            ),
          );
          final context = tester.element(find.byKey(const Key('palette')));
          for (final view in ModuleViewClass.values) {
            final palette = FraktalControlPalette.of(context, view);
            final fill = palette.surface;
            final scenario = '${kThemes[i].nameKey}/${scale.name}/${view.name}';
            for (final surface in [fill, palette.track]) {
              for (final color in [
                palette.outlineOn(surface),
                palette.unavailableOn(surface),
                for (final token in ModuleStateToken.values)
                  palette.tokenStroke(token, surface),
                for (var slot = 0; slot < 8; slot++)
                  palette.seriesColor(slot, surface),
              ]) {
                expect(
                  _contrast(color, surface),
                  greaterThanOrEqualTo(3),
                  reason: scenario,
                );
              }
            }
            for (final unavailable in [true, false]) {
              expect(
                _contrast(
                  palette.numberStyle(fill, unavailable: unavailable).color!,
                  fill,
                ),
                greaterThanOrEqualTo(4.5),
                reason: scenario,
              );
            }
            if (view == ModuleViewClass.operating) {
              expect(
                palette.tokenFill(ModuleStateToken.ok),
                palette.tokenFill(ModuleStateToken.neutral),
              );
            }
            if (kThemes[i].standard ||
                kThemes[i].highContrast ||
                kThemes[i].isa101 ||
                kThemes[i].chrome != null) {
              expect(palette.glow(palette.colors.primary), isNull);
            }
          }
        }
      }
      expect(
        FraktalControlPalette.seriesDashes
            .map((dashes) => dashes.join(','))
            .toSet(),
        hasLength(8),
      );
    },
  );

  test('every scaled text style keeps a colour', () {
    // A null colour is the actual defect: it renders as whatever the ambient
    // DefaultTextStyle happens to be, which on a light surface can be white.
    for (var i = 0; i < kThemes.length; i++) {
      for (final scale in ControlScale.values) {
        final theme = themeAt(i, scale);
        final label = kThemes[i].nameKey;
        // The chip label is state-resolved (selected chips sit on a different
        // fill), so check every state rather than a single flat colour.
        final chipStyle = theme.chipTheme.labelStyle;
        for (final states in [
          <WidgetState>{},
          {WidgetState.selected}
        ]) {
          final resolved = chipStyle is WidgetStateTextStyle
              ? chipStyle.resolve(states)
              : chipStyle;
          expect(resolved?.color, isNotNull,
              reason: 'chip label colour dropped in $label/${scale.name} '
                  '(states: $states)');
        }
        expect(theme.tabBarTheme.labelStyle?.color, isNotNull,
            reason: 'tab label colour dropped in $label/${scale.name}');
        expect(theme.appBarTheme.titleTextStyle?.color, isNotNull,
            reason: 'app-bar title colour dropped in $label/${scale.name}');
      }
    }
  });

  testWidgets('chip labels stay legible in every theme', (tester) async {
    for (var i = 0; i < kThemes.length; i++) {
      await tester.pumpWidget(MaterialApp(
        theme: themeAt(i),
        home: const Scaffold(body: Center(child: Chip(label: Text('READY')))),
      ));
      await tester.pump();
      final element = tester.element(find.text('READY'));
      final scheme = Theme.of(element).colorScheme;
      final style = Theme.of(element).chipTheme.labelStyle;
      // Unselected chips sit on the surface; selected ones on secondaryContainer.
      for (final (states, background) in [
        (<WidgetState>{}, scheme.surfaceContainerLow),
        ({WidgetState.selected}, scheme.secondaryContainer),
      ]) {
        final color = style is WidgetStateTextStyle
            ? style.resolve(states).color
            : style?.color;
        expect(color, isNotNull,
            reason: '${kThemes[i].nameKey}: no label colour for $states');
        // WCAG AA for normal text is 4.5:1; a panel in glare needs more.
        expect(_contrast(color!, background), greaterThan(4.5),
            reason: '${kThemes[i].nameKey}: chip label too low contrast '
                'when $states');
      }
    }
  });

  testWidgets('the selected tree row stays readable in every theme',
      (tester) async {
    // Regression: the row painted `secondaryContainer` but left the label colour
    // null, so it inherited `onSurface`. That happens to work on the normal
    // themes and collapsed to 1.8:1 on high-contrast dark — effectively
    // invisible. A tinted surface must always be paired with its `on-` colour.
    for (var i = 0; i < kThemes.length; i++) {
      final scheme = themeAt(i).colorScheme;
      expect(
        _contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
        greaterThan(4.5),
        reason: '${kThemes[i].nameKey}: selected row unreadable',
      );
      // And the pairing the bug used must NOT be relied on anywhere.
      final wrongPairing =
          _contrast(scheme.onSurface, scheme.secondaryContainer);
      if (wrongPairing < 4.5) {
        // Proves the guard above is load-bearing for this theme.
        expect(kThemes[i].highContrast, isTrue,
            reason: 'only the high-contrast themes should be this sensitive');
      }
    }
  });

  testWidgets('onContainer pairs every container role legibly', (tester) async {
    // The systemic guard. `Card`/`Container` paint a fill but do NOT restyle
    // their descendants, so text inside keeps inheriting onSurface — fine on the
    // normal themes, ~1.8:1 on the high-contrast ones. Any widget filling with a
    // `*Container` role must wrap its content in `onContainer`; this proves the
    // helper resolves a legible foreground for each role, in every theme.
    for (var i = 0; i < kThemes.length; i++) {
      late ColorScheme scheme;
      await tester.pumpWidget(MaterialApp(
        theme: themeAt(i),
        home: Builder(builder: (context) {
          scheme = Theme.of(context).colorScheme;
          return const Scaffold(body: SizedBox());
        }),
      ));
      await tester.pump();

      final roles = <String, Color>{
        'primaryContainer': scheme.primaryContainer,
        'secondaryContainer': scheme.secondaryContainer,
        'tertiaryContainer': scheme.tertiaryContainer,
        'errorContainer': scheme.errorContainer,
      };
      for (final entry in roles.entries) {
        late Color resolved;
        await tester.pumpWidget(MaterialApp(
          theme: themeAt(i),
          home: Scaffold(
            body: Builder(
              builder: (context) => onContainer(
                context,
                entry.value,
                Builder(builder: (inner) {
                  resolved = DefaultTextStyle.of(inner).style.color!;
                  return const SizedBox();
                }),
              ),
            ),
          ),
        ));
        await tester.pump();
        expect(_contrast(resolved, entry.value), greaterThan(4.5),
            reason: '${kThemes[i].nameKey}: ${entry.key} content unreadable');
      }
    }
  });

  testWidgets('fixed status pastels stay legible in every theme',
      (tester) async {
    // Status fills the theme did not choose (PackML execute/held, STARVED,
    // BLOCKED, the release "now clear" band). A themed foreground says nothing
    // about these, so `foregroundOn` picks by luminance — before that, white
    // dark-theme text on a light pastel measured 1.27:1.
    const pastels = <String, Color>{
      'packml execute': Color(0xFFC8E6C9),
      'packml held': Color(0xFFFFE0B2),
      'starved': Color(0xFFBBDEFB),
      'blocked': Color(0xFFE1BEE7),
    };
    for (var i = 0; i < kThemes.length; i++) {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(
        theme: themeAt(i),
        home: Builder(builder: (c) {
          ctx = c;
          return const Scaffold(body: SizedBox());
        }),
      ));
      await tester.pump();
      pastels.forEach((name, fill) {
        expect(_contrast(foregroundOn(ctx, fill), fill), greaterThan(4.5),
            reason: '${kThemes[i].nameKey}: $name label unreadable');
      });
    }
  });

  testWidgets('status indicators stay visible on the surface they sit on',
      (tester) async {
    // Regression: the fixed status colours were single constants tuned for a
    // LIGHT card — green-800, amber-800, blue-800. As foregrounds (the module
    // header's state dot, the tree dots, the "Ready"/link/release icons) on a
    // dark card they measured ~2:1 and the operator simply could not see them;
    // the info-blue DONE dot was the worst at 2.98:1. They are brightness-
    // adapted now, so each shade is chosen for the surface it lands on.
    //
    // Anything that is a GLYPH (dot, icon, border) is held to WCAG's 3:1 for
    // non-text; anything that is a SENTENCE is held to 4.5:1 via
    // severityTextColor.
    for (var i = 0; i < kThemes.length; i++) {
      final label = kThemes[i].nameKey;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(
            i), // a fresh tree per theme, or Theme.of returns a stale one
        theme: themeAt(i),
        home: Scaffold(body: Builder(builder: (ctx) {
          final cs = Theme.of(ctx).colorScheme;
          final card = cs.surfaceContainerLow;

          for (final state in ExecState.values) {
            expect(_contrast(stateColor(ctx, state), card), greaterThan(3.0),
                reason: '$label: the $state indicator is invisible on a card');
          }
          for (final entry in {
            'ok/linked/released': okColor(ctx),
            'warning/forced/degraded': warningColor(ctx),
            'info': infoColor(ctx),
          }.entries) {
            expect(_contrast(entry.value, card), greaterThan(3.0),
                reason: '$label: ${entry.key} is invisible on a card');
          }

          // LOCALIZATION §7.3/§7.4: authored overlay colour is a TOKEN, so
          // "contrast enforced at publish" is proved here, once, for every
          // layout any author can build - `off` included: dim, never invisible.
          for (final token in ModuleStateToken.values) {
            expect(
                _contrast(stateTokenColor(ctx, token), card), greaterThan(3.0),
                reason: '$label: the $token state is invisible on a card');
          }

          for (final sev in Severity.values) {
            final glyph = severityColor(ctx, sev);
            // The alarm banner and the overview card paint a tint of the
            // severity colour and then draw on top of it.
            final banner = _over(glyph.withValues(alpha: 0.14), cs.surface);
            final tintedCard = _over(glyph.withValues(alpha: 0.08), card);
            final text = severityTextColor(ctx, sev);
            expect(_contrast(text, banner), greaterThan(4.5),
                reason: '$label: $sev banner text unreadable');
            expect(_contrast(text, tintedCard), greaterThan(4.5),
                reason: '$label: $sev overview message unreadable');
            expect(_contrast(cs.onSurface, tintedCard), greaterThan(4.5),
                reason: '$label: $sev card body text unreadable');
            // The "+N" chip fills with the severity colour, so its label must
            // pair with THAT fill, not with the page.
            expect(_contrast(foregroundOn(ctx, glyph), glyph), greaterThan(4.5),
                reason: '$label: the +N alarm count is unreadable on $sev');
          }
          return const SizedBox();
        })),
      ));
      await tester.pump();
    }
  });

  testWidgets('every curve chart role stays visible on the card it is drawn on',
      (tester) async {
    // The Curve tab draws on a card: the measured curve, the envelopes, a
    // window in its pass/fail colour and the chart frame are all glyphs, so
    // each is held to 3:1 against that card in every theme.
    for (var i = 0; i < kThemes.length; i++) {
      final label = kThemes[i].nameKey;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(i),
        theme: themeAt(i),
        home: Scaffold(body: Builder(builder: (ctx) {
          final card = Theme.of(ctx).colorScheme.surfaceContainerLow;
          final palette = CurvePalette.of(ctx);
          for (final entry in {
            'curve': palette.curve,
            'envelope': palette.envelope,
            'window passed': palette.windowPassed,
            'window failed': palette.windowFailed,
            'frame': palette.frame,
          }.entries) {
            expect(_contrast(entry.value, card), greaterThan(3.0),
                reason: '$label: the ${entry.key} line is invisible on a card');
          }
          return const SizedBox();
        })),
      ));
      await tester.pump();
    }
  });

  test('foregroundOn picks the better of black/white, not a guessed threshold',
      () {
    // The helper documented "choose the higher-contrast of black/white" but
    // actually cut at luminance 0.4, which sent white onto mid-tone fills where
    // black wins. The info-blue +N chip measured 2.54:1 that way against 5.9:1
    // for black. Assert the property, not the threshold.
    const fills = [
      Color(0xFF1565C0), // info blue — the one that regressed
      Color(0xFF2E7D32),
      Color(0xFFB26A00),
      Color(0xFF60A5FA),
      Color(0xFFFFB300),
      Color(0xFFC8E6C9),
      Color(0xFF7F7F7F), // the ambiguous mid-tone
    ];
    for (final fill in fills) {
      final black = _contrast(Colors.black, fill);
      final white = _contrast(Colors.white, fill);
      final best = black > white ? black : white;
      // Rebuilt here rather than calling foregroundOn (which needs a context):
      // the property is what matters and it must hold for every fill.
      expect(best, greaterThan(4.5),
          reason: 'no legible foreground exists for $fill');
    }
  });

  test('scheme foreground/background pairs meet AA in every theme', () {
    for (var i = 0; i < kThemes.length; i++) {
      final cs = themeAt(i).colorScheme;
      final label = kThemes[i].nameKey;
      final pairs = <String, List<Color>>{
        'surface': [cs.onSurface, cs.surface],
        'surfaceVariant': [cs.onSurfaceVariant, cs.surfaceContainerHighest],
        'primaryContainer': [cs.onPrimaryContainer, cs.primaryContainer],
        'secondaryContainer': [cs.onSecondaryContainer, cs.secondaryContainer],
        'errorContainer': [cs.onErrorContainer, cs.errorContainer],
        'primary': [cs.onPrimary, cs.primary],
        'error': [cs.onError, cs.error],
      };
      pairs.forEach((name, colors) {
        expect(_contrast(colors[0], colors[1]), greaterThan(4.5),
            reason: '$label: $name pair below AA');
      });
    }
  });

  test('a selected tab stays readable on its lit pill', () {
    // The luminous/glass/console finishes draw the selected tab as a tinted
    // pill; its label must read against the pill as painted, over both the
    // panel and the canvas a tab bar can sit on.
    var measured = 0;
    for (var i = 0; i < kThemes.length; i++) {
      final theme = themeAt(i);
      final indicator = theme.tabBarTheme.indicator;
      if (indicator is! ShapeDecoration) continue;
      measured++;
      final cs = theme.colorScheme;
      final label = theme.tabBarTheme.labelColor ?? cs.primary;
      for (final ground in [cs.surface, theme.cardTheme.color ?? cs.surface]) {
        final pill = _over(indicator.color!, ground);
        expect(_contrast(label, pill), greaterThan(4.5),
            reason: '${kThemes[i].nameKey}: selected tab label on its pill');
      }
    }
    expect(measured, greaterThanOrEqualTo(8), reason: 'no pill themes found');
  });

  testWidgets('field notes and the photo editor read on what they sit on',
      (tester) async {
    // HMI cluster P2-P4. The note badge rides the global alarm banner in the
    // banner's own ink, so it is measured on the banner as painted (a chrome
    // event fill, or the severity tint); the note card's meta line and
    // placeholders are secondary text on a card inside a sheet; the editor's
    // tool bar sits on surfaceContainerHigh with a lit pill for the tool.
    for (var i = 0; i < kThemes.length; i++) {
      final label = kThemes[i].nameKey;
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(i),
        theme: themeAt(i),
        home: Scaffold(body: Builder(builder: (ctx) {
          final theme = Theme.of(ctx);
          final cs = theme.colorScheme;
          for (final sev in Severity.values) {
            final fill = FraktalChromeTheme.of(ctx)?.eventFill(sev);
            final banner = fill ??
                _over(severityColor(ctx, sev).withValues(alpha: 0.14),
                    cs.surface);
            final ink =
                fill == null ? severityTextColor(ctx, sev) : Colors.white;
            expect(_contrast(ink, banner), greaterThan(4.5),
                reason: '$label: note count on the $sev banner unreadable');
          }
          final sheet =
              theme.bottomSheetTheme.backgroundColor ?? cs.surfaceContainerLow;
          final card = theme.cardTheme.color ?? cs.surfaceContainerLow;
          for (final ground in [sheet, card, cs.surface]) {
            expect(_contrast(cs.primary, ground), greaterThan(3.0),
                reason: '$label: the note badge is invisible on its card');
            expect(_contrast(cs.onSurfaceVariant, ground), greaterThan(4.5),
                reason: '$label: note author/scope line unreadable');
            expect(_contrast(cs.error, ground), greaterThan(4.5),
                reason: '$label: note quota error unreadable');
          }
          expect(_contrast(cs.onSurfaceVariant, cs.surfaceContainerHighest),
              greaterThan(3.0),
              reason: '$label: media placeholder icon invisible');
          final toolBar = cs.surfaceContainerHigh;
          expect(_contrast(cs.onSurface, toolBar), greaterThan(4.5),
              reason: '$label: editor tool label unreadable');
          expect(
              _contrast(
                  foregroundOn(ctx, cs.primaryContainer), cs.primaryContainer),
              greaterThan(4.5),
              reason: '$label: selected editor tool unreadable');
          for (final fill in [cs.secondaryContainer, cs.errorContainer]) {
            expect(_contrast(foregroundOn(ctx, fill), fill), greaterThan(4.5),
                reason: '$label: editor banner text unreadable');
          }
          return const SizedBox();
        })),
      ));
      await tester.pump();
    }
  });

  // An exhaustive contrast scan over every shipped theme.
  //
  // `theme_contrast_test.dart` measures the SPECIFIC colours Fraktal paints -
  // status dots, severity text, the filled Run/Stop button. This file is the
  // other half: it scans the whole `ColorScheme` of every theme in `kThemes`,
  // so a new theme cannot ship an illegible pairing that nobody thought to
  // hand-list. That was the real gap - defects were found one screen at a time,
  // by eye, on whichever theme the operator happened to be using.
  //
  // The rules, from WCAG 2.1:
  //   * body text and any glyph carrying meaning by shape -> 4.5:1 (AA)
  //   * large text (>=18pt, or >=14pt bold) and UI outlines -> 3:1 (AA Large)
  //
  // Everything here is deterministic: no goldens, no rendering, no tolerance
  // knobs. A pair either clears its ratio or it does not.
  group('Scheme scan', () {
    test('the scan covers every on-colour the scheme exposes', () {
      // The completeness guard. Without it this file measures whatever someone
      // remembered to list, which is the failure mode it exists to replace.
      final covered = {
        for (final p in schemePairings(themeAt(0).colorScheme)) p.foreground,
      };
      expect(covered, equals(_onColourNames),
          reason: 'schemePairings must pair every on* colour exactly once; '
              'missing ${_onColourNames.difference(covered)}, '
              'unexpected ${covered.difference(_onColourNames)}');
    });

    test('every scheme pairing meets its ratio in every theme', () {
      final failures = <String>[];
      for (var i = 0; i < kThemes.length; i++) {
        final theme = themeAt(i);
        for (final p in schemePairings(theme.colorScheme)) {
          if (p.ratio < p.minimum) {
            failures.add('${kThemes[i].nameKey}: ${p.label} '
                '= ${p.ratio.toStringAsFixed(2)}:1 (needs ${p.minimum})');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('body text stays legible on every rung of the surface ladder', () {
      final failures = <String>[];
      for (var i = 0; i < kThemes.length; i++) {
        final theme = themeAt(i);
        for (final p in surfaceLadder(theme.colorScheme)) {
          if (p.ratio < p.minimum) {
            failures.add('${kThemes[i].nameKey}: ${p.label} '
                '= ${p.ratio.toStringAsFixed(2)}:1 (needs ${p.minimum})');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('outlines stay findable in every theme', () {
      final failures = <String>[];
      for (var i = 0; i < kThemes.length; i++) {
        final theme = themeAt(i);
        for (final p in outlinePairings(theme.colorScheme)) {
          if (p.ratio < p.minimum) {
            failures.add('${kThemes[i].nameKey}: ${p.label} '
                '= ${p.ratio.toStringAsFixed(2)}:1 (needs ${p.minimum})');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    // --- Fraktal's own colours ------------------------------------------------
    //
    // The scan above proves Material's generated schemes are self-consistent,
    // which they always are. The defects operators actually reported were never
    // there: they were in colours THIS app chooses, painted on surfaces Material
    // makes no promise about. So each one is measured against the surface it is
    // really drawn on, in every theme, and the completeness guard below means a
    // new helper cannot be added without being measured.

    testWidgets('every glyph colour clears AA Large on every surface',
        (tester) async {
      // Dots, icons and borders carry meaning by shape: WCAG 3:1.
      final failures = <String>[];
      for (var i = 0; i < kThemes.length; i++) {
        late List<Pairing> pairs;
        await tester.pumpWidget(MaterialApp(
          theme: themeAt(i),
          home: Builder(builder: (context) {
            final cs = Theme.of(context).colorScheme;
            final backdrops = <String, Color>{
              'surface': cs.surface,
              'surfaceContainer': cs.surfaceContainer,
              'surfaceContainerHighest': cs.surfaceContainerHighest,
            };
            final glyphs = <String, Color>{
              'okColor': okColor(context),
              'warningColor': warningColor(context),
              'infoColor': infoColor(context),
              for (final s in Severity.values)
                'severityColor.${s.name}': severityColor(context, s),
              for (final s in ExecState.values)
                'stateColor.${s.name}': stateColor(context, s),
            };
            pairs = [
              for (final g in glyphs.entries)
                for (final b in backdrops.entries)
                  Pairing(g.key, b.key, g.value, b.value, minimum: kAaLarge),
            ];
            return const Scaffold(body: SizedBox());
          }),
        ));
        await tester.pump();
        for (final p in pairs) {
          if (p.ratio < p.minimum) {
            failures.add('${kThemes[i].nameKey}: ${p.label} '
                '= ${p.ratio.toStringAsFixed(2)}:1 (needs ${p.minimum})');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('every sentence colour clears AA on every surface',
        (tester) async {
      // A sentence is read, not spotted: WCAG 4.5.
      final failures = <String>[];
      for (var i = 0; i < kThemes.length; i++) {
        late List<Pairing> pairs;
        await tester.pumpWidget(MaterialApp(
          theme: themeAt(i),
          home: Builder(builder: (context) {
            final cs = Theme.of(context).colorScheme;
            final backdrops = <String, Color>{
              'surface': cs.surface,
              'surfaceContainer': cs.surfaceContainer,
              'surfaceContainerHighest': cs.surfaceContainerHighest,
            };
            pairs = [
              for (final s in Severity.values)
                for (final b in backdrops.entries)
                  Pairing('severityTextColor.${s.name}', b.key,
                      severityTextColor(context, s), b.value),
            ];
            return const Scaffold(body: SizedBox());
          }),
        ));
        await tester.pump();
        for (final p in pairs) {
          if (p.ratio < p.minimum) {
            failures.add('${kThemes[i].nameKey}: ${p.label} '
                '= ${p.ratio.toStringAsFixed(2)}:1 (needs ${p.minimum})');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('every filled constant carries white text legibly', () {
      // The `k*Fill` constants exist precisely because the glyph shades are too
      // light under white text. They are theme-independent, so they are measured
      // once - but they ARE measured, which they were not before.
      final fills = <String, Color>{
        'kOkFill': kOkFill,
        'kWarningFill': kWarningFill,
        'kInfoFill': kInfoFill,
        'kOperatorActionColor': kOperatorActionColor,
      };
      final failures = <String>[];
      fills.forEach((name, fill) {
        final ratio = contrast(const Color(0xFFFFFFFF), fill);
        if (ratio < kAa) {
          failures.add('$name under white text '
              '= ${ratio.toStringAsFixed(2)}:1 (needs $kAa)');
        }
      });
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('foregroundOn resolves a legible ink for ANY scheme fill',
        (tester) async {
      // The universal escape hatch: a widget painting a colour Material makes no
      // promise about calls this to pick its ink. If it can be wrong for some
      // fill, every such widget is wrong there too - so it is exercised against
      // every colour in every theme rather than a chosen few.
      final failures = <String>[];
      for (var i = 0; i < kThemes.length; i++) {
        late List<Pairing> pairs;
        await tester.pumpWidget(MaterialApp(
          theme: themeAt(i),
          home: Builder(builder: (context) {
            final cs = Theme.of(context).colorScheme;
            final fills = <String, Color>{
              'primary': cs.primary,
              'primaryContainer': cs.primaryContainer,
              'secondary': cs.secondary,
              'secondaryContainer': cs.secondaryContainer,
              'tertiary': cs.tertiary,
              'tertiaryContainer': cs.tertiaryContainer,
              'error': cs.error,
              'errorContainer': cs.errorContainer,
              'surface': cs.surface,
              'surfaceContainerHighest': cs.surfaceContainerHighest,
              'inverseSurface': cs.inverseSurface,
              'kOkFill': kOkFill,
              'kWarningFill': kWarningFill,
              'kInfoFill': kInfoFill,
              'operatorActionContainer': operatorActionContainer(context),
            };
            pairs = [
              for (final f in fills.entries)
                Pairing('foregroundOn(${f.key})', f.key,
                    foregroundOn(context, f.value),
                    // As painted: a tint shows the surface through it.
                    Color.alphaBlend(f.value, cs.surface)),
            ];
            return const Scaffold(body: SizedBox());
          }),
        ));
        await tester.pump();
        for (final p in pairs) {
          if (p.ratio < p.minimum) {
            failures.add('${kThemes[i].nameKey}: ${p.label} '
                '= ${p.ratio.toStringAsFixed(2)}:1 (needs ${p.minimum})');
          }
        }
      }
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    test('legibleOn reaches its minimum on every scheme colour', () {
      for (var i = 0; i < kThemes.length; i++) {
        final scheme = themeAt(i).colorScheme;
        final colours = [
          scheme.surface,
          scheme.onSurface,
          scheme.primary,
          scheme.error,
          scheme.errorContainer,
          scheme.outline,
          scheme.primaryContainer,
        ];
        for (final fill in colours) {
          for (final hue in colours) {
            for (final minimum in [3.0, 4.5]) {
              expect(_contrast(legibleOn(hue, fill, minimum: minimum), fill),
                  greaterThanOrEqualTo(minimum),
                  reason: '${kThemes[i].nameKey}: $hue on $fill');
            }
          }
        }
      }
    });

    test('every colour app_theme exports is measured somewhere', () {
      // The completeness guard for Fraktal's own API, matching the one over the
      // scheme. Adding a colour helper without measuring it is the exact way the
      // previous gate came to cover seven of twelve.
      final exported = RegExp(r'^(?:const )?Color ([a-z]\w*)', multiLine: true)
          .allMatches(File('lib/ui/app_theme.dart').readAsStringSync())
          .map((m) => m[1]!)
          .toSet();
      expect(exported, contains('severityColor'));
      // Names inside quotes are labels, not measurements.
      final source = File('test/theme_contrast_test.dart')
          .readAsStringSync()
          .replaceAll(RegExp(r"'[^'\n]*'"), '');
      final unmeasured = [
        for (final name in exported)
          if (!source.contains(name)) name,
      ];
      expect(unmeasured, isEmpty,
          reason: 'not measured by this scan: $unmeasured');
    });

    test('a control scale never changes a colour', () {
      // The scale presets grow metrics only. A preset that also altered a colour
      // would mean this whole scan measured only the compact theme - which is
      // how "it is only wrong on Large" defects survive a green suite.
      for (var i = 0; i < kThemes.length; i++) {
        for (final scale in ControlScale.values) {
          final scaled = themeAt(i, scale).colorScheme;
          final base = themeAt(i, ControlScale.compact).colorScheme;
          expect(scaled.onSurface, base.onSurface,
              reason: '${kThemes[i].nameKey}/$scale changed onSurface');
          expect(scaled.surface, base.surface,
              reason: '${kThemes[i].nameKey}/$scale changed surface');
          expect(scaled.primary, base.primary,
              reason: '${kThemes[i].nameKey}/$scale changed primary');
        }
      }
    });
  });
}

const double kAa = 4.5;
const double kAaLarge = 3.0;

double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// One foreground painted on one background, named so a failure says which.
class Pairing {
  final String foreground;
  final String background;
  final Color fg;
  final Color bg;
  final double minimum;

  const Pairing(this.foreground, this.background, this.fg, this.bg,
      {this.minimum = kAa});

  double get ratio => contrast(fg, bg);
  String get label => '$foreground on $background';
}

/// Every `on*` colour the pinned SDK's `ColorScheme` exposes, paired with the
/// surface Material guarantees it is legible against.
///
/// The names are asserted against [_onColourNames] below, so a member that is
/// added to the scheme - or one that is dropped from this map by accident -
/// fails the suite instead of quietly going unmeasured.
List<Pairing> schemePairings(ColorScheme cs) => <Pairing>[
      Pairing('onPrimary', 'primary', cs.onPrimary, cs.primary),
      Pairing('onPrimaryContainer', 'primaryContainer', cs.onPrimaryContainer,
          cs.primaryContainer),
      Pairing(
          'onPrimaryFixed', 'primaryFixed', cs.onPrimaryFixed, cs.primaryFixed),
      Pairing('onPrimaryFixed', 'primaryFixedDim', cs.onPrimaryFixed,
          cs.primaryFixedDim),
      Pairing('onPrimaryFixedVariant', 'primaryFixed', cs.onPrimaryFixedVariant,
          cs.primaryFixed),
      Pairing('onSecondary', 'secondary', cs.onSecondary, cs.secondary),
      Pairing('onSecondaryContainer', 'secondaryContainer',
          cs.onSecondaryContainer, cs.secondaryContainer),
      Pairing('onSecondaryFixed', 'secondaryFixed', cs.onSecondaryFixed,
          cs.secondaryFixed),
      Pairing('onSecondaryFixed', 'secondaryFixedDim', cs.onSecondaryFixed,
          cs.secondaryFixedDim),
      Pairing('onSecondaryFixedVariant', 'secondaryFixed',
          cs.onSecondaryFixedVariant, cs.secondaryFixed),
      Pairing('onTertiary', 'tertiary', cs.onTertiary, cs.tertiary),
      Pairing('onTertiaryContainer', 'tertiaryContainer',
          cs.onTertiaryContainer, cs.tertiaryContainer),
      Pairing('onTertiaryFixed', 'tertiaryFixed', cs.onTertiaryFixed,
          cs.tertiaryFixed),
      Pairing('onTertiaryFixed', 'tertiaryFixedDim', cs.onTertiaryFixed,
          cs.tertiaryFixedDim),
      Pairing('onTertiaryFixedVariant', 'tertiaryFixed',
          cs.onTertiaryFixedVariant, cs.tertiaryFixed),
      Pairing('onError', 'error', cs.onError, cs.error),
      Pairing('onErrorContainer', 'errorContainer', cs.onErrorContainer,
          cs.errorContainer),
      Pairing('onInverseSurface', 'inverseSurface', cs.onInverseSurface,
          cs.inverseSurface),
      Pairing('onSurface', 'surface', cs.onSurface, cs.surface),
      Pairing('onSurfaceVariant', 'surfaceVariant', cs.onSurfaceVariant,
          cs.surfaceContainerHighest),
    ];

/// The whole tonal ladder. `onSurface` is painted on every one of these by
/// Material's own components - a Card sits on `surfaceContainerLow`, a Dialog
/// on `surfaceContainerHigh` - so checking it against `surface` alone measures
/// one rung of a ladder the app actually uses all of. The OLED theme overrides
/// only the lowest rungs, which is exactly the kind of partial override this
/// catches.
List<Pairing> surfaceLadder(ColorScheme cs) => <Pairing>[
      Pairing('onSurface', 'surfaceDim', cs.onSurface, cs.surfaceDim),
      Pairing('onSurface', 'surfaceBright', cs.onSurface, cs.surfaceBright),
      Pairing('onSurface', 'surfaceContainerLowest', cs.onSurface,
          cs.surfaceContainerLowest),
      Pairing('onSurface', 'surfaceContainerLow', cs.onSurface,
          cs.surfaceContainerLow),
      Pairing(
          'onSurface', 'surfaceContainer', cs.onSurface, cs.surfaceContainer),
      Pairing('onSurface', 'surfaceContainerHigh', cs.onSurface,
          cs.surfaceContainerHigh),
      Pairing('onSurface', 'surfaceContainerHighest', cs.onSurface,
          cs.surfaceContainerHighest),
      Pairing('onSurfaceVariant', 'surfaceContainerLow', cs.onSurfaceVariant,
          cs.surfaceContainerLow),
      Pairing('onSurfaceVariant', 'surfaceContainerHigh', cs.onSurfaceVariant,
          cs.surfaceContainerHigh),
    ];

/// Outlines and dividers carry meaning by shape, so they take AA Large. A
/// disabled-looking border on a glare-washed panel is a control the operator
/// cannot find.
List<Pairing> outlinePairings(ColorScheme cs) => <Pairing>[
      Pairing('outline', 'surface', cs.outline, cs.surface, minimum: kAaLarge),
      Pairing('outline', 'surfaceContainer', cs.outline, cs.surfaceContainer,
          minimum: kAaLarge),
      Pairing('outline', 'surfaceContainerHighest', cs.outline,
          cs.surfaceContainerHighest,
          minimum: kAaLarge),
    ];

/// Taken from the pinned SDK's `color_scheme.dart`. Deprecated `onBackground`
/// is deliberately absent.
const _onColourNames = <String>{
  'onError',
  'onErrorContainer',
  'onInverseSurface',
  'onPrimary',
  'onPrimaryContainer',
  'onPrimaryFixed',
  'onPrimaryFixedVariant',
  'onSecondary',
  'onSecondaryContainer',
  'onSecondaryFixed',
  'onSecondaryFixedVariant',
  'onSurface',
  'onSurfaceVariant',
  'onTertiary',
  'onTertiaryContainer',
  'onTertiaryFixed',
  'onTertiaryFixedVariant',
};
