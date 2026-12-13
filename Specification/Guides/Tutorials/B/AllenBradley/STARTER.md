# Build and run the Allen-Bradley starter

This chapter builds your own Studio 5000 project from the Allen-Bradley starter, downloads it to an emulated controller and reads it in a Watch list. It does not commission physical I/O or safety.

The starter is distributed as `Starter.L5X` only. Studio turns it into a new `.ACD` project that is yours; no `.ACD` is shipped. The `Starter.L5X` you import already contains the released runtime library, the sixteen `FRK_` Add-On Instructions and their data types.

Before you start: install Studio 5000 Logix Designer v38 and FactoryTalk Logix Echo. In the Logix Echo Dashboard, add one emulated 1756-L81E controller at revision 38 in slot 0 and start it. Copy the repository's `FraktalCore/PLC/Allen-Bradley/Starter` folder to your disk, and create the folder for your project, `C:\Fraktal\Projects` below. The paths below use `C:\Fraktal\Source\Fraktal` as the place of the repository copy; replace it with yours. Keep the Studio project outside the repository, and download only to the one emulated controller whose serial number you identified.

Every action below has a stable capture ID. The screenshots were taken on a development host, not on the qualified capture machine, and are drafts pending human review. Nobody new to the project has followed this chapter yet. Click a picture to open it at full size. To connect the HMI after the last step, continue with *Connect the generic HMI* in the [starter README](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#connect-the-generic-hmi).

Code is the native [starter](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md). The screenshot manifest is the authored step list; this Markdown is its readable projection. Regenerate it with the public capture tool when the step text changes.

## Import Starter.L5X as your project

<a id="ab-starter-001"></a>

### 1. Open the File menu

**Do:** Start Studio 5000 Logix Designer v38 and click File.

**Expect:** The File menu lists Open. Opening an L5X makes a new project from it; Import Component is for adding parts to a project that is already open.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-002"></a>

### 2. Choose Starter.L5X

**Do:** Click Open. In the Open Project dialog type the starter folder of your copy of the repository in File name, press Enter and click Starter.L5X.

**Enter:**

**Folder (example; use your copy)**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\Allen-Bradley\Starter
```

**Expect:** The address bar shows the Starter folder and File name shows Starter.L5X. The file type list, Logix Designer (*.acd;*.l5k;*.l5x...), includes L5X files.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-003"></a>

### 3. Name the new project

**Do:** Click the dialog's Open button. In Save Imported Project As type the project folder, ending with a backslash, in File name and press Enter. Then type the project name. Keep To at revision 38.

**Enter:**

**Project folder (create it first)**

```text
C:\Fraktal\Projects\
```

**File name**

```text
Starter
```

**Expect:** Save in shows the empty Projects folder, File name is Starter and Save as type is Logix Designer Project File (*.ACD). Without the backslash, a folder that does not exist is taken as the file name and the project is created one folder up.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-004"></a>

### 4. Import

**Do:** Click Import.

**Expect:** Studio converts the L5X into Starter.ACD in the folder you chose.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-005"></a>

### 5. Read the import result

**Do:** Look at the Errors pane and the Controller Organizer.

**Expect:** The import completes with 0 errors and 0 warnings. MainTask (10 ms) holds four programs, and I/O Configuration shows the 1756-L81E in slot 0. The Path box may already show a path Studio remembered from an earlier session; its trailing * means the project does not hold that path yet.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Inspect the station

<a id="ab-starter-006"></a>

### 6. Open the controller properties

**Do:** Right-click Controller Starter and click Properties.

**Expect:** The menu offers Verify, Generate Report, Print and Properties.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-007"></a>

### 7. Check the controller

**Do:** Read the General tab, then click Cancel.

**Expect:** Type 1756-L81E ControlLogix 5580 Controller, revision 38.011, chassis 1756-A17, slot 0. The starter is qualified on this controller and revision.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-008"></a>

### 8. Open the task properties

**Do:** Right-click MainTask (10 ms) and click Properties.

**Expect:** The menu ends with Properties.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-009"></a>

### 9. Check the task period

**Do:** Open the Configuration tab.

**Expect:** MainTask is Periodic with a period of 10 ms, priority 10 and a watchdog of 500 ms.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-010"></a>

### 10. Check the program order

**Do:** Open the Program Schedule tab, then click Cancel.

**Expect:** Four programs run in this order: FRK_NativeRegistration, FRK_NativeSeal, FRK_NativeMailbox, FRK_CellOwner.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-011"></a>

### 11. Open the owner program

**Do:** Expand FRK_CellOwner.

**Expect:** Main, the mode chains and Pusher are the station code. HOME runs FRK_CellHomeSt. AUTO comes in three renditions of one chain: FRK_CellAutoSt in Structured Text (the default), the SFC FRK_CellAutoSfc run by FRK_CellAutoSfcRun, and the ladder FRK_CellAutoLd. The FRK_Cell_ routines are its services.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-012"></a>

### 12. Read Main

**Do:** Double-click Main.

**Expect:** From line 10, Main sets the simulation inputs. With USE_SIMULATION set, FRK_Cell_FaultCylinder and FRK_Cell_HoldCylinder reach the cylinder; without it the unmapped physical stub keeps them at 0.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-013"></a>

### 13. Find the Unit call

**Do:** Scroll down in Main.

**Expect:** JSR(Pusher, 0) runs the equipment module, FRK_NativeUnitV1 runs the released Unit, and the manual commands follow from line 28.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-014"></a>

### 14. Open Pusher

**Do:** Double-click Pusher in the organizer.

**Expect:** Pusher begins with FRK_ModuleBeginV1 and calls the library cylinder FRK_M_CylinderR8RevL1, whose timeout comes from NativeR1PusherCylinderParCfg.MoveTimeout.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-015"></a>

### 15. Find the command dispatch

**Do:** Scroll down to the CASE statement.

**Expect:** Step 10 starts PUSH (command 1) at step 1010 and RETRACT (command 2) at step 2010. Any other command faults with reason 2008.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-016"></a>

### 16. Follow the extend and dwell steps

**Do:** Scroll down to step 1010.

**Expect:** Step 1010 commands the cylinder to extend and 1011 waits for its Done. Step 1020 clears the dwell timer and 1021 adds each scan's time and compares it with NativeR1PusherParCfg.Dwell.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-017"></a>

### 17. Follow the retract and completion

**Do:** Scroll down to step 1030.

**Expect:** When the dwell has passed, step 1030 commands the cylinder to retract and 1031 waits for its Done. Step 1040 completes PUSH with CompleteReq := 1.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-018"></a>

### 18. Find the library Add-On Instructions

**Do:** Collapse FRK_CellOwner, then expand Add-On Instructions under Assets.

**Expect:** Sixteen FRK_ Add-On Instructions of the released runtime library, from FRK_AdoptChildV1 to FRK_NativeUnitV1. Leave them unchanged: they are the library release.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-019"></a>

### 19. Find the published root

**Do:** Collapse Add-On Instructions and double-click Controller Tags. If Monitor Tags is active, click the Edit Tags tab at the bottom of the list.

**Expect:** Cell has data type FRK_T_CellUnit and External Access Read Only; the Properties pane shows the same for the selected tag. Cell is the root the gateway discovers.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Verify the project

<a id="ab-starter-020"></a>

### 20. Verify the controller

**Do:** Click Logic > Verify > Controller.

**Expect:** Verify offers Routine, Controller, Program, Instruction and Tags.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-021"></a>

### 21. Read the verify result

**Do:** Look at the Errors pane when Verify finishes, then save the project with Ctrl+S.

**Expect:** Verify completes with 0 errors and 0 warnings; the status bar reads Verify complete with no errors or warnings.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Download to the Echo controller

<a id="ab-starter-022"></a>

### 22. Open the Network Browser

**Do:** Click Communications > Network Browser.

**Expect:** The Communications menu lists Network Browser above Go Online, Upload and Download.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-023"></a>

### 23. Find the Echo driver

**Do:** Look at the drivers under FactoryTalk Linx. If the browser opens on a controller from an earlier session, collapse Ethernet, EmulateEthernet first.

**Expect:** Ethernet, EmulateEthernet is the FactoryTalk Logix Echo driver. Your computer name heads the tree; it is blurred here.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-024"></a>

### 24. Open the Echo controller

**Do:** Expand Ethernet, EmulateEthernet, then 127.0.0.1 and Backplane, Emulate 1756 Backplane, 17 Slot.

**Expect:** Slot 00 holds the emulated controller. Its name is the project it holds now, not yours.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-025"></a>

### 25. Select the controller

**Do:** Click 00, the controller in slot 0.

**Expect:** Path shows EmulateEthernet\127.0.0.1\Backplane\0. Path in Project is still <none>.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-026"></a>

### 26. Open its device properties

**Do:** Right-click the controller and click Device Properties.

**Expect:** The menu lists Device Properties between Refresh and Device Statistics.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-027"></a>

### 27. Check its identity

**Do:** Read the General tab, then close the dialog.

**Expect:** Emulate 5580 Controller, revision 38.011, and its CIP serial number. Record the serial number: you check it again before the download, and the gateway is pinned to it.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-028"></a>

### 28. Set the project path

**Do:** Click Set Project Path.

**Expect:** Path in Project shows EmulateEthernet\127.0.0.1\Backplane\0, and the * after the path in the toolbar is gone: the project now holds its target.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-029"></a>

### 29. Check the download target

**Do:** Click Download on the right of the Network Browser. Read Connected Controller before you confirm.

**Expect:** The name, type ([Emulator] ControlLogix 5580 Controller), path and serial number are those you identified. The controller changes from Remote Run to Remote Program for the download. Click Cancel if anything differs.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-030"></a>

### 30. Download

**Do:** Click Download in the dialog and wait for the download to finish.

**Expect:** The log ends with 0 errors and 0 warnings, and Studio asks whether to change the controller mode back to Remote Run.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-031"></a>

### 31. Return to Run

**Do:** Click Yes.

**Expect:** The Network Browser closes and Studio is online: Run Mode and Controller OK are lit, the mode reads Rem Run and the path is the Echo controller. In its first scans the starter registers its three modules and seals the manifest the gateway reads.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Read the starter live

<a id="ab-starter-032"></a>

### 32. Open the Watch pane

**Do:** Click Watch at the bottom left. If there is no Watch tab, use View > Watch (Alt+3).

**Expect:** The Watch pane slides in with an empty Quick Watch list; it hides again when you click elsewhere.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-033"></a>

### 33. Pin the Watch pane

**Do:** Click the pin at the right of the Watch title bar.

**Expect:** The Watch pane stays docked above the Errors pane, with Name, Scope, Value and Force Mask columns.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-034"></a>

### 34. Enter the watch entries

**Do:** Double-click the empty Name cell, type each entry and press Enter after each one. Then drag the right edge of the Name column header to widen it.

**Enter:**

**Row 1**

```text
Cell.ModeActivePublished
```

**Row 2**

```text
Cell.Status.State
```

**Row 3**

```text
Cell.Pusher.Status.State
```

**Row 4**

```text
Cell.Pusher.Cylinder.Status.State
```

**Row 5**

```text
Cell.Pusher.Cylinder.Status.Name
```

**Row 6**

```text
Cell.Pusher.OutImm.Retracted
```

**Row 7**

```text
Cell.AlarmLog.Active[0].ReasonCode
```

**Row 8**

```text
Cell.Nameplate.SerialNumber
```

**Expect:** Each entry shows its live value. Eight rows do not fit yet: the list scrolls, and the first two rows are above the visible part.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-035"></a>

### 35. Read the eight values

**Do:** Close the Errors pane with the x at its right, then drag the Watch pane's top border up until all eight rows show.

**Expect:** The values of a running, healthy starter. Nothing is written to the controller from this list.

| Entry | Value | Meaning |
|---|---|---|
| `Cell.ModeActivePublished` | 1 | MANUAL |
| `Cell.Status.State` | 0 | Cell is READY |
| `Cell.Pusher.Status.State` | 0 | Pusher is READY |
| `Cell.Pusher.Cylinder.Status.State` | 0 | Cylinder is READY |
| `Cell.Pusher.Cylinder.Status.Name` | 'Cell.Pusher.Cylinder' | registered under its path |
| `Cell.Pusher.OutImm.Retracted` | 1 | the cylinder is retracted |
| `Cell.AlarmLog.Active[0].ReasonCode` | 2030 | the simulation notice |
| `Cell.Nameplate.SerialNumber` | 'SN-0001' | the synthetic nameplate |

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-036"></a>

### 36. Go offline

**Do:** Click Communications > Go Offline.

**Expect:** While Studio is online the menu offers Go Offline in place of Go Online.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-starter-037"></a>

### 37. Leave the controller running

**Do:** Look at the toolbar and the Watch pane.

**Expect:** Studio shows Offline and the Watch pane now shows the project's offline values. Retracted (1 to 0) and the active alarm reason (2030 to 0) change: the scanning controller computes them, and the offline project only holds initial values. The identities, the mode and the serial number are initial values and stay. The Echo controller keeps running the starter for the gateway and the HMI.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).
