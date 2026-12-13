# Copy the starter and rename it as your machine

Start every machine from a copy of the starter, never from the downloaded folder itself. This chapter copies the folder in File Explorer, opens the copy, and renames the solution, the TwinCAT project and the PLC project to `MyMachine`. Use your own machine name wherever `MyMachine` appears. No code changes here, so the copy must still build at the end.

Do [the unmodified starter walkthrough](STARTER.md) first. The IDE applies each rename to the files on disk: after Save All the folder holds `MyMachine.slnx`, `MyMachine.tsproj` and `MyMachine_PLC/MyMachine_PLC.plcproj`.

After the PLC project folder is renamed, close the app and update the 16 `Compile Include` links and six `Folder Include` entries in `StarterTests.plcproj` from `Fraktal_Starter` to `MyMachine_PLC`. Keep the logical `Link` labels. The [hand-authoring exercise](../../../../../FraktalCore/PLC/TwinCAT/Starter/HAND_AUTHORING.md) explains how to verify those paths and rename the application root from Cell to Line.

Every action below has a stable capture ID. This draft has not completed screenshot review or second-person clean-machine acceptance.

<a id="tc3-rename-001"></a>

### 1. Close the starter solution

**Do:** In the IDE open File and click Close Solution.

**Expect:** The IDE closes the solution, or first asks whether to save.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-002"></a>

### 2. Save pending changes

**Do:** If Save changes to the following items? appears, click Save.

**Expect:** The solution closes and the Visual Studio start window returns.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-004"></a>

### 3. Go to the downloaded starter

**Do:** In File Explorer click the address bar and type the folder that contains the downloaded Starter folder.

**Enter:**

**Address**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\TwinCAT
```

**Expect:** The address bar holds the path. Press Enter to go there.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-005"></a>

### 4. Copy the Starter folder

**Do:** Click the Starter folder once, then press Ctrl+C.

**Expect:** Starter is selected and copied.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-006"></a>

### 5. Go to your machines folder

**Do:** Click the address bar, type the folder where you keep machine projects and press Enter.

**Enter:**

**Address**

```text
C:\Fraktal\Machines
```

**Expect:** The folder opens. Here it is still empty.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-007"></a>

### 6. Paste the copy

**Do:** Press Ctrl+V.

**Expect:** A Starter folder appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-008"></a>

### 7. Type the machine name

**Do:** Click the pasted Starter folder, press F2 and type the name.

**Enter:**

**Folder name**

```text
MyMachine
```

**Expect:** The name box holds MyMachine.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-009"></a>

### 8. Confirm the folder name

**Do:** Press Enter.

**Expect:** The folder is named MyMachine.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-010"></a>

### 9. Look inside the copy

**Do:** Double-click MyMachine.

**Expect:** Starter.slnx, Starter.tsproj and the Fraktal_Starter folder are still named after the starter.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-011"></a>

### 10. Open the solution picker

**Do:** In the Visual Studio start window click Open a project or solution.

**Expect:** The Open Project/Solution dialog appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-012"></a>

### 11. Enter the copied solution path

**Do:** Type the path of Starter.slnx inside your copy in File name, then click Open.

**Enter:**

**File name**

```text
C:\Fraktal\Machines\MyMachine\Starter.slnx
```

**Expect:** The copied solution starts loading.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-013"></a>

### 12. Check the copy is open

**Do:** Wait for Solution Explorer to fill.

**Expect:** Solution 'Starter' shows one TwinCAT project named Starter.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-014"></a>

### 13. Start renaming the solution

**Do:** Right-click Solution 'Starter' and point at Rename.

**Expect:** Rename is highlighted in the context menu.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-015"></a>

### 14. Type the solution name

**Do:** Click Rename and type the name.

**Enter:**

**Solution name**

```text
MyMachine
```

**Expect:** The name box holds MyMachine.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-016"></a>

### 15. Confirm the solution name

**Do:** Press Enter.

**Expect:** The top node reads Solution 'MyMachine'.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-017"></a>

### 16. Start renaming the TwinCAT project

**Do:** Right-click the TwinCAT project Starter beneath the solution and point at Rename.

**Expect:** Rename is highlighted in the context menu.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-018"></a>

### 17. Type the project name

**Do:** Click Rename and type the name.

**Enter:**

**Project name**

```text
MyMachine
```

**Expect:** The name box holds MyMachine.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-019"></a>

### 18. Confirm the project name

**Do:** Press Enter.

**Expect:** The project node and the title bar read MyMachine.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-020"></a>

### 19. Expand the PLC branch

**Do:** Click the arrow beside PLC.

**Expect:** The PLC project Fraktal_Starter appears.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-021"></a>

### 20. Start renaming the PLC project

**Do:** Right-click Fraktal_Starter beneath PLC and point at Rename.

**Expect:** Rename is highlighted in the context menu.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-022"></a>

### 21. Type the PLC project name

**Do:** Click Rename and type the name.

**Enter:**

**PLC project name**

```text
MyMachine_PLC
```

**Expect:** The name box holds MyMachine_PLC.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-023"></a>

### 22. Accept the rename warning

**Do:** Press Enter, read the TwinCAT PLC Control warning, then click Yes.

**Expect:** The warning says a renamed application needs an online change. Nothing is online yet, so Yes is correct.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-024"></a>

### 23. Check the PLC project name

**Do:** Wait for Solution Explorer to refresh.

**Expect:** The PLC project, its Project node and its Instance node read MyMachine_PLC.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-025"></a>

### 24. Save everything

**Do:** Open File and click Save All.

**Expect:** The IDE writes the renamed solution and projects to disk.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-026"></a>

### 25. Check the saved tree

**Do:** Look at Solution Explorer after saving.

**Expect:** Solution, TwinCAT project and PLC project all carry the new names.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-027"></a>

### 26. Build the renamed solution

**Do:** Open Build and click Build Solution.

**Expect:** The build starts.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-028"></a>

### 27. Read the build result

**Do:** Open Output and select Build in Show output from.

**Expect:** The Build pane ends with 2 succeeded or up-to-date, 0 failed.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="tc3-rename-029"></a>

### 28. Check the files on disk

**Do:** Return to File Explorer and press F5.

**Expect:** The folder holds MyMachine.slnx, MyMachine.tsproj and MyMachine_PLC.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).
