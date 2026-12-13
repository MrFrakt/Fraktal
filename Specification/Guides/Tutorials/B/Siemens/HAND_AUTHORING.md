# Add a module and rename the root by hand in TIA Portal

This chapter changes a copy of the TIA starter by hand, as [Add PartPresent and rename the TIA starter root](../../../../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md) describes: it adds a passive digital input, PartPresent, from the runtime library and renames the root Unit from Cell to Line. Every edit is made in TIA Portal's editors; nothing is generated. Start from the starter built as in the [starter chapter](STARTER.md), saved under a new project folder.

The screenshots were taken with starter 0.2.1 on the qualified capture machine and are drafts pending human review.

<a id="tia-hand-authoring-001"></a>

### 1. Open your copy of the starter

**Do:** Open your copy of the TIA starter project in TIA Portal; keep the original untouched.

**Expect:** Portal reports that the project Starter was opened successfully.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-002"></a>

### 2. Open the Station data block

**Do:** Click Project view. Under PLC_1 > Program blocks double-click Station [DB25].

**Expect:** The Station data block opens: CylinderHal, SimHoldCylinder, SimFeedbackBlocked and Abort.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-003"></a>

### 3. Insert a row

**Do:** Right-click the row below CylinderHal and click Insert row.

**Expect:** The context menu offers Insert row, which inserts above the clicked row.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-004"></a>

### 4. Declare the PartPresent HAL

**Do:** Type the name, press Tab, type the data type and press Enter.

**Enter:**

**Name**

```text
PartPresentHal
```

**Data type**

```text
"ST_DigitalInputHal"
```

**Expect:** Row 3 holds PartPresentHal of type "ST_DigitalInputHal" from the runtime library.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-005"></a>

### 5. Match the cylinder HAL's access

**Do:** Untick Accessible from HMI/OPC UA/Web API, Writable from HMI/OPC UA/Web API and Visible in HMI engineering for PartPresentHal.

**Expect:** PartPresentHal has the same external access as CylinderHal: the HAL is not published to the HMI.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-006"></a>

### 6. Open FB_CellUnit's interface

**Do:** Double-click FB_CellUnit [FB9]. In the interface collapse Input and Output so InOut shows.

**Expect:** InOut holds CylinderHal and AutoChart.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-007"></a>

### 7. Add the HAL parameter

**Do:** Right-click AutoChart, click Add row, type PartPresentHal, press Tab, type "ST_DigitalInputHal" and press Enter.

**Enter:**

**Name**

```text
PartPresentHal
```

**Data type**

```text
"ST_DigitalInputHal"
```

**Expect:** InOut now also holds PartPresentHal.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-008"></a>

### 8. Add the PartPresent module

**Do:** Scroll to Pusher in Static, right-click it, click Add row, type PartPresent, press Tab, type "FB_DigitalInputCM" and press Enter.

**Enter:**

**Name**

```text
PartPresent
```

**Data type**

```text
"FB_DigitalInputCM"
```

**Expect:** Static holds PartPresent of type "FB_DigitalInputCM", the library's digital input control module, right after Pusher.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-009"></a>

### 9. Find the Pusher call

**Do:** In the code press Ctrl+F, search for #Pusher(ParentIndex and click Find.

**Expect:** The editor jumps to the Pusher call in section 4: apply the release, then scan the child.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-010"></a>

### 10. Scan the new child

**Do:** Place the cursor at the end of the Pusher call, press Enter and type the two lines below.

**Enter:**

**Code**

```text
"FRK_ChildRelease"(Core := #PartPresent.Core, Execute := #PartPresent.Execute);
#PartPresent(ParentIndex := #Core.RegIndex, Startup := #Startup, Hal := #PartPresentHal);
```

**Expect:** The release and the call of PartPresent follow the Pusher's, so the Unit scans the new child once per cycle.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-011"></a>

### 11. Wire Main

**Do:** Open Main [OB1]. Before the Cell call set the simulated input's value and quality; add the PartPresentHal argument to the call.

**Enter:**

**Before the call**

```text
"Station".PartPresentHal.Value := TRUE;
"Station".PartPresentHal.Quality := TRUE;
```

**In the call**

```text
PartPresentHal := "Station".PartPresentHal,
```

**Expect:** Main feeds the new HAL. The call is underlined until FB_CellUnit is compiled.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-012"></a>

### 12. Compile the software

**Do:** Right-click PLC_1 and click Compile > Software (rebuild all).

**Expect:** Compiling finished (errors: 0; warnings: 0).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-013"></a>

### 13. Rename the root

**Do:** In Program blocks right-click Cell [DB26] and click Rename.

**Expect:** The context menu offers Rename (F2).

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-014"></a>

### 14. Type the new name

**Do:** Type Line.

**Enter:**

**Name**

```text
Line
```

**Expect:** The data block is called Line; its number stays DB26.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-015"></a>

### 15. Check Main

**Do:** Press Enter and look at Main.

**Expect:** Portal renamed the call too: Main now calls "Line", with the PartPresent argument and AutoChart unchanged.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-016"></a>

### 16. Compile again

**Do:** Right-click PLC_1 and click Compile > Software (rebuild all).

**Expect:** Compiling finished (errors: 0; warnings: 0); Line (DB26) is among the compiled blocks.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-017"></a>

### 17. Download to the simulated CPU

**Do:** Download to device > Hardware and software (only changes) to your identified PLCSIM instance, as in the starter chapter; in the results choose Start module.

**Expect:** Downloading to device completed without error; Start modules is set to Start module.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hand-authoring-018"></a>

### 18. Check the renamed station online

**Do:** Add a watch table with the rows below and click Monitor all.

**Enter:**

**Rows**

```text
"Line".Status.Name, "Line".PartPresent.Status.Name, "Line".PartPresent.OutImm.Value, "Line".PartPresent.OutImm.Quality, "Line".Pusher.Status.Name, "Line".Pusher.Cylinder.Status.Name
```

**Expect:** The root is Line, the new module is Line.PartPresent with Value and Quality TRUE, and the Pusher and Cylinder sit under Line.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).
