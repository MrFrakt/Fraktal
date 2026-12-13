# Add a module to the Allen-Bradley starter by hand

This chapter adds a module to your Studio 5000 project by hand: a passive part-present sensor beneath the Pusher, published as `Cell.Pusher.PartPresent`. It is passive on purpose: HOME and AUTO gain no new condition, so the station runs as before. You declare its type member and identity, create its tags, call the released digital-input instruction, register it in the manifest, verify, export, download to Echo and watch it follow a simulated input.

Before you start: finish *Build and run the Allen-Bradley starter*, so `Starter.ACD` exists and your Echo controller is the download target. Keep the runtime library revision the starter pinned.

After the export, run the L5X lint from the repository root on your file; it must exit 0 and list four modules, `Cell.Pusher.PartPresent` among them:

```powershell
python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_native_lint.py C:\Fraktal\Projects\StarterSensor.L5X FraktalCore/PLC/Allen-Bradley/Library/Fraktal_AB_Runtime_0.2.6.L5X
```

Renaming the root from `Cell` to `Line` is not a Studio procedure: it touches about 127 names and the root's text pool, so it is an edit of the exported L5X. It is written out, without screenshots, in [the starter's hand-authoring notes](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/HAND_AUTHORING.md#rename-the-root-instance).

Every action below has a stable capture ID. The screenshots were taken on a development host, not on the qualified capture machine, and are drafts pending human review. Nobody new to the project has followed this chapter yet. Click a picture to open it at full size.

Code is the native [starter](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md). The screenshot manifest is the authored step list; this Markdown is its readable projection. Regenerate it with the public capture tool when the step text changes.

## Add a type member for the sensor

<a id="ab-hand-authoring-001"></a>

### 1. Open your Starter project

**Do:** Open the Starter.ACD you built in the starter chapter, offline.

**Expect:** The Controller Organizer shows the four programs of MainTask and the released FRK_ Add-On Instructions.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-002"></a>

### 2. Select the Pusher type

**Do:** Expand Assets, Data Types and User-Defined, and select FRK_T_PusherEm.

**Expect:** FRK_T_PusherEm is selected in the User-Defined list. It is the type of the Pusher module, so a member added here appears in Cell.Pusher.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-003"></a>

### 3. Open the type

**Do:** Double-click FRK_T_PusherEm.

**Expect:** The data type editor lists the Pusher's members: Status, OutImm, CatalogCount, Catalog, Timing and Cylinder, then an empty Add Member row.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-004"></a>

### 4. Name the member and its type

**Do:** Click Add Member, type the name, press Tab and type the data type.

**Enter:**

**Name**

```text
PartPresent
```

**Data Type**

```text
FRK_T_CanonicalLeafTypedCommands0V61S3b
```

**Expect:** The new row holds PartPresent and FRK_T_CanonicalLeafTypedCommands0V61S3b, the released leaf type for a module with no commands.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-005"></a>

### 5. Confirm the row

**Do:** Press Enter.

**Expect:** PartPresent is a member. The Properties pane shows its External Access, Read/Write by default.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-006"></a>

### 6. Open External Access

**Do:** In the Properties pane, open the External Access list.

**Expect:** The list offers Read/Write, Read Only and None.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-007"></a>

### 7. Make it Read Only

**Do:** Choose Read Only.

**Enter:**

**External Access**

```text
Read Only
```

**Expect:** External Access reads Read Only: a client may read the sensor's published record but never write it.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-008"></a>

### 8. Apply the change

**Do:** Click OK.

**Expect:** Studio warns that tags use this type and asks Change data type?. Adding a member keeps the existing values.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-009"></a>

### 9. Accept

**Do:** Click Yes.

**Expect:** The editor closes; FRK_T_PusherEm now carries PartPresent.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Give the sensor its identity

<a id="ab-hand-authoring-010"></a>

### 10. Open the controller tags

**Do:** Scroll the organizer to the top and double-click Controller Tags.

**Expect:** The tag editor opens on Edit Tags, with Cell, the root Unit, first.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-011"></a>

### 11. Find Cell.Pusher

**Do:** Click Monitor Tags, expand Cell, scroll to the end of its members and expand Cell.Pusher.

**Expect:** Cell.Pusher lists its members; PartPresent is the last one.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-012"></a>

### 12. Open its Status

**Do:** Expand Cell.Pusher.PartPresent and its Status.

**Expect:** Status holds Name, DisplayNameKey, TypeKey, ModuleType, State, FaultActive and Diagnostic. The three strings are empty and ModuleType is 0.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-013"></a>

### 13. Enter the name

**Do:** Click the Value of Status.Name, click its ... button, type the name and click OK.

**Enter:**

**Status.Name**

```text
Cell.Pusher.PartPresent
```

**Expect:** The String Browser holds Cell.Pusher.PartPresent: the qualified path the module is published under.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-014"></a>

### 14. Enter the other values

**Do:** Set DisplayNameKey and TypeKey the same way, then click the ModuleType value, type 3 and press Enter.

**Enter:**

**Status.DisplayNameKey**

```text
project.module.partPresent
```

**Status.TypeKey**

```text
std.moduleType.digitalInput
```

**Status.ModuleType**

```text
3
```

**Expect:** Name, DisplayNameKey and TypeKey hold their strings and ModuleType is 3, a control module. These are initial values: the download takes them to the controller.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Add the controller tags

<a id="ab-hand-authoring-015"></a>

### 15. Create the sensor instance

**Do:** Press Ctrl+W. Type the name, set Data Type and set External Access to None.

**Enter:**

**Name**

```text
NativeR1PartPresent
```

**Data Type**

```text
FRK_M_DigitalInputR8RevL1
```

**External Access**

```text
None
```

**Expect:** New Tag holds NativeR1PartPresent, a FRK_M_DigitalInputR8RevL1 instance: the released digital-input Add-On Instruction.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-016"></a>

### 16. Create its registrar

**Do:** Click Create. Press Ctrl+W again and enter the registrar.

**Enter:**

**Name**

```text
NativeModule4
```

**Data Type**

```text
FRK_NativeRegisterModuleV1
```

**External Access**

```text
None
```

**Expect:** NativeModule4 of type FRK_NativeRegisterModuleV1, External Access None: the instance that adds the sensor to the manifest.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-017"></a>

### 17. Create its header revision

**Do:** Click Create, press Ctrl+W and enter the revision counter.

**Enter:**

**Name**

```text
FRK_Cell_HeaderRevision3
```

**Data Type**

```text
DINT
```

**External Access**

```text
Read Only
```

**Expect:** FRK_Cell_HeaderRevision3, a DINT, External Access Read Only: the revision the sensor's published header carries.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-018"></a>

### 18. Create the simulated input

**Do:** Click Create, press Ctrl+W and enter the simulation input.

**Enter:**

**Name**

```text
FRK_Cell_PartPresentInput
```

**Data Type**

```text
DINT
```

**External Access**

```text
Read/Write
```

**Expect:** FRK_Cell_PartPresentInput, a DINT, External Access Read/Write: the value the simulated sensor reads while USE_SIMULATION is set.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-019"></a>

### 19. Check the four tags

**Do:** Click Create.

**Expect:** Edit Tags lists NativeR1PartPresent, NativeModule4, FRK_Cell_HeaderRevision3 and FRK_Cell_PartPresentInput at its end.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Call the sensor

<a id="ab-hand-authoring-020"></a>

### 20. Open the Pusher routine

**Do:** In FRK_CellOwner, double-click the Pusher routine and press Ctrl+End.

**Expect:** The cursor is at the end of the routine, after the Pusher's Retracted assignment (line 153).

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-021"></a>

### 21. Add the sensor call

**Do:** Press Enter and type the lines below.

**Enter:**

**Lines**

```text
NativeR1PartPresent.RawValue := 0;
NativeR1PartPresent.RawQuality := 0;
IF USE_SIMULATION THEN
    NativeR1PartPresent.RawValue := FRK_Cell_PartPresentInput;
    NativeR1PartPresent.RawQuality := 1;
END_IF;
FRK_M_DigitalInputR8RevL1(NativeR1PartPresent, Cell.Pusher.PartPresent,
    FRK_Cell_HeaderRevision3, FRK_Cell_CanonicalGeneration);
```

**Expect:** Lines 154 to 161 feed the sensor its raw value and quality - the simulation input while USE_SIMULATION is set, and 0 and bad quality otherwise - and call FRK_M_DigitalInputR8RevL1 on Cell.Pusher.PartPresent. The root's scan revision covers the call.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Register the sensor

<a id="ab-hand-authoring-022"></a>

### 22. Open the registration

**Do:** Expand FRK_NativeRegistration, double-click Main and press Ctrl+End.

**Expect:** Stage 6 registers the read view and moves to stage 7; ELSE starts the seal.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-023"></a>

### 23. Insert stage 6

**Do:** Renumber the view registrar from 6 to 7 and its successor from 7 to 8, then insert the new stage 6 above it.

**Expect:** Stage 6 registers Cell.Pusher.PartPresent with the empty catalogue and moves to 7 on Done or Error; stage 7 registers the view and moves to 8. An Error leaves the manifest truncated and the seal refuses it.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-037"></a>

### 24. Restart the sensor's registrar

**Do:** Press Ctrl+Home and, in stage 0, add the line below after NativeView1.Restart := 1;.

**Enter:**

**Line**

```text
NativeModule4.Restart := 1;
```

**Expect:** Stage 0 sets the Restart of every registrar, NativeModule4 among them, so a return from Program to Run registers the sensor again from its first phase.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Verify and export

<a id="ab-hand-authoring-024"></a>

### 25. Open Logic

**Do:** Click Logic.

**Expect:** The Logic menu lists Verify.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-025"></a>

### 26. Verify the controller

**Do:** Point to Verify and click Controller.

**Expect:** The submenu offers Routine and Controller.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-026"></a>

### 27. Read the result

**Do:** Wait for the Errors pane.

**Expect:** Verifying Controller ... Complete - 0 error(s), 0 warning(s).

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-027"></a>

### 28. Save, then export

**Do:** Press Ctrl+S, then click File.

**Expect:** The File menu lists Save As.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-028"></a>

### 29. Export an L5X

**Do:** Click Save As, choose Logix Designer XML File (*.L5X) and name the file.

**Enter:**

**File name**

```text
StarterSensor
```

**Save as type**

```text
Logix Designer XML File (*.L5X)
```

**Expect:** Save As will write StarterSensor.L5X beside your project. The open project stays Starter.ACD.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-029"></a>

### 30. Check the export

**Do:** Click Save.

**Expect:** Exporting ... Complete - 0 error(s), 0 warning(s). Run the native lint on StarterSensor.L5X now (see below): it lists four modules.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Download and check on Echo

<a id="ab-hand-authoring-030"></a>

### 31. Download

**Do:** Click Communications.

**Expect:** The menu lists Download; the path is your Echo controller from the starter chapter.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-031"></a>

### 32. Check the target

**Do:** Click Download.

**Expect:** The Download dialog names the connected controller, its path and serial number. Continue only if they are your Echo controller's.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-032"></a>

### 33. Return to Remote Run

**Do:** Click Download.

**Expect:** Download elapsed time ... Complete - 0 error(s), 0 warning(s). Studio asks to change the mode back to Remote Run.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-033"></a>

### 34. Online

**Do:** Click Yes.

**Expect:** Studio is online with the controller in Rem Run.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-034"></a>

### 35. Watch the registration

**Do:** Open View, Watch, and add the tags below to the Quick Watch.

**Enter:**

**Tags**

```text
NativeRegistrationStage, NativeModule4.Error, FRK_Cell_PartPresentInput, NativeR1PartPresent.OutImm_Value, NativeR1PartPresent.OutImm_Quality
```

**Expect:** NativeRegistrationStage is 8 and NativeModule4.Error is 0: registration ran through the sensor's stage 6 without an error and went on to the seal. The sensor reads 0 with quality 1.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-035"></a>

### 36. Set the simulated input

**Do:** Click the Value of FRK_Cell_PartPresentInput, type 1 and press Enter.

**Enter:**

**FRK_Cell_PartPresentInput**

```text
1
```

**Expect:** OutImm_Value follows to 1, with quality 1.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hand-authoring-036"></a>

### 37. Set it back

**Do:** Type 0 in the same Value and press Enter.

**Enter:**

**FRK_Cell_PartPresentInput**

```text
0
```

**Expect:** OutImm_Value returns to 0. Go offline (Communications, Go Offline) when you are done.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).
