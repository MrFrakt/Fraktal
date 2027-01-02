# Allen-Bradley starter: Cell → Pusher → Cylinder

Copy this project when starting a new Fraktal station on Studio 5000. It contains one project-owned Unit, one project-owned equipment module and one library control module, on the released Fraktal AB runtime library:

```text
Cell                     Unit   program FRK_CellOwner: the Unit, its HOME and AUTO chains, its services
└─ Pusher                EM     routine Pusher in FRK_CellOwner: PUSH = extend, dwell, retract
   └─ Cylinder           CM     NativeR1PusherCylinder, an instance of the released FRK_M_CylinderR9RevL1
```

The profile is **Studio 5000 Logix Designer v38**, a **1756-L81E** (ControlLogix 5580) at firmware 38, with one periodic task, `MainTask`, at **10 ms** (watchdog 500 ms). You can [change the period](../../../../Specification/Guides/Station/UNITS.md#allen-bradley-period-and-size) in one place. The bench is FactoryTalk Logix Echo emulating that controller. `Starter.L5X` was emitted by Fraktal's private generator and exported by Studio; you change it in Studio, without the generator.

## What is in the folder

| File | Content |
|---|---|
| `Starter.L5X` | The project as Studio exports it: the station and the 16 Add-On Instructions and data types of `../Library/Fraktal_AB_Runtime_0.2.10.L5X`, unchanged. |
| `README.md` | This page. |
| [HAND_AUTHORING.md](HAND_AUTHORING.md) | Add a passive module and rename the root instance. |

Import the L5X in Studio to create the `.ACD` project.

## Install and prerequisites

1. Install Studio 5000 Logix Designer v38.
2. Choose an isolated target: a FactoryTalk Logix Echo controller emulating a 1756-L81E at v38, added in slot 0 with the Logix Echo Dashboard, or a test controller you are authorized to download to. Record its identity (slot, serial number) before you download anything. A physical controller is commissioned with its own I/O, safety and network decisions; the starter maps no physical I/O. [Deploy to a real controller](../../../../Specification/Guides/AB_FIRST_DEPLOYMENT.md) (draft) lists the checks.
3. Create the folder your Studio project will live in, outside the repository, for example `C:\Fraktal\Projects`. Studio's import dialog does not create a missing folder.
4. Decide, and record, whether the gateway is **read-only** (the default) or **write-enabled**, and the controller baseline. Both are mandatory questions for every Allen-Bradley project ([Part III](../../../../Specification/Fraktal_AB_Part_III.md) §11.2.1; the gateway side is in the [gateway deployment guide](../../../../Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md)).
5. Have the Fraktal gateway and the generic HMI ready ([gateway and Web HMI deployment](../../../../Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md)).
6. For the checks under [Verify a changed copy](#verify-a-changed-copy): Python 3.11 or later.

## Build it in Studio

The same procedure, with a screenshot for every action from the import to a running Echo controller, is the [illustrated Allen-Bradley chapter](../../../../Specification/Guides/Tutorials/B/AllenBradley/STARTER.md).

1. In Studio, **File → Open**, choose `Starter.L5X` and open it. In **Save Imported Project As**, type the folder you created with a trailing backslash and press Enter, type a name, then click **Import**. Studio creates the `.ACD` you will work in.
2. Keep the controller type, 1756-L81E revision 38.
3. Run **Logic → Verify → Controller**. Expect 0 errors and 0 warnings.
4. Inspect the composition. `MainTask` schedules four programs in this order:

| Program | Role |
|---|---|
| `FRK_NativeRegistration` | Registers the root using the initial key count, then each module and the configuration view. It advances one registration stage per scan, with multi-scan `Done` handshakes, then starts the seal. |
| `FRK_NativeSeal` | Seals the native manifest that the gateway reads (CRC over 64,340 bytes, 512 bytes a scan). |
| `FRK_NativeMailbox` | The HMI's request mailbox: ingress, the root's command dispatch and access gate, completion and reply. |
| `FRK_CellOwner` | `Main`: the simulation inputs, `JSR(Pusher)`, the released Unit `FRK_NativeUnitV1`, manual commands, the active mode's chain, then the services and the publication of `Cell`. HOME runs `FRK_CellHomeSt`. AUTO is carried in three renditions of one chain, chosen by the tag `FRK_Cell_RenditionSelect`: 0 runs Structured Text `FRK_CellAutoSt` (the default), 1 the SFC `FRK_CellAutoSfc` through `FRK_CellAutoSfcRun`, 2 the ladder `FRK_CellAutoLd`. Change it in Studio, online, while `Cell` is stopped; an HMI or another client can read it but not write it. |

The controller tag `Cell` is the published root (external access Read Only). Its `Status`, `Pusher.Status` and `Pusher.Cylinder.Status` carry the module identities the HMI discovers.

## Download

1. **Communications → Network Browser.** Under the controller's driver (`EmulateEthernet` for Logix Echo), open its chassis and select the controller in its slot. Read its serial number in **Device Properties**, then click **Set Project Path**.
2. Click **Download** on the right of the Network Browser. Check the name, type, path and serial number under **Connected Controller** before you confirm. Do not download to a controller in production use.
3. When Studio asks whether to change the controller mode back to Remote Run, answer **Yes**. The Network Browser closes and Studio is online. In the first scans the starter registers its three modules and seals the manifest; then the gateway can discover it.

## Connect the generic HMI

1. Start a gateway instance for the controller: `cip://<host>?slot=<slot>&serial=<serial>` ([CIP transport](../../../../Specification/OPCUA_TRANSPORT.md#allen-bradley-cip-transport-fraktalab)). Without a write root it is read-only and refuses every command before the controller sees it.
2. Verify exactly `Cell`, `Cell.Pusher` and `Cell.Pusher.Cylinder`, with tiers Unit, EM and CM. The nameplate is synthetic: Example Machines, Fraktal Starter, SN-0001, `starter-ab-v0.2.15`.
3. Confirm MANUAL, READY, a retracted cylinder and the simulation notice (`USE_SIMULATION`, a LOW event) before issuing a command.

A write-enabled gateway needs an authenticated principal and least-privilege roles (Part III §11.2.1). The starter ships with an empty PLC user table and every PLC access gate at level 0, so the controller refuses nothing on access grounds: authentication is the gateway's.

The HMI still shows a module's Operations, Diagnostics and Documentation sections, the Pusher's manual commands among them, only to a logged-in Operator or above. To create users, go online in Studio and type a PIN of 1 to 32 printable characters into `FRK_Cell_OperatorPin`, `FRK_Cell_TechnicianPin` or `FRK_Cell_AdminPin`. The controller registers the user `operator`, `tech` or `admin` at that level as a salted hash and clears the tag within a second; `FRK_Cell_AccessCommission.Result` then reads 1, or -1 when the PIN was refused. A new PIN for the same role replaces the old one. Only Studio can write these tags (External Access None). The table holds four users in controller memory; a download replaces it, so register again after downloading. Then log in from the HMI with that user and PIN.

## Operate the example

| Action | Expected result |
|---|---|
| MANUAL → Pusher → PUSH | The cylinder extends (500 ms), dwells `Dwell` (250 ms), retracts; Pusher completes. |
| MANUAL → Pusher → RETRACT | The cylinder retracts and Pusher completes. |
| MANUAL → Cylinder → EXTEND or RETRACT | The Cylinder accepts its own command. Pusher and Cylinder commands exclude each other while either owns the stroke. |
| MANUAL → Pusher, release report | Pusher's release is reported; in MANUAL with nothing held it is released. |
| Select HOME, then Start | The HOME chain commands RETRACT and completes. |
| Select AUTO, then Start | Repeated PUSH cycles; each complete cycle increments the cycle and good counts. The chart records named steps and their PLC-measured durations. |
| Stop during a cycle | The cycle finishes at its end step, then the Unit is idle with the cylinder retracted. |
| Change mode during AUTO PUSH | `Aborted` is reported on `Cell` and the sequence stops. |
| Set `FRK_Cell_Abort` in Studio | The Unit drops its run request and aborts commands still in flight. Clear the input before restarting. |
| An undeclared command | The mailbox refuses it with `project.mailbox.refused.command_not_in_catalog`. |
| Configuration → Pusher → Dwell | Read and write 0–10,000 ms, the TwinCAT starter’s bounds. The mailbox refuses stale revisions and out-of-range values. The 31 s Pusher command timeout covers two strokes at the longest cylinder timeout and the longest dwell. |
| Configuration → Cylinder → MoveTimeout | Read and write 500–10,000 ms. The active Cylinder instance reads its timeout from `NativeR1PusherCylinderParCfg`. |
| Shelve the active simulation notice | The simulation notice (reason `2030`) is marked not shelvable in the alarm metadata table, so shelving or unshelving it is refused by name (`project.mailbox.refused.rejected`), and an unknown identity is refused (`std.error.alarmIdentityNotUnique`). Shelving, manual unshelving, and timed auto-expiry with audit entries are verified on a shelvable alarm (reason `21`) in the `0.2.0` Echo test; the starter itself has no on-demand trigger for a shelvable alarm. |

`Homed` is derived every scan from the cylinder's retracted feedback; it is not latched by HOME. AUTO's start release (`project.starter.requiresHome`) refuses Start while the cylinder is not retracted, for example after a stroke stopped midway; HOME clears it.

For the fault checkpoint, set the controller tag `FRK_Cell_FaultCylinder` to 1 in Studio's online view **during an extending stroke**. The simulated cylinder stops; its travel timeout (`CYL_NOT_EXTENDED`, 10101) is the first-out of `Cell.Pusher.Cylinder`, adopted by Pusher and Cell; the alarm names `Cell.Pusher.Cylinder` as its source, and the awaited chart row is marked. Set it back to 0, reset once, run HOME, then AUTO. `FRK_Cell_HoldCylinder` instead withdraws the cylinder's permissive: the cylinder holds, BUSY with the LOW reason `INTERLOCK_DROPPED` (2003), and so do Pusher and Cell: no fault, no alarm and no timeout however long it is held, and the command completes once it is set back to 0.

## Start your own station

Keep the working starter as a checkpoint in version control, and change one thing at a time.

| What | Where |
|---|---|
| Nameplate | Initial values of `Cell.Nameplate`. |
| Dwell default | Initial value of `NativeR1PusherParCfg.Dwell` (ms). |
| Cylinder timeout default | Initial value of `NativeR1PusherCylinderParCfg.MoveTimeout` (ms). |
| Task period | **Period** in the properties of `MainTask`, in whole milliseconds, and nowhere else: the station reads it from the task into `FRK_TaskPeriodMs` and `FRK_TaskPeriodUs`, and every timer uses them. See [period and size](../../../../Specification/Guides/Station/UNITS.md#allen-bradley-period-and-size). |
| Speed of the simulated cylinder | Initial value of `NativeR1PusherCylinder.Par_Speed`, in percent of the stroke **per scan**. |
| DEFAULT | The starter’s single local model. Its downloaded values live in the module configuration records. |
| Simulation | Controller constant `USE_SIMULATION`. TRUE feeds and announces simulation. FALSE runs the cylinder on real I/O: `Main` sets `Par_RealIo` and holds motion, with both coils off, until you map the I/O (next row). |
| The cylinder’s I/O | `Main` in `FRK_CellOwner`, the `ELSE` branch under *Real I/O*: replace the three zeros with your extended sensor, retracted sensor and area-safe condition. At the end of `Main`, copy `NativeR1PusherCylinder.OutExtend` and `OutRetract` to the outputs. [Deploy to a real controller](../../../../Specification/Guides/AB_FIRST_DEPLOYMENT.md) says what the cylinder does on real I/O. |
| PUSH and RETRACT | Routine `Pusher` in `FRK_CellOwner`: one `CASE` step pair per declared step. |
| HOME and AUTO | Routines `FRK_CellHomeSt` and `FRK_CellAutoSt`. |

The [hand-authoring tutorial](HAND_AUTHORING.md) adds a passive sensor beneath
Pusher and renames the root instance from `Cell` to `Line`. It covers module
publication, staged registration and the root-qualified configuration and alarm paths.

## Verify a changed copy

1. Studio: **Logic → Verify → Controller**, 0 errors and 0 warnings.
2. The L5X lint, from the repository root, on Studio's export of your project:

   ```text
   python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_native_lint.py <your.L5X> FraktalCore/PLC/Allen-Bradley/Library/Fraktal_AB_Runtime_0.2.10.L5X
   ```

   It prints each discovered module with its tier and exits 0 when every module names itself by its path, the tiers are legal, each Unit and equipment module publishes into the type its type key names, each module is registered exactly once, the root's revision and mailbox tags exist under the names the gateway reads, and every library Add-On Instruction and type is the release's.
3. On an identified Echo controller: discovery, the operations above, and the fault and recovery.

## Troubleshooting

| What you see | Cause and remedy |
|---|---|
| The project appears one folder up, named after your folder (for example `C:\Fraktal\Projects.ACD`), or *Path does not exist* | The project folder did not exist when you typed it into **Save Imported Project As**. Studio reads a missing last folder as the file name, and refuses a path whose parent is missing. Create the folder first, type it with a trailing backslash (`C:\Fraktal\Projects\`), press Enter, then type the project name. |
| `Starter.L5X` is not listed, or a component import dialog opens | Open the project with **File → Open**, not **File → Import Component**, which imports parts into a project that is already open. Keep the file type at the Logix Designer files, which include `*.L5X`. |
| Studio offers a revision other than 38 | Keep **To** at 38 in **Save Imported Project As**. The starter is qualified on v38 only. |
| No `EmulateEthernet` driver, or no controller under `127.0.0.1` → **Backplane** in the Network Browser | FactoryTalk Logix Echo is not running or has no controller. In the Logix Echo Dashboard, add a 1756-L81E at revision 38 in slot 0, start it, then refresh the Network Browser. |
| The serial number, name or path under **Connected Controller** is not the one you identified | Click **Cancel**. Select the controller again in the Network Browser, check **Device Properties**, and **Set Project Path** before downloading. |
| The download refuses the mode change | The controller's key switch is in Run or Program rather than Remote. Use a controller whose mode Studio may change, as an Echo controller is, or change the mode at the controller. |
| Verify reports errors | The project no longer matches the release: it was imported at another revision or edited. Import `Starter.L5X` again into a new project. |
| The Watch pane is not at the bottom left | Open it with **View → Watch** (Alt+3). **View → Errors** (Alt+1) brings back a closed Errors pane. |
| The **External Access** column is missing in **Controller Tags** | Click the **Edit Tags** tab at the bottom of the tag list, or select the tag and read **External Access** in the **Properties** pane. |
| The gateway discovers nothing after the download | The controller is not in Run, or registration has not finished. Return the controller to Remote Run and check that `Cell.Pusher.Cylinder.Status.Name` reads `Cell.Pusher.Cylinder`. |

## Qualification

The starter builds on both Studio v38 targets with matching readback.
Its offline capacity estimate uses 1,819,244 of 3,145,728 blocks (57%). The
two-root reference station uses 2,715,420 blocks (86%).

`FRK_NativeRegisterViewV1` takes the released `FRK_T_ConfigReadViewV1` record.
Each root can expose up to 64 definitions and 64 values. The sibling
`DefinitionCount` and `ValueCount` describe the populated extents. The root’s
key table holds the initial service and project keys as controller tag data.
The module registrar appends the identities and command catalogue keys.


Stage 2 peak scans after download were 2.523 ms for the starter, 4.954 ms
for the two-root station and 2.527 ms for the renamed station. Each run
recorded zero task overlaps.
