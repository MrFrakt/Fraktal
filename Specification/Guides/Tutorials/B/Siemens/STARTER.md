# Build and run the TIA Portal starter

This chapter builds the TIA starter by hand in TIA Portal V20, downloads it to a simulated CPU, takes a first look in a watch table and prepares the CPU web server for the generic HMI. It does not commission physical I/O or safety.

This chapter builds starter 0.2.1 from its sources; there is no TIA project archive to download. You need TIA Portal V20 and S7-PLCSIM Advanced, and the repository's `Starter` and `Library/RuntimeCandidate` folders on your disk. The paths below use `C:\Fraktal\Source\Fraktal` as the place of that copy; replace it with wherever you cloned or unpacked the repository. Keep the TIA project outside the repository.

The chapter uses PLCSIM Advanced in its PLCSIM (Softbus) mode, which TIA Portal reaches without any network setting. The generic HMI cannot use Softbus: it reaches the CPU web server over the PLCSIM virtual Ethernet adapter (TCP/IP), set up as *Connect the generic HMI* in the starter README describes. Download only to the one simulated instance you identified.

Every action below has a stable capture ID. The screenshots were taken with starter 0.2.1 on the qualified capture machine and are drafts pending human review. Nobody new to the project has followed this chapter yet. To connect the HMI after the last step, continue with *Connect the generic HMI* in the [starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md#connect-the-generic-hmi); the [illustrated HMI chapter](STARTER_HMI.md) then connects the HMI and operates the starter.

Code is the native [starter](../../../../../FraktalCore/PLC/Siemens/Starter/README.md). The screenshot manifest is the authored step list; this Markdown is its readable projection. Regenerate it with the public capture tool when the step text changes.

<a id="tia-starter-001"></a>

### 1. Create the project

**Do:** In the Portal view click Create new project. Enter the project name and a folder outside the repository.

**Enter:**

**Project name**

```text
Starter
```

**Path**

```text
C:\Fraktal\Projects
```

**Expect:** The form holds the name, the path and version V20. The author field shows your Windows account name.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-002"></a>

### 2. Open the project view

**Do:** Click Create. On the First steps page click Open the project view.

**Expect:** Portal reports that the project Starter was opened successfully.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-003"></a>

### 3. Add a device

**Do:** In the project tree double-click Add new device.

**Expect:** The project view shows the empty project Starter.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-004"></a>

### 4. Pick the CPU and its firmware

**Do:** Open Controllers > SIMATIC S7-1500 > CPU > CPU 1516-3 PN/DP and select the article. Change Version to V3.0, then click OK.

**Enter:**

**Article no.**

```text
6ES7 516-3AP03-0AB0
```

**Version**

```text
V3.0
```

**Expect:** Portal proposes V4.0 for this article. V3.0 is the version the starter is qualified on.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-005"></a>

### 5. Skip the confidential-data password

**Do:** In PLC security settings untick Protects the PLC configuration data, then click Next.

**Expect:** The password fields are disabled. A simulated starter does not need this protection.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-006"></a>

### 6. Keep secure communication

**Do:** Leave Only allow secure PG/PC and HMI communication ticked and click Next.

**Expect:** Only secure PG/PC and HMI communication is allowed.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-007"></a>

### 7. Open the access levels

**Do:** Open the Access level without password list.

**Expect:** The default is No access (complete protection), which would need a password.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-008"></a>

### 8. Choose Full access

**Do:** Select Full access (no protection) and click Next.

**Expect:** No password is required. Choose a protection level and passwords before connecting a real machine.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-009"></a>

### 9. Finish the security wizard

**Do:** Check the overview and click Finish.

**Expect:** Confidential data protection is disabled, only secure communication is allowed and access is Full access (no protection).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-010"></a>

### 10. See the CPU in the rack

**Do:** Look at the device view that opens.

**Expect:** The CPU sits in slot 1 and PLC_1 appears in the project tree.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-011"></a>

### 11. Confirm the access level

**Do:** Click the CPU, then Properties > General > Protection & Security > Access control.

**Expect:** Full access (no protection) is selected. A higher level without a password stops the hardware compile.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-012"></a>

### 12. Open the project properties

**Do:** Right-click the project node Starter and click Properties.

**Expect:** The project context menu lists Properties.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-013"></a>

### 13. Allow simulation

**Do:** On the Protection tab tick Support simulation during block compilation, then click OK.

**Expect:** PLCSIM Advanced accepts a download only with this option.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-014"></a>

### 14. Set the CPU address

**Do:** Select the CPU's first PROFINET interface: PROFINET interface_1 in the device overview, or the green X1 port on the CPU. Open Properties > Ethernet addresses and set the IP address and subnet mask.

**Enter:**

**IP address**

```text
192.168.252.1
```

**Subnet mask**

```text
255.255.255.0
```

**Expect:** The interface uses the address your PLCSIM Advanced instance will take with the first download.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-015"></a>

### 15. Choose the input module

**Do:** In the Hardware catalog open DI > DI 16x24VDC BA and select its article. Under Information at the bottom of the catalog, check Article no. and set Version to V1.0.

**Enter:**

**Article no.**

```text
6ES7 521-1BH10-0AA0
```

**Version**

```text
V1.0
```

**Expect:** Information shows the full article number 6ES7 521-1BH10-0AA0 and version V1.0. Slots 2 and 3 are still free.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-016"></a>

### 16. Insert the input module, choose the output module

**Do:** Drag the selected DI article into slot 2. Then open DQ > DQ 16x24VDC/0.5A BA, select its article and set its Version to V1.0 the same way.

**Enter:**

**Article no.**

```text
6ES7 522-1BH10-0AA0
```

**Version**

```text
V1.0
```

**Expect:** The DI module occupies slot 2. Information shows 6ES7 522-1BH10-0AA0, version V1.0; drag it into slot 3 next.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-017"></a>

### 17. Check the I/O addresses

**Do:** Drag the DQ article into slot 3. Select the DQ module and open Properties > Output 0 - 15 > I/O addresses.

**Expect:** The outputs start at address 0, so the first channel is Q0.0. The DI module starts at I0.0 the same way.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-018"></a>

### 18. Add a tag table

**Do:** Save the project with Ctrl+S. Under PLC tags double-click Add new tag table.

**Expect:** The project is saved and PLC tags is expanded.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-019"></a>

### 19. Enter the cylinder tags

**Do:** Rename the new table with F2. Enter each tag in its own row, pressing Enter after every cell.

**Enter:**

**Table name**

```text
StarterIO
```

**_CylinderExtended**

```text
Bool %I0.0
```

**_CylinderRetracted**

```text
Bool %I0.1
```

**_CylinderExtend**

```text
Bool %Q0.0
```

**_CylinderRetract**

```text
Bool %Q0.1
```

**Expect:** Four Bool tags on the first channels of the DI and DQ modules. The table name is free.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-020"></a>

### 20. Add external source files

**Do:** Under External source files double-click Add new external file.

**Expect:** A file dialog opens.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-021"></a>

### 21. Select the 116 library sources

**Do:** In File name type the library source folder of your copy of the repository and press Enter. Click a file, press Ctrl+A to select all files, then click Open. If the dialog lists only some file types, set the filter at the right of File name to All sources.

**Enter:**

**Folder (example; use your copy)**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\Siemens\Library\RuntimeCandidate\src
```

**Expect:** The address bar shows the src folder and File name lists the selected files: all 116, with .udt, .db and .scl shown.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-022"></a>

### 22. Generate the first batch

**Do:** Click 00_000_ST_Diagnostic.udt, then Shift+click 08_FRK_Views.db (97 files). Right-click the selection and click Generate blocks from source.

**Expect:** The selection ends at 08_FRK_Views.db; the rows above it, scrolled up to 00_000_ST_Diagnostic.udt, are selected as well.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-023"></a>

### 23. Confirm the generation

**Do:** Click OK.

**Expect:** Portal warns that generation may overwrite existing blocks. Nothing exists yet.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-024"></a>

### 24. Read the first result

**Do:** Look at Info > Compile.

**Expect:** Every import ends with 0 errors, 0 warnings. Filtering the list to errors shows none.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-025"></a>

### 25. Generate the second batch

**Do:** Select 10_Registry.scl down to 22_CylinderApi.scl (19 files), right-click and click Generate blocks from source, then OK.

**Expect:** The 19 service sources starting 10_ to 22_ are selected.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-026"></a>

### 26. Expect errors on the first pass

**Do:** Show only errors in Info > Compile: switch off the yellow warning and blue info buttons, keep the red error button on.

**Expect:** Blocks call blocks that come later in the same batch, so the first pass reports tags that are not defined yet.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-027"></a>

### 27. Generate the second batch again

**Do:** Keep the same selection and generate it once more. Then switch the blue info button back on so the result lines show.

**Expect:** External source files reports 0 errors and 0 warnings.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-028"></a>

### 28. Add the System sources

**Do:** Use Add new external file again. Open the folder src\System of the starter, select all seven files and click Open.

**Enter:**

**Folder (example; use your copy)**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\Siemens\Starter\src\System
```

**Expect:** The All sources filter shows the seven System sources, 30_CellAutoChart.db among them, and hides StarterIO.xml.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-029"></a>

### 29. Add the Cell sources

**Do:** Use Add new external file once more and open src\Cell. Click 24_000_ST_CellParCfg.udt, Shift+click 29_FB_CellUnit.scl and click Open. Do not use Ctrl+A here: it also selects the Pusher folder, and Open would then open that folder instead.

**Enter:**

**Folder (example; use your copy)**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\Siemens\Starter\src\Cell
```

**Expect:** Seven files are selected: the four Cell types, 28_20_FB_CellAutoGraph.scl, 28_CellChains.scl and 29_FB_CellUnit.scl. The All sources filter hides the two .xml blocks; the Pusher folder is not selected.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-030"></a>

### 30. Add the Pusher sources

**Do:** Use Add new external file a last time and open src\Cell\Pusher. Select all five files and click Open.

**Enter:**

**Folder (example; use your copy)**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\Siemens\Starter\src\Cell\Pusher
```

**Expect:** Five files are selected. With System and Cell that makes the 19 starter sources.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-031"></a>

### 31. Generate the starter types

**Do:** Select 23_000 to 24_003 (8 files) and generate them, then OK.

**Expect:** The four data contracts of the Pusher and of the Cell are generated.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-032"></a>

### 32. Generate the chains

**Do:** Select 25_F_StarterIo.scl, 26_FB_CylinderSim.scl, 27_FB_PusherEM.scl and 28_CellChains.scl with Ctrl+click, leaving out 28_20_FB_CellAutoGraph.scl and 29_FB_CellUnit.scl. Right-click, click Generate blocks from source, then OK.

**Expect:** Info > Compile reports no errors. FB_CellAutoGraph and FB_CellUnit are generated after the GRAPH and LAD blocks are imported.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-033"></a>

### 33. Open the version control interface

**Do:** In the project tree open Version control interface and double-click Add new workspace. In Workspace_1 click the configure button at the top of the workspace pane, enter the folder src\Cell of your copy of the repository as Workspace path and click OK.

**Enter:**

**Workspace folder (example; use your copy)**

```text
C:\Fraktal\Source\Fraktal\FraktalCore\PLC\Siemens\Starter\src\Cell
```

**Expect:** The workspace lists 28_10_FB_GRAPH_CellAuto.xml and 28_30_FB_LD_CellAuto.xml. TIA Portal keeps its workspace data in a .vci folder that it creates in src\Cell.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-034"></a>

### 34. Import the LAD block

**Do:** Drag 28_30_FB_LD_CellAuto.xml from the workspace onto Program blocks.

**Expect:** TIA Portal reports Import has been completed successfully. FB_LD_CellAuto is in Program blocks.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-035"></a>

### 35. Import the GRAPH block

**Do:** Drag 28_10_FB_GRAPH_CellAuto.xml from the workspace onto Program blocks.

**Expect:** TIA Portal reports Import has been completed successfully. FB_GRAPH_CellAuto is in Program blocks.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-036"></a>

### 36. Generate the GRAPH wrapper and the Unit

**Do:** Under External source files select 28_20_FB_CellAutoGraph.scl and 29_FB_CellUnit.scl, right-click, click Generate blocks from source, then OK.

**Expect:** Info > Compile reports no errors. FB_CellUnit selects the SCL rendition of AUTO by default (AUTO_RENDITION = 0).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-037"></a>

### 37. Generate the data blocks

**Do:** Select 30_CellAutoChart.db, 30_Station.db, 31_Cell.db and 32_Sim.db and generate them, then OK.

**Expect:** The four data blocks are generated without errors.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-038"></a>

### 38. Generate Main

**Do:** Generate 40_Main.scl on its own and confirm with OK.

**Expect:** Main replaces the empty OB1 of the new project: 0 errors, 0 warnings.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-039"></a>

### 39. Rebuild all software

**Do:** Right-click PLC_1 and click Compile > Software (rebuild all).

**Expect:** Use rebuild all. Software (only changes) lists only changes and can hide blocks that were never generated.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-040"></a>

### 40. Read the software result

**Do:** Look at Info > Compile when the compile finishes.

**Expect:** Compiling finished (errors: 0; warnings: 0). FB_PusherEM, FB_CellHome, FB_CellAuto, FB_CellAutoGraph, FB_CellUnit, Main, Sim, CellAutoChart and Cell are in the list.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-041"></a>

### 41. Rebuild all hardware

**Do:** Right-click PLC_1 and click Compile > Hardware (rebuild all).

**Expect:** The Compile submenu lists Hardware (rebuild all) beside Software (rebuild all).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-042"></a>

### 42. Read the hardware result

**Do:** Look at Info > Compile when the compile finishes.

**Expect:** Compiling finished with 0 errors and 2 warnings: the CPU has no protection level and its display no password.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-043"></a>

### 43. Start the simulated CPU

**Do:** Open the S7-PLCSIM Advanced Control Panel from the notification area. Keep Online Access on PLCSIM. Under Start Simulated PLC Instance enter an instance name, keep PLC family S7-1500 and click Start.

**Expect:** The instance is listed under Active PLC Instance(s). A new instance takes its IP address from the first download; this one already runs at 192.168.252.1. PLCSIM (Softbus) is reachable from TIA Portal only: the generic HMI later needs TCP/IP, see the starter README.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-044"></a>

### 44. Start the download

**Do:** Right-click PLC_1 and click Download to device > Hardware and software (only changes).

**Expect:** Download to device lists Hardware and software (only changes).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-045"></a>

### 45. Find exactly one device

**Do:** (1) Set Type of the PG/PC interface to PN/IE, PG/PC interface to PLCSIM, never a network card, and Connection to interface/subnet to Direct at slot '1 X1'. (2) Click Start search. (3) Check the result. (4) Click Load.

**Enter:**

**Type of the PG/PC interface**

```text
PN/IE
```

**PG/PC interface**

```text
PLCSIM
```

**Connection to interface/subnet**

```text
Direct at slot '1 X1'
```

**Expect:** Exactly one device is listed: PLC_1, CPU 1516-3 PN/DP, at 192.168.252.1 (a new instance shows no address yet). Never load to a controller you have not identified.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-046"></a>

### 46. Trust the identified CPU

**Do:** Click Connect.

**Expect:** On the first connection the CPU presents a self-signed certificate. Connect only after the one-device check.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-047"></a>

### 47. Replace an older program

**Do:** Only if this dialog appears, click Continue without synchronization.

**Expect:** It appears when the simulated CPU still holds another project. A fresh instance skips it.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-048"></a>

### 48. Check the load preview

**Do:** Keep Stop all for Stop modules and click Load.

**Expect:** The preview confirms that the target is a simulated PLC and that the modules stop for loading.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-049"></a>

### 49. Start the CPU

**Do:** Keep Start module for Start modules and click Finish.

**Expect:** Downloading to device completed without error.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-050"></a>

### 50. Add a watch table

**Do:** Under Watch and force tables double-click Add new watch table.

**Expect:** A watch table is added below Force table.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-051"></a>

### 51. Open the watch table

**Do:** Look at the editor and at Info > General.

**Expect:** Watch table_1 is open and empty. Info still reads Loading completed (errors: 0; warnings: 0).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-052"></a>

### 52. Enter the watch entries

**Do:** Type one entry per row in the Name column. Press Enter until the row is accepted.

**Enter:**

**Row 1**

```text
"Cell".ModeActivePublished
```

**Row 2**

```text
"Cell".Status.State
```

**Row 3**

```text
"Cell".Pusher.Status.State
```

**Row 4**

```text
"Cell".Pusher.Cylinder.Status.State
```

**Row 5**

```text
"Cell".OutImm.Homed
```

**Row 6**

```text
"Cell".AlarmLog.NActive
```

**Row 7**

```text
"Cell".Nameplate.SerialNumber
```

**Row 8**

```text
"Cell".Nameplate.SoftwareVersion
```

**Expect:** Eight rows. The serial number and the software version use display format String.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-053"></a>

### 53. Monitor the values

**Do:** (1) Click Monitor all, the glasses on the watch table toolbar (enlarged). (2) Read the values. (3) Check the CPU operator panel.

**Expect:** Mode 1 (MANUAL), the three Status.State values 0 (READY), Homed TRUE, one active alarm (the simulation notice), serial number 'SN-0001' and software version 'starter-tia-v0.2.1'. The CPU is in RUN.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-054"></a>

### 54. Go offline

**Do:** Click Go offline on the toolbar (Ctrl+M), then double-click Device configuration under PLC_1 and click the CPU.

**Expect:** The toolbar offers Go online again and the device view is open. The web server settings that follow can be edited only offline.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-055"></a>

### 55. Activate the web server

**Do:** Open Properties > Web server > General and tick Activate web server on this module. Click OK on the security note.

**Expect:** Portal notes that the web server reduces protection from unauthorized access.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-056"></a>

### 56. Keep HTTPS only

**Do:** Leave Permit access only with HTTPS ticked.

**Expect:** The web server is active and answers HTTPS only.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-057"></a>

### 57. Check the interface

**Do:** Open Web server > Overview of interfaces.

**Expect:** Portal enabled the web server on PROFINET interface_1 by itself when it was activated. Leave the other interface off.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-058"></a>

### 58. Open the user management

**Do:** Open Web server > User management.

**Expect:** Only Everybody with Minimum rights exists until you add a user.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-059"></a>

### 59. Give the user tag rights

**Do:** In Add new user type a user name. Open its Access level list and, under Tag access, tick Read tags and Write tags.

**Expect:** Read tags and Write tags are ticked; the Access level column then reads Restricted.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-060"></a>

### 60. Set the user password

**Do:** Close the list. In the Password cell click the button, enter the password twice and click OK.

**Expect:** The row shows the user, Restricted and a masked password. Keep the password out of the folders you share.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-061"></a>

### 61. Find the server certificate

**Do:** Open Web server > Security.

**Expect:** Portal created the server certificate PLC-1/Webserver-2 when the web server was activated.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-062"></a>

### 62. Compile the hardware again

**Do:** Right-click PLC_1 and click Compile > Hardware (rebuild all).

**Expect:** Compiling finished (errors: 0; warnings: 2): the same two protection warnings as before.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-starter-063"></a>

### 63. Download the web server settings

**Do:** Right-click PLC_1 and click Download to device > Hardware and software (only changes). If Portal goes straight to asking whether PLC_1 is trustworthy, without a search, it is reconnecting to a previous target: cancel, click Online > Extended download to device and search with the same settings as step 45. Click Connect only after the search lists exactly the one instance. In the load preview click Load; in the results set Start modules to Start module and click Finish.

**Expect:** Downloading to device completed without error. The Info list shows the hardware configuration, with the web server settings, loaded with the software, and the CPU goes to RUN with its web server on. To read the certificate fingerprint and connect the HMI, continue with Connect the generic HMI in the starter README; that needs the PLCSIM instance in TCP/IP mode, not Softbus. The chapter Operate the TIA starter with the generic HMI then shows a first session.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).
