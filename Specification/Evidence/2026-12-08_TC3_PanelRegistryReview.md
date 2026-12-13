# TwinCAT HMI panel registry (Core 0.27.0.0): review corrections and gates — 2026-12-08

The owner's review of PR 37 approved the panel registry with four findings. This record
covers the corrections and the gates run on them. It adds to
[2026-12-07_TC3_PanelRegistry.md](2026-12-07_TC3_PanelRegistry.md) and does not
replace it. Reasoning: `FraktalCore/PLC/TwinCAT/IMPLEMENTATION_NOTES.md` section 184,
in the closing paragraph "Review of PR 37". Source: Fraktal-I5.0 branch
`claude/project-thread-tigyp3` at `02d0b71f8`, plus the uncommitted change this
record accompanies. The release is still unreleased, so it stays Core 0.27.0.0 and
Modules 0.18.1.3.

Host and runtime are the same as on 2026-12-07:
- TwinCAT XAE/XAR 3.1.4026.24, TwinCAT OS (x64), XAE through `VisualStudio.DTE.18.0`.
- `UmRT_Default`, AMS Net ID `192.168.1.6.1.1`, ADS port 851, an isolated usermode runtime with no I/O.
- Trial licence `ExpireTime` 2026-12-15T00:00 UTC, read at 2026-12-08 07:46 UTC, before the first activation.
- No physical I/O or machine was involved.

## Corrections

| Finding | Change | Test that fails without it |
|---|---|---|
| A second `SetPanelRegistry` call from the same root counted as a second owner | `M_ClaimOwner(pOwner := THIS)`; the registry remembers the root that won | `The_same_root_claiming_twice_stays_the_owner`: the second claim from the same root returned FALSE and a conflict stood |
| `_M_ValidImage` did not check Address or Port | A row also needs `_M_IsAddress(Address)` and `Port <> 0` | `A_retained_row_with_a_bad_address_or_port_restores_nothing`: a CRC-valid image restored a row on port 0 |
| `PANEL_HEARTBEAT` reset a held import piece and the export cursor | Both resets exempt `PANEL_HEARTBEAT` | `A_panel_heartbeat_does_not_drop_an_export_cursor` (Handover) refused the continuation; the import-pieces test in ConfigSet lost the held piece |
| A boot read the medium could not answer was announced as a failed save | `std.error.storageUnreadable` while `NOT Restored`, as `FB_AccessManager` does | `An_unreadable_table_is_announced_as_unreadable` read `std.error.panelRegistryPersistFailed` |

The "fails without it" column was worked out from the old code paths. The tests were
not run against the old library.

The image test first writes a well-formed image and checks that it restores one row.
This proves the crafted image is valid apart from the field under test, so the two
refusals that follow are not a checksum or format refusal. The unreadable-table test
uses `FB_ProbeFailingMedium`, a test-only `I_PersistMedium` that answers every request
with `Ok = FALSE`.

## Gates

| Gate | Result |
|---|---|
| `plc_lint.py` (modern / `--profile 4024`) | 504 / 504 files clean |
| `python -m unittest discover` (TwinCAT tools) | 84 tests OK, 1 skipped |
| `check_consistency.py --strict` | 0 errors, 0 warnings; the same with `FRAKTAL_CHECK_PROFILE=public` |
| `compatibility.py --check` | 0 errors |
| `export/export.py --worktree --check` | 0 errors |
| `Invoke-TwinCatLibraryInstall.ps1` | Core 0.27.0.0 and Modules 0.18.1.3 reinstalled |
| `Invoke-TwinCatBuild.ps1` | `CheckAllObjects()` TRUE for all 8 solutions, 0 errors, 0 warnings |

| Library file | SHA-256 |
|---|---|
| `Fraktal_Core.library` | `cbc3125d479bf30539d45db0b42d3dd8088fab0d0e575df37d16d763b22682ad` |
| `Fraktal_Modules.library` | `86443bee9883c3cc03edc7b58ad89dc4989b3e20bc09dd72fc4dfcd7eb362b53` |

## TcUnit

Each gate ran `Invoke-TwinCatTcUnitGate.ps1 -StartBootProjectWithAds -TargetNetId
192.168.1.6.1.1 -ExpectedNetId 192.168.1.6.1.1`, and `tcunit_to_junit.py` validated
each run's runner, test count and suite count.

| Gate | Runner | Result | Raw log | JUnit |
|---|---|---|---|---|
| CoreModules | `PRG_TcUnitRunner` | **382/382**, 55 suites | [log](2026-12-08_TC3_PanelRegistryReview_CoreModulesTcUnit.log) `a32badad…8a49` | [xml](2026-12-08_TC3_PanelRegistryReview_CoreModulesJUnit.xml) `c45f02c7…49a7` |
| Starter | `PRG_StarterTestRunner` | **15/15**, 2 suites | [log](2026-12-08_TC3_PanelRegistryReview_StarterTcUnit.log) `e8e6704c…59f6` | [xml](2026-12-08_TC3_PanelRegistryReview_StarterJUnit.xml) `9cfda330…388e` |
| Press | `PRG_PressTestRunner` | **9/9**, 2 suites | [log](2026-12-08_TC3_PanelRegistryReview_PressTcUnit.log) `31f8d201…4b4b` | [xml](2026-12-08_TC3_PanelRegistryReview_PressJUnit.xml) `c15a8ccc…ee6f` |

The CoreModules log records these tests as PASS:
- the three new `PanelRegistryTests`;
- `HandoverTests.A_panel_heartbeat_does_not_drop_an_export_cursor`;
- `ConfigSetTests.A_line_longer_than_a_request_imports_in_pieces`, which now sends a heartbeat between the two pieces.

The image test used the default file medium in the Boot directory under a per-run key,
and deleted both slot files afterwards.

## Final state

After the last gate, the target held the press test boot project in Run mode with the
PLC stopped. The Starter solution was then activated without a restart.
`CurrentProjectInfo.json` names `Starter`, created 2026-12-08T01:56:09 local. The
system was then switched to Config over ADS (port 10000), and a read-back shows
`Config`. No test application is left as the boot project.
