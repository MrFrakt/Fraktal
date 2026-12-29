# TwinCAT starter 0.2.0 runtime gates — 2026-11-21

Follows the [preflight record](2026-11-21_TC3_Starter_020_Preflight.md) on the same
uncommitted source candidate (Fraktal-I5.0 `eb714aefb` plus the working-tree changes),
Core `0.26.11.0`, Modules `0.18.1.0`, starter `0.2.0`. The installed library files
match the preflight hashes (`590ac4f1…`, `62ecbdf2…`).

The owner renewed the `UmRT_Default` trial licence at 17:49 local. The new
`ExpireTime` is 2026-11-29T00:00 UTC. Target: `UmRT_Default`, AMS Net ID
`192.168.1.6.1.1` (read from `TcRegistry.xml`), port 851, XAE/XAR 3.1.4026.24,
TwinCAT OS (x64). Before each activation, every gate checked the named target and
that boot autostart was disabled. It then started the boot project over ADS and
verified the loaded project name over ADS.

| Gate | Runner | Result |
| --- | --- | --- |
| StarterTests | `PRG_StarterTestRunner` | **13/13**, 1 suite: S1–S13 including Hold, manual conflict, Dwell/MoveTimeout and shelving |
| CoreModules (`Tests/FraktalTests.slnx`) | `PRG_TcUnitRunner` | **359/359**, 54 suites |
| Press (`PressTests.slnx`) | `PRG_PressTestRunner` | **9/9**, 2 suites |
| Hand-authoring copy, renamed to `Line` (`MyMachine_PLC`) | `PRG_StarterTestRunner` | **13/13**, 1 suite |
| Hand-authoring copy, first change (`PartPresent`) | `PRG_StarterTestRunner` | **13/13**, 1 suite |

`tcunit_to_junit.py` validated each run against its runner, test count and suite count.
On the first-change run, a console-output truncation on our side ended the gate process
before its `finally`. The PLC was found in Stop. The orphaned hidden XAE (`devenv
-Embedding`, started by that gate) was closed. The `.tsproj` that XAE rewrote in that
gitignored copy was restored from the committed starter file. That incident did not
affect the result, which was read over ADS beforehand.

## Live HMI over direct ADS: blocked by discovery scope

The unmodified starter application was activated and verified running. The live
starter test (`live_starter_test.dart`, starter profile, Flutter 3.47.5, ADS bridge
built from the worktree source) failed at discovery:

> Discovery was truncated after 40000 nodes.

The ADS bridge (`HMI/native/ads/fraktal_ads_bridge.cpp`) expands every `MAIN.*` symbol
and stops at `kMaxLeaves = 40000`. It ignores the `OPC.UA.DA` attributes that TF6100
honours. An uncapped census over ADS, using the same expansion rule, gives:

| Starter | `MAIN.*` leaves | Largest members |
| --- | --- | --- |
| 0.2.0 (this candidate) | 45,812 | `Cell._liveDoc` 16,399 (`DA=0`); `MAIN.Recipe` 16,517 (no `DA` marker) |
| 0.1.0 (`eb714aefb`, Core 0.26.10.0) | 45,805 | same members, same sizes |
| 0.1.0 counted with `DA=1` roots and `DA=0` pruning | 8,073 | — |

The 0.1.0 application, activated on the same runtime, is also reported as truncated
by the current bridge. This finding is therefore not a 0.2.0 regression. It also means
that the 2026-11-11 live ADS pass cannot be reproduced with the bridge built from this
source. That run used a prebuilt bridge from a disposable public copy that no longer
exists. The PLC already marks its publication scope: `MAIN.Cell` carries `DA=1`, and
48 private `Cell` members, `_liveDoc` among them, carry `DA=0`. ADS exposes both
attributes.

The gateway and first-change live walkthroughs were not run. They use the same bridge
and would stop at the same point. The release decision is pending an owner decision on
the discovery fix.

## Final state

PLC application on port 851 in Stop; runtime (port 10000) in Run. No autostart file
exists in the runtime's `Boot` folder. The last activated boot project is the scratch
0.1.0 starter used for the census. Autostart is off, and the next activation replaces
it. No XAE process is left, and the tracked `.tsproj` files are unchanged.

| Local artifact (`artifacts/tc3-020/`) | SHA-256 |
| --- | --- |
| `runtime/starter/StarterTests-2026-11-21_175155.raw.log` | `270bca68a2fb16991b0b3bfe3fe0e04747eaeed67996d0fafef65fb1586c3c44` |
| `runtime/core-modules/FraktalTests-2026-11-21_175330.raw.log` | `952985f8440942a049ec5cd55c309d5df0f5eb7e6f787315c40e0cb427b29ba6` |
| `runtime/press/PressTests-2026-11-21_175458.raw.log` | `4d817019998c6a63e86196e0afb5b1f4a758b457dc48da5b50532534a37f42a2` |
| `runtime/renamed/StarterTests-2026-11-21_175605.raw.log` | `534c283f2830d8b75aa0b17077665bc6cad0bce87182a26e553daea4ac513fb1` |
| `runtime/first-change/StarterTests-2026-11-21_175710.raw.log` | `3600107a5100c8c6238f110e8b7758ddce0925171a9344b91efb068953fcaa77` |
| `live/direct-ads-starter.log` | `643df314bff8ef4abeef2726a50f8d612f132c824f793d5aadc1752fda0e6fab` |
| `live/census-starter020.txt` | `91e1d965153734d32db2144bf8a419bfd0eb03989917f60c09b64e19e20ef0ea` |
| `live/census-starter010.txt` | `cec417841aec163418a45e6e1d0838746803c9aecbca37677afd6dfa83c63907` |
| `ads/Release/fraktal_ads.dll` | `def2f2ccb6f0599d9a08745306036bcb8a6cb61ddb79a9eeedc72fd75d0454de` |

## Addendum: ADS discovery honours the publication markers (same day, owner-approved)

The owner chose to fix the bridge rather than the starter.
`HMI/native/ads/fraktal_ads_bridge.cpp` now discovers the top-level symbols marked
`OPC.UA.DA := '1'` and prunes members marked `DA=0`, the scope TF6100 publishes.
An image with no `DA=1` symbol keeps the earlier `MAIN.*`/`*Fieldbus*` scope. An
explicit path read or write outside the snapshot resolves on demand
(`SYM_INFOBYNAMEEX`), scalars only, within that earlier reach plus the published roots.
This keeps engineering injections such as `MAIN.SimHoldCylinder` reachable, as well
as the `DA=0` `ChannelCount` used by fieldbus pruning. The gateway still writes only
root mailboxes. [OPCUA_TRANSPORT](../OPCUA_TRANSPORT.md) §ADS records the rule. The
bridge built clean with MSVC through the cached CMake configuration.

Checked against the live 0.2.0 starter:

| Check | Result |
| --- | --- |
| Discovery | 8,077 leaves, one root `PLC1/MAIN/Cell`, not truncated (was 45,812 and truncated) |
| `DA=0` pruning against the Beckhoff .NET loader | The 49 `Cell` members the loader reports as `DA=0` are absent; no other member was dropped |
| On-demand paths | `MAIN.SimHoldCylinder`, `MAIN.Hal.ExtendOut`, `Cell.Nameplate.SerialNumber` and `MAIN.Recipe._n` read; the `SimHoldCylinder` write was accepted. A missing symbol, a struct path and `TwinCAT_SystemInfoVarList` were refused, and that write failed as an unknown path |
| Reconnect stress (`live_ads_client_test`, renamed copy) | 6 cycles, a stable 8,690 leaves, 80–94 ms each |

The first live run past discovery exposed a defect in the uncommitted test. During the
injected Hold, Pusher and Cylinder were BUSY, with no fault, and published reason 2003
(`INTERLOCK_DROPPED`), which the mapper renders as `std.reason.2003`. The test had expected
the raw description `std.interlock.areaSafe`. It now expects the catalogue key and
separately reads Pusher's PLC description, `std.interlock.areaSafe`, over ADS.

| Live walkthrough, Flutter 3.47.5 | Result |
| --- | --- |
| Starter profile, direct `ads://` with Hold injection | PASS: 3 modules; Dwell write, read-back and range refusal; manual PUSH held without a fault, outputs withdrawn; RETRACT; unsupported command refused; HOME; 11 AUTO cycles; graceful stop; named chart |
| Starter profile, gateway `ws://127.0.0.1:8099/fraktal` (write root `PLC1/MAIN/Cell`), Hold over direct ADS | PASS, same coverage |
| First-change profile, direct `ads://` | PASS: 4 modules including `PartPresent`; 8,690 leaves |
| First-change profile, gateway | PASS |
| Renamed copy (`MyMachine_PLC`) | One discovered root, `PLC1/MAIN/Line`, with `Pusher`, `Cylinder` and `PartPresent` |

The first activation of the first-change copy started with an empty ADS symbol table
(0 symbols). The event log showed "Persistent data of symbol 'MAIN.Cell' not
restored". The same guarded activation repeated came up normally. That failure is retained.

Offline: `flutter analyze` clean; HMI suite 907 passed, 14 opt-in skips; gateway suite
44 passed; `check_consistency.py --strict` 0/0; lockfiles unchanged.

**Not run:** the press bench over ADS. `PressDemo.tsproj` carries the physical EtherCAT
master `=000+S-A610-A1` with `USE_SIMULATION := FALSE`. Its target is the physical press,
not this runtime. The bridge change also applies there, so `live_ads_repository_test`
(forest, modes, fieldbus tree, mode latency) remains owed on the press bench.

Final state after the addendum: PLC application on port 851 in Stop; runtime in Run.
There is no autostart file, no XAE or gateway process, and the tracked `.tsproj` files
are unchanged. The last activated boot project is the renamed `MyMachine_PLC` copy.

| Local artifact (`artifacts/tc3-020/`) | SHA-256 |
| --- | --- |
| `ads/Release/fraktal_ads.dll` (DA-scoped bridge) | `142e6bc60ba86f4900db4447205d873edf87a39683386d4d34932fd6f236e6bb` |
| `live/direct-ads-starter-2.log` (test defect run) | `96f6a27185f85ff02f424a3aa4fb3007ef1eee0be2c77122a035b4ff0f833311` |
| `live/direct-ads-starter-3.log` | `1bd59515907e6b6daa066cf347ecac5f48fa2e6bd6c4422627034fcb3c996ffd` |
| `live/gateway-starter.log` | `c35880e33ec2807fbee8314697a7f033778f5bc3f0d363af78807a20e9c0f1aa` |
| `live/direct-ads-first-change.log` | `6071c7329942c319ba04227a0ee68d4741710c737d5d0996ed347205038195f7` |
| `live/gateway-first-change.log` | `691a68a47da72b655d6122e1762934f0774c9c7e00728364e169e3313af07b80` |
| `live/reconnect-stress.log` | `f48015351f43f536368e7ef6260a52accea6b399ddfc289519c303c67513d3bd` |
| `live/hmi-suite.log` | `5d178c4629aadb87063aa61dc9ae73faffb814061d212d30ccd31ed460774653` |
| `live/gateway-suite.log` | `1726894d9d845dab0ccf91ed9692e167e7c8e07de3c38b321cb788a6d53cfc07` |

## Addendum: release record and public export (same day)

`compatibility.json` now records `starter-tc3 0.2.0` as qualified, with a 0.2.0
compatibility row. `COMPATIBILITY.md` was regenerated, and `compatibility.py --check`
reported 0 errors, including the library-pin and nameplate cross-checks. Owner decision
D3 is applied: `Examples/CoreDemo/**` left `export/public-manifest.toml`. The public
READMEs no longer list it, and its entry in `Invoke-TwinCatBuild.ps1` is now a
private-home-only block. The worktree export dry run reported 0 errors, 237 warnings
(previously 238) and 108 accepted. In the exported tree, under
`FRAKTAL_CHECK_PROFILE=public`, `plc_lint` was clean in both profiles (456 files). The
tool suite passed 55 tests (1 skip), strict consistency reported 0/0, and the
consistency tests passed 42 (13 skips). The private home passed `plc_lint` in both
profiles (489 files), strict consistency at 0/0, and 23 export tests.
`TWINCAT_XAE_WORKFLOW.md` and Part II still name CoreDemo alongside the private press
bench, as the public tree already does for PressDemo.

Not committed, tagged or exported. The press bench over ADS remains open (see above).
