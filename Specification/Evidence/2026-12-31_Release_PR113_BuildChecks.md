# Release checks for PR 113: builds, compile, TcUnit gates, 0.2.0-alpha comparison — 2026-12-31

Source: Fraktal-I5.0 `4db8bb779266287ad13e29985247fea0d55b4456` (branch
`claude/project-thread-8965tl`), in a separate worktree. Toolchain: Flutter 3.47.5, Dart 3.13.4,
MSVC 14.51.36231, TwinCAT XAE/XAR 3.1.4026.24, XAE through `VisualStudio.DTE.18.0`.

**Not run:** the native HMI and the Android app were not started; the installer was not tested with its window,
HTTPS proxy, firewall or certificate options; the Web HMI was not connected to a PLC.

## TwinCAT compile

`Invoke-TwinCatLibraryInstall.ps1`, then `Invoke-TwinCatBuild.ps1` (Debug, TwinCAT OS (x64)).

- Installed Fraktal_Core 0.29.1.0, SHA-256 `b4926068f8b4595ff9f7936fba38916f88ff6c48bf96b71bda28645b1980aa3c`.
- Installed Fraktal_Modules 0.18.7.0, SHA-256 `5545d052a7b847ce8157b25dd1797fab261a00f849c892b6ba4e1a0d33c98412`.
- 10 of 10 solutions: `CheckAllObjects=True`, 0 errors, 0 warnings. FraktalCore, FraktalModules,
  PressDemo, CoreDemo, Starter, StarterTests, ScrewdriverDemo, ScrewdriverTests, PressTests,
  FraktalTests.

## TcUnit gates

The owner approved the run on 2026-12-31. Runtime: `UmRT_Default` on this PC, local AMS Net ID,
ADS port 851, a usermode runtime with no I/O; trial licence `ExpireTime`
2027-01-05T00:00 UTC. Before each activation the PC, the runtime's own Net ID and the loaded project
were checked; before the first, the loaded project was `Fraktal_Tests` and the PLC was stopped.

`Invoke-TwinCatTcUnitGate.ps1 -StartBootProjectWithAds` with `-TargetNetId` and `-ExpectedNetId` set
to that runtime, then `tcunit_to_junit.py` with the expected runner and counts.

| Gate | Start (UTC) | Runner | Result | Suites | Test time | Raw log SHA-256 |
|---|---|---|---|---|---|---|
| Core/Modules | 19:08:00 | `PRG_TcUnitRunner` | **425/425**, 0 failed | 56 | 8.390 s | `23492c7464bb86bf6b8c166239cade8cb3490e20116598cf78d03c49259d1265` |
| Press | 19:09:13 | `PRG_PressTestRunner` | **9/9**, 0 failed | 2 | 0.014 s | `36b85e78bbc7fa3463a6dd408232a2e34e508d41a0881b175ec48320d6d6048e` |
| Starter | 19:10:12 | `PRG_StarterTestRunner` | **15/15**, 0 failed | 2 | 28.778 s | `8beadc5389426c03b94a81a8fc77b48ebca1c0e6bf21f35d3d06db63ec614c88` |
| Screwdriver | 19:11:14 | `PRG_ScrewdriverTestRunner` | **28/28**, 0 failed | 2 | 12.629 s | `8b61c31c4c24e031f2ee60bad3dfd6fbeda9239b422ff8469a1cfd1fde1b2173` |

Each gate compiled clean first and passed on its first run. Afterwards the runtime is in Run, the
application on port 851 is stopped, `ScrewdriverTests` is loaded, and boot autostart is off. The raw
logs stay on the test PC; they are not in the repository.

## HMI and gateway 0.2.1, trial builds

Trial files only, not release files.

| File | Bytes | SHA-256 |
|---|---|---|
| `FraktalSetup.exe` (unsigned) | 57344000 | `30d576b65ec7f9f01e25bf92829770b8876b0ce59fa24351e72b2b59c85fa675` |
| `app-release.apk` (throwaway signing key) | 92855846 | `617a4e9ff1f27d94c5c06821034f5769b98cf2b45d2b1368660844c8132cf03f` |

- Installer: `dart run tool/build_gateway.dart --clean`. The first run failed, out of compiler
  memory (C1002), while two builds ran in parallel; alone it passed.
- Android: `flutter build apk --release`. A first run with `--no-pub` failed on the test-only
  `integration_test` plugin; the plain command passed.
- Microsoft Defender (signatures 1.469.53.0): no threats in either file.
- Installer sandbox: payload unpacked, not run through the self-extractor; Start Menu, Startup and
  registry paths redirected; tray program replaced by a stub. Silent install of HMI and two gateway
  instances, then an upgrade: exit 0 both times. The installation on the PC was unchanged.
- Web HMI: served by the packaged gateway, opened in Chrome with a new profile and every host except
  127.0.0.1 blocked. The first page drew with text and icons; 15 requests, 0 to other hosts. Control:
  the 0.2.0-alpha page in the same test asked for 3 files from gstatic.com.

**Open before release**

- The APK has `versionCode` 1. The published 0.2.0-alpha has 2 (built with `--build-number 2`), so
  Android refuses 0.2.1 as an update. Build with `--build-number 3` or higher.
- The published 0.2.0-alpha APK is signed with the Android debug key (certificate SHA-256
  `733ab765a945aab07877fd0c4e0910879244d971662e5c92e4ac00f5385be6ea`). With any other key, a user must
  uninstall the old app first. The debug keystore on the build PC holds this same certificate.

## Public 0.2.0-alpha compared with its source

Rebuilt from MrFrakt/Fraktal `452244a4b4158600d523a0de2fedcb8d8ef74365`. The published files were
copies already on this PC; their hashes equal the digests on the GitHub release. The published
installer was unpacked, never run.

- `FraktalSetup-0.2.0-alpha.exe` `456d4fbf8c8ad2429e567b2bc6daca7aeba76138e50d5a46bccc522db5869b25`,
  `fraktal-hmi-android-0.2.0-alpha.apk` `92899326faa4d5958c19e75d8e4b4ee8741534af3842af579b6ef215b3f5ca80`:
  Defender found no threats.
- A rebuild in another folder differed in several files, because the build path is compiled in.
  A rebuild at the original build path gave:

| Result | Files |
|---|---|
| Byte for byte the same | `fraktal_gateway.exe`, `fraktal_host_adapter.exe` (with their `snapshot` section), `data\app.so`, `flutter_windows.dll`, `pdfium.dll`, `caddy.exe` |
| Same after masking PE timestamps, checksum and debug records | `fraktal_gateway_tray.exe`, `fraktal_ads.dll`, `fraktal_opcua.dll`, `fraktal_hmi.exe`, `camera_windows_plugin.dll`, `video_player_win_plugin.dll`, `url_launcher_windows_plugin.dll` |
| Same as the source | install scripts, guides, icon |
| One generated number differs (`serviceWorkerVersion`) | `web\flutter_bootstrap.js`; every other Web HMI file is the same |

- Self-extractor: all code and data sections are the same; only the packed archive and its recorded
  size differ.
- Limits: the rebuild ran on the PC that built the release, with the same Flutter and compiler
  installation, so it cannot show a compromised toolchain on that PC. The APK was scanned, not rebuilt.
