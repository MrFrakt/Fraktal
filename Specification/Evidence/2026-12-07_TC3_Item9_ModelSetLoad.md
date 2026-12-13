# TwinCAT item 9 (model-set load): gates — 2026-12-07

Item 9 of the AB census, shared with TwinCAT: loading a configuration set for a model
(design and review: `planning/2026-11-27-item9/HANDOVER_ITEM9_TWINCAT.md`;
reasoning: `FraktalCore/PLC/TwinCAT/IMPLEMENTATION_NOTES.md` section 183). The reviewed
patch `planning/2026-11-27-item9/item9-model-set-load.patch` (SHA-256 `5cc7ecb1…ed3a`,
22 files, +734/−56) was applied with `git apply` to Fraktal-I5.0 `eaf3603ec` (`main` at
`5ebf72097` plus one planning commit). `git apply --check` was clean; no 3-way merge or
hand edit was needed.

Host: the TC3 workstation (Windows 11 26H2), TwinCAT XAE/XAR 3.1.4026.24, TwinCAT OS
(x64), XAE through `VisualStudio.DTE.18.0`. Runtime: `UmRT_Default`, AMS Net ID
`192.168.1.6.1.1` (read from `TcRegistry.xml`), ADS port 851. Trial licence
`ExpireTime` 2026-12-15T00:00 UTC, checked before activation.

The usual isolated TcUnit VM (`192.168.132.128.1.1`, recorded as `TargetNetId` in
`FraktalTests.tsproj` and `PressTests.tsproj`) did not answer on 2026-12-07, so all three
gates ran on `UmRT_Default` with `-TargetNetId 192.168.1.6.1.1 -ExpectedNetId
192.168.1.6.1.1`. The gate script snapshots and restores each `.tsproj`, so no
`TargetNetId` changed in source. The owner allowed TcUnit on this runtime on 2026-10-06.

## Source gates

| Gate | Result |
|---|---|
| `plc_lint.py` (modern / `--profile 4024`) | 498 files clean / 498 files clean |
| TwinCAT tools unittest | 84 tests OK (1 skipped) |
| `check_consistency.py --strict` | 0 errors, 0 warnings |
| `check_tia_contracts.py` | clean (31 records, 22 enums) |
| `check_ab_spec.py`, `check_ab_contracts.py` | clean |
| `tia_lint.py` | 0 findings |
| TIA generator `--verify` / examples `--verify` | 24 verified sources / exit 0 |
| Siemens tools unittest | 329 tests OK |
| `compatibility.py --check` | 2 expected starter-tc3 pin errors until the repin below, then 0 errors |

## Library install and object check

`Invoke-TwinCatLibraryInstall.ps1` saved and installed Core, then Modules. The local
repository then held `Fraktal_Core` 0.26.13.0 (2026-12-07T19:00:02) and
`Fraktal_Modules` 0.18.1.2 (2026-12-07T19:00:35).

| Library file | SHA-256 |
|---|---|
| `Fraktal_Core.library` | `28174f1c634ed22204c6a4c68e58bacb088db85f1ceb73559b8ab6c81f43b50d` |
| `Fraktal_Modules.library` | `c007c398a8251a6e125da51493d33fdd3e3b1c1f38db5a355109fc75d6d08957` |

`Invoke-TwinCatBuild.ps1` (`CheckAllObjects()` in isolated hidden XAE): **TRUE for all
8 solutions** (FraktalCore, FraktalModules, PressDemo, CoreDemo, Starter, StarterTests,
PressTests, FraktalTests).

## TcUnit

Each gate checked the target and that boot autostart was off, activated, started the
boot project over ADS (`-StartBootProjectWithAds`), read results over ADS and restored
the `.tsproj`. `tcunit_to_junit.py` validated each run against runner, test count and
suite count.

| Gate | Solution | Runner | Result | Raw log | JUnit |
|---|---|---|---|---|---|
| Starter | `Starter/StarterTests.slnx` | `PRG_StarterTestRunner` | **15/15**, 2 suites | [log](2026-12-07_TC3_Item9_StarterTcUnit.log) `04466ca8…1d30` | [xml](2026-12-07_TC3_Item9_StarterJUnit.xml) `5d153264…990b` |
| CoreModules | `Tests/FraktalTests.slnx` | `PRG_TcUnitRunner` | **366/366**, 54 suites | [log](2026-12-07_TC3_Item9_CoreModulesTcUnit.log) `6414da90…23b0` | [xml](2026-12-07_TC3_Item9_CoreModulesJUnit.xml) `e263e13e…18d9` |
| Press | `Examples/PressDemo/PressTests.slnx` | `PRG_PressTestRunner` | **9/9**, 2 suites | [log](2026-12-07_TC3_Item9_PressTcUnit.log) `40e8ce10…c01f` | [xml](2026-12-07_TC3_Item9_PressJUnit.xml) `137568f2…7989` |

The CoreModules log carries the item 9 tests by name, all PASS, among them
`ModelDataTests.Another_models_set_is_staged_into_its_record_only`,
`The_running_models_set_is_applied_through_a_changeover`,
`A_model_set_with_a_station_value_is_refused_by_name`,
`A_running_models_set_the_root_cannot_activate_changes_nothing`,
`A_childs_recipe_value_stays_out_of_a_model_set` and
`ConfigSetTests.A_model_set_for_a_model_not_offered_is_refused`.

## Final state

After the last gate the runtime was switched to Config over ADS (port 10000,
`Run` → `Config`). Its boot project is the last gate's (`PressTests`, autostart off);
before the gates it was the starter application. `Specification/compatibility.json`
now pins starter-tc3 0.2.2 to Core 0.26.13.0 / Modules 0.18.1.2, and
`COMPATIBILITY.md` was regenerated.
