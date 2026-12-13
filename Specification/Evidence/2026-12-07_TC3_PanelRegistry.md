# TwinCAT HMI panel registry (Core 0.27.0.0): row size and gates — 2026-12-07

HMI cluster Release 2, phases P0b (TwinCAT row) and P5.1/P5.2
(`planning/2026-12-07-hmi-cluster/SPEC.md` §3, `IMPLEMENTATION_PLAN.md`; reasoning:
`FraktalCore/PLC/TwinCAT/IMPLEMENTATION_NOTES.md` section 184). Source: Fraktal-I5.0
branch `claude/project-thread-tigyp3` on `main` `2cb12bc6c`, with the uncommitted change
this record accompanies.

Host: the TC3 workstation (Windows 11 26H2), TwinCAT XAE/XAR 3.1.4026.24, TwinCAT OS
(x64), XAE through `VisualStudio.DTE.18.0`. Runtime: `UmRT_Default`, AMS Net ID
`192.168.1.6.1.1`, ADS port 851, isolated usermode runtime with no I/O. Trial licence
`ExpireTime` 2026-12-15T00:00 UTC, read from `TrialLicense.tclrs` at 2026-12-08 03:35 UTC,
before the first activation. No physical I/O or machine was involved.

## Row size (P0b, TwinCAT)

Read over ADS from the symbol table of the loaded `Fraktal_Tests` application
(`TcAdsClient.ReadSymbolInfo`, `ITcAdsSymbol5.Size`), after the Core/Modules run below,
on the instances `PRG_TcUnitRunner.PanelRegistryTests._a` (an `FB_ProbeUnit` root) and
`._reg` (its `FB_PanelRegistry`):

| Symbol | Type | Size |
|---|---|---|
| `_a.Panels.Rows[1]` | `ST_HmiPanel` | **284 B** |
| `_a.Panels.Rows` | `ARRAY [1..8] OF ST_HmiPanel` | 2,272 B (8 × 284, no padding between rows) |
| `_a.Panels` | `ST_HmiPanels` (`OwnerPath` STRING(80), `Count`, `Generation`, `Rows`) | **2,360 B** |
| `_reg._image` | `ST_HmiPanelImageV1` (retained image document) | 2,292 B |
| `_reg` | `FB_PanelRegistry` | 9,016 B |
| `_a.Access.Policy` | `ST_AccessPolicy` | 52 B |

Leaves of one row as published: `PanelId` STRING(36) 37 B, `Name` STRING(32) 33 B,
`Address`, `PeerKey`, `ContentHash` STRING(64) 65 B each, `Port` UINT 2 B, `Flags`
DWORD 4 B, `LastSeen` DT 4 B, `TimeSynchronized` BOOL 1 B, `KeyChanged` DT 4 B:
**10 leaves per row**, 83 for the published table with 8 rows (80 + `OwnerPath`,
`Count`, `Generation`). The offline estimate in `P0B_SPIKES.md` §f (284 B, 10 leaves)
holds exactly.

**`ACCESS_POLICY` reuse leaves `Policy` untouched.** The registry adds no gated action:
`E_GatedAction.TcDUT` and `ST_AccessPolicy.TcDUT` have no diff against `main`
`2cb12bc6c`, and `FB_AccessManager.TcPOU` is unchanged. The persistent `Policy` measured
52 B on the new Core; with its type unchanged TwinCAT keeps the retained value across a
download (no reinitialization). The level is checked with the existing
`Access.Permits(E_GatedAction.ACCESS_POLICY)`.

## Source gates

| Gate | Result |
|---|---|
| `plc_lint.py` (modern / `--profile 4024`) | 503 files clean / 503 files clean |
| `check_consistency.py --strict` | 0 errors, 0 warnings (also `FRAKTAL_CHECK_PROFILE=public`) |
| `compatibility.py --check` | 0 errors after the repin below |

## Library install and object check

`Invoke-TwinCatLibraryInstall.ps1` saved and installed Core, then Modules:
`Fraktal_Core` 0.27.0.0 and `Fraktal_Modules` 0.18.1.3.

| Library file (last install) | SHA-256 |
|---|---|
| `Fraktal_Core.library` | `80efd9d408273bdbe7f291b7d913fb376f3effc3055c3a82edf4a106adbfa96f` |
| `Fraktal_Modules.library` | `b48c35c47149dfe538530c7c8dc32ac46669971c361146900ecbb5b10ae0369e` |

`Invoke-TwinCatBuild.ps1` (`CheckAllObjects()` in isolated hidden XAE): **TRUE for all
8 solutions** (FraktalCore, FraktalModules, PressDemo, CoreDemo, Starter, StarterTests,
PressTests, FraktalTests), 0 compile errors or warnings. The three test solutions each
list one Error List row, XAE's "Unknown TMC file version found - ignoring the file",
which is not a compiler message.

## TcUnit

`Invoke-TwinCatTcUnitGate.ps1 -StartBootProjectWithAds -TargetNetId 192.168.1.6.1.1
-ExpectedNetId 192.168.1.6.1.1`: each gate checked the target and that boot autostart was
off, activated, started the boot project over ADS, read results over ADS and restored
the `.tsproj`. `tcunit_to_junit.py` validated each run against runner, test count and
suite count.

| Gate | Solution | Runner | Result | Raw log | JUnit |
|---|---|---|---|---|---|
| CoreModules | `Tests/FraktalTests.slnx` | `PRG_TcUnitRunner` | **378/378**, 55 suites | [log](2026-12-07_TC3_PanelRegistry_CoreModulesTcUnit.log) `888d0efd…bfad2` | [xml](2026-12-07_TC3_PanelRegistry_CoreModulesJUnit.xml) `ad056b19…6a05` |
| Starter | `Starter/StarterTests.slnx` | `PRG_StarterTestRunner` | **15/15**, 2 suites | [log](2026-12-07_TC3_PanelRegistry_StarterTcUnit.log) `c8f195ab…472f` | [xml](2026-12-07_TC3_PanelRegistry_StarterJUnit.xml) `ab4c5f8c…808c` |
| Press | `Examples/PressDemo/PressTests.slnx` | `PRG_PressTestRunner` | **9/9**, 2 suites | [log](2026-12-07_TC3_PanelRegistry_PressTcUnit.log) `0195b654…c01e` | [xml](2026-12-07_TC3_PanelRegistry_PressJUnit.xml) `b90232ad…a6f2` |

The first CoreModules run (21:35 local) was **375/378**: three `PanelRegistryTests`
failed because the owner published its table before handling the mailbox, so a row
appeared under the owner one scan after the answer (`one row on the owner`, `the new
key is published`, `the table is full`). `_M_PanelCyclic` now runs after
`_M_HandleHmiRequest`; Core was reinstalled under the same version and the run above
(21:38) is the result. The CoreModules log carries the twelve new tests by name, all
PASS: `Register_needs_the_policy_level_and_publishes_under_every_root`,
`A_malformed_argument_is_refused_not_cut`,
`A_heartbeat_changes_only_the_advisory_fields_and_is_not_audited`,
`A_key_change_is_refused_without_the_level`, `A_full_table_refuses_another_panel`,
`Remove_needs_the_level`, `A_stale_row_stays_until_someone_with_the_level_removes_it`,
`A_static_row_is_untouched_by_a_heartbeat`, `A_request_to_another_root_is_refused`,
`A_heartbeat_does_not_extend_the_session`, `The_table_survives_a_restart` and
`A_corrupt_table_is_announced_once_and_replaced`. The two retention tests used the
default file medium in the runtime's Boot directory under per-run keys and deleted
their files.

## Final state

After the last gate the runtime was switched to Config over ADS (port 10000). The Starter
solution was then activated without a restart, so the boot project is the starter
application again (`CurrentProjectInfo.json`: `Starter`, 21:43 local), as before the
gates; no test application is left as the boot project. `Specification/compatibility.json`
pins starter-tc3 0.2.2 to Core 0.27.0.0 / Modules 0.18.1.3, and `COMPATIBILITY.md` was
regenerated.
