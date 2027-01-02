# Develop a control module

A control module (CM) is one device: a cylinder, a valve, an analog output, an
axis, a sensor. It is the only tier that touches I/O, and it contains no other
module. This guide takes a new CM from the first question to a released type:
the PLC code, its fault texts and events, what the HMI shows, its tests and its
version.

The other two tiers have their own guides:
[Develop an equipment module](EQUIPMENT_MODULES.md) and
[Develop a Unit](UNITS.md). They refer back here for the parts all tiers share,
such as fault texts and releases.

The running example is the library's analog output, `FB_AnalogOutputCM`. It has
one command, `SET`, and still needs almost everything a CM can need: limits, an
interlock, a safe value, a retained setting and a manual command. Code excerpts
are from the shipped source; `...` marks lines left out. The [Per brand](#per-brand)
section gives the Siemens and Allen-Bradley form of each part.

## Do you need a new type?

Try these in order, and stop at the first that fits.

1. **Use a shipped type.** The
   [module catalog](../../../FraktalCore/PLC/TwinCAT/Framework/MODULE_CATALOG.md)
   lists them. Most differences between two devices are configuration, not
   code: travel times, sensor count, scaling, limits.
2. **Configure a shipped type.** Set its `ParCfg` for this station.
3. **Write a new type** when the device has commands, states or faults that no
   shipped type can express.

Name a type after its function, not its vendor. A cylinder CM drives any
cylinder.

Do not write a CM for a group of devices that move together. That is an
[equipment module](EQUIPMENT_MODULES.md). A device that talks over a network
needs a connector inside its CM; see [Devices with a link](#devices-with-a-link).

## The two halves of a module

A finished CM is more than its function block. Plan both halves from the start.

| PLC half | What people see |
|---|---|
| Commands, configuration, results, status | Names and descriptions of the module and its type |
| Step logic, interlocks, abort behaviour | Command labels, value labels and units |
| Reason codes | Fault texts, operator action, consequence, priority |
| Simulation model and tests | Icon, manual controls, documents |
| Library version | Release note and catalog entry |

The PLC never sends sentences. It publishes **keys** such as
`std.error.analogOutputTargetOutOfRange`, and the HMI shows the text for that
key in the operator's language.

Keys and objects also exist in two scopes. A **library type** is reused by many
stations: its keys start with `std.` and its texts ship with the HMI. A
**project type** belongs to one station: its keys start with `project.` and its
texts are imported into that station's HMI. The PLC code is written the same way.

## Design it on paper first

Answer these before you write code. The answers become the declarations.

| Question | Analog output |
|---|---|
| Which commands? | `SET` |
| What does each command need? | A target in engineering units |
| When is a command done? | When the value is written |
| What may never happen? | A value outside the band; a value nobody asked for |
| What is configured once? | Scaling, unit, accepted band, safe value |
| What may an operator change? | The target used by a manual `SET` |
| What is true right now? | The driven value, whether it is withdrawn |
| What can go wrong? | Target out of range; invalid configuration |
| What does the process merely interrupt? | The area interlock: hold, then continue |
| What does it do on abort? | Drive the safe value |

Separate the last three rows with care. A **fault** is a defect that someone must
reset. A **hold** is an expected interruption that ends by itself. See
[Held is not a fault](INTERLOCKS.md#held-is-not-a-fault).

## Reserve the reason codes

Every fault needs a number, and all libraries and projects share one number
space. Codes 1 to 9999 belong to the framework. Codes from 10000 belong to
module types, in one contiguous block per type.

1. Open the [reason and alarm codes](../../REASON_CATALOG.md) and find a free
   block. Library CMs use blocks of 100 between 10000 and 10999.
2. Declare one constant for each fault your design lists. In the library they
   live in `PL_ModuleReasons`; a project type has its own list, `PL_<Type>Reasons`.
3. Record the block, so nobody else takes it.

The analog output has two codes: `AO_TARGET_OOR` (10801) and `AO_CFG_INVALID`
(10802). Reuse the framework's
codes for what every module shares, and do not invent your own:

| Situation | Code |
|---|---|
| The command took too long, and no better reason exists | `TIMEOUT` (2001) |
| An interlock dropped | `INTERLOCK_DROPPED` (2003) |
| Configuration or recipe data is invalid | `RECIPE_INVALID` (2004) |
| The step number is not one you wrote | `STEP_STALLED` (2005) |
| The command is not one the module offers | `UNSUPPORTED_COMMAND` (2008) |

In TwinCAT, lint rule R1 fails on a duplicate code or one below 10000.

## Create the files

| Object | Holds |
|---|---|
| `E_AnalogOutputCommand` | The commands. `NONE := 0`, then one number each. |
| `ST_AnalogOutputParCfg` | Configuration. `SchemaVersion` is the first member. |
| `ST_AnalogOutputParCmd` | The parameters of a command. |
| `ST_AnalogOutputOutCmd` | The result of a command. |
| `ST_AnalogOutputOutImm` | What is true right now. |
| `ST_AnalogOutputHal` | The signals to and from the I/O driver. |
| `ST_AnalogOutputStationCfg` | Retained settings of this station. Only if it has any. |
| `FB_AnalogOutputCM` | The module. |
| `FB_AnalogOutputCM_Tests` | Its tests. |

In TwinCAT, always create the four structures `ParCfg`, `ParCmd`, `OutCmd` and
`OutImm`, also when one has no members yet; a comment inside says so. Lint rule D1
fails without them. Add every new file to the project, and to each test project
that compiles the same sources; rule P1 finds a file you forgot.

In TwinCAT, start from the
[control module template](../../../FraktalCore/PLC/TwinCAT/Tests/Templates/README.md).
It is a complete small CM with two commands, two faults, an interlock, an editable
setting, a simulation and its tests. Copy it, rename it and replace the device logic.

A command number is part of the contract with the HMI and with retained data.
Add new ones at the end, and never reuse an old number.

## Declare the contract

```iecst
FUNCTION_BLOCK FB_AnalogOutputCM EXTENDS FB_ControlModuleBase
VAR_INPUT
    Command : E_AnalogOutputCommand;
    ParCfg  : ST_AnalogOutputParCfg;
    ParCmd  : ST_AnalogOutputParCmd;
END_VAR
VAR_OUTPUT
    OutCmd : ST_AnalogOutputOutCmd;
    OutImm : ST_AnalogOutputOutImm;
    Intlk  : FB_PermIntlk;
END_VAR
VAR
    {attribute 'OPC.UA.DA' := '0'}
    _hal : REFERENCE TO ST_AnalogOutputHal;
    ...
END_VAR
```

`Execute`, `Abort`, `Busy`, `Done`, `Error`, `ErrorID` and `Status` come from the
base class. Do not declare them again, and do not add a second diagnostic: the
base publishes `Status.Diagnostic` for every module.

The body of the function block is one line, `Cyclic();`. The base runs the scan
and calls the methods you override:

| Method | Write here |
|---|---|
| `Setup` | Identity, wiring, command list, configuration values |
| `OnCommandStart` | What must be reset once for each new command |
| `OnCyclic` | Status, interlock conditions, the held output |
| `_M_Dispatch` | The steps of the commands |
| `OnAbort` | The safe reaction to an abort |

Start every overridden method except `_M_Dispatch` with its `SUPER^` call, and
return its result.

## Write Setup

`Setup` runs once from the parent. It does five things.

**1. Say what the module is.**

```iecst
_M_SetName(Name);
_M_SetPresentation(DisplayNameKey := DisplayNameKey, DescriptionKey := DescriptionKey,
    TypeKey := 'std.moduleType.analogOutput');
_hal REF= HalRef;
```

`Name` is the full path, such as `Cell.Oven.Heater`; its last part equals the
instance name. The **type key** names the type, not this instance. The HMI
chooses the icon and the shared layout by it, so never change it after release.

**2. Restore retained settings**, if there are any. A data layout this version
does not know is replaced by defaults, never read field by field.

```iecst
IF NOT M_RestoreStationCfg(pVersion := ADR(StationCfg.SchemaVersion),
        SchemaVersion := AO_STATIONCFG_SCHEMA) THEN
    StationCfg.ManualTarget := 0.0;
END_IF
```

**3. Publish the commands.** The HMI builds its manual buttons from this list.

```iecst
_M_PublishCommand(Value := TO_DINT(E_AnalogOutputCommand.SET), Label := 'std.command.set');
```

**4. Define the interlock conditions**, each with a text key and a reason.

```iecst
Intlk.Define(Index := 1, Description := 'std.interlock.areaSafe', Reason := E_Reason.INTERLOCK_DROPPED,
    Bypassable := FALSE);
```

**5. Check the wiring and register the editable values.** Return `FALSE` if
anything is wrong, so the station cannot start half configured.

```iecst
Setup := __ISVALIDREF(_hal) AND _M_ParCfgValid();
Setup := M_RegisterConfigNumber(Key := 'analogOutput.manualTarget',
    Item := 'StationCfg/ManualTarget', LabelKey := 'std.config.analogOutputManualTarget',
    Unit := ParCfg.UnitCode, Kind := E_ConfigKind.STATION_CFG, Storage := E_ConfigStorage.AS_LREAL,
    pTarget := ADR(StationCfg.ManualTarget), Minimum := ParCfg.Minimum, Maximum := ParCfg.Maximum,
    RequiresReady := TRUE) AND Setup;
```

## Publish what is true now

`OnCyclic` runs every scan, with or without a command. It evaluates the
interlock, decides what the output drives and fills `OutImm`.

```iecst
Intlk.Cond[1] := _areaSafe;          // re-evaluated every scan (S7.2.1)
Intlk();
...
IF (NOT _applied) OR _withdrawn OR _suspended OR (NOT Intlk.AllOk) THEN
    drive := ParCfg.SafeValue;
ELSE
    drive := _value;
END_IF
OutImm.Value := drive;
```

Three rules apply to status:

- **Derive it, never latch it.** A flag set by a command keeps claiming its value
  after someone moves the device by hand. See
  [Derived state](INTERLOCKS.md#derived-state).
- **Publish it on every scan**, not behind an `IF`.
- **Separate it from results.** `OutCmd` holds what the last command produced.
  `OutImm` holds what is true at this moment.

For a yes/no state the operator should see by name, use
`OutImm.X := _M_State(Idx := 1, Key := '...', Ok := ...)`. The HMI lists these
states without knowing the module.

## Write the commands

`_M_Dispatch` runs only while a command is active. Always keep this order.

The operator's button uses the same steps as the sequence. One line in `Setup`
is enough: the base then writes a manual command into `Command` before
`_M_Dispatch` runs.

```iecst
_M_UseCommand(pCommand := ADR(Command), Size := SIZEOF(Command));
```

If a manual command must behave differently, ask `_manualActive`. The analog
output does: an operator's SET takes the manual set point.

**First refuse what you do not know**, and name the command for the timing
statistics.

```iecst
IF Command <> E_AnalogOutputCommand.SET THEN
    _M_Fault(E_Reason.UNSUPPORTED_COMMAND, 'std.error.unsupportedAnalogOutputCommand');
    RETURN;
END_IF
_M_TagCommand(Id := 1, Label := 'std.command.set');      // S8.11.4(a)
```

**Then run the steps.** Each command starts at step 10. Check the request, act,
wait for the feedback, and end with `_M_Complete()` or a fault.

```iecst
CASE _step OF
    10:
        IF NOT _M_ParCfgValid() THEN
            _M_FaultN(Code := PL_ModuleReasons.AO_CFG_INVALID,
                Text := 'std.error.analogOutputConfigurationInvalid');
        ELSE
            ...
            IF NOT ((target >= ParCfg.Minimum) AND (target <= ParCfg.Maximum)) THEN
                _M_FaultN(Code := PL_ModuleReasons.AO_TARGET_OOR,
                    Text := 'std.error.analogOutputTargetOutOfRange');
            ELSIF NOT Intlk.AllOk THEN
                ...
            ELSE
                _value := target;
                _applied := TRUE;
                ...
                OutCmd.Applied := target;
                ...
                _M_Complete();
            END_IF
        END_IF
ELSE
    _M_Fault(E_Reason.STEP_STALLED, 'std.error.undefinedStep');    // defined ELSE (S5.6)
END_CASE
```

The range test is written as `NOT (inside)` on purpose. An invalid number (NaN)
fails every comparison, so a test for "outside" would let it through.

Always keep the `ELSE` branch. Without it, a wrong step number stops the module
silently.

A command that waits for the device, such as a cylinder move, drives its output
in one step and waits for the sensor in the next. When the wait takes too long,
fault with your own code, such as "not extended", instead of the general
`TIMEOUT`. The operator then knows which sensor to check.

**Switch the output off yourself before you fault.** The base stops the steps, but
it does not know your outputs, and leaves them as they are. This example, a
gripper that waits for its vacuum, is not a shipped module:

```iecst
20:
    _reach(IN := TRUE, PT := ParCfg.ReachTimeout);
    IF _hal.VacuumFb THEN
        _M_Complete();
    ELSIF _reach.Q THEN
        _hal.ValveOut := FALSE;
        _M_FaultN(Code := PL_GripperReasons.VACUUM_NOT_REACHED,
            Text := 'project.reason.vacuumNotReached');
    END_IF
```

Reset the timer in `OnCommandStart`, so that the next command gets its full time.

## Interlocks, hold, abort and withdraw

Decide for each of these what the output does. Test each answer.

| Event | Analog output | Continues by itself? |
|---|---|---|
| Interlock missing during a command | Safe value, command held | Yes |
| Interlock lost after `Done` | Safe value | No, needs a new `SET` or a restore |
| Abort | Safe value | No |
| Withdrawn by its parent | Safe value | No, until restored or the next `SET` |
| Invalid configuration | Raw zero | No |

A hold passes on the interlock's own reason, with this module as the source:

```iecst
Intlk();
d := Intlk.Diagnostic;
d.SourcePath := _name;                    // owner sets the path (S7.2)
_M_HoldDiag(Diag := d);
```

Call it on every scan of the wait. The module stays `Busy`, no alarm is raised,
and the hold ends in the first scan that does not repeat it. Withdraw the output
yourself: only the device type knows which outputs may stay on.

If the command was already waiting for the device, also go back to the step that
drives the output (`_step := 10`) and stop the timer. Otherwise the output stays
off after the hold, and the command ends in a timeout.

An abort calls the base first, then puts the device in its safe state:

```iecst
METHOD PROTECTED OnAbort : DINT
OnAbort := SUPER^.OnAbort();            // base first (S3.14.2)
// An aborted channel stands behind nothing: SafeValue until the next SET
// or an explicit RestoreOutputs (S5.6/S6.1).
_applied := FALSE;
```

Without your own `OnAbort`, a module still reports `Aborted`, but an output that
its steps switched on stays on.

The station supplies its area condition through a method such as `SetAreaSafe`.
The module never reads a raw input or a global variable of the project.

None of this is a safety function. Safe stops belong to the safety system; see
[Safety and control power](../../SAFETY_AND_CONTROL_POWER_PROFILE.md).

## Configuration and retained settings

[Configure and parametrize](CONFIGURE.md) explains the two kinds of data. For a
new type, decide:

- **Which values belong in `ParCfg`.** Give each a default that is safe on a real
  machine, and a range.
- **Which values an operator may edit.** Only registered values are editable.
  Set `RequiresReady := TRUE` when a change during a command would be wrong.
- **What makes the configuration invalid.** Write one check, like
  `_M_ParCfgValid`, and refuse bad data. Never correct it silently.

`SchemaVersion` is the first member. Raise it when you add, remove or
change the meaning of a member. Data stored with another version is then migrated
or refused with `RECIPE_INVALID`.

## Fault texts and events

This part applies to CMs, EMs and Units alike. Each fault has six parts:

| Part | Example: target out of range |
|---|---|
| Code | 10801 |
| Text | "The set point is outside the accepted band." |
| Operator action | "Command a target inside the accepted band, or have engineering widen it." |
| Consequence | "The channel was not driven; it keeps its previous state." |
| Priority and category | Medium, Process |
| May it be shelved? | No |

The source path, the time and the I/O tag are added when the fault is raised.
When a device input or output is involved, use `_M_FaultIoN`, which also carries
its tag and address. The alarm then links to the I/O channel.

### Write a good fault text

- Say what is wrong, in one short sentence: "Cylinder did not reach
  extended position." Do not write "Error in step 20."
- Leave out the module name. The HMI already shows the source.
- Write the **action** as an instruction the operator can carry out: "Check the
  air supply and the extended sensor."
- Write the **consequence** as what happens if nobody acts.
- Use one code per cause. If two causes need different actions, they need two
  codes.

### Choose the priority

Take it from the consequence and the time left to respond, not from how
important the module is.

| Priority | The operator must respond |
|---|---|
| Low | during the current operating period |
| Medium | promptly, before production can continue or things get worse |
| High | immediately, to prevent serious damage |

Most alarms should be low, and few high. If there is nothing for the operator to
do, it is an event for the history, not an alarm. A safety alarm can never be
shelved, and shelving never changes what the machine does.

### Fault, hold, warning or message?

| Use | When | Effect |
|---|---|---|
| `_M_Fault`, `_M_FaultN`, `_M_FaultIoN` | A defect. Someone must act. | Module stops in `Error` until reset |
| `_M_Hold`, `_M_HoldDiag` | An expected interruption | Module waits and continues by itself |
| `M_RaiseCustom` in a sequence | A rule only the application knows | The sequence stops on its step |
| `M_RaiseWarning` in a sequence | A condition the sequence handles itself | Logged; the sequence continues |

### Add the texts of a project type

This example adds a fault to the starter's Pusher: the part is still there after
the return stroke. It assumes the `PartPresent` sensor of the
[hand-authoring exercise](../../../FraktalCore/PLC/TwinCAT/Starter/HAND_AUTHORING.md).

1. Declare the code in a free block:

   ```iecst
   {attribute 'qualified_only'}
   // Reason codes of the Pusher, block 20000-20099.
   VAR_GLOBAL CONSTANT
       PART_JAMMED : DINT := 20001;   // a part is still there after the return stroke
   END_VAR
   ```

2. Raise it in the module, with a text key:

   ```iecst
   IF PartPresent.OutImm.Value THEN
       _M_FaultN(Code := PL_PusherReasons.PART_JAMMED, Text := 'project.reason.partJammed');
       RETURN;
   END_IF
   ```

3. Register its action, consequence, priority and category once, in the root
   Unit's `Setup`:

   ```iecst
   Ok := AlarmLog.RegisterMetaFull(Reason := PL_PusherReasons.PART_JAMMED,
       OperatorAction := 'project.reason.partJammed.action',
       Consequence := 'project.reason.partJammed.consequence',
       Priority := E_Severity.MED, Category := E_Category.PROCESS, Shelvable := FALSE) AND Ok;
   ```

   The call refuses an incomplete record, a code the framework already
   describes, and a safety alarm marked as shelvable. One log holds up to 32
   project records. The alarm list uses the registered priority and category;
   the module's own `Status.Diagnostic` still says medium and process.

4. Write the texts in a UTF-8 CSV file, one row per key and language:

   ```text
   schemaVersion,scope,locale,key,value
   1,project,en,project.reason.partJammed,A part is still in front of the pusher.
   1,project,en,project.reason.partJammed.action,Remove the part and check the outfeed.
   1,project,en,project.reason.partJammed.consequence,The next part cannot be pushed.
   ```

5. Import the file as an administrator, in the project catalogue of the HMI. A
   file with an error changes nothing. See
   [Languages](../HMI/LANGUAGE_AND_DOCUMENTATION.md#languages).

A key without a text is shown as the key itself. That is how you find the ones
you forgot: open every module and force every fault once.

### Add the texts of a library type

1. Add the code to `reasons` in
   [`reason_rationalization.json`](../../reason_rationalization.json):

   ```json
   "AO_TARGET_OOR": {
     "priority": "MED",
     "category": "PROCESS",
     "shelvable": false,
     "action": "Command a target inside the accepted band, or have engineering widen it.",
     "consequence": "The channel was not driven; it keeps its previous state."
   }
   ```

2. From `FraktalCore/HMI`, run `dart run tool/generate_reason_catalog.dart`. It
   writes the PLC tables, the HMI catalogue and the
   [reason page](../../REASON_CATALOG.md). Do not edit those by hand.
3. Add the `std.error.…` text in English and Spanish to
   `FraktalCore/HMI/lib/localization/default_catalogs.dart`.
4. Run the generator again with `--check`, then the HMI tests.

A project cannot override the priority or action of a library code. The same
fault means the same thing on every machine.

## Names, icon, manual controls and documents

The HMI needs no screen for a new type. It reads the module's published data and
shows it. You supply the words and the icon.

| Item | Key or place | Library type | Project type |
|---|---|---|---|
| Type name | `std.moduleType.analogOutput` | `default_catalogs.dart` | CSV, `project.moduleType.…` |
| Module name and description | `DisplayNameKey`, `DescriptionKey` | Given by the station | CSV |
| Command label | `std.command.set` | `default_catalogs.dart` | CSV |
| Label of an editable value | `std.config.…` | `default_catalogs.dart` | CSV |
| Unit | `UnitCode` | Chosen from `E_EngUnit` | Same |
| Icon | The type key, in `lib/ui/hmi_icons.dart` | Add one line | A general icon for its tier |
| Layout of the tabs | The type key | Arranged on the HMI | Same |
| Manuals and drawings | The module's Description tab | Uploaded per station | Same |

- **Reuse a standard key** when the meaning is the same, such as
  `std.command.retract`. It is already translated.
- **Arrange a layout once.** A layout stored for a type key applies to every
  module of that type. See
  [Customize tabs and cards](../HMI/CUSTOMIZE_TABS_AND_CARDS.md) and
  [Share a customization](../HMI/SHARE_A_CUSTOMIZATION.md).
- **Manual buttons** come from the published command list. They work only in
  MANUAL, for a user with the right access level, and only while the release
  conditions allow it. If a button is blocked, the operator sees why. See
  [Manual commands](../HMI/MANUAL_COMMANDS.md).
- **An action that runs only while a button is held**, such as jogging, must
  stop when the requests stop. Publish it with the `HELD` style. It is not a
  safety enabling device.

## Simulate and test it

A type is ready when its tests pass against simulated signals. No machine is
needed, because the module only knows its HAL structure.

Write a small **plant model** if the device answers with feedback, such as
`FB_CylinderSim`: it reads the outputs from the HAL and sets the sensors after a
travel time. Leave the module's own code free of simulation switches.

| Row | A CM must show | Where |
|---|---|---|
| T1 | Execute, Busy, Done, and back to ready | Base tests; do not repeat |
| T2 | Each fault gives your code and this module's path, and leaves the outputs safe | Your tests |
| T3 | A missing interlock holds back the output, with the right reason | Your tests |
| T4 | Abort reaches the safe state and does not resume | Base tests; test your own safe value |
| T5 | Invalid configuration is refused and drives nothing | Your tests |
| T7 | Loss of the link, for a device with a connector | Connector tests |

T6 is missing because it tests how a parent reports the fault of its child, and a CM
has no children. T8 to T10 are for Units.

A test commands the module as a parent would, and checks numbers, not only
"an error happened":

```iecst
_band.ParCmd.Target := 95.0;
_band.Command := E_AnalogOutputCommand.SET;
_band.Execute := TRUE;
_band();
AssertTrue(Condition := _band.Error, Message := 'an out-of-band target is refused');
AssertEquals_DWORD(Expected := TO_DWORD(PL_ModuleReasons.AO_TARGET_OOR),
    Actual := _band.ErrorID, Message := 'with the type-band reason');
_d := _band.GetFaultSummary();
AssertEquals_STRING(Expected := 'Test.AOBand', Actual := _d.SourcePath,
    Message := 'first-out names the owning module');
```

Test the interlock through the method a station uses, `SetAreaSafe`. Never add a
special test input to the module. Also test what your design table promised:
the value before the first command, the behaviour after a lost interlock, and a
manual command followed by an automatic one.

[Test and verify a station](TEST_AND_VERIFY.md) explains how to run the tests on
an isolated simulator.

## Use the module in a station

The parent declares the CM as an output variable, sets it up once and registers
it. The starter's Pusher does this with its cylinder:

```iecst
Ok := Cylinder.Setup(Name := CONCAT(Name, '.Cylinder'), HalRef := HalRef, Recipe := Recipe);
Ok := _M_Register(Child := Cylinder) AND Ok;
```

Registration gives the CM its cyclic call, its place in the HMI tree, abort from
its parent and fault rollup. Do not call it a second time.

Outside the module, the station still has to:

1. map the raw I/O to the HAL structure in the hardware driver, nowhere else
   ([I/O architecture](../IO_ARCHITECTURE.md));
2. set the `ParCfg` values of this instance. In TwinCAT its parent does that:
   the compiler refuses a write from further up;
3. give the electrical tag and address, exactly as in the drawings;
4. supply the area condition, if the type has one;
5. add the instance's name and description texts.

## Release the type

A library type changes for every station that uses it, so its release has a fixed
list.

1. The code compiles without errors and all tests pass, on the simulator.
2. Lint and consistency checks pass.
3. The reason catalogue is generated again and has no difference.
4. Texts exist in every shipped language, and the icon is mapped.
5. The library version is raised. These are the steps of the TwinCAT libraries
   before their version 1.0
   ([Part II §2.2](../../Fraktal_TC3_Part_II.md#tc3-22-library-distribution));
   the other deliverables follow [semantic versioning](../../COMPATIBILITY.md#how-fraktal-is-versioned):

   | Raise | When |
   |---|---|
   | minor | A station must change something: a renamed or removed member, a new layout of stored or published data |
   | patch | Something was added and existing stations keep working |
   | revision | Nothing a station can observe has changed |

6. The type is in [`compatibility.json`](../../compatibility.json), which states
   what each brand supports; `python tools/module_catalog.py` then renews the
   module catalog.
7. The release note says what changed, why, and what a station must do.

A project type needs steps 1, 2 and 4, and the project's own version.

## Devices with a link

A robot, a camera or a code reader can lose its connection. Put the protocol in
a **connector** inside the CM. The rest of the station still sees an ordinary
module with commands, `Done` and `Error`.

- The connector supervises the link with a heartbeat and a time limit.
- On loss it reacts as configured: hold, abort, or stop the mode. The reason is
  one of the framework's link codes.
- It reconnects by itself but **never** repeats or resumes the command.
- Addresses and credentials are configuration, never source code.

For a simple text protocol, start from `FB_AsciiDeviceCM`. For everything else,
extend `FB_DeviceConnectorBase`. Test with the simulated byte channel,
`FB_SimByteChannel`, including silence and a wrong answer. Core §3.15 has the
full contract.

[Worked example: a networked device](DEVICE_EXAMPLE.md) builds a complete device
of this kind, with programs, measured results, device errors, two exchangeable
connectors and tests. Start there for any device with its own controller.

## Per brand

The contract, the codes, the text keys and the test rows are the same. What
differs is how a type gets its lifecycle and which editor you write it in.

### TwinCAT 3

Everything above is the TwinCAT form. The type extends `FB_ControlModuleBase`,
and the lifecycle is inherited.

- Add each new file to the `.plcproj`; a file outside it is not compiled.
- After a change to a library, install it again before you compile a station.
- Mark private references with `{attribute 'OPC.UA.DA' := '0'}`, so the HMI does
  not see them.
- Check with `python FraktalCore/PLC/TwinCAT/tools/plc_lint.py`, also with
  `--profile 4024`. Its rule M1 reports a child that is not registered, a recipe
  step that does not reach the children, and a command list without its refusal.
  Then run the object check in the
  [XAE workflow](../TWINCAT_XAE_WORKFLOW.md).

[Part II §3.14](../../Fraktal_TC3_Part_II.md#tc3-314-lifecycle-extension-binding).

### Siemens TIA Portal

There is no base class. A module is a function block that calls the runtime
functions in a fixed order. Copy the
[control module template](../../../FraktalCore/PLC/Siemens/Tests/Templates/README.md),
a complete small CM with its simulation and tests, and keep the order:

| Order | Call | Purpose |
|---|---|---|
| 1 | `FRK_SetIdentity`, and the command list in `#Frame.Catalog` | Name, type key, commands; once at startup |
| 2 | `FRK_CfgTime`, `FRK_CfgDInt`, `FRK_CfgReal`, `FRK_CfgLReal`, `FRK_CfgBool`, then `FRK_CfgApply` | Editable values |
| 3 | `FRK_ManualFor`, `FRK_ManualCondition` | Conditions of a manual command, if any |
| 4 | **`FRK_ModuleOpen`** | Take the command, start the scan, turn an abort into `Aborted` |
| 5 | `FRK_Start` | Accept or refuse the command, set its time limit |
| 6 | Your `CASE #Core.Step OF`, inside `IF #Core.Dispatch` | Steps, ending in `FRK_Complete` or `FRK_Fault` |
| 7 | **`FRK_ModuleClose`** | Outputs, status, diagnostic |
| 8 | `FRK_State` | Derived states |

`FRK_ModuleOpen` and `FRK_ModuleClose` are the lifecycle. They keep their data in one
hidden member, `Frame : "FRK_ModuleFrame"`. Do not leave out a call of this list: TIA
Portal compiles the module without it. The lint reports a missing call (rule T-CALLS).
After `FRK_ModuleClose`, also drop your output on an abort or a fault, as the
screwdriver example does.

The library's cylinder and digital input, and a module written before starter 0.3.0,
make the same calls one by one: `FRK_ModulePublish`, `FRK_StateSweep`,
`FRK_ModuleTake`, `FRK_Begin`, `FRK_RouteAbort`, then `FRK_End`, `FRK_ModuleEnd` and
`FRK_DiagSync`. Such a module keeps working. Use one form in a block, never a mix.

The library's cylinder accepts its commands and names its own timeout reason
like this:

```scl
1: "FRK_Start"(Core := #Core, Status := #Status, Supported := TRUE, Timeout := #ParCfg.Timeout, Label := 'std.command.extend');
...
ELSE "FRK_Start"(Core := #Core, Status := #Status, Supported := FALSE, Timeout := T#0ms, Label := '');
...
"FRK_TimeoutDiagnostic"(Core := #Core, ReasonCode := 10101, Description := WSTRING#'std.error.cylinderExtendTimeout');
```

- **Interlocks.** There is no interlock block. The HAL carries a permit and its
  diagnostic; the module holds with `FRK_HoldDiag` while the permit is missing,
  and the same permit gates the output.
- **Faults.** `FRK_Fault` takes the code and the text key. A code the runtime
  knows gets its catalogue priority. A project code gets medium priority and the
  process category until you register it.
- **Operator action and consequence.** Register each project code once, in the
  module that raises it. The call stands outside every `IF` and works at startup only:

  ```scl
  "FRK_ReasonRegister"(Startup := #Startup, ReasonCode := 20102,
      OperatorAction := 'project.reason.vacuumSensorStuck.action',
      Consequence := 'project.reason.vacuumSensorStuck.consequence',
      Priority := 2,    // 0 low, 1 medium, 2 high
      Category := 2,    // 0 process, 1 safety, 2 system
      Shelvable := FALSE);
  ```

  From then on every fault, timeout and event with this code has that priority and
  category, and the HMI shows the action and the consequence. Write the three texts
  in the CSV file, as above. One CPU holds up to 32 project records. The call refuses
  an incomplete record, a code below 10000 or one the runtime already describes, and a
  safety reason marked as shelvable. The station then logs one event at startup, with
  the code of the last record it refused. `tia_lint.py` finds the same mistakes earlier,
  and a code that two modules register.
- **Faults of a manual command.** The module returns to ready by itself when the
  command ends in a fault. The alarm stays and blocks until the operator resets it.
- **Texts.** Project texts are imported into the HMI by CSV, as above.
- **Limits.** 12 commands and 12 derived states per module, 16 manual
  conditions, and 16 modules on one CPU in the standard registry. Editable
  values are times, whole numbers, decimal numbers and yes/no values, 32 on one CPU.
- **Decimal values.** `FRK_CfgReal` and `FRK_CfgLReal` take the limits as `LReal`, and
  the code of the engineering unit, for example 17 for newton metre
  (0 is no unit; the numbers are in `E_EngUnit`):

  ```scl
  "FRK_CfgReal"(Startup := #Startup, Key := 'gripper.torque', Item := 'ParCfg/Torque', Label := 'project.gripper.torque',
      Revision := 1, Schema := 1, Minimum := 0.1, Maximum := 9.3, UnitCode := 17, RequiresReady := TRUE, ModelScoped := FALSE,
      Core := #Core, Status := #Status, Value := #ParCfg.Torque, Stage := #ConfigStage.Torque, Default := #ConfigDefault.Torque);
  ```

  A `Real` holds about seven digits. Use `LReal` when a value needs more.
- **Sources.** ASCII only, one type per `.udt` file. The number in front of a
  file name sets the generation order.
- **Checks.** `python tools/tia_lint.py Library/RuntimeCandidate/src Starter`
  from the Siemens folder, then compile in TIA Portal.

The [hand-authoring page](../../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md)
adds a digital input step by step. The runtime has been tested on simulated CPUs
only, so test a new type on your own hardware before you rely on it.
[Part IV §3.1](../../Fraktal_TIA_Part_IV.md#tia-31-the-module-type-form),
[§3.14](../../Fraktal_TIA_Part_IV.md#tia-314-lifecycle-binding--generated-frk_beginfrk_end-composition).

### Allen-Bradley Studio 5000

The library modules are Add-On Instructions and are not edited. A module of your
own is a **routine** that calls the released kernel: begin first, end last, your
steps between. The routine `Device` of the
[copy templates](../../../FraktalCore/PLC/Allen-Bradley/Templates/README.md) is a
complete one, with two faults, an interlock and a simulation. An
[analog input](../../../FraktalCore/PLC/Allen-Bradley/Templates/ANALOG_INPUT.md) is
ready to copy.

**Give your CM its own type key**, such as `project.moduleType.clamp`, and import
its text into the HMI. A CM and an EM can each have up to eight commands. This
needs runtime 0.2.10 or later; before it, a CM had to use one of four library
keys and could have two commands.

The registrar recognizes a CM by the size of its command list, so publish the CM
into one of these released types:

| Commands | Type | Pass to the registrar |
|---|---|---|
| 1 or 2 | `FRK_T_CanonicalLeafTypedCommands2V61S3b` | its own `Catalog` and the number of commands |
| 3 to 8 | `FRK_T_CanonicalLeafTypedCommands8V61S3b` | its own `Catalog` and the number of commands |
| None | `FRK_T_CanonicalLeafTypedCommands0V61S3b` | `NativeEmptyCatalog` and 0 |

With any other command list the project still passes Studio 5000 Verify, but
registration fails and the HMI finds **no module at all** on that controller. The
lint reports it (rule G-CM-KEY). On the controller, look at `ErrorCode` of the
registrars `NativeModule<n>`: the one that is not 0 names the module and the cause.

| `ErrorCode` | Cause |
|---|---|
| 1 | `Status.Name` is empty or too long, or the manifest has no module row left |
| 2 | `Status.TypeKey` is empty, or too long for the type name made from it |
| 3 | `CatalogCount` does not fit the `Catalog` array |
| 4 | A CM whose command list is not one of the sizes above |
| 5 | Too many different module types |
| 6 | The Unit at the start of `Status.Name` is not registered |
| 7 | A display name key, type key or command label is empty or too long |
| 8 | The Unit's key table is full |

```iecst
FRK_ModuleBeginV1(NativeR1PusherBegin, NativeR1PusherCore, Cell.Pusher.Status, FRK_Cell_CtxPusher.Execute,
    FRK_Cell_CtxPusher.Abort, FRK_Cell_CtxPusher.ParCmd_Command, FRK_TaskPeriodMs);
...
IF NativeR1PusherCore.Dispatch <> 0 THEN
    IF NativeR1PusherCore.EvCommandStart <> 0 THEN
        NativeR1PusherCore.TimeoutMs := 31000;
    END_IF;
    CASE NativeR1PusherCore.Step OF
        ...
        ELSE
            NativeR1PusherCore.FaultReason := 2005;
    END_CASE;
END_IF;
FRK_ModuleEndV1(NativeR1PusherEnd, NativeR1PusherCore, Cell.Pusher.Status, Cell.Pusher.Timing,
    FRK_Cell_HeaderRevision1);
```

This is the starter's `Pusher` routine. A CM looks the same, but drives its HAL
tags where the Pusher commands its cylinder. Inside the steps:

| To | Write |
|---|---|
| Finish | `Core.CompleteReq := 1` |
| Fault | `Core.FaultReason := <code>` |
| Limit the time | `Core.TimeoutMs`, always above zero, when the command starts |
| Name your own timeout | Test `Core.ActiveMs` against your limit and set `Core.FaultReason`. Keep `TimeoutMs` longer; it gives the general reason 2001 |

For a hold, write `Core.HoldReason := <code>` between begin and end, on every scan
of the wait. It stops the time limit, **not your steps**. To stop them too, state
the reason before the steps and run the steps only without one:

```iecst
IF ClampPressureOk = 0 THEN
    NativeR1ClampCore.HoldReason := 10110;
END_IF;
IF (NativeR1ClampCore.Dispatch <> 0) AND (NativeR1ClampCore.HoldReason = 0) THEN
    CASE NativeR1ClampCore.Step OF
```

Do not state the reason inside a step that this test skips: the hold would then
end and start again on alternate scans.

**After the end call, write three things yourself.** The lint reports a missing
copy of the first point, but not of the other two:

1. Copy `Busy`, `Done`, `Error`, `ErrorID`, `Aborted` and `Held` to the module's
   command record, a tag of type `FRK_T_NativeCommandV1`.
2. Fill the fault text. The kernel sets the number and leaves the text empty. Copy
   the block of the `Pusher` routine that calls `FRK_Cell_CanonicalDiagnostic`.
3. Take your output back. The kernel does not know your output, so one that only
   the steps write **stays on** after an abort, after a fault and during a hold.
   The end block says when to act, in the same scan (runtime 0.2.10):

| Output of `FRK_ModuleEndV1` | On when | Use it for |
|---|---|---|
| `WithdrawOutputs` | The command faulted, was aborted or is held | An output that the steps latch |
| `OutputPermit` | The command runs and is not held | An output that is on only while the module works |

```iecst
NativeR1ClampEnd.ParentWithdraw := NativeR1GripperEnd.WithdrawOutputs;
FRK_ModuleEndV1(NativeR1ClampEnd, NativeR1ClampCore, Cell.Gripper.Clamp.Status, Cell.Gripper.Clamp.Timing,
    FRK_Cell_HeaderRevision4);
IF (NativeR1ClampEnd.WithdrawOutputs <> 0) OR (ClampPressureOk = 0) THEN
    FRK_Cell_ClampRequest := 0;  (* the steps write the request *)
END_IF;
FRK_Cell_ClampCloseOutput := FRK_Cell_ClampRequest;
```

- The first line is optional. With it, the CM also withdraws when its parent
  faults, is aborted or is held. The CM must run after its parent in the scan, or
  it follows one scan later.
- **Test your interlock here too**, as `ClampPressureOk` above. After `Done` no
  command runs, so the module is not held and `WithdrawOutputs` stays off. Without
  the test, the output **stays on** when the interlock is lost after `Done`. With it, the
  output comes back only with a new command.
- After a hold, the step must write its request again. Write the request in the
  step on every scan, not only when the step starts.
- `WithdrawOutputs` stays on until the next command starts, or until the
  commander releases the faulted or aborted one.
- This example drops the output. Write the value that is safe for your device.

**A fault text needs these edits**, because a Logix string is built in code:

1. In the routine `FRK_Cell_CanonicalDiagnostic`, add a `CASE` branch for the
   code. Write its key character by character, like the branches already there,
   or copy it with one `COP` from a tag of type `FRK_T_CanonicalString255V6` that
   holds the key as its initial value. Without the branch, the alarm has a number
   but no text.
2. In `FRK_CellOwner/Main`, add the code to the two `CASE` lists that set the
   alarm priority. A code that is not listed is treated as high.
3. For an **operator action and a consequence**, fill the next free row of
   `FRK_Cell_AlarmMetadata.AlarmLog.Meta`: the code, the two text keys, and the
   same priority as in step 2 (0 low, 1 medium, 2 high). Then raise the
   initial value of `Cell.AlarmLog.MetaCount` by one for each row. The HMI does not
   read a row past that count.
4. Import the texts into the HMI's project catalogue. The starter's keys have the
   form `std.reason.<code>`; use a `project.reason.…` key for your own.

A fault of a manual command shows on the module only. The alarm list gets an entry
when a sequence adopts the fault.

**A CM with its own commands also needs edits outside its routine.** Give the
module the next registration number: in the starter, Cell is 1, Pusher 2 and
Cylinder 3, so yours is 4. Copy how the Pusher or the cylinder appears in each
place:

| For | Edit |
|---|---|
| The published data | A member in the parent's data type, of the released type for its number of commands (see above). Its initial values are the name, the type key, `ModuleType` 3, the command list, and the number and label of each timing row |
| Discovery by the HMI | `FRK_NativeRegistration/Main`: a registration stage, and the registrar's `Restart` in stage 0. The tag `FRK_Cell_HeaderRevision<n>` has the registration number minus one |
| Manual commands | `FRK_NativeMailbox/Main`: the `CASE` that turns the registration number into `FRK_Cell_MailRoute`, then a branch for your route in the release report, in the manual command and in the report's source path |
| | `FRK_CellOwner/Main`: the block that runs a manual command in mode 1 |
| **Abort, mode change and reset** | `FRK_NativeMailbox/Main`: the lines after `IF FRK_Cell_Abort` that abort a running command and drop `Execute`. Without them the module **goes on after an abort or a mode change** |
| | `FRK_CellOwner/Main`: the line that clears `Abort` when the module is no longer busy |
| The alarm's source | `FRK_CellOwner/Main`: the `CASE` that names the deepest module, and the source path in the two alarm lists. Its number is the registration number |
| Editable values | The configuration records, the write cases in the mailbox and their loop limits. Not exercised yet |

The [hand-authoring page](../../../FraktalCore/PLC/Allen-Bradley/Starter/HAND_AUTHORING.md)
covers the smallest case, a digital input without commands. When a released
module can do the job, use it instead.

These steps were followed for a clamp with its own type key, eight commands and
two faults of its own. The project passed the lint and Studio 5000 Verify, and ran on an emulated
controller. It has not run on a physical controller or with the HMI's screens.

Check an export with the lint command in the
[starter's README](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#verify-a-changed-copy), then
verify the project in Studio 5000.
[Part III §3.1](../../Fraktal_AB_Part_III.md#ab-31-the-module-type-form),
[§3.14](../../Fraktal_AB_Part_III.md#ab-314-lifecycle-binding--generated-begin--end-composition),
[§5.3](../../Fraktal_AB_Part_III.md#ab-53-structural-gates).

## Checklist

- [ ] No shipped type fits, even with configuration.
- [ ] Reason codes are reserved in a free block.
- [ ] `SchemaVersion` is the first member of every configuration structure.
- [ ] Unknown commands and unknown steps fault.
- [ ] Every target is checked against its limits.
- [ ] Expected interruptions hold; only defects fault.
- [ ] The safe state is defined for hold, abort, withdrawal and bad configuration.
- [ ] Status is derived on every scan.
- [ ] Every fault has a text, an action, a consequence and a priority.
- [ ] Every key has a text in every language of the station.
- [ ] T2, T3 and T5 pass, and the abort reaches your safe value.
- [ ] The version and the release note are done.

## Common mistakes

| Mistake | What happens | Instead |
|---|---|---|
| Copying the handshake into the module | Subtle differences in reset and abort | Use the base or the kernel |
| Faulting when an interlock drops | Operators reset alarms all day | Hold |
| Text instead of a key in `_M_Fault` | Cannot be translated | Use a key |
| One code for several causes | The action cannot be right | One code per cause |
| Reading a global input in the CM | Cannot be tested or reused | Use the HAL and a `Set…` method |
| A flag latched by a command | Stays true after a manual move | Derive it |
| Clamping a bad value to the limit | The machine does something nobody asked for | Refuse it |
| A test-only input in the type | Ships to real machines | Test through the station's own methods |

## Reference

- Core [§3.12 Data contract](../../Fraktal_Core_Part_I.md#312-standard-object-data-contract),
  [§6.1 Command handshake](../../Fraktal_Core_Part_I.md#61-command-execution-model-plcopen-handshake),
  [§3.14 Lifecycle extensions](../../Fraktal_Core_Part_I.md#314-module-lifecycle-extensions-framework-callbacks)
- Core [§7.2 PermIntlk](../../Fraktal_Core_Part_I.md#72-the-permintlk-object),
  [§7.6.1 Manual commands](../../Fraktal_Core_Part_I.md#761-manual-command-surface-discovery--gated-entry)
- Core [§8.8 Reason codes](../../Fraktal_Core_Part_I.md#88-reason-codes--message-generation),
  [§8.9 Alarm rationalization](../../Fraktal_Core_Part_I.md#89-alarm-philosophy--rationalization)
- Core [§3.15 Device connectors](../../Fraktal_Core_Part_I.md#315-external-device-connector--link-supervision),
  [§5.7 Tests](../../Fraktal_Core_Part_I.md#57-automated-testing-unit--integration)
- [Localization and module content](../../LOCALIZATION_AND_MODULE_CONTENT.md)
- Worked examples: [Annex A, a separator CM](../../Annexes/Annex_A_Separator_ControlModule.md),
  [Annex H, tests](../../Annexes/Annex_H_Testing_TcUnit.md)
