# TIA starter: Cell → Pusher → Cylinder (0.3.0)

Copy this project when starting a new Fraktal station on a Siemens S7-1500 in TIA Portal. It contains one project-owned Unit, one project-owned equipment module and one library control module:

```text
Cell                         FB_CellUnit      project-owned Unit: modes, HOME and AUTO chains, nameplate
└─ Pusher                    FB_PusherEM      project-owned EM: PUSH = extend, dwell, retract; RETRACT
   └─ Cylinder               FB_CylinderCM    library CM: double-acting cylinder, one HAL record
```

Everything here is SCL source you import, read and edit in TIA Portal, except the GRAPH and LAD renditions of the AUTO chain, which are SimaticML blocks. Nothing is generated for your station: the shared behaviour comes from the Fraktal runtime library, and your blocks call it. Import the **0.2.0 runtime source candidate** with the project sources to build this version.

| Profile | Value |
|---|---|
| Engineering | TIA Portal V20 |
| Target | S7-1500, qualified on a simulated CPU 1516-3 PN/DP V3.0 (S7-PLCSIM Advanced, Softbus) with one DI 16x24VDC BA and one DQ 16x24VDC/0.5A BA module |
| Runtime library | `../Library/RuntimeCandidate/src`, imported as sources |
| Task | `Main` (OB1, program cycle) |

## What is in the folder

| Path | Contents | Edit point |
|---|---|---|
| `src/System/40_Main.scl` | Composition root: boot services, the `USE_SIMULATION` build constant, the simulation gate, simulation or real I/O, scan order. | `USE_SIMULATION`, direction permits, the order of calls. |
| `src/System/30_Commissioning.db` | Where the first users get their PINs, typed online ([Log in](#log-in)). No PIN is in the program. | Keep the start values empty. |
| `src/System/30_Station.db` | The cylinder's HAL record, the simulation-only `SimFeedbackBlocked` and `SimHoldCylinder` flags and the functional `Abort` input. Nothing here is published to the HMI. | Add your station's HAL records. |
| `src/System/25_F_StarterIo.scl` | The only block that touches the process tags: inputs before the Cell, outputs after it, outputs held FALSE in simulation. | Map your terminals. |
| `src/System/StarterIO.xml` | The PLC tag table `StarterIO`: four Bool tags on the first channels of the DI and DQ modules. In simulation nothing is wired to them and the outputs stay FALSE. | Your terminals. |
| `src/System/26_FB_CylinderSim.scl`, `32_Sim.db` | Simulated cylinder, 500 ms travel. | — |
| `src/Cell/29_FB_CellUnit.scl`, `31_Cell.db` (in `System`) | The Unit. The four `FRK_UnitFrame...` calls carry the shared Unit lifecycle; between them it sets the AUTO start release, runs the chains, publishes `Homed` and makes its configuration field call. | Modes, start release, chains, nameplate, configuration fields. |
| `src/Cell/28_CellChains.scl` | `FB_CellHome` (retract) and `FB_CellAuto` (await retracted, PUSH, loop; Stop at the end of a cycle) on the shared sequence services, and `F_CellAutoCycleEnd`, the cycle-end decision every AUTO rendition calls. | Steps of your own mode chains. |
| `src/Cell/28_10_FB_GRAPH_CellAuto.xml`, `28_20_FB_CellAutoGraph.scl`, `src/System/30_CellAutoChart.db` | The AUTO chain as an S7-GRAPH chart, the block that runs it, and the chart's instance DB. A GRAPH block cannot be a multi-instance, so `Main` passes the DB to the Cell as `AutoChart`. | Steps in the GRAPH editor. |
| `src/Cell/28_30_FB_LD_CellAuto.xml` | The AUTO chain in ladder: one network per call, each gated by the step captured once per scan. | Networks in the LAD editor. |
| `src/Cell/Pusher/27_FB_PusherEM.scl` | The EM: bounded PUSH/RETRACT dispatch, its command catalog, its `Dwell` configuration field. | Commands and their steps. |
| `src/Cell/24_*`, `src/Cell/Pusher/23_*` | The four data contracts of each module: `ParCfg` (configuration), `ParCmd`, `OutCmd`, `OutImm`. `SchemaVersion` is the first member of every `ParCfg`. | Members, then the field calls that register them. |
| `tests/33_GDB_StarterTest.db`, `tests/34_F_StarterTests.scl` | Native S1–S9 assertions. Not part of the machine program. | — |

The folders are for people; the numeric file-name prefixes give the order in which TIA Portal must generate the blocks.

## Install and prerequisites

You need TIA Portal V20 and, for a simulated target, S7-PLCSIM Advanced. Keep your project outside this repository. The Fraktal/TIA runtime library is not installed separately: its sources in `Library/RuntimeCandidate/src` are imported in step 6 of the build. To connect the HMI you also need the generic Windows HMI; its platforms and build are described in the [HMI README](../../../HMI/README.md#platforms).

## Build it in TIA Portal

Every step happens in TIA Portal's project view. The same procedure with a screenshot for every action is the [illustrated TIA chapter](../../../../Specification/Guides/Tutorials/B/Siemens/STARTER.md).


1. **Create the project and the CPU.** *Project → New*, give the project your machine's name. In the project tree, *Add new device → Controllers → SIMATIC S7-1500 → CPU → CPU 1516-3 PN/DP* (`6ES7 516-3AP03-0AB0`), version **V3.0**: Portal proposes V4.0, change it (another S7-1500 CPU at firmware V3.0 or later should work but is not yet qualified).
2. **Set the access level.** Adding the CPU opens the *PLC security settings* wizard: untick protection of confidential PLC configuration data, keep *Only allow secure PG/PC and HMI communication*, and change *Access level without password* from its default *No access (complete protection)* to **Full access (no protection)**. Check it afterwards under CPU → *Properties → General → Protection & Security → Access control*. A higher level without a password stops the hardware compile with an error. Choose a protection level and passwords before connecting a real machine.
3. **Allow simulation.** Right-click the project (top node) → *Properties → Protection*, tick **Support simulation during block compilation**. PLCSIM Advanced refuses a download without it.
4. **Set the CPU address and add the I/O modules.** CPU → *Properties → PROFINET interface [X1] → Ethernet addresses*: the address your PLCSIM instance uses (the qualified bench uses `192.168.252.1/24`). In the device view, drag from the hardware catalog into the rack beside the CPU: *DI → DI 16x24VDC BA* (`6ES7 521-1BH10-0AA0`, V1.0) into slot 2 and *DQ → DQ 16x24VDC/0.5A BA* (`6ES7 522-1BH10-0AA0`, V1.0) into slot 3. Select each article first and set its version under *Information* at the bottom of the catalog, which also shows the full article number; the catalog proposes V1.1. Keep their default addresses, `I0.0` and `Q0.0`. Use your own modules on a real machine and move the tags with them.
5. **Create the tag table.** CPU → *PLC tags → Add new tag table*; any name will do (`StarterIO` here). Enter each cell and press Enter:

   | Name | Data type | Address |
   |---|---|---|
   | `_CylinderExtended` | Bool | `%I0.0` |
   | `_CylinderRetracted` | Bool | `%I0.1` |
   | `_CylinderExtend` | Bool | `%Q0.0` |
   | `_CylinderRetract` | Bool | `%Q0.1` |

   `src/System/StarterIO.xml` holds the same table for scripted imports through TIA Openness. Without the modules of step 4, the compile warns that inputs or outputs do not exist in the configured hardware.
6. **Import the runtime library.** CPU → *External source files → Add new external file*, open the folder `Library/RuntimeCandidate/src` and select all source files (if the dialog lists only some file types, switch its filter so `.udt`, `.db` and `.scl` all show). Generate the blocks in two batches, each time selecting the files in the project tree and choosing right-click → **Generate blocks from source**: first everything starting `00_` to `08_` (types and data blocks), then everything starting `10_` to `22_` (functions and function blocks). The second batch reports errors on its first pass, because its blocks call blocks later in the same batch: generate the same selection once more and it ends with 0 errors. If Portal reports a missing type or block in any batch, generate that batch again.
7. **Import the starter.** Add every `.udt`, `.scl` and `.db` file from `Starter/src/System`, `Starter/src/Cell` and `Starter/src/Cell/Pusher` (20 files; leave out the `.xml` files; in `Cell`, select the files with Shift+click, because Ctrl+A also selects the `Pusher` folder and *Open* then opens that folder) and generate them in file-name order: `23_` and `24_` (types), `25_` to `28_CellChains` (functions and blocks). Then import the two SimaticML blocks `28_10_FB_GRAPH_CellAuto.xml` and `28_30_FB_LD_CellAuto.xml`: *External source files* does not take them. The qualification imported them through TIA Openness; from the editor, the *Version control interface* imports a block when you add a workspace on the folder that holds the file and drag the file onto *Program blocks* (both the GRAPH and the LAD block were imported this way on 6 December 2026). TIA Portal creates a `.vci` folder in the workspace folder (`src\Cell`); do not commit it. Then generate `28_20_FB_CellAutoGraph.scl` and `29_FB_CellUnit.scl`, the data blocks `30_` to `32_`, and `40_Main`, which replaces the empty OB1 of a new project; confirm the overwrite. Check that *Program blocks* now holds `FB_CellUnit`, `FB_PusherEM`, `FB_CellHome`, `FB_CellAuto`, `FB_GRAPH_CellAuto`, `FB_CellAutoGraph`, `FB_LD_CellAuto`, `F_StarterIo`, `FB_CylinderSim`, `Commissioning`, `Station`, `Cell`, `CellAutoChart` and `Sim`.
8. **Compile.** CPU → right-click → *Compile → Software (rebuild all)*, not *Software (only changes)*; then *Hardware (rebuild all)*. Expect **0 errors and 0 warnings** in software. With full access the hardware compile warns that the CPU has no protection level and its display no password.

## Download to a simulated CPU

Start a PLCSIM Advanced instance: in its Control Panel keep *Online Access* on **PLCSIM** (Softbus, reachable from TIA Portal only), enter an instance name under *Start Simulated PLC Instance*, keep *PLC family* S7-1500 and click *Start*. A new instance takes its IP address from the first download; an instance that already runs must be the one at the CPU address you set in step 4 of the build. Then CPU → right-click → *Download to device → Hardware and software (only changes)*. Set *Type of PG/PC interface* to **PN/IE**, *PG/PC interface* to **PLCSIM**, never a network card, and *Connection to interface/subnet* to **Direct at slot '1 X1'**: a physical adapter reaches whatever real controller answers at that address. *Start search* must list exactly one device, at that address (a new instance shows none yet). On the first connection Portal says the device *might not be a trustworthy device* because it uses a self-signed certificate: choose *Connect* only after that one-device check. If the instance still holds another project's program, Portal offers a software synchronization; *Continue without synchronization* replaces it. In the load preview choose **Stop all**, then *Start module* in the load results. Never download to a controller you have not identified.

`USE_SIMULATION` is `TRUE`, so the simulator drives the cylinder's feedback and the outputs are held FALSE. Selecting real I/O is a source edit of the constant plus your hardware configuration, tag addresses and safety commissioning; [Deploy to a real CPU](../../../../Specification/Guides/TIA_FIRST_DEPLOYMENT.md) (draft) lists the checks.

**A first look without the HMI.** Add a watch table with `"Cell".ModeActivePublished` (1 = MANUAL), `"Cell".Status.State`, `"Cell".Pusher.Status.State` and `"Cell".Pusher.Cylinder.Status.State` (0 = READY), `"Cell".OutImm.Homed`, `"Cell".AlarmLog.NActive` (1: the simulation notice), and `"Cell".Nameplate.SerialNumber` and `"Cell".Nameplate.SoftwareVersion` with display format *String*. They read `SN-0001` and `starter-tia-v0.3.0`; another version means the CPU runs a different program. After a start no coil is energized until the first move; the cylinder reads retracted from its feedback. To issue a manual PUSH from the table, write `"Cell".HmiRequest.Kind` = `11`, `IntValue` = `1`, `TargetPath` = `WSTRING#'Cell.Pusher'` and a new `Sequence` number together with *Modify now*; `"Cell".Pusher.OutCmd.Confirmed` turns TRUE when it completes. Untick the modify values afterwards so they cannot write again.

## Connect the generic HMI

The Windows HMI reaches the CPU directly over its web server (`s7web://`, no gateway). The CPU must be reachable over Ethernet. TIA Portal downloads to PLCSIM Advanced over PLCSIM (Softbus), which only TIA Portal can reach; for the HMI, run the instance on its virtual Ethernet adapter (TCP/IP), kept on an isolated network. The [illustrated HMI chapter](../../../../Specification/Guides/Tutorials/B/Siemens/STARTER_HMI.md) shows the connection and a first session step by step.

1. Go offline first: the web server settings are read-only while TIA Portal is online. CPU → *Properties → Web server*: tick **Activate web server on this module**. Portal enables it on *PROFINET interface_1 [X1]* by itself; check that under *Overview of interfaces*.
2. *Web server → User management*: add a user; in its *Access level* list, under *Tag access*, tick **Read tags** and **Write tags**, then set its password in the *Password* cell. Keep the password out of the project folder you share.
3. *Web server → Security*: check the server certificate; Portal creates one when the web server is activated. Compile the hardware and download.
4. Read the certificate's SHA-256 fingerprint, for example from your browser's certificate view of `https://<cpu>`.
5. In the HMI's connection wizard enter `s7web://<cpu>?pin=<fingerprint>` and the web user's login.

The HMI then shows `Cell` with its Pusher and cylinder, the simulation strip, the manual commands, the modes and the step chart, and its nameplate shows software version `starter-tia-v0.3.0`. Writing configuration values needs the Unit idle.

**First check.** With the Unit idle in MANUAL, set the Pusher's `Dwell` to 400 ms and check that the HMI reads 400 ms back. Then run HOME, select AUTO, Start, let a few cycles complete and Stop: the Cell's GoodCount equals its completed AUTO cycles (`OutCmd.CycleCount`).

## Log in

The program contains no user and no PIN. Go online, open the data block `Commissioning`, and set `OperatorPin`, `TechnicianPin` or `AdminPin` to a PIN of 1 to 32 characters with *Modify*. The CPU takes it in the same scan, clears the entry, and registers the user `operator`, `tech` or `admin` with a salted hash of the PIN; `Result` shows `1`, or `-1` when it refused the entry. The users survive a restart. Typing a new PIN for a user replaces the old one and ends the current session. Then log in from the HMI with that user and PIN.

A PIN typed online is visible on your screen and may stay in a watch table: use the data block, not a saved table, and only over a connection you trust. Every action is open to everyone until an administrator raises the level it requires, so set the access policy from the HMI before handing the station over.

## Operate the example

Operate it through the generic Fraktal HMI (see *Connect the generic HMI* above, and the [illustrated HMI chapter](../../../../Specification/Guides/Tutorials/B/Siemens/STARTER_HMI.md) for homing, AUTO, a fault and its recovery) or, for a first look, through a watch table on `"Cell"`.

| Action | Expected result |
|---|---|
| MANUAL → Pusher → PUSH | The cylinder extends for its 500 ms travel, dwells for the Pusher's `Dwell` (250 ms by default), retracts; the Pusher completes. |
| MANUAL → Pusher → RETRACT | The cylinder retracts; the Pusher completes. |
| Select HOME, Start | The HOME chain commands RETRACT and completes (`OutCmd.HomeCompleted`). |
| Select AUTO, Start | Repeated PUSH cycles; `OutCmd.CycleCount` and `Cell.GoodCount` count them. The step chart records named steps and PLC-measured durations. |
| Stop during a cycle | The cycle finishes, then the Unit is idle with the cylinder retracted. |
| Functional abort (`"Station".Abort`) during PUSH | Commands are cancelled and the outputs withdraw. A held abort does not let the sequence resume. |
| Unknown manual command | Refused with `UNSUPPORTED_COMMAND`; nothing moves. |

`Homed` is derived every scan from the retracted feedback, never latched; `OutCmd.HomeCompleted` records the HOME command. AUTO's start release names the reason when the cylinder is not retracted.

**Fault and recovery.** Set `"Station".SimFeedbackBlocked` during an extending AUTO stroke. The timeout reports `10101` and names `Cell.Pusher.Cylinder`. The awaited PUSH step is marked and all three modules remain in ERROR until Operator Reset. Clear the flag, reset once, run HOME, then AUTO.

**Hold.** Set `"Station".SimHoldCylinder` during an extending stroke or dwell. The permit withdraws the extend coil and the Pusher reports reason `2003`. The command timeout and dwell clock pause. Clear the flag to resume.

**Simulation notice.** `USE_SIMULATION` is declared to the engineering-gate register in `Main`, so the Cell raises one LOW, SYSTEM event and the HMI shows its permanent simulation strip. It is the only alarm after a clean start.

**Configuration.** Every `ParCfg` member is registered by one field call in its own module (`FRK_CfgTime` in the Cell and the Pusher, and in the library cylinder). The step names, `pusher.dwell` and the cylinder's movement timeout (500 ms to 10 s) carry the same names and limits as in the TwinCAT starter. A project copied from starter 0.2.1 or earlier keeps its own names; do not copy these over a running station, or its saved values no longer match. Main registers `DEFAULT`. Each root can register up to four models. Pusher dwell is model-scoped. The Cell and Cylinder timeouts apply to every model. The HMI lists the values, writes them within their bounds, and changes the model; a write needs the Unit idle.

**Nameplate.** Synthetic: Example Machines, Fraktal Starter, SN-0001, `starter-tia-v0.3.0`. Replace it in `FB_CellUnit`'s setup.

### One chain, three languages

The AUTO chain is carried in SCL (`FB_CellAuto`), as an S7-GRAPH chart (`FB_GRAPH_CellAuto`, run by `FB_CellAutoGraph`) and in ladder (`FB_LD_CellAuto`), so you can compare the forms on the same steps. Only one runs: set `AUTO_RENDITION` in `FB_CellUnit` to `0` (SCL, the default), `1` (GRAPH) or `2` (LAD), then compile and download. It is a constant, so switching language is a source change, never an online write. The steps, the step chart and the stall diagnostics are the same in each, and the S1–S9 harness passes on each. GRAPH runs on S7-1500 only; on an S7-1200 delete the GRAPH blocks, the `AutoChart` parameter and its branch. A real station carries one rendition per chain and needs no selector: keep the language your maintenance team reads and delete the other two.

## Start your own station

Follow [Hand-authoring the TIA starter](HAND_AUTHORING.md) to add a `PartPresent` digital input under the Pusher, rename the root to `Line`, and add a service such as the signal tower or shifts.

## Verify a changed copy

Import `tests/33_GDB_StarterTest.db` and `tests/34_F_StarterTests.scl` as well, and add one line at the end of `Main`:

```text
"F_StarterTests"(Startup := #Initial_Call);
```

Download to an identified PLCSIM instance and allow up to two minutes. `"GDB_StarterTest".Done` becomes TRUE with `Failures = 0`. `Scenario[1..9]` report S1–S9; `Failed[1..62]` name each check. The harness registers `admin` with a PIN nobody knows; type your own `AdminPin` afterwards. Remove the test call and blocks before using the program on a machine.

| Scenario | Checked |
|---|---|
| S1 Structure | Exactly three registered modules, `Cell`, `Cell.Pusher`, `Cell.Pusher.Cylinder`, tiers Unit/EM/CM. |
| S2 Boot | MANUAL, all READY, cylinder retracted; the only alarm is the LOW simulation-gate event; nameplate published. |
| S3 Manual command | PUSH through the HMI mailbox: Busy, Done, extend and retract observed, the Pusher's timing row recorded. |
| S4 HOME then AUTO | HOME completes; ten AUTO cycles; the step chart names the PUSH step with a measured duration. |
| S5 Graceful stop | Stop while extending: the cycle finishes, the Unit is idle and retracted. |
| S6 Missing feedback | First-out reason 10101 from `Cell.Pusher.Cylinder` on the Cell, outputs off, the awaited step marked and all three modules latched in ERROR. |
| S7 Recovery | One reset, HOME, AUTO runs; the reset alone moves nothing. |
| S8 Abort | Aborted reported; nothing moves while the abort is held. |
| S9 Unsupported command | Command 99 refused with `UNSUPPORTED_COMMAND`; nothing moves. |

The harness also checks the good-cycle count, manual and AUTO holds longer than the cylinder timeout, manual exclusion in both directions, and shelving, unshelving and automatic expiry. The manifest and configuration checks cover the catalog, engineering gate, model scope, restore, accepted and refused writes, model change, unknown model and refused restore acknowledgement. The last checks register a user from a PIN, log in and log out.

## Qualification status

Version 0.3.0 compiled in TIA Portal V20 with zero software errors and warnings. On an isolated simulated CPU 1516 it passed the 62 PLC assertions with each AUTO rendition selected (SCL, GRAPH and LAD), the 93 checks of the optional Unit services over four starts, the Cell and Feeder two-root project and the Line and PartPresent exercise. The live HMI test ran it straight over `s7web://`. It has not run on a physical CPU.

Compared with 0.2.2, `FB_CellUnit` makes four `FRK_UnitFrame...` calls instead of eight and `FB_PusherEM` makes three lifecycle calls. The members the HMI reads and the behaviour are the same. A project built from an earlier starter needs no change: the calls it makes are still in the library.

The walkthrough in the native Windows HMI passed on version 0.2.2 on 2026-12-27, on the isolated simulated CPU, with HOME, AUTO, a blocked-feedback fault, one operator reset, HOME again and a graceful Stop. See the [compatibility record](../../../../Specification/COMPATIBILITY.md).
