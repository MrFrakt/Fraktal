# Develop a Unit

A Unit is a part of the machine that runs on its own: a station, a cell, a
loading area. It owns the operating **modes**, runs a sequence for each of them,
decides when it may start, and collects the alarms of everything below it. It is
the first thing an operator sees.

Read [Develop a control module](CONTROL_MODULES.md) and
[Develop an equipment module](EQUIPMENT_MODULES.md) first; the contract, the fault
texts and the handling of children are the same. This guide covers what only a
Unit has: modes, sequences, Start conditions, services and the wiring at the top.

The running example is the starter's **Cell**, `FB_CellUnit`. It owns the Pusher
and offers MANUAL, HOME and AUTO. Code excerpts are from the shipped source;
`...` marks lines left out.

## Do you need a Unit?

| You have | Use |
|---|---|
| A part of the machine that starts, stops and changes mode on its own | A Unit |
| A finite job inside someone else's sequence | An [equipment module](EQUIPMENT_MODULES.md) |
| Two stations that run independently in one PLC | Two root Units |
| A sub-station that follows the mode of its station | A Unit inside a Unit |

Root Units are equals. Do not add a Unit above them only to group them. Shared
line data and shared control power have their own objects and are not Units
either.

A Unit is almost always **project code**. The library gives you its behaviour;
the modes, sequences and Start conditions of your station stay visible in your
project.

## Design it on paper first

| Question | Cell |
|---|---|
| Which modes? | MANUAL, HOME, AUTO |
| What happens in one AUTO cycle? | Push, then count one good piece |
| Where may an operator stop the cycle? | At the end of the cycle |
| What must be true to start each mode? | AUTO: the Pusher is retracted |
| What does HOME do? | Retract the Pusher |
| After a stop or a reset, start over or continue? | Start over |
| What can go wrong that no module can see? | Nothing here |
| Which services? | None in the starter |

Write the AUTO cycle as a numbered list before you program it. Each line becomes
a step.

## Create the files

In TwinCAT, you can copy the [Unit template](../../../FraktalCore/PLC/TwinCAT/Tests/Templates/README.md), which has MANUAL, HOME and
AUTO and its tests. Project folders follow the machine, one folder for each root
Unit:

```text
00_System/          MAIN, raw I/O, hardware driver, simulation
01_Cell/            FB_CellUnit
    Pusher/         FB_PusherEM
    Sequences/Mode/ FB_CellAuto, FB_CellHome
    Types/          the Unit's and its modules' data types
```

Add a `Release` folder when the Start and manual conditions grow. Do not make
one large folder for all sequences or all types of the project.

## Declare and set up

```iecst
FUNCTION_BLOCK FB_CellUnit EXTENDS FB_UnitBase
VAR_INPUT
    ParCfg : ST_CellParCfg;
    ParCmd : ST_CellParCmd;
END_VAR
VAR_OUTPUT
    Pusher : FB_PusherEM;
    OutCmd : ST_CellOutCmd;
    OutImm : ST_CellOutImm;
END_VAR
```

The sequences are private function blocks inside the Unit. `Setup` names the
Unit, sets up the children, connects the sequences and selects the first mode:

```iecst
_M_SetName(Name);
_M_SetPresentation(DisplayNameKey := 'project.starter.cell',
    DescriptionKey := 'project.starter.cellDescription', TypeKey := 'project.moduleType.cell');
Ok := Pusher.Setup(Name := CONCAT(Name, '.Pusher'), HalRef := HalRef, Recipe := Recipe);
Ok := _M_Register(Child := Pusher) AND Ok;
...
Ok := _homeSequence.Setup(Host := THIS^, Pusher := Pusher, OutCmd := OutCmd) AND Ok;
Ok := SetMode(Mode := E_Mode.MANUAL) AND Ok;
```

Start in MANUAL, so that nothing moves by itself after power-up.

## Modes

Say which modes the Unit has. The base refuses all others, without a fault:

```iecst
_M_Supports := (Mode = E_Mode.MANUAL) OR (Mode = E_Mode.HOME) OR (Mode = E_Mode.AUTO);
```

| Mode | Use it for |
|---|---|
| `MANUAL` | Commands by hand. No sequence runs. |
| `HOME` | Bring the station to its start position |
| `AUTO` | Production, until Stop |
| `CHANGEOVER` | A guided change to another product model |
| `CALIBRATION` | Reference and calibration runs |

`_M_Dispatch` only chooses the sequence:

```iecst
CASE ModeActive OF
    E_Mode.AUTO: _M_SequenceAuto();
    E_Mode.HOME: _homeSequence.M_Run();
ELSE
    _M_Fault(E_Reason.UNSUPPORTED_COMMAND, 'project.starter.unsupportedMode');
END_CASE
```

**Leaving a running mode** follows a policy for each mode: ask first, wait for
the end of the cycle, or refuse until stopped. The defaults suit most stations:
AUTO asks and then finishes its cycle, HOME can be left at once, and CHANGEOVER
and CALIBRATION must be stopped first. Override `OnModeExit` only when the
station must reach a certain position before it leaves the mode.

**A Unit inside a Unit** follows its parent's mode if it supports that mode. If
not, it is stopped, and the event is logged. You write nothing for this.

You cannot add your own mode. The mode numbers are shared with the HMI, so a new
one needs a change of the framework. Use a `HOME` or `CHANGEOVER` sequence with
an operator question instead.

## Sequences

Each mode's sequence is a function block of its own that extends
`FB_SequenceBase`. [Write sequences](SEQUENCES.md) covers steps, waiting,
branches, operator questions and parallel work in ST, SFC and ladder. This is the
HOME step of the Cell:

```iecst
100:
    M_Step(StepNo := 100, StepName := 'project.step.home', Awaits := _pusher,
        AwaitingLabel := 'Pusher.RETRACT', TimeClass := E_TimeClass.WORK, ExpectedTime := T#0S, Branch := 0);
    IF M_TryIssue(Steppable := TRUE) THEN
        _pusher.Abort := FALSE;
        _pusher.Command := E_PusherCommand.RETRACT;
        _pusher.Execute := TRUE;
    END_IF
    IF _pusher.Done THEN
        _pusher.Execute := FALSE;
        _retVal := E_StepResult.ADVANCE;
    END_IF
    M_Advance(OnAdvance := 999, OnJump1 := -1, OnJump2 := -1, OnJump3 := -1);
```

For the Unit, remember:

- **AUTO repeats, HOME ends.** The last AUTO step counts the part and asks
  `M_EndOfCycle()`, which is where a requested Stop takes effect. The last HOME
  step calls `M_Complete()`.
- **Only the running sequence commands the children**, and only one sequence
  commands a child at a time.
- **HOME must work from any position**, including after a fault. Move the axes
  and cylinders in an order that cannot collide.
- **Step names are keys** and need texts, like everything else.

**Start over or continue?** After Start and after a reset, the Cell starts its
sequences over:

```iecst
METHOD PROTECTED OnOperatorReset : DINT
OnOperatorReset := SUPER^.OnOperatorReset();
_M_RestartSequences();
```

Leave this line out, and the sequence continues at the step where it stopped.
Choose that only if every step can be repeated safely after someone has moved
things by hand.

## Start conditions

An operator who presses Start and sees nothing happen must be told why. So a
Unit has **one** list of conditions, used both to decide and to explain. Add
yours in `_M_AppendInterlocks`:

```iecst
SUPER^._M_AppendInterlocks(Report := Report);
IF (ModeActive = E_Mode.AUTO) AND NOT Pusher.OutImm.Retracted THEN
    _M_AddReason(Report := Report, Text := 'project.starter.requiresHome',
        Reason := E_Reason.INTERLOCK_DROPPED, Kind := E_ReleaseKind.INTERLOCK);
END_IF
```

- Call `SUPER^` first. The base adds the common conditions to the same list by
  itself: mode, access level, alarms waiting for a reset, control power.
- Add **every** failing condition, not only the first. Give each its own text.
- Write the text as what is needed: "Retract the cylinder with
  HOME before starting AUTO."
- Do not test the same condition again anywhere in front of Start.
- List only what must be true **now**. "No part present" is something AUTO waits
  for in a step, not a reason to refuse Start.

### Manual releases

A manual move can be dangerous for a neighbour: the slide must not move while the
press is down. Only the Unit sees both. Add such conditions in
`_M_AppendManualInterlocks`, which receives the target module and the command, so
each direction can have its own. The module's own interlocks still apply. Without
this method, the Start conditions also apply to manual moves, so tie each of
those to its mode, as the example above does with AUTO. See
[Interlocks and permissives](INTERLOCKS.md).

## Faults, events and their texts

| Event | What the Unit does | What you write |
|---|---|---|
| The module a step waits for faults | Stops on that step with the module's own fault | Nothing |
| A step takes too long | Shows what it is waiting for; keeps waiting | Step texts |
| A module is held | Is held, then continues | Nothing |
| A module nobody waits for faults | Nothing by itself | `M_RaiseFromChild(...)` in the step |
| A rule of the station is broken | Stops on the step | `M_RaiseCustom(...)` in the step |
| A condition the sequence handles | Logs it and goes on | `M_RaiseWarning(...)` |
| Operator reset | Clears the fault and all child commands | Restart policy |

Each Unit keeps an alarm list, and the HMI reads the texts for operator action
and consequence from the root Unit. Register all **project** codes there, in the
Unit's `Setup`, also those of its EMs and CMs. If a Unit inside a Unit raises
project codes, register them in its own list as well. The steps, with an
example and the text import, are in
[Fault texts and events](CONTROL_MODULES.md#fault-texts-and-events).

One reset must make the station ready to start again. Test it: cause a fault,
clear the cause, reset **once**, and start.

## Status, results and part counting

The Unit publishes derived states like any module. The Cell's `Homed` is computed
from the Pusher on every scan, so it turns false as soon as someone moves it:

```iecst
OutImm.Homed := _M_State(Idx := 1, Key := 'project.starter.homed', Ok := Pusher.OutImm.Retracted);
```

Count each part once, in the last step of the cycle, through the sequence's
method (`M_CountGood()` in the starter). Cycle time, OEE, shift figures and the
reject limit all use that count.

## Services you can switch on

A service is off until you connect it, and the HMI hides what is not there.

| Service | TwinCAT call | More |
|---|---|---|
| Users and access levels | `Access.Setup(...)` | [Users and access](../HMI/USERS_AND_ACCESS.md) |
| Product models and changeover | `RegisterAvailableModel`, `SetModel` | [Models and changeover](CONFIGURE.md#models-and-changeover) |
| Data kept across a restart | `SetPersistMedium`, `SetConfigPersistence` | [Keep it across a restart](CONFIGURE.md#keep-it-across-a-restart) |
| Part tracking | `SetPartCarrier` | Core [§3.16](../../Fraktal_Core_Part_I.md#316-traceability--part-context) |
| Stop after too many rejects | `SetNokPolicy` | Core [§3.16.5](../../Fraktal_Core_Part_I.md#3165-nok-part-limit) |
| Target cycle time for OEE | `SetIdealCycle` | |
| Line data and shifts | `SetLine` | Core [§3.8e](../../Fraktal_Core_Part_I.md#38e-line-config--one-owner-mirrored) |
| Signal tower | `SetSignalTowerConfig` | |
| Controller health | `SetSystemHealth` | [System health](../HMI/SYSTEM_HEALTH.md) |
| HMI panel list | `SetPanelRegistry` | |
| Notice while simulating | `SetEngineeringMode` | [Commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates) |

Switch on what the station uses, one at a time, and test each.

## Wire it in the main program

`MAIN` creates the Units and connects them. It contains no machine logic.

1. **Declare the root** and mark only this instance for the HMI:

   ```iecst
   {attribute 'OPC.UA.DA' := '1'}
   Cell : FB_CellUnit;
   ```

2. **Set it up once**: recipes, the Unit, models, nameplate, access.

   ```iecst
   _setupOk := Cell.Setup(Name := 'Cell', HalRef := Hal, Recipe := Recipe) AND _setupOk;
   ...
   _model.ModelCode := 'DEFAULT';
   _setupOk := Cell.SetModel(Id := _model) AND _setupOk;
   _setupOk := Cell.RegisterAvailableModel(Id := _model) AND _setupOk;
   ```

3. **Run every scan in this order**: read the inputs or run the simulation, call
   the Unit, write the outputs. Write real outputs only if the setup succeeded:

   ```iecst
   Cell();
   IoDriver.M_WriteOutputs(Enabled := NOT USE_SIMULATION AND _setupOk, Hal := Hal);
   ```

The choice between simulation and real I/O is a constant. Changing it takes a new
download, never a click on a screen. A PIN never appears in the source code.

## What the operator sees

The HMI finds the Unit by itself and builds its page: mode selection, Start and
Stop, the reasons why Start is blocked, the running step in a flow chart, alarms,
counters and the module tree. See [Run a Unit](../HMI/RUN_A_UNIT.md).

You supply the texts for the Unit's name, description and type, every step, every
Start and manual condition, every state, and your own faults. Import them by CSV
as shown in
[Add the texts of a project type](CONTROL_MODULES.md#add-the-texts-of-a-project-type).
Then switch the HMI to each language, run every mode once, and look for keys that
appear instead of words.

## Test it

Test the whole Unit with its real modules and a simulated plant. The starter's
test suite is a good base to copy.

| Row | Test |
|---|---|
| Modes, T8 | Every mode runs; an unsupported mode is refused; the Unit starts up idle |
| AUTO | Several cycles, the count is right, Stop ends after the cycle |
| Start conditions, T10 | Break each condition: Start is refused and the report names it |
| Stall, T9 | Hold back a sensor: the step names what it waits for |
| Rollup, T6 | A cylinder's fault reaches the Unit with the cylinder's code and path |
| Reset | One reset, HOME, then AUTO runs again |
| Abort, T4 | All outputs drop, and nothing resumes |
| Hold, T3 | The cycle pauses and continues without a fault |
| Manual | Every published command works; others are refused |

The starter checks the way from the sensor to the Unit in one test:

```iecst
AssertEquals_STRING(Expected := 'Cell.Pusher.Cylinder', Actual := _fault.SourcePath, Message := 'first out names the cylinder');
AssertEquals_DWORD(Expected := Cell.Pusher.Cylinder.ErrorID, Actual := Cell.ErrorID, Message := 'Unit preserves cylinder reason');
...
AssertFalse(Condition := Hal.ExtendOut OR Hal.RetractOut, Message := 'fault withdraws outputs');
AssertTrue(Condition := Cell.AlarmLog.Blocking, Message := 'manual reset event blocks restart');
```

Run these on an isolated simulator, never on the machine. Then commission the
real station with [Test and verify a station](TEST_AND_VERIFY.md).

## Per brand

### TwinCAT 3

Everything above is the TwinCAT form. The Unit extends `FB_UnitBase`. To give the
AUTO sequence in SFC or ladder, add it as a second function block and choose with
a constant, as `FB_CellUnit` does with `AUTO_SEQUENCE_LANGUAGE`. Three root Units
in one PLC were tested on a simulated runtime and ran side by side.
[Part II §3.14](../../Fraktal_TC3_Part_II.md#tc3-314-lifecycle-extension-binding),
[§7.5](../../Fraktal_TC3_Part_II.md#tc3-75-commissioning-gates-and-the-engineering-gate-register).

### Siemens TIA Portal

Start from the starter's `FB_CellUnit`, or copy the
[Unit template](../../../FraktalCore/PLC/Siemens/Tests/Templates/README.md), which has
the sequences in SCL only and its tests. The Unit is a frame of four calls that
must all stay, in this order, with your code between them:

| Call | Your code after it |
|---|---|
| `FRK_UnitFrameOpen` (takes the Start condition) | Restart policy, the Unit's own editable values, then for each child: `FRK_ChildRelease` and its call, once per scan |
| `FRK_UnitFrameAfterChildren` | Run the sequence of the active mode while it returns TRUE |
| `FRK_UnitFrameEnd` (set `CompletedGoodCycle` for each good part) | |
| `FRK_UnitFrameFinish` | Derived states |

What the frame keeps between scans is one hidden member, `Frame : "FRK_UnitFrame"`.
Optional services such as production figures and the signal tower go between the last
two calls. A Unit from starter 0.2.2 or earlier makes eight calls instead of four
(`Begin`, `Operate`, `Resolve`, `Release`, `Config`, `Dispatch`, `End`, `Finish`).
It keeps working. Use one form in a block, never a mix; the lint reports a mix.

The variables marked "copy this block unchanged" in the starter are the contract
with the HMI. Do not rename or remove them.

**Modes** are published as a list, for example
`#SupportedModesPublished[#MODE_AUTO] := TRUE;`.

**The Start condition** has a diagnostic with a code and a text key, and one
permit:

```scl
#RequiresHome.ReasonCode := 2003;
#RequiresHome.SourcePath := STRING_TO_WSTRING(#Status.Name);
#RequiresHome.Description := WSTRING#'project.starter.requiresHome';
...
// in the call of FRK_UnitFrameOpen:
StartPermit := #Unit.Mode <> #MODE_AUTO OR #Pusher.OutImm.Retracted, StartDiagnostic := #RequiresHome,
```

There is one permit and one diagnostic, not a list. With several conditions,
combine them in `StartPermit` and set the diagnostic to the first one that is missing.

**A sequence** is a function block that runs while its mode is active:

```scl
"FRK_SeqStep"(Steppable := TRUE, StepNo := 100, StepName := 'project.step.home', AwaitingLabel := 'Pusher.RETRACT',
    AwaitsPath := #Pusher.Status.Name, TimeClass := 0, ExpectedTime := #Seq.NoTimeGuard, Seq := #Seq, Row := #Row2);
#Ready1 := "FRK_SeqCommand"(Seq := #Seq, Lease := #Pusher.Lease, Execute := #Pusher.Execute, Command := #Pusher.Command,
    Value := #RETRACT, Label := 'RETRACT', TargetIndex := #Pusher.Core.RegIndex, OwnFailure := FALSE);
"FRK_SeqReady"(Seq := #Seq, Ok1 := #Ready1, Ok2 := TRUE, Ok3 := TRUE, Ok4 := TRUE, Ok5 := TRUE);
"FRK_SeqRoute"(Seq := #Seq, OnAdvance := 999, OnJump1 := -1);
```

`FRK_SeqLease` at the start and end of the block makes sure only one sequence
commands a child. After the sequence call, `FRK_SeqOwnerStatus` passes its faults
to the Unit, and the Unit ends its run with `FRK_Complete` when the sequence is
done.

**Services** are extra calls in the frame; the table in the
[hand-authoring page](../../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md)
says where each goes. **Fault texts** have the limits described for the
[Siemens CM](CONTROL_MODULES.md#per-brand).

`Main` boots the runtime services, chooses simulation or real I/O, and calls the
Unit between reading and writing the I/O.

**A second Unit** at the top level needs its own lines in `Main`: its call with
`ParentIndex := 0`, `Access.ProviderEnabled`, and `FRK_ConfigModelRegister` with
`RootIndex := 2`. **Two top-level Units per CPU is the limit.** A third one
compiles without a warning, but it sets `FRK_Registry.Fault` at startup, and then
no module on that CPU carries out a command.

The runtime has been tested on simulated CPUs only.
[Part IV §3.4](../../Fraktal_TIA_Part_IV.md#tia-34-3637-mode-device-and-cascade-mechanics),
[§3.5](../../Fraktal_TIA_Part_IV.md#tia-35-sequence-binding--scl-reference-form-and-s7-graph-chart-form).

### Allen-Bradley Studio 5000

Start from the starter project and change it, or
[copy the template station](../../../FraktalCore/PLC/Allen-Bradley/Templates/README.md),
which has a module of each tier to write yourself. A Unit is a program,
`FRK_CellOwner`, whose `Main` routine runs in a fixed order: inputs, modules, the
released Unit instruction `FRK_NativeUnitV1`, the sequence of the active mode,
then services and publication. The controller also needs the registration, seal
and mailbox programs of the starter, in their order in the task.

**A sequence** is a routine that `Main` calls while its mode is active. A step
marks itself, commands the module and moves on:

```iecst
100:
    ...
    JSR(FRK_Cell_SequenceMarkStep, 0);
    IF FRK_Cell_ScanCount = FRK_Cell_Unit.StepScan THEN
        FRK_Cell_CtxPusher.Execute := 0;
    ELSE
        FRK_Cell_CtxPusher.ParCmd_Command := 2;
        ...
        FRK_Cell_CtxPusher.Execute := 1;
        IF FRK_Cell_CtxPusher.Done <> 0 THEN
            FRK_Cell_CtxPusher.Execute := 0;
            FRK_Cell_Chart.LastMs[1] := FRK_Cell_Chart.CurrentStepMs;
            FRK_Cell_Unit.Step := 999;
```

The first scan of a step holds `Execute` low, so the module always sees a new
command. Copy the error branch of the starter's step too: it stops the Unit with
the module's own code. Set `ErrorSource` in it as described for the
[Allen-Bradley EM](EQUIPMENT_MODULES.md#per-brand).

**Changing the starter's Unit by hand:**

| To change | Edit |
|---|---|
| Steps within a mode | The mode's sequence routine, and the published step list, as below |
| A Start condition | The routine `FRK_Cell_ReleaseStart`: text key, reason, source and kind. A new text also needs a key number, as below |
| A child module | See the [Allen-Bradley EM](EQUIPMENT_MODULES.md#per-brand) |
| A fault text | See the [Allen-Bradley CM](CONTROL_MODULES.md#per-brand) |
| The name of the root | The [hand-authoring page](../../../FraktalCore/PLC/Allen-Bradley/Starter/HAND_AUTHORING.md) |

**Steps.** Give each new step a chart index of its own in the mode, and use it for
`StepCursor` and `LastMs`. Check every jump: the AUTO chain returns to its first
working step after a cycle. Then publish the step:

1. Add an entry to `FRK_Cell_CanonicalStepSource`: mode, chart index, step number,
   name, what it waits for and the module's path. Its data type has a fixed number
   of entries, so raise that too.
2. In `FRK_CellOwner/Main`, raise the loop limits. Two loops count all entries;
   three count the most steps in one mode. A step past the limit runs, but the
   HMI does not show it.

The starter has AUTO three times, as ST, SFC and ladder, and
`FRK_Cell_RenditionSelect` chooses one. A change in the ST routine leaves the
other two as they were. Change them too, or keep the selector on yours.

**Key numbers.** A Start condition names its text by number. Put the new key in the
first free row of `FRK_Cell_MfLocalization`, with the next number, and raise the
key count in the `FRK_NativeRegisterRootV1` call from 128 by one for each key.

**A new mode.** The modes and their numbers are fixed in Core
[§3.17](../../Fraktal_Core_Part_I.md#317-additional-modes-and-extension-control),
because the HMI shows them by number. The starter has AUTO 0, MANUAL 1 and HOME 2.
You can add CHANGEOVER 3, CALIBRATION 4, CAPABILITY 5 or ADJUSTMENT 6. For
CHANGEOVER:

1. Copy the routine `FRK_CellHomeSt` in `FRK_CellOwner` to a new name, such as
   `FRK_CellChangeoverSt`. Set `FRK_Cell_Chart.ActiveChain` in it to 3, and write
   your steps.
2. In `FRK_CellOwner/Main`, call it after HOME is called:

   ```iecst
   IF (FRK_Cell_Unit.Mode = 3) AND (FRK_Cell_Unit.Running <> 0) THEN
       JSR(FRK_CellChangeoverSt, 0);
   END_IF;
   ```

3. In `FRK_NativeMailbox/Main`, under `SET_MODE`, add
   `OR (NativeR1Request.IntValue = 3)` to the condition. Without it the PLC
   refuses the mode.
4. Set the initial value of `Cell.SupportedModesPublished[3]` to 1. The HMI offers
   the modes of this list.
5. Publish the steps as described above, with mode 3.
6. A Start condition applies to every mode, unless its line in
   `FRK_Cell_ReleaseStart` tests the mode. Read each one.

**A second Unit.** Do not copy the first one by hand: a Unit has about 270 tags,
types and routines, and publishes its names as text. The
[copy templates](../../../FraktalCore/PLC/Allen-Bradley/Templates/README.md#add-a-unit-to-a-station-you-have)
bring a tool that adds a small complete Unit under your names, with its
registration, mailbox and program. Then write its behaviour.

Two Units took 86% of a 1756-L81E, so a third needs a larger controller. On the
emulator their longest scan was 5.10 ms in the 10 ms task, without an overrun and
twice that of one Unit. Measure it on your controller, and read the next section.

The library registers up to 4 top-level Units on one controller, and up to 32
modules and configuration views together. A Unit with editable values has one
view. Past either limit the project still compiles, but the registration is
refused and the HMI finds nothing on that controller. The lint reports it. Read
Studio's capacity estimate first.

New steps, a new Start condition, a new mode and a second Unit were run on an
emulated controller, not on a physical one. The new mode was tried on the
template station, whose edits are the same. The hand-authoring page covers a new root name.
[Part III §3.5](../../Fraktal_AB_Part_III.md#ab-35-sequence-binding),
[§7.8](../../Fraktal_AB_Part_III.md#ab-78-act-or-explain),
[§5.7](../../Fraktal_AB_Part_III.md#ab-57-unit-test-framework--ci-runner).

### Allen-Bradley: period and size

The station runs in one periodic task, `MainTask`, at 10 ms. Two things limit how
much fits: the memory of the controller, and the time that one scan takes.

| Project, on the emulated 1756-L81E | Memory | Longest scan |
|---|---|---|
| Starter: one Unit with one EM and one CM | 57% | 2.5 ms |
| Starter with one more Unit from the copy templates | 86% | 5.1 ms |

**These are not limits for your project.** Our tests accept 5 ms for one Unit and
6 ms for two, in a 10 ms task. Nothing in the starter or the library enforces that.
A real controller has other scan times than the emulator, so measure yours:

1. Run the station through its longest work, with the HMI connected.
2. In Studio, open the properties of `MainTask`, page **Monitor**. Read the maximum
   scan time and the overlap count.
3. The overlap count must stay 0. Keep a good part of the period free as well,
   because communication and your next changes need time too. How much is your
   decision; we aim for about half.

**If the scan is too long, lengthen the period.** From starter 0.2.15:

1. Open the properties of `MainTask`, page **Configuration**, and change **Period**.
   Use whole milliseconds, for example 20. The lint reports any other value
   (G-PERIOD).
2. Download. Nothing else needs a change: the station reads the period from the
   task, and the step times, dwells, timeouts, login limit and the update rate
   that the gateway is told all follow it.
3. Check what the longer period does to your machine. Inputs are seen later and
   outputs are set later, by up to one period. A time is counted in whole scans, so
   it can end up to one period late.
4. In simulation, raise `Par_Speed` of the cylinder in proportion. It is the
   movement per scan, so at 20 ms the simulated stroke takes twice as long, and
   from 40 ms it reaches the 2 s timeout.

Do not write a period as a number in your own code. Pass `FRK_TaskPeriodMs` to
`FRK_ModuleBeginV1` and count your own timers in it. Starters before 0.2.15 have
10 ms written in many places; do not change their period.

**If the memory is full, or a longer period is not acceptable,** use a larger
controller, or divide the machine over two controllers, each with its own Units.
Moving slow Units to a second task is not supported: the registration, the mailbox
and the Units count on running one after the other in the same task.

## Checklist

- [ ] The Unit runs, stops and changes mode on its own.
- [ ] It starts up in MANUAL, and nothing moves.
- [ ] Each mode has its own sequence; the dispatcher only selects.
- [ ] HOME works from every position.
- [ ] Every Start condition is in the one release list, with its own text.
- [ ] Manual moves that could collide have a condition.
- [ ] Stop ends at a defined point in the cycle.
- [ ] Restart or continue is decided and tested.
- [ ] One reset after a fault is enough to start again.
- [ ] All project codes have their action, consequence and priority registered.
- [ ] All keys have texts in all languages of the station.
- [ ] The main program contains only wiring.

## Common mistakes

| Mistake | What happens | Instead |
|---|---|---|
| All modes in one large `CASE` | Nobody can follow or test a mode | One sequence for each mode |
| A second Start check beside the report | Start is refused without a reason | One list |
| Waiting conditions in the Start list | AUTO can never be started empty | Wait in a step |
| A latched "homed" flag | True after a manual move | Derive it |
| Machine logic in `MAIN` | Cannot be tested with the Unit | Put it in a module |
| A Unit above the root Units | Modes and alarms get mixed | Peer root Units |
| HOME that assumes a clean start | Fails exactly after a crash | Test HOME from the middle of every step |

## Reference

- Core [§3.4 Mode model](../../Fraktal_Core_Part_I.md#34-mode-model-fb_unit),
  [§3.7 Mode cascade](../../Fraktal_Core_Part_I.md#37-mode-cascade-unit--child-unit),
  [§3.14 Lifecycle extensions](../../Fraktal_Core_Part_I.md#314-module-lifecycle-extensions-framework-callbacks)
- Core [§7.6 Manual release](../../Fraktal_Core_Part_I.md#76-manual-function-release-onmanrelease),
  [§7.8 Release reporting](../../Fraktal_Core_Part_I.md#78-release-reporting-why-is-this-blocked)
- Core [§4.2 Project structure](../../Fraktal_Core_Part_I.md#42-ownership-first-project-structure),
  [§8.9 Alarm rationalization](../../Fraktal_Core_Part_I.md#89-alarm-philosophy--rationalization)
- [Write sequences](SEQUENCES.md), [Configure and parametrize](CONFIGURE.md),
  [I/O architecture](../IO_ARCHITECTURE.md)
- Worked example: [Annex C, a station Unit](../../Annexes/Annex_C_Station_Unit.md)
