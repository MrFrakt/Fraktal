# Add a module and rename the root by hand in TIA Portal

This chapter changes a copy of the TIA starter by hand, as [Add PartPresent and rename the TIA starter root](../../../../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md) describes: it adds a passive digital input, PartPresent, from the runtime library to the Pusher and renames the root Unit from Cell to Line. Every edit is made in TIA Portal's editors; nothing is generated. Start from the starter built as in the [starter chapter](STARTER.md), saved under a new project folder.

The chapter shows starter 0.3.0. Pictures that look the same on 0.2.2 were kept; a comparison report says why each one still holds.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

## Add the PartPresent module

<a id="tia-hand-authoring-001"></a>

### 1. Open your copy of the starter

**Do:** Open your copy of the TIA starter project in TIA Portal; keep the original untouched.

**Expect:** Portal reports that the project Starter was opened successfully.

<a id="tia-hand-authoring-002"></a>

### 2. Open the Station data block

**Do:** Click Project view. Under PLC_1 > Program blocks double-click Station [DB38].

**Expect:** The Station data block opens: CylinderHal, SimHoldCylinder, SimFeedbackBlocked and Abort.

<a id="tia-hand-authoring-003"></a>

### 3. Insert a row

**Do:** Right-click the row below CylinderHal and click Insert row.

**Expect:** The context menu offers Insert row, which inserts above the clicked row.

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

<a id="tia-hand-authoring-005"></a>

### 5. Match the cylinder HAL's access

**Do:** Untick Accessible from HMI/OPC UA/Web API for PartPresentHal. Portal then clears Writable and Visible in HMI engineering too.

**Expect:** PartPresentHal has the same external access as CylinderHal: the HAL is not published to the HMI.

<a id="tia-hand-authoring-006"></a>

### 6. Open the Pusher's interface

**Do:** Double-click FB_PusherEM [FB6]. If only the code shows, click the small down arrow above it to open the block interface.

**Expect:** InOut holds CylinderHal. The sensor belongs to the Pusher, so its HAL and its module go into this block.

<a id="tia-hand-authoring-007"></a>

### 7. Add the HAL parameter to the Pusher

**Do:** Right-click CylinderHal under InOut, click Add row, type PartPresentHal, press Tab, type "ST_DigitalInputHal" and press Enter.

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

<a id="tia-hand-authoring-008"></a>

### 8. Add the PartPresent module

**Do:** Scroll to Cylinder in Static, right-click it, click Add row, type PartPresent, press Tab, type "FB_DigitalInputCM" and press Enter. Untick Writable from HMI/OPC UA/Web API for the new row.

**Enter:**

**Name**

```text
PartPresent
```

**Data type**

```text
"FB_DigitalInputCM"
```

**Expect:** Static holds PartPresent of type "FB_DigitalInputCM", the library's digital input control module, with the same access as Cylinder: accessible and visible, not writable.

<a id="tia-hand-authoring-009"></a>

### 9. Find the cylinder's release

**Do:** Click the small up arrow below the interface to go back to the code. Press Ctrl+F, search for FRK_ChildRelease and click Find.

**Expect:** The editor jumps to the one hit, the release of the Cylinder.

<a id="tia-hand-authoring-010"></a>

### 10. Scan the new child

**Do:** Place the cursor at the start of that line and type the two calls below, each ending with Enter.

**Enter:**

**Code**

```text
"FRK_ChildRelease"(Core := #PartPresent.Core, Execute := #PartPresent.Execute);
#PartPresent(ParentIndex := #Core.RegIndex, Startup := #Startup, Hal := #PartPresentHal);
```

**Expect:** The release and the call of PartPresent stand just before the Cylinder's release, so the Pusher scans the new child once per cycle.

<a id="tia-hand-authoring-011"></a>

### 11. Pass the HAL through the Unit

**Do:** Double-click FB_CellUnit [FB11] and open its interface. Right-click CylinderHal under InOut, click Add row and add PartPresentHal the same way.

**Enter:**

**Name**

```text
PartPresentHal
```

**Data type**

```text
"ST_DigitalInputHal"
```

**Expect:** InOut holds CylinderHal, PartPresentHal and AutoChart. Portal marks the block and the type of AutoChart in red because FB_PusherEM changed; the compile in step 14 clears that.

<a id="tia-hand-authoring-012"></a>

### 12. Extend the Pusher call

**Do:** Go back to the code and search for #Pusher(ParentIndex. Add the PartPresentHal argument after CylinderHal, before the closing parenthesis.

**Enter:**

**After CylinderHal := #CylinderHal**

```text
, PartPresentHal := #PartPresentHal
```

**Expect:** The Unit hands the HAL to the Pusher. The call stays underlined until the compile.

<a id="tia-hand-authoring-013"></a>

### 13. Wire Main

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

**Expect:** Main feeds the new HAL. The call is underlined until the compile.

<a id="tia-hand-authoring-014"></a>

### 14. Compile the software

**Do:** Right-click PLC_1 and click Compile > Software (rebuild all).

**Expect:** Compiling finished (errors: 0; warnings: 0).

## Rename the root and check it online

<a id="tia-hand-authoring-015"></a>

### 15. Rename the root

**Do:** Save the project. In Program blocks right-click Cell [DB39] and click Rename.

**Expect:** The context menu offers Rename (F2).

<a id="tia-hand-authoring-016"></a>

### 16. Type the new name

**Do:** Type Line and press Enter.

**Enter:**

**Name**

```text
Line
```

**Expect:** The name is open for editing. After Enter the data block is called Line; its number stays DB39.

<a id="tia-hand-authoring-017"></a>

### 17. Check Main

**Do:** Look at Main.

**Expect:** Portal renamed the root there too: Main sets "Line".Access.ProviderEnabled and calls "Line", with the PartPresentHal argument and AutoChart unchanged.

<a id="tia-hand-authoring-018"></a>

### 18. Compile again

**Do:** Right-click PLC_1 and click Compile > Software (rebuild all).

**Expect:** Compiling finished (errors: 0; warnings: 0); Line (DB39) is among the compiled blocks.

<a id="tia-hand-authoring-019"></a>

### 19. Download to the simulated CPU

**Do:** Download to device > Hardware and software (only changes) to your identified PLCSIM instance, as in the starter chapter; in the results choose Start module and click Finish.

**Expect:** Downloading to device completed without error; Start modules is set to Start module.

<a id="tia-hand-authoring-020"></a>

### 20. Check the renamed station online

**Do:** Add a watch table with the rows below and click Monitor all.

**Enter:**

**Rows**

```text
"Line".Status.Name, "Line".Pusher.PartPresent.Status.Name, "Line".Pusher.PartPresent.OutImm.Value, "Line".Pusher.PartPresent.OutImm.Quality, "Line".Pusher.Status.Name, "Line".Pusher.Cylinder.Status.Name
```

**Expect:** The root is Line. The new module is Line.Pusher.PartPresent with Value and Quality TRUE, beside Line.Pusher.Cylinder.
