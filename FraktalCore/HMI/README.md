# fraktal-hmi — Generic Operator HMI (Flutter, Material 3)

Implements [the HMI contract](../../Specification/HMI_CONTRACT.md) (Core §3.13):
the client is **generic** — it walks the module forest and renders it; a station
adds zero HMI code. The UI binds only `PlcRepository`
(`lib/data/plc_repository.dart`); `SimRepository` is the built-in demo, and the
transports are swap-in adapters behind the same interface.

This page is for developing the HMI. What it does and how to operate, configure
and customize it is in the [HMI guides](../../Specification/Guides/HMI/WHAT_THE_HMI_DOES.md);
which transport each platform uses is in
[platform routing](../../Specification/OPCUA_TRANSPORT.md#platform-routing).

## Platforms

One codebase for **Windows, Linux, Android, iOS, Web**. Platform folders for all
five are generated; **linux**, **android** and **ios** have not been built yet:
follow [the Linux and mobile targets checklist](../../Specification/Guides/HMI_LINUX_AND_MOBILE_TARGETS.md)
(application ID, prerequisites and the acceptance checklist) before the first
device install.

```
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter run -d windows|linux|<device>|chrome
```

Use the pinned SDK in [the requirements](../../Specification/COMPATIBILITY.md#requirements).
`pubspec.lock` pins packages Flutter ships by SDK version, so a plain
`flutter pub get` on another SDK silently re-resolves and rewrites the lockfile;
`--enforce-lockfile` fails loudly instead.

The UI remains repository-driven and dependency-light. Flutter's SDK
localization delegates provide locale-aware widgets; `file_picker` supplies
cross-platform CSV/PDF open/save dialogs, `pdfrx` the embedded PDF viewer, the
Flutter-published `cupertino_icons` asset completes its platform controls, and
the Dart-team `ffi` package carries the native transports. Field notes add the
pure-Dart `image` encoder and the dart.dev `web` package for the browser media
store, and capture and play photos and video with the flutter.dev `camera`,
`camera_windows` and `video_player` packages plus `video_player_win` on Windows
(pinned to exactly 3.3.2; see
`planning/2026-12-07-hmi-cluster/P0A_DEPENDENCY_REVIEW.md`). Linux has no capture
or playback package in Release 1. Versions are pinned
in `pubspec.lock`; `analysis_options.yaml` is self-contained. Do not add a
package without a spec-backed need and a cross-platform review.

- **Windows** builds need Visual Studio's *Desktop development with C++*
  workload, and Windows Developer Mode because Flutter creates plugin symlinks
  (`Settings > System > For developers`).
- **Web** reaches a PLC only through the Fraktal gateway in [`gateway/`](gateway/);
  its CLI is in the [gateway reference](gateway/DEPLOYMENT.md) and its
  installation in the
  [Web HMI gateway deployment guide](../../Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md).

## The integrated demo

Choosing **Built-in simulation** in the connection wizard runs `SimRepository`:
a simulated controller with three roots (`StationA`, `ConveyorB`, `PackerC`,
with a Unit inside a Unit) whose plant exercises every surface the HMI renders.
Every chain runs on one engine (`lib/data/sim_sequence.dart`), and `SimTour`
scripts a 150 s loop of faults, decisions, muting and recovery.

- Demo logins: `op1/1111`, `tech1/4711`, `eng1/9999`, `admin1/2468`. The PLC
  policy starts fully open.
- The demo is a commissioning build: it declares its simulation and
  output-forcing gates. `SimRepository(commissioning: false)` is a
  production-like build.

### Seeing the HMI without a display

`flutter test tool/screenshots/capture_test.dart` renders a screenshot catalog
from the demo into `doc/screenshots/` (PNG, the screen as text, and
`manifest.json`); `FRAKTAL_HMI_SCRIPT=<json> flutter test tool/screenshots/script_test.dart`
drives any state you describe. Neither runs in the normal suite. See
[`tool/screenshots/README.md`](tool/screenshots/README.md).

## Honest status

Verified against Flutter 3.47.5 (2026-09-28 — the pinned SDK; `pubspec.lock` cannot
resolve on an older one): `flutter analyze` clean, **591 tests passing** with 12
intentional live-environment skips (`flutter test`),
and `flutter build web` succeeds. The suite is offline by design — SimRepository and
fakes, no PLC, no ADS, no network; anything needing hardware lives in `tool/probe_*.dart`
and is deliberately not run. `tool/screenshots/*_test.dart` render the demo to
PNG and are also not part of the suite (run them by path).

What is not built yet is tracked in the contract's
[known deferred](../../Specification/HMI_CONTRACT.md#known-deferred-tracked)
list, and how each binding bounds published arrays in
[array bounds across bindings](../../Specification/HMI_CONTRACT.md#array-bounds-across-bindings-d2-canonical-unification).

## Rules for changing the HMI

### Enum ordinals are the PLC contract

Enum **ordinals in `lib/domain/types.dart` are the PLC contract**: they must
match the Core DUTs (`E_Mode`, `E_ExecState`, `E_NodeState`, `E_ChannelDir`,
`E_ChannelKind`, `E_GatedAction`, …). `plc_lint` rule E1 checks that parity on
every commit; verify them first when changing either side.

### Connection startup

The operator shell is fail-closed behind `ConnectionBootstrap`
([contract](../../Specification/HMI_CONTRACT.md#connection-bootstrap-fail-closed)).
Never bypass it or queue writes across a reconnect. Startup logs each stage to
the Flutter debug console with the `[Fraktal/Connection]` prefix: settings load,
endpoint and transport, TCP preflight, repository creation, subscription state
and link-state transitions. A successful ping is not sufficient.

Credential material for native `wss://` (device mTLS certificate/key, plant Web
CA, bearer token) comes only from the protected `FRAKTAL_WSS_*` /
`FRAKTAL_GATEWAY_BEARER_TOKEN` process environment and is never persisted in
connection settings.

### Themes

Settings → Appearance and the setup wizard share one picker. Theme indices in
`kThemes` are persisted, so a new theme is **appended**, never inserted;
`FraktalThemeSpec.group` derives its picker group from the surface finish and
optional `FraktalChromeTheme`, and only the display order changes.

`FraktalSurfaceTheme` is a Flutter `ThemeExtension`; `FraktalCard` and
`FraktalBackdrop` apply it across setup, standard facets and custom module cards.
Material retains input, focus, hover, disabled-state and touch-size behavior.
Glass blur is clipped to each panel, backgrounds are static, and the platform's
reduced-animation preference substitutes opaque panels without blur. These
treatments use Flutter SDK primitives and add no package dependencies.
Add future material tokens in `ui/app_theme.dart`, use `FraktalCard` for panels,
and extend `test/theme_material_test.dart` plus the contrast gates below.

### Status colours and contrast

The §8.1 status semantics are fixed across all selectable themes (READY/BUSY/DONE/
ERROR/ABORTED, HIGH/MEDIUM/LOW) — but the **shade** is not, because the same
colour is not legible on a light card and a dark one. Each semantic therefore
has three forms in `ui/app_theme.dart`:

| Use | API | Held to |
|-----|-----|---------|
| Glyph — dot, icon, border | `stateColor` · `severityColor` · `okColor` / `warningColor` / `infoColor` | 3:1 (WCAG non-text) |
| Sentence — banner, message | `severityTextColor` | 4.5:1 |
| Filled area under white text | `kOkFill` / `kWarningFill` / `kInfoFill`, `timeClassColor` | white-on-fill |

Getting this wrong is invisible in review and obvious on a panel: the single
light-card constants used before measured ~2:1 as a dot on a dark card, so the
module header's state indicator, the tree dots and the link/release icons simply
were not there. Two more rules follow from the same failure — never write a bare
`TextStyle(fontSize: …)` (it carries no colour and inherits whatever ambient
`DefaultTextStyle` applies), and any widget painting a `*Container` role or a
fixed fill must pair it with `foregroundOn` / `onContainer`.

`test/theme_contrast_test.dart` measures the palette against the **tinted**
surface each indicator is drawn on. `test/rendered_contrast_test.dart` goes
further and is the one that catches real defects: it boots the whole shell in
every theme and checks each glyph the app actually paints against the fill it
actually lands on. A correct palette is not enough — a widget can paint one of
those fills and still forget to pair its foreground with it, which is exactly
how the Modules/Fieldbus selector, the tree's expand chevron and the machine's
STOP button each went invisible. Extend these rather than eyeballing a
screenshot.

### Typed facets

All facet and view data is defined in `lib/domain/types.dart` as optional
classes; a facet card appears only when its data is present, and the demo
populates representative values so every widget is exercisable.
