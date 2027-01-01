# Develop an equipment module

An equipment module (EM) makes several devices do one job: a clamp with two
cylinders, a pusher that extends, waits and returns, a gripper on an axis. It
offers a few finite commands and carries them out by commanding its children. It
has no I/O of its own and no operating mode.

Read [Develop a control module](CONTROL_MODULES.md) first. An EM has the same
contract, the same command handshake and the same fault texts. This guide covers
what is different: children, steps across several devices, rollup and recipes.

The running example is the starter's **Pusher**, `FB_PusherEM`. It owns one
cylinder and offers `PUSH` (extend, dwell, retract) and `RETRACT`. Code excerpts
are from the shipped source; `...` marks lines left out.

## Do you need an equipment module?

| You have | Use |
|---|---|
| One device | A [control module](CONTROL_MODULES.md) |
| Devices that together do one named, finite job | An equipment module |
| A few steps that only one sequence uses | A private sub-sequence; see [Write sequences](SEQUENCES.md#what-a-chain-is) |
| Something with its own AUTO, HOME or MANUAL | A [Unit](UNITS.md) |

Good signs for an EM: an operator would give the job a name, you want to run it
by hand as a whole, or two sequences need it. An EM that only passes one command
on to one child adds nothing.

An EM may contain CMs and other EMs. It may **never** contain a Unit: something
that runs in its own mode cannot be a step of a finite command.

## Design it on paper first

| Question | Pusher |
|---|---|
| Which jobs? | `PUSH`, `RETRACT` |
| Which children? | `Cylinder` |
| What are the steps of each job? | Extend, dwell, retract, confirm |
| When is the job done? | The cylinder is back and confirmed |
| What varies per product? | The dwell time |
| What is true right now? | Retracted |
| Which children must not move together? | None here; name them if you have any |
| What can go wrong that no child can see? | Nothing here |

The last question decides whether you need reason codes of your own. Often you do
not: a missing sensor is the cylinder's fault, and the cylinder already reports
it. Add an EM code only for something that is wrong **between** the children,
such as two clamps that confirm in the wrong order.

If two parts of the job run at the same time and each has several steps, make
each part an EM of its own.

## Create the files

In TwinCAT, you can copy the [equipment module template](../../../FraktalCore/PLC/TwinCAT/Tests/Templates/README.md), a small EM with
one child and its tests. Put the EM in a folder under its owner, with its types
beside it:

| Object | Holds |
|---|---|
| `E_PusherCommand` | `NONE`, `PUSH`, `RETRACT` |
| `ST_PusherParCfg` | `SchemaVersion` first, then the dwell time |
| `ST_PusherParCmd` | Command parameters |
| `ST_PusherOutCmd` | `Confirmed`: the result of the last command |
| `ST_PusherOutImm` | `Retracted`: true right now |
| `FB_PusherEM` | The module |

A reusable EM belongs in the library and takes a block of 1000 reason codes from
11000. A project EM stays in the project's folder tree, under the Unit that owns
it.

## Declare the contract

```iecst
FUNCTION_BLOCK FB_PusherEM EXTENDS FB_EquipmentModuleBase
VAR_INPUT
    Command : E_PusherCommand;
    ParCfg : ST_PusherParCfg;
    ParCmd : ST_PusherParCmd;
END_VAR
VAR_OUTPUT
    Cylinder : FB_CylinderCM;
    OutCmd : ST_PusherOutCmd;
    OutImm : ST_PusherOutImm;
END_VAR
```

Children are **outputs**, so that the HMI and the tests can see them. In code,
only the EM commands them. As in every module, the body is `Cyclic();`.

## Set up the children

`Setup` receives everything the children need, sets them up and registers them.

```iecst
_M_SetName(Name);
_M_SetPresentation(DisplayNameKey := 'project.starter.pusher',
    DescriptionKey := 'project.starter.pusherDescription', TypeKey := 'project.moduleType.pusher');
_recipe := Recipe;
Ok := Cylinder.Setup(Name := CONCAT(Name, '.Cylinder'), HalRef := HalRef, Recipe := Recipe);
Ok := _M_Register(Child := Cylinder) AND Ok;
_M_PublishCommand(Value := TO_DINT(E_PusherCommand.PUSH), Label := 'project.starter.push');
_M_PublishCommand(Value := TO_DINT(E_PusherCommand.RETRACT), Label := 'std.command.retract');
```

- The child's name is the EM's name plus the instance name: `Cell.Pusher.Cylinder`.
- `_M_Register` gives the child its cyclic call, abort, fault rollup, recipe
  handling and HMI place. Do not call the child yourself.
- Combine every result into `Ok`. One child with bad wiring must fail the whole
  station's setup.
- An EM holds up to 16 children.

## Write the commands

`_M_Dispatch` has the same opening as in a CM: refuse an unknown command. Two
checks on the children follow, before any step.

The starter's Pusher was written before `_M_UseCommand` existed and still takes a
manual command itself, in the first block below. In a new module, leave that
block out and call `_M_UseCommand` in `Setup`, as shown for a
[CM](CONTROL_MODULES.md#write-the-commands).

```iecst
IF _manualReq THEN
    _manualReq := FALSE;
    Command := _manualCmd;
END_IF
IF (Command <> E_PusherCommand.PUSH) AND (Command <> E_PusherCommand.RETRACT) THEN
    _M_Fault(E_Reason.UNSUPPORTED_COMMAND, 'project.starter.unsupportedPusherCommand');
    RETURN;
END_IF
IF Cylinder.Error THEN
    _M_RollupFault();
    // Keep the child first-out available until the inherited operator reset releases it.
    RETURN;
END_IF
IF _M_RollupHold() THEN RETURN; END_IF
```

**Every move of a child takes two steps.** The first gives the command. The
second waits for `Done` and drops `Execute`.

```iecst
10:
    Cylinder.Abort := FALSE;
    Cylinder.Command := SEL(Command = E_PusherCommand.PUSH,
        E_CylinderCommand.RETRACT, E_CylinderCommand.EXTEND);
    Cylinder.Execute := TRUE;
    _step := 20;
20:
    IF Cylinder.Done THEN
        Cylinder.Execute := FALSE;
        IF Command = E_PusherCommand.PUSH THEN
            _step := 30;
        ELSE
            OutCmd.Confirmed := TRUE;
            _M_Complete();
        END_IF
    END_IF
```

Dropping `Execute` matters. A child accepts its next command only after one scan
with `Execute` low, so two moves of the same child must never follow each other
in one scan. In the Pusher, the dwell step lies between them.

**A process delay is a step**, with its time in the configuration:

```iecst
30:
    _dwell(IN := TRUE, PT := ParCfg.Dwell);
    IF _dwell.Q THEN
        _dwell(IN := FALSE);
        _step := 40;
    END_IF
```

Clear what belongs to one command in `OnCommandStart`, so that a repeated
command starts clean:

```iecst
OnCommandStart := SUPER^.OnCommandStart();
OutCmd.Confirmed := FALSE;
_dwell(IN := FALSE);
```

To move two children together, start both in one step and wait for both in the
next. Drop each child's `Execute` only when both are done, or remember which one
has finished. The library's `FB_ClampEM` does this with two cylinders.

Finish with the usual `ELSE` branch that faults with `STEP_STALLED`. Keep device
logic out: if a step needs to know about a valve or a sensor, that belongs in the
CM.

## Faults, holds, abort and reset

| Event | What the EM does | What you write |
|---|---|---|
| A child faults | Adopts the child's fault unchanged | `_M_RollupFault()`, stop the other children, `RETURN` |
| A child is held | Is held too, and continues with it | `IF _M_RollupHold() THEN RETURN; END_IF` |
| The EM is aborted | Aborts every child | Nothing |
| Operator reset | Releases the EM and the child commands | Nothing |
| A rule between children is broken | Faults with its own code | `_M_FaultN(...)` |

**Adopt, do not translate.** The operator must see "Cell.Pusher.Cylinder:
Cylinder did not reach extended position", not "Pusher error". `_M_RollupFault` copies the
child's code, text and path as they are.

**Leave the child's `Execute` on after its fault.** Dropping it would clear the
child's first message before anyone has read it. One operator reset clears both.

**Stop the other children yourself.** `_M_RollupFault` ends the EM's steps, but
another child that is moving finishes its move. If it must stop, cancel it; its
own abort then switches its outputs off. For an EM with a cylinder and a vacuum:

```iecst
IF Cylinder.Error OR Vacuum.Error THEN
    _M_RollupFault();
    IF Cylinder.Busy THEN Cylinder.M_ReleaseCommand(); END_IF
    IF Vacuum.Busy THEN Vacuum.M_ReleaseCommand(); END_IF
    RETURN;
END_IF
```

This cancels only a child that is still busy. The faulted child keeps its message.

**Do not time the children again.** Each child already watches its own moves.

### Fault texts of an equipment module

Codes, texts, operator action, consequence and priority work exactly as for a
CM. Follow [Fault texts and events](CONTROL_MODULES.md#fault-texts-and-events),
which also uses the Pusher as its project example. For an EM:

- write a text only for the EM's own faults; the children bring theirs;
- word it for the whole job: "The two clamps did not close together.";
- in the action, name what to check first across the children.

## Publish the state of the job

Derive the EM's status from its children on every scan:

```iecst
OnCyclic := SUPER^.OnCyclic();
OutImm.Retracted := _M_State(Idx := 1, Key := 'project.starter.retracted',
    Ok := Cylinder.OutImm.Retracted AND NOT Cylinder.OutImm.Extended);
```

Check both sensors here: a cylinder that reports both ends is in neither. The
Unit above uses this state for its Start condition, so it must stay right after
a manual move.

## Model data and changeover

An EM often holds what changes from product to product. The Pusher's dwell time
is **model data**. [Configure and parametrize](CONFIGURE.md#models-and-changeover)
explains the principle. The base class runs the changeover:

| Method | Does | May it fail? |
|---|---|---|
| `PrepareRecipe` | Loads the new record into a staging copy and checks it | Yes |
| `CommitRecipe` | Copies the staging copy to `ParCfg` | No |
| `AbortRecipe` | Discards the staging copy | No |

The EM declares a second variable of its record type, `_staged`, and registers
both once in `Setup`:

```iecst
Ok := _M_UseRecipe(pParCfg := ADR(ParCfg), pStaged := ADR(_staged), Size := SIZEOF(ParCfg),
    RecipeKey := 'PusherEM', Provider := Recipe) AND Ok;
```

It writes only its own limits, on the staging copy:

```iecst
METHOD PROTECTED _M_ValidateRecipe : BOOL
_M_ValidateRecipe := SUPER^._M_ValidateRecipe();
IF TIME_TO_UDINT(_staged.Dwell) > MAX_DWELL_MS THEN
    _M_Fault(E_Reason.RECIPE_INVALID, 'std.error.recipeSchemaInvalid');
    _M_ValidateRecipe := FALSE;
END_IF
```

The base passes the changeover to the children, so either the whole tree changes
or nothing does. Do all checks in `_M_ValidateRecipe`; the commit must not be able
to fail. If something else must follow the new values, override `CommitRecipe` and
call `SUPER^` first. The starter's Pusher still writes the three methods itself,
which also works.

**A refused record does not block the EM.** It keeps its previous values, and the
next command clears the fault and runs with them. When the very first record is
refused, those values are only the defaults from the code. If the EM must not
move with them, set a flag when a record is accepted, and check it at the start
of `_M_Dispatch`:

```iecst
IF NOT _haveRecord THEN
    _M_Fault(E_Reason.RECIPE_INVALID, 'std.error.recipeSchemaInvalid');
    RETURN;
END_IF
```

To make the value editable on the HMI, register it with its limits:

```iecst
Ok := M_RegisterConfigDuration(Key := 'pusher.dwell', Item := 'ParCfg/Dwell',
    LabelKey := 'project.config.dwell', Kind := E_ConfigKind.PAR_CFG,
    pTarget := ADR(ParCfg.Dwell), MinimumMs := 0, MaximumMs := MAX_DWELL_MS,
    RequiresReady := TRUE) AND Ok;
```

An edit that must survive a changeover is also saved to the active model's
record. The Pusher does this in `M_ApplyConfigWrite`, and restores the old value
if the save fails. The HMI is never told "accepted" for a value that was lost.

## What the operator sees

| On the HMI | Comes from |
|---|---|
| Tile with name, icon and state | `_M_SetPresentation` and `Status` |
| The children, one level down | `_M_Register` |
| Manual buttons for the whole job | `_M_PublishCommand` |
| "Retracted" with the time it last changed | `_M_State` |
| Dwell time, editable with limits | `M_RegisterConfigDuration` |
| Fault with a link to the cylinder | `_M_RollupFault` |

Every key needs a text: the module name and description, the type name, each
command, state, configuration value and fault. A project EM gets them through the
CSV import described in
[Add the texts of a project type](CONTROL_MODULES.md#add-the-texts-of-a-project-type):

```text
schemaVersion,scope,locale,key,value
1,project,en,project.moduleType.pusher,Pusher
1,project,en,project.config.dwell,Dwell time
```

An operator can command the whole EM or a single child by hand, but not both at
once. Conditions for a manual move that depend on other modules belong to the
Unit; see [Manual releases](UNITS.md#manual-releases).

## Test it

The base tests already cover the handshake and the abort. An EM must show:

| Row | Test |
|---|---|
| T2, T6 | Hold back a child's sensor. The EM reports the **child's** code and the **child's** path. |
| T3 | Remove a child's interlock. No output moves; the EM is held with the child's reason. |
| T5 | Offer a record with a wrong schema version. The EM refuses it with `RECIPE_INVALID` and keeps its previous values. With the flag above, a refused first record also blocks every command. |
| Each command | Every step in order, `Done` at the end, and the same command again |
| Each fault of its own | The code, and the EM's own path |

The library's clamp test checks the rollup with the real child and a simulated
plant:

```iecst
AssertTrue(Condition := _em.Error, Message := 'EM faults on child error');
_d := _em.GetFaultSummary();
AssertEquals_DWORD(Expected := TO_DWORD(PL_ModuleReasons.CYL_NOT_EXTENDED),
                   Actual   := TO_DWORD(_d.ReasonCode),
                   Message  := 'EM adopts the child first-out verbatim (8.2)');
AssertEquals_STRING(Expected := 'ClampStation.CylB', Actual := _d.SourcePath,
                    Message := 'rollup names CylB, not the EM (H.5)');
```

Also run a second command after a fault and one reset. It must start from its
first step.

Release a library EM with the list in
[Release the type](CONTROL_MODULES.md#release-the-type).

## Per brand

### TwinCAT 3

Everything above is the TwinCAT form. The type extends `FB_EquipmentModuleBase`.
The compiler accepts a Unit as a child of an EM; `plc_lint.py` rule A1 reports it.
[Part II §3.14](../../Fraktal_TC3_Part_II.md#tc3-314-lifecycle-extension-binding).

### Siemens TIA Portal

`FB_PusherEM` in the TIA starter does the same job. To start a new type, copy the
[equipment module template](../../../FraktalCore/PLC/Siemens/Tests/Templates/README.md),
which brings its tests. Both have the fixed call order
of a CM ([Siemens](CONTROL_MODULES.md#per-brand)), with the children
between the command start and the steps, and one more call after them:

```scl
"FRK_ChildRelease"(Core := #Cylinder.Core, Execute := #Cylinder.Execute);
#Cylinder.Abort := #Abort OR #Core.EvAbort OR #Core.EvAbortInError;
...
#Cylinder(ParentIndex := #Core.RegIndex, Startup := #Startup, Hal := #CylinderHal);
...
#Active := "FRK_ModuleAfterChildren"(Core := #Core, Status := #Status, ChildFault => #ChildFault);
IF #ChildFault THEN
    // withdraw what must not go on, such as a permit you gave the child
END_IF;
IF #Active THEN
    CASE #Core.Step OF
```

What TwinCAT inherits, you write here:

- **Call each child exactly once per scan**, with `ParentIndex := #Core.RegIndex`.
  That puts it in the tree.
- **Pass the abort on** and drop the child's `Execute` with it.
- **Set a time limit that covers the whole job.** The Pusher adds two cylinder
  moves, the dwell and one second.
- **Release the child after a reset.** Remember in a flag that you issued a
  command, and drop the child's `Execute` when `#Core.Exec = 0`.
- **Wait until the child is ready again** before its next command: the dwell step
  also tests `NOT #Cylinder.Done`.
- **Declare `Lease : "ST_SequenceCommandLease"`** if a sequence commands the EM.
  `FRK_SeqLease` and `FRK_SeqCommand` need it. Clear its three index fields at
  the command start when `#Lease.Raised` is FALSE, as `FB_PusherEM` does.

`FRK_ModuleAfterChildren` makes the EM held while a child is held. The EM's time limit
pauses with it, so a blocked permit does not become a timeout fault.

**A fault in one child does not stop the others.** The same call puts the
EM in error, but another child finishes the move it started. If it must stop,
add the EM's error to its abort. Write one such line for each child:

```scl
#CylinderB.Abort := #Abort OR #Core.EvAbort OR #Core.EvAbortInError
    OR (#Core.Exec = 3 AND #CylinderB.Busy);
```

A library cylinder that has completed its move keeps its output on, also while
another child is in fault. This line does not change that.

Model data needs no prepare and commit methods. Register the value with
`ModelScoped := TRUE`; `FRK_CfgApply` tells the module when to take the staged
record or the defaults:

```scl
#ConfigApplied := "FRK_CfgApply"(Core := #Core, Status := #Status);
IF #ConfigApplied = 1 THEN
    #ParCfg := #ConfigStage;
ELSIF #ConfigApplied = 2 THEN
    #ParCfg := #ConfigDefault;
END_IF;
```

Manual commands are listed in `#Frame.Catalog`, and `FRK_ModuleOpen` delivers them.
Project fault texts have the limits described for the
[Siemens CM](CONTROL_MODULES.md#per-brand).
[Part IV §3.1](../../Fraktal_TIA_Part_IV.md#tia-31-the-module-type-form),
[§3.3](../../Fraktal_TIA_Part_IV.md#tia-33-public-contract-variable-classes).

### Allen-Bradley Studio 5000

An EM is a routine over the released kernel; the starter's `Pusher` routine in
`FRK_CellOwner` is the model to copy. The order is: begin, children, adopt,
steps, end.

When the child is a module of your own, copy the routine `Group` of the
[copy templates](../../../FraktalCore/PLC/Allen-Bradley/Templates/README.md)
instead. `Group` calls its child last, after the end call: the child then withdraws
its output in the same scan in which the EM faults, is aborted or is held. The EM
sees the child's answer in the next scan.

```iecst
FRK_AdoptChildV1(NativeR1PusherAdoptCylinder, NativeR1PusherCore, Cell.Pusher.Status, Cell.Pusher.Cylinder.Status, 0);
IF NativeR1PusherCylinder.OutImm_Held <> 0 THEN
    NativeR1PusherCore.HoldReason := NativeR1PusherCylinder.OutImm_Reason;
END_IF;
IF (NativeR1PusherCore.EvAbort <> 0) OR (NativeR1PusherCore.EvAbortInError <> 0) THEN
    NativeR1PusherCylinder.Execute := 0;
    NativeR1PusherCylinder.Abort := 1;
END_IF;
```

A child move again takes two steps, and the first waits until the child is ready:

```iecst
1010:
    (* the child returns to READY before it is commanded again *)
    IF NativeR1PusherCylinder.Done = 0 THEN
        NativeR1PusherCylinder.Abort := 0;
        NativeR1PusherCylinder.ParCmd_Command := 1;
        NativeR1PusherCylinder.ParCmd_Target := 100;
        NativeR1PusherCylinder.Execute := 1;
        NativeR1PusherCore.Step := 1011;
    END_IF;
1011:
    IF NativeR1PusherCylinder.Done <> 0 THEN
        NativeR1PusherCylinder.Execute := 0;
        NativeR1PusherCore.Step := 1020;
    END_IF;
```

After the end call, the routine releases its child commands, copies `Busy`,
`Done`, `Error`, `ErrorID`, `Aborted` and `Held` to the command record its
sequence reads, and fills its fault text. Keep all three parts.

**A fault of the EM does not stop its children.** The lines above pass on an abort
only, so a child finishes the move it started: after a timeout of the EM, or while
another child is in fault. If it must stop, add this after the end call, once for
each child:

```iecst
IF (NativeR1PusherEnd.Error <> 0) AND (NativeR1PusherCylinder.Busy <> 0) THEN
    NativeR1PusherCylinder.Execute := 0;
    NativeR1PusherCylinder.Abort := 1;
END_IF;
```

A child CM of your own is called with `JSR` in place of the library instruction,
before `FRK_AdoptChildV1`. The EM then uses the child's command record.

You also need:

- a data type for the published EM, with `Status`, `OutImm`, the command
  catalogue, `Timing` and one member per child. Its name ends like the type key:
  `project.moduleType.pusher` and `FRK_T_PusherEm`;
- a member of that type in the Unit's data type, `FRK_T_CellUnit`;
- a registration stage for the EM and for each child, the EM first;
- a `JSR` to the EM's routine in `FRK_CellOwner/Main`, before the Unit instruction;
- for manual commands, abort, alarm source and fault texts, the edits listed for
  the [Allen-Bradley CM](CONTROL_MODULES.md#per-brand);
- in `FRK_CellOwner/Main`, what the Unit reads from an EM: `FRK_Cell_AnyHeld`, the
  hold in `FRK_Cell_Unit.DiagReason`, and the two places that copy the EM's
  diagnostic to `Cell.Status.Diagnostic`, for a fault and for a hold.

**Choose the source number with care.** A sequence reports a fault with
`FRK_Cell_Unit.ErrorSource`, and the alarm names the module with that number plus
one. So `ErrorSource` is the EM's **registration number minus one**, not its
position among the EMs. In the starter, a second EM with source 2 would put the
Pusher's cylinder in the alarm; its number is 3.

The compiler does not stop you from putting a Unit in an EM; the lint checks it.
[Part III §3.1](../../Fraktal_AB_Part_III.md#ab-31-the-module-type-form),
[§3.14](../../Fraktal_AB_Part_III.md#ab-314-lifecycle-binding--generated-begin--end-composition).

## Checklist

- [ ] The job has a name an operator would use, and it ends.
- [ ] Children are only CMs and EMs, each registered once.
- [ ] No I/O and no device logic in the EM.
- [ ] Each child move has a command step and a wait step that drops `Execute`.
- [ ] Child faults and holds are passed on unchanged.
- [ ] Own codes exist only for faults between children, each with all its texts.
- [ ] Status is derived from the children on every scan.
- [ ] Recipe checks are all in the prepare step.
- [ ] Rollup, interlock, recipe and repeat tests pass.

## Common mistakes

| Mistake | What happens | Instead |
|---|---|---|
| Replacing a child's fault by a general one | The operator cannot find the cause | `_M_RollupFault()` |
| Commanding a child twice without dropping `Execute` | The second command is never accepted | A wait step between |
| Calling a registered child in the EM body | It runs twice per scan | Let the base call it |
| Two chains commanding the same child | They overwrite each other | One owner for each child |
| A loop that never ends | It is a mode, not a command | Make it a Unit sequence |
| Storing "is retracted" when the command ends | Wrong after a manual move | Derive it with `_M_State` |
| Checking values in `CommitRecipe` | Half the station has changed over | Check in `_M_ValidateRecipe` |

## Reference

- Core [§3.3 Containment](../../Fraktal_Core_Part_I.md#33-containment-rules),
  [§6.1 Command handshake](../../Fraktal_Core_Part_I.md#61-command-execution-model-plcopen-handshake),
  [§3.12 Data contract](../../Fraktal_Core_Part_I.md#312-standard-object-data-contract)
- Core [§3.8 Recipe and type data](../../Fraktal_Core_Part_I.md#38-recipe--type-data-and-its-source),
  [§8.2 Fault rollup](../../Fraktal_Core_Part_I.md#82-recursive-parent-child-rollup)
- [Module architecture](MODULE_ARCHITECTURE.md),
  [Test and verify a station](TEST_AND_VERIFY.md)
- Worked example: [Annex B, a clamp EM](../../Annexes/Annex_B_Clamp_EquipmentModule.md)
