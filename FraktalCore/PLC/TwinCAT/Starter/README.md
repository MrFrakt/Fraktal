# TwinCAT starter: Cell → Pusher → Cylinder

Copy this project when starting a new Fraktal station. It contains one project-owned Unit, one project-owned equipment module and one library control module:

```text
Cell                         FB_CellUnit : FB_UnitBase
└─ Pusher                    FB_PusherEM : FB_EquipmentModuleBase
   └─ Cylinder               FB_CylinderCM (Fraktal_Modules)
```

The native application is `Starter.slnx`, with a legacy `Starter.sln` wrapper for the TwinCAT XAE Shell. Its integration gate is the separate `StarterTests.slnx`. The test project links the shipping Cell sources; it carries no duplicate application implementation. Open these solutions separately.

The initial profile is TwinCAT XAE/XAR **3.1.4026.24, x64**, with one **10 ms** cyclic task. The 0.2.3 project pins Core 0.28.0.0 and Modules 0.18.5.0 in `Fraktal_Starter/Fraktal_Starter.plcproj`. Source lint also checks the 4024 compatibility profile; native 4024 qualification is separate.

## Install and prerequisites

1. Install TwinCAT XAE/XAR at the profile above. The [XAE workflow](../../../../Specification/Guides/TWINCAT_XAE_WORKFLOW.md) covers library installation and build mechanics.
2. Install the release's `Fraktal_Core.library`, then `Fraktal_Modules.library`, using XAE's Library Repository. If building from source, use the [library installation procedure](../../../../Specification/Guides/TWINCAT_XAE_WORKFLOW.md) in the same order.
3. Show step comments in SFC charts, so `FB_SFC_CellAuto` reads N000 *Initialize*, N100 *Push*, N999 *Cycle Complete*: **Tools → Options → TwinCAT → PLC Environment → SFC editor**, **View** tab, **Property Visibility**: under **Step → Common → Comment**, tick **Value**. XAE stores this per user; see the [XAE workflow §2.1](../../../../Specification/Guides/TWINCAT_XAE_WORKFLOW.md#21-editor-setting-step-comments-in-sfc-charts).
4. Identify an isolated simulator with no linked physical I/O. Record its runtime identity, ADS port and boot policy before downloading anything. Keep simulation and physical commissioning as separate checkpoints.
5. Have the generic Windows HMI ready; its platforms and build are described in the [HMI README](../../../HMI/README.md#platforms).

The [first-project guide](../../../../Specification/Guides/FIRST_PROJECT_GUIDE.md) lists the checks a project records.

## Open and build the starter

1. Copy this `Starter` folder (`FraktalCore/PLC/TwinCAT/Starter` in the Fraktal repository) into your machine project's repository. Copy the source files only: leave out `.vs`, `_Boot`, `_CompileInfo` and `_Libraries`, which XAE generates in a built copy. Keep `Fraktal_Starter` and the `StarterTests.*` files side by side, because the test project links the application sources by relative path.
2. Open `Starter.slnx` in Visual Studio with the TwinCAT integration, or `Starter.sln` in the TwinCAT XAE Shell, which cannot read `.slnx`. Both wrap the same `Starter.tsproj`. The native PLC project is `Fraktal_Starter/Fraktal_Starter.plcproj`.
3. Under **Fraktal_Starter Project**, open **References**. In the Library Manager, the **Effective Version** column must show the pinned versions: Fraktal_Core 0.28.0.0 and Fraktal_Modules 0.18.5.0. If you install a library while the solution is open, close and reopen the solution so the references resolve again.
4. Inspect where the module tree is built. `MAIN` declares `Cell` and calls `Cell.Setup`. `FB_CellUnit.Setup` sets up and registers `Pusher`, and `FB_PusherEM.Setup` sets up and registers `Cylinder`. Add a new module the same way, at the level that owns it.
5. On the toolbar, select **Debug** and **TwinCAT OS (x64)**; the solution can open on Release. Right-click **Fraktal_Starter Project** (the PLC project node, not the solution) and choose **Check all objects**. Then choose **Build › Build Solution**. The Error List must show 0 errors and 0 warnings. In **Output**, set **Show output from** to **Build**: the result line must report 0 failed.

Opening or building the solution in XAE rewrites `Starter.tsproj` and drops `BootProjectAutostart="false"`, because false is XAE's default. Autostart stays off. If you commit the explicit setting, restore it before committing your first checkpoint.

Illustrated (draft): steps 1–59 of the [starter chapter](../../../../Specification/Guides/Tutorials/B/TwinCAT/STARTER.md#tc3-starter-001) open the solution, select the platform, check the libraries, walk through the source and build it.

## Run it on a simulated target

1. Select the intended isolated usermode runtime explicitly. The distributed project contains no saved target AMS Net ID.
2. Check that boot-project autostart is disabled. No fieldbus devices or physical links are included.
3. Activate the configuration and start the PLC application on that identified runtime. Recheck autostart after activation.

Compiler success and runtime execution are separate checks. Illustrated (draft): steps 60–71 of the [starter chapter](../../../../Specification/Guides/Tutorials/B/TwinCAT/STARTER.md#tc3-starter-035).

## Connect the generic HMI

1. Connect the generic Windows HMI to `ads://<target-AmsNetId>:851`. Confirm the actual target's six-component AMS Net ID; IP reachability alone does not identify an ADS runtime.
2. Verify exactly `Cell`, `Cell.Pusher` and `Cell.Pusher.Cylinder`, with tiers Unit, EM and CM. The nameplate is synthetic: Example Machines, SN-0001, `starter-tc3-v0.2.3`.
3. Confirm MANUAL, READY, a retracted cylinder and the simulation notice before issuing a command.
4. Provision a user before you operate. In XAE's online view, write a PIN to `GVL_StarterCommissioning.OperatorPin`. Use `TechnicianPin` or `AdminPin` for the other levels. In the same scan, `MAIN` registers user `operator` (or `tech`, or `admin`), stores only a salted hash of the PIN, and clears the variable. The user table is retained across restarts. Log in on the HMI with that user and PIN. Until a user logs in, the HMI only displays: a module's operations and diagnostics need OPERATOR.

TF6100 OPC UA is an additional commissioning path, described in the [first-project guide](../../../../Specification/Guides/FIRST_PROJECT_GUIDE.md). It is not required for the Windows ADS checkpoint. Illustrated (draft): steps 1–9 of the [shared HMI chapter](../../../../Specification/Guides/Tutorials/B/Shared/STARTER_HMI.md#hmi-starter-001).

## Operate the example

| Action | Expected result |
|---|---|
| MANUAL → Pusher → PUSH | Cylinder extends for its simulated travel time, dwells, retracts; Pusher completes. |
| MANUAL → Pusher → RETRACT | Cylinder retracts and Pusher completes. |
| Select HOME, then Start | The HOME chain commands RETRACT and completes. |
| Select AUTO, then Start | Repeated PUSH cycles; each complete cycle increments GoodCount. The chart records named steps and PLC-measured durations. |
| Stop during a cycle | The current cycle finishes, then the Unit becomes idle with the cylinder retracted. |
| Hold during an extending stroke | Set `MAIN.SimHoldCylinder` in the simulator. The cylinder withdraws both coils and holds the stroke, and Pusher and Cell report the cause. Clear the flag to resume. |
| Functional Abort during PUSH | Set `MAIN.SimAbort` in the simulator. Descendant commands are cancelled and cylinder outputs withdraw immediately. Clear the flag before restarting. A held run request does not resume the sequence. |
| Unknown manual command | The standard manual-command surface rejects a value outside Pusher's published command catalog. No movement is issued. |

`Homed` is derived from current, consistent retracted feedback. It is not a latched HOME result. The separate `OutCmd.HomeCompleted` records completion of the HOME command. AUTO's start release explains when the cylinder must first be retracted.

For the fault/recovery checkpoint, set `MAIN.SimFeedbackBlocked` to TRUE in XAE's online view **during an extending AUTO stroke**. It is an engineering injection outside the published module tree. Both simulated end-position feedbacks are withheld; travel timeout names `Cell.Pusher.Cylinder`, Pusher and Cell adopt that first-out, and the awaited PUSH chart row is marked. Clear the flag, reset once, run HOME, then AUTO. Reset releases the command latches and keeps the position condition authoritative.

Illustrated (draft): steps 10–54 of the [shared HMI chapter](../../../../Specification/Guides/Tutorials/B/Shared/STARTER_HMI.md#hmi-starter-004c) register and log in an operator, then show the manual commands, HOME, AUTO, graceful Stop, the simulated feedback fault and one-reset recovery.

## Start your own station

Copy the starter and rename it as your machine first. The illustrated [copy-and-rename chapter](../../../../Specification/Guides/Tutorials/B/TwinCAT/RENAME.md) (draft) renames the solution, the TwinCAT project and the PLC project, then proves the copy still builds. Keep the working starter as a checkpoint in version control. Change one project behavior at a time and verify it before extending the station. Concrete modules inherit the framework lifecycle; project changes add device and sequence logic at the owning level.

| File or folder | Ownership and edit point |
|---|---|
| `Fraktal_Starter/00_System/MAIN.TcPOU` | Composition root: recipe registration, one-time Setup, nameplate, simulation selection and scan order. |
| `00_System/GVL_StarterIO.TcGVL` | Four unlinked raw mapped BOOLs. They have no physical addresses in this checkpoint. |
| `00_System/FB_StarterIoDriver.TcPOU` | The only POU that reads or writes the raw I/O GVL. Maps between process symbols and semantic HAL. |
| `01_Cell/FB_CellUnit.TcPOU` | Registers Pusher and its chains, declares supported modes, derives Homed and adds the AUTO start release. `AUTO_SEQUENCE_LANGUAGE` selects which AUTO rendition runs. |
| `01_Cell/Sequences/Mode/` | HOME and AUTO chains on `FB_SequenceBase`, using `M_Step`, the inherited command-issue latch and `M_Advance`. AUTO is carried three times, the same three steps in each language: `FB_CellAuto` (ST), `FB_SFC_CellAuto` (SFC) and `FB_LD_CellAuto` (ladder). |
| `01_Cell/Pusher/FB_PusherEM.TcPOU` | Bounded PUSH/RETRACT dispatch. Cylinder lifecycle, ticking, abort routing and command reset remain inherited. |
| `01_Cell/Types/` | Project command enum, the AUTO rendition selector `E_RenditionLanguage`, and four-section data contracts. Pusher recipe schema 1 contains Dwell; no command parameters are needed. |

The local recipe provider supplies the cylinder's initial empty-model fallback and the Pusher's `DEFAULT` record. Only `DEFAULT` is offered as a product model. Pusher validates its schema and the Dwell limit before committing a recipe. The initial Dwell is 250 ms; simulated cylinder travel is 500 ms. With Cell idle, open **Pusher → Configuration** to edit DEFAULT model **Dwell** (0–10,000 ms).
The edit is saved back to DEFAULT in the local recipe provider. Open **Cylinder → Configuration**
to edit station **Move timeout** (500–10,000 ms). That setting stays with the cylinder when the
model reloads. The starter does not configure a persistent station medium. A running parent
or descendant also blocks a conflicting manual command, and the release report names the blocker.

`USE_SIMULATION` is TRUE by default and declared in the engineering-gate register. Physical output writes are disabled in simulation. Selecting real I/O requires completing the application's hardware, output-authority and safety commissioning described in the first-project guide.

Project display names, descriptions, commands and state flags use `project.starter.*` localization keys. Their English and Spanish entries are in the shipped project catalogs. The HMI uses its existing generic tree, manual cards, release reports and chart.

### One chain, three languages

The AUTO chain is carried in Structured Text, as a Sequential Function Chart and as ladder, so you can compare the forms on the same three steps. Only one runs: set `AUTO_SEQUENCE_LANGUAGE` in `FB_CellUnit` to `STRUCTURED_TEXT` (the default), `SEQUENTIAL_FUNCTION_CHART` or `LADDER_DIAGRAM`, then build and download. It is a constant, so switching language is a source change, never an online write. The step numbers, the HMI chart and the stall diagnostics are the same in each; `check_consistency.py` proves the ladder has the ST chain's steps and transitions, and `StarterTests` runs ten AUTO cycles on each rendition.

A real station carries one rendition per chain and needs no selector: keep the language your maintenance team reads and delete the other two. Edit charts and rungs in the XAE editor, and read a changed body back with `tools/sfc_dump.py` or `tools/ld_dump.py`; a clean compile does not prove every box exists. The language-neutral guide is [Write sequences](../../../../Specification/Guides/Station/SEQUENCES.md).

Use the [hand-authoring exercise](HAND_AUTHORING.md) to add a passive PartPresent input and rename the root to Line.

## Verify a changed copy

From the repository root:

```text
python FraktalCore/PLC/TwinCAT/tools/plc_lint.py
python FraktalCore/PLC/TwinCAT/tools/plc_lint.py --profile 4024
python tools/check_consistency.py --strict
```

Build the app and test solutions separately. On an explicitly identified isolated runtime with autostart disabled, run `StarterTests.slnx` and validate **PRG_StarterTestRunner: 15 tests, 2 suites, zero failures**. These scenarios cover structure, boot, manual commands, HOME/ten AUTO cycles, graceful Stop, travel timeout/first-out/chart marking, one-reset recovery, immediate abort, unsupported commands, Hold beyond MoveTimeout, manual command conflicts, Dwell and MoveTimeout edits, and alarm shelving, unshelving and timed expiry. A second suite runs HOME and ten AUTO cycles on the SFC and the ladder rendition of the AUTO chain.

The opt-in HMI acceptance test uses the production repository and ADS transport:

```powershell
$env:FRAKTAL_STARTER_LIVE = '1'
$env:FRAKTAL_ADS_ENDPOINT = 'ads://<isolated-target-AmsNetId>:851'
# Optional Hold injection on the same explicitly identified simulator.
$env:FRAKTAL_STARTER_SIM_ENDPOINT = $env:FRAKTAL_ADS_ENDPOINT
# Set FRAKTAL_ADS_LIBRARY if the built native ADS bridge is outside its normal location.
flutter test --no-pub --run-skipped test/live_starter_test.dart
```

Run it from `FraktalCore/HMI` while the unmodified starter app is running. It checks the synthetic starter identity before commands, exact three-module discovery, MANUAL, HOME, ten AUTO cycles, graceful Stop and the named chart. It exercises an editable Dwell value and its range refusal. The optional simulation endpoint enables the live Hold check. To check the gateway, set the HMI endpoint to the loopback gateway URL and keep the simulation endpoint on the same ADS target. Native StarterTests supplies travel-fault and abort coverage. Stop the PLC after isolated acceptance.

Record the source checkpoint, versions, target, test results and final state. Finish the isolated exercise with a graceful machine Stop, then PLC Stop and a boot-autostart check. Move to physical I/O only through the [deployment and commissioning checks](../../../../Specification/Guides/FIRST_PROJECT_GUIDE.md).

This source checkpoint precedes the illustrated tutorial and second-person cold-start release gate. Dated results belong in [Specification/Evidence](../../../../Specification/Evidence/); screenshots belong to the tutorial checkpoint they demonstrate.
