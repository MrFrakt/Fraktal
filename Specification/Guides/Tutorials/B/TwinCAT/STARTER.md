# Open and run the TwinCAT starter

This is the first native starter walkthrough: open the unmodified project, inspect its composition, build it and bring it online on an isolated simulator. It does not commission physical I/O. [Copying and renaming the project](RENAME.md) and the first developer modification are separate chapters.

Complete the [prerequisites and first-project checks](../../../FIRST_PROJECT_GUIDE.md) first. Install the exact Core and Modules libraries named in the starter manifest, in that order. Prepare the copied project at `C:\Fraktal\Projects\Starter`, use the qualified Visual Studio 2026/TwinCAT XAE 3.1.4026.24 x64 profile, and identify an isolated usermode runtime with no physical I/O links. Source lint alone does not qualify native 4024 execution.

Every action below has a stable capture ID. This draft has not completed screenshot review or second-person clean-machine acceptance. Development pilot images must not be treated as approved release figures. At the final idle checkpoint continue with [the shared HMI walkthrough](../Shared/STARTER_HMI.md).

Code is the native [starter project](../../../../../FraktalCore/PLC/TwinCAT/Starter/README.md). The screenshot manifest is the authored step list; this Markdown is its readable projection. Regenerate it with the public capture tool when the step text changes.

<a id="tc3-starter-001"></a>

### 1. Launch the engineering IDE

**Do:** Launch the installed Visual Studio 2026 instance with TwinCAT XAE 4026.24.

**Expect:** The IDE start screen appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-002"></a>

### 2. Locate the open-project action

**Do:** Locate Open a project or solution on the IDE start screen.

**Expect:** The action is visible; no recent project is selected.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-003"></a>

### 3. Open the solution picker

**Do:** Click Open a project or solution.

**Expect:** The Open Project/Solution dialog appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-004"></a>

### 4. Enter the starter solution path

**Do:** Enter the complete path of the copied Starter.slnx in File name.

**Enter:**

**File name**

```text
C:\Fraktal\Projects\Starter\Starter.slnx
```

**Expect:** The filename field contains the copied starter solution.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-005"></a>

### 5. Open the starter solution

**Do:** Click Open in the solution picker.

**Expect:** Solution Starter opens with one TwinCAT project.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-006a"></a>

### 6. Open the configuration list

**Do:** Click the Solution Configurations box on the toolbar.

**Expect:** The list offers Debug and Release.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-006"></a>

### 7. Select Debug configuration

**Do:** Select Debug in Solution Configurations.

**Enter:**

**Solution Configurations**

```text
Debug
```

**Expect:** The toolbar configuration reads Debug.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-007a"></a>

### 8. Open the platform list

**Do:** Click the Solution Platforms box beside it.

**Expect:** The list offers the TwinCAT platforms, including TwinCAT OS (x64).

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-007"></a>

### 9. Select the x64 target platform

**Do:** Select TwinCAT OS (x64) in Solution Platforms.

**Enter:**

**Solution Platforms**

```text
TwinCAT OS (x64)
```

**Expect:** The Solution Platforms box shows TwinCAT. The toolbar is too narrow for the full name, TwinCAT OS (x64).

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-008"></a>

### 10. Expand the PLC branch

**Do:** Expand PLC beneath Starter in Solution Explorer.

**Expect:** The Fraktal_Starter PLC container appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-009"></a>

### 11. Expand the PLC container

**Do:** Expand Fraktal_Starter beneath PLC.

**Expect:** Fraktal_Starter Project and its instance appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-010"></a>

### 12. Expand the IEC project

**Do:** Expand Fraktal_Starter Project.

**Expect:** References, 00_System, 01_Cell and PlcTask are visible.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-011"></a>

### 13. Locate References

**Do:** Select References beneath Fraktal_Starter Project.

**Expect:** The reference node is selected.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-012"></a>

### 14. Open Library Manager

**Do:** Open the References node.

**Expect:** Library Manager shows installed library resolutions.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-013"></a>

### 15. Verify the Core resolution

**Do:** Select Fraktal_Core in Library Manager.

**Expect:** The effective Core version is 0.26.11.0.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-014"></a>

### 16. Verify the Modules resolution

**Do:** Select Fraktal_Modules in Library Manager.

**Expect:** The effective Modules version is 0.18.1.0.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-015"></a>

### 17. Return to the source tree

**Do:** Select 00_System in Solution Explorer.

**Expect:** The system folder is selected.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-016"></a>

### 18. Expand the system folder

**Do:** Expand 00_System in Solution Explorer.

**Expect:** MAIN, GVL_StarterIO and FB_StarterIoDriver are visible.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-017"></a>

### 19. Open MAIN

**Do:** Open MAIN beneath 00_System.

**Expect:** The declaration and cyclic implementation appear in the native ST editor.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-018"></a>

### 20. Inspect the deployed root

**Do:** Inspect Cell and its adjacent OPC.UA.DA marker in MAIN.

**Expect:** One deployed Cell instance of FB_CellUnit has the publication marker.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-019"></a>

### 21. Inspect simulation selection

**Do:** Inspect USE_SIMULATION in MAIN.

**Expect:** The build constant is TRUE; this checkpoint uses the simulated plant.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-020"></a>

### 22. Inspect one-time setup

**Do:** Inspect the initialization block in MAIN.

**Expect:** Recipe records, Cell.Setup, Sim.Setup, DEFAULT and the engineering gate are wired once.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-021"></a>

### 23. Inspect the raw I/O boundary

**Do:** Open GVL_StarterIO beneath 00_System.

**Expect:** Only unlinked raw mapped input/output BOOLs are declared.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-022"></a>

### 24. Inspect the hardware driver

**Do:** Open FB_StarterIoDriver beneath 00_System.

**Expect:** The driver owns raw I/O access; simulation keeps physical output writes disabled.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-022a"></a>

### 25. Show the driver methods

**Do:** Click the arrow beside FB_StarterIoDriver.

**Expect:** M_ReadInputs and M_WriteOutputs appear beneath it.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-022b"></a>

### 26. Open the output method

**Do:** Double-click M_WriteOutputs.

**Expect:** The method that writes the raw outputs opens in the editor.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-023a"></a>

### 27. Expand the Cell folder

**Do:** Click the arrow beside 01_Cell.

**Expect:** Pusher, Sequences, Types and FB_CellUnit appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-023"></a>

### 28. Inspect the project Unit

**Do:** Open FB_CellUnit beneath 01_Cell.

**Expect:** The Unit extends FB_UnitBase and publishes Pusher. Its HOME and AUTO chain instances follow in the VAR block below.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-023b"></a>

### 29. Show the Unit methods

**Do:** Click the arrow beside FB_CellUnit.

**Expect:** Setup, OnCyclic, _M_Dispatch and the other methods appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-023c"></a>

### 30. Open the Unit logic

**Do:** Double-click _M_Dispatch beneath FB_CellUnit.

**Expect:** The Unit dispatch opens. It runs the HOME or AUTO chain for the active mode.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-024a"></a>

### 31. Expand the Pusher folder

**Do:** Click the arrow beside Pusher.

**Expect:** FB_PusherEM appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-024"></a>

### 32. Inspect the project EM

**Do:** Open FB_PusherEM beneath 01_Cell/Pusher.

**Expect:** The EM extends FB_EquipmentModuleBase and contains one library cylinder.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-024b"></a>

### 33. Show the EM methods

**Do:** Click the arrow beside FB_PusherEM.

**Expect:** Setup, the recipe methods, OnCyclic and _M_Dispatch appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-024c"></a>

### 34. Open the EM logic

**Do:** Double-click _M_Dispatch beneath FB_PusherEM.

**Expect:** The PUSH and RETRACT command logic opens.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-025a"></a>

### 35. Expand the sequences folder

**Do:** Click the arrow beside Sequences.

**Expect:** The Mode folder appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-025b"></a>

### 36. Expand the mode chains

**Do:** Click the arrow beside Mode.

**Expect:** FB_CellAuto and FB_CellHome appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-025"></a>

### 37. Inspect the HOME chain

**Do:** Open FB_CellHome beneath 01_Cell/Sequences/Mode.

**Expect:** The HOME chain issues RETRACT through inherited sequence services.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-025c"></a>

### 38. Show the HOME chain methods

**Do:** Click the arrow beside FB_CellHome.

**Expect:** Setup and M_Run appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-025d"></a>

### 39. Open the HOME steps

**Do:** Double-click M_Run beneath FB_CellHome.

**Expect:** The HOME chain steps open as one CASE _step OF block.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-026"></a>

### 40. Inspect the AUTO chain

**Do:** Open FB_CellAuto beneath 01_Cell/Sequences/Mode.

**Expect:** The AUTO chain issues PUSH and honors Stop at end of cycle.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-026a"></a>

### 41. Show the AUTO chain methods

**Do:** Click the arrow beside FB_CellAuto.

**Expect:** Setup and M_Run appear.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-026b"></a>

### 42. Open the AUTO steps

**Do:** Double-click M_Run beneath FB_CellAuto.

**Expect:** The AUTO chain steps open as one CASE _step OF block.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-027"></a>

### 43. Verify task timing

**Do:** Double-click PlcTask (PlcTask) in the IEC project.

**Expect:** Solution Explorer jumps to PlcTask beneath SYSTEM > Tasks. That node holds the task settings.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-027a"></a>

### 44. Open the task settings

**Do:** Double-click PlcTask beneath SYSTEM > Tasks.

**Expect:** The Task tab opens. Cycle ticks reads 10, shown as 10.000 ms.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-028"></a>

### 45. Verify boot autostart

**Do:** Double-click the Fraktal_Starter PLC container, the node directly beneath PLC.

**Expect:** The Project tab opens. Autostart Boot Project is not ticked before any activation.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-029"></a>

### 46. Open the PLC project menu

**Do:** Right-click Fraktal_Starter Project in Solution Explorer.

**Expect:** The project context menu includes Check all objects.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-030a"></a>

### 47. Point at Check all objects

**Do:** Move the pointer to Check all objects in the context menu.

**Expect:** The entry is highlighted.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-030"></a>

### 48. Check all PLC objects

**Do:** Click Check all objects.

**Expect:** The native object check runs. The status bar returns to Ready and Error List stays at 0 Errors.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-031"></a>

### 49. Inspect compiler diagnostics

**Do:** Open Error List after the object check.

**Expect:** The compiler reports zero errors and zero warnings; investigate any other result.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-032a"></a>

### 50. Open the Build menu

**Do:** Click Build on the menu bar and point at Build Solution.

**Expect:** Build Solution is highlighted.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-032"></a>

### 51. Build the whole solution

**Do:** Click Build Solution.

**Expect:** The complete TwinCAT application build completes.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-033"></a>

### 52. Open compiler output

**Do:** Open Output.

**Expect:** The Output pane is visible.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-034a"></a>

### 53. Open the output source list

**Do:** Click the Show output from box in the Output pane.

**Expect:** The list includes Build.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-034"></a>

### 54. Inspect the full build output

**Do:** Select Build in the Output pane selector.

**Enter:**

**Show output from**

```text
Build
```

**Expect:** The Build pane ends with 2 succeeded or up-to-date, 0 failed. This full build is distinct from Check all objects.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-035"></a>

### 55. Open target selection

**Do:** Open Choose Target System.

**Expect:** Available runtime targets are listed.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-036"></a>

### 56. Select the isolated simulator

**Do:** Check the target box on the toolbar.

**Expect:** It reads <Local>: the isolated simulation runtime on this PC.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-037"></a>

### 57. Verify target identity

**Do:** Compare the selected runtime AMS Net ID and ADS port with the approved capture-environment record.

**Expect:** The identities match exactly; a mismatch stops the procedure.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-038"></a>

### 58. Activate the identified configuration

**Do:** Click Activate Configuration on the toolbar.

**Expect:** The dialog names project Starter and target <Local>. Autostart PLC Boot Project(s) is not ticked. Click OK.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-039"></a>

### 59. Complete the isolated restart

**Do:** Click OK in Restart TwinCAT System in Run Mode.

**Expect:** TwinCAT restarts the identified runtime in Run mode.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-039a"></a>

### 60. Wait for Run mode

**Do:** Wait until the restart finishes.

**Expect:** The IDE is usable again and the runtime is in Run mode. The PLC application is not running yet.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-040"></a>

### 61. Recheck boot autostart

**Do:** Reopen the PLC container boot-project setting after activation.

**Expect:** Autostart Boot Project is still not ticked.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-041"></a>

### 62. Log in to the PLC application

**Do:** Click Login on the PLC toolbar.

**Expect:** TwinCAT PLC Control says application Port_851 does not exist on the device and offers to create and download it. Click Yes.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-042"></a>

### 63. Download the application

**Do:** Wait for the download to finish.

**Expect:** The editor tabs read [Online]. Start and Logout are available; the PLC is still stopped.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-043"></a>

### 64. Start the simulated PLC

**Do:** Click Start on the PLC toolbar.

**Expect:** Stop becomes available: the application is running.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-044"></a>

### 65. Verify the idle station

**Do:** Click the MAIN [Online] tab.

**Expect:** Live values appear. USE_SIMULATION and every setup flag read TRUE.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-starter-044a"></a>

### 66. Expand the Cell Unit

**Do:** Click the plus sign beside Cell.

**Expect:** Execute, Abort, Busy and Done read FALSE: no command is active.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).
