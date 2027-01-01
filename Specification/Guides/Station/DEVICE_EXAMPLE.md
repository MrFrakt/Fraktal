# Worked example: a networked device

A cylinder has two outputs and two sensors. Many devices are harder: they have
their own controller, a protocol, programs, measured results, errors of their
own, and a cable that somebody can unplug. This page builds one such device
completely, so that you can develop any other device the same way.

The device is a **screwdriver of no particular make**. It was chosen because it
needs nearly everything a complex device can need. Read
[Develop a control module](CONTROL_MODULES.md) first; this page only explains
what is new.

The source is in `FraktalCore/PLC/TwinCAT/Examples/ScrewdriverDemo`; its
[README](../../../FraktalCore/PLC/TwinCAT/Examples/ScrewdriverDemo/README.md) lists
the folders. Every excerpt below is copied from it. The object check reports no
errors, and its 28 tests pass on a simulated TwinCAT runtime. No real controller has
been connected, and both protocols in the example are made up.

The same device exists for the other brands. Read this page first, then
[The same device on Siemens](#the-same-device-on-siemens) or
[The same device on Allen-Bradley](#the-same-device-on-allen-bradley).

## Find your device in the example

| Your device ... | Look at |
|---|---|
| speaks text over TCP or a serial line | [The text connector](#a-connector-for-text) |
| exchanges process data on a fieldbus | [The fieldbus connector](#a-connector-for-a-fieldbus) |
| exists in several makes | [The interface](#the-interface-between-module-and-make) |
| runs numbered programs or recipes | Step 30, select and confirm |
| starts something that must not run twice | [Start once, judge once](#start-once-judge-once) |
| returns measured values | [A bad result is not a fault](#a-bad-result-is-not-a-fault) |
| has its own error numbers | [Errors of the device](#errors-of-the-device) |
| moves or turns something | [Stop without the network](#stop-without-the-network) |
| can lose its connection | [When the link is lost](#when-the-link-is-lost) |
| only sends values, like a scale | The text connector, with a read command in place of steps 40 and 50 |

## Three layers

| Layer | Knows | Does not know |
|---|---|---|
| Unit sequence | Tighten, and what to do with a bad screw | That there is a network |
| `FB_ScrewdriverCM` | Commands, steps, limits, reasons, the enable output | Any protocol or make |
| Connector | One protocol, one make's numbers | Commands, parts, limits |

A new make is a new connector. The module, its tests, its texts and its screens
stay the same. The example proves this with two connectors behind one module.

## Design it on paper first

Answer these questions before you write code. They are the same for any device
with a controller.

| Question | Screwdriver |
|---|---|
| Which commands does a sequence need? | `SELECT_PROGRAM`, `TIGHTEN`, `LOOSEN`, `RESET_DEVICE` |
| What does each command need and return? | A program number; torque, angle, verdict and cause |
| How do I know that a result belongs to this run? | Every run gets a number, and the result returns it |
| Which outcomes are results, which are faults? | A bad screw is a result; no result is a fault |
| What stops the device if the network is down? | A hardwired enable output |
| What happens to a command when the link is lost? | Hold, by default; nothing starts again by itself |
| Which numbers belong to the product? | Torque and angle limits, in `ParCfg`, loaded per model |
| Which numbers belong to the station? | The program for manual tightening, retained |
| Which numbers belong to the installation? | Address and port, set at commissioning |

If the device cannot number its runs, look for something else that changes with
every run: a counter, a time stamp, a cleared result. Without one, an old result
can pass for a new one.

## The interface between module and make

The interface is the most important file. It uses only words that every make
shares:

```iecst
INTERFACE I_ScrewdriverConnector EXTENDS I_DeviceConnector
```

| Member | Purpose |
|---|---|
| `RequestProgram`, `RequestRun`, `RequestReset` | Hand over one request; `FALSE` while another is pending |
| `RequestStop` | Tell the controller to stop; overtakes a waiting request |
| `DeviceStatus` | One structure with everything known about the device |

```iecst
TYPE ST_ScrewdriverStatus :
STRUCT
    Updates   : UDINT;                  // counts fresh reports from the controller
    Ready     : BOOL;
    Running   : BOOL;
    ProgramNo : INT;                    // the program the controller has selected
    Fault     : E_ScrewdriverFault;
    ErrorCode : DINT;                   // the controller's own number, unchanged
    Result    : ST_ScrewdriverResult;   // of the last run that ended
    Request   : E_ScrewdriverRequest;
END_STRUCT
END_TYPE
```

Two members need care in every such interface:

- **`Request`** says what became of the last request. `UNANSWERED` is a value of
  its own, because a request without an answer may still have arrived.
- **`Updates`** counts reports from the device. The module uses it to wait for a
  report that is newer than its request.

`I_DeviceConnector`, which this interface extends, adds the link itself:
`Linked`, `LastSeen` and `LinkReason`.

## Commands and steps

| Step | Waits for | Leaves with |
|---|---|---|
| 10 | Nothing: checks configuration, program number and command | A fault, 20 or 60 |
| 20 | Link, interlock, ready, no earlier run | 30, or 40 if the program is already selected |
| 30 | The program is accepted **and** reported as selected | Done, or 40 |
| 40 | The run request is taken | 50, with the enable on |
| 50 | The result of this run | Done |
| 60, 70 | The reset is accepted and the device is ready | Done |

`StartTimeout` covers everything before the run, `RunTimeout` the run. An
answer "OK" to a program request is not enough: step 30 also waits until the
controller reports the program.

The command and its program number are copied in step 10. A sequence that changes
its inputs during the run changes the next command, not this one.

## Start once, judge once

A lost answer must not start a second run, and an old result must not pass for a
new one. Step 40 gives the run a new number and asks once. Step 50 only looks:

```iecst
IF dev.Request = E_ScrewdriverRequest.PENDING THEN
    _mark := dev.Updates;
ELSIF dev.Request = E_ScrewdriverRequest.IDLE THEN
    _step := 20;                      // withdrawn before it was sent: nothing has turned
    RETURN;
ELSIF dev.Request = E_ScrewdriverRequest.REFUSED THEN
    _M_Stop(Code := PL_ScrewdriverReasons.REFUSED, Text := 'project.reason.screwdriverRefused');
    RETURN;
ELSIF dev.Updates <> _mark THEN        // a report made after the answer to the start
    IF dev.Result.RunNo = _runNo THEN
        _hal.EnableOut := FALSE;
        _M_Judge(Result := dev.Result);
        _M_Complete();
        RETURN;
    ELSIF NOT dev.Running THEN         // neither running nor finished: nobody knows
        _M_Stop(Code := PL_ScrewdriverReasons.RESULT_LOST, Text := 'project.reason.screwdriverResultLost');
        RETURN;
    END_IF
END_IF
_tRun(IN := TRUE, PT := ParCfg.RunTimeout);
```

The last branch is the one that is often forgotten. The device is not running
and has no result for this run, for example after a power failure. The module
does not guess and does not try again. It stops with `RESULT_LOST`, because only
a person can say whether the screw is tight.

A program request is different: asking twice does no harm. So step 30 simply
repeats an unanswered one until `StartTimeout`.

## A bad result is not a fault

The command was "tighten and tell me the result". A screw with too little torque
is a result, so the command ends with `Done` and the verdict `NOK`. A fault would
stop the machine and hide the measured values. The sequence decides what a bad
screw means for the part.

The module also checks the values against the limits of the model:

```iecst
OutCmd.Result := Result;
IF (_cmd <> E_ScrewdriverCommand.TIGHTEN) OR (Result.Verdict <> E_Verdict.OK) THEN
    RETURN;
END_IF
IF NOT (Result.Torque >= ParCfg.TorqueMin) THEN
    OutCmd.Result.Cause := E_ScrewdriverCause.TORQUE_LOW;
ELSIF NOT (Result.Torque <= ParCfg.TorqueMax) THEN
    OutCmd.Result.Cause := E_ScrewdriverCause.TORQUE_HIGH;
ELSIF NOT (Result.Angle >= ParCfg.AngleMin) THEN
    OutCmd.Result.Cause := E_ScrewdriverCause.ANGLE_LOW;
ELSIF NOT (Result.Angle <= ParCfg.AngleMax) THEN
    OutCmd.Result.Cause := E_ScrewdriverCause.ANGLE_HIGH;
ELSE
    RETURN;
END_IF
OutCmd.Result.Verdict := E_Verdict.NOK;
```

The first lines leave two results as they are: `LOOSEN` has no limits, and a `NOK` of
the controller keeps its own cause.

The limits catch a wrong program in the controller. The comparisons are written with
`NOT`, so that a value which is not a number also counts as bad.

## Stop without the network

The network may be the thing that failed, so it cannot be the only way to stop.
The HAL has one output, the hardwired enable of the drive. One rule in `OnCyclic`
covers done, fault, abort and reset:

```iecst
// One rule for every way a command can end: no command, no enable.
IF (_exec <> E_ExecState.BUSY) AND __ISVALIDREF(_hal) THEN
    _hal.EnableOut := FALSE;
END_IF
```

During a command the same method serves the lost interlock, the lost link and the
abort. It drops the output first and tells the controller second:

```iecst
// Functional stop, not a safety function: enable off first, then tell the controller.
METHOD WithdrawOutputs
IF __ISVALIDREF(_hal) THEN
    _hal.EnableOut := FALSE;
END_IF
IF (_conn <> 0) AND NOT _stopSent THEN
    _conn.RequestStop();
    _stopSent := TRUE;
END_IF
```

This is a functional stop. A stop that protects people belongs to the safety
system. See [Interlocks](INTERLOCKS.md).

A run that was stopped does not continue. When the reason is gone, the controller
reports the run as stopped, and the command ends with `NOK` and the cause
`STOPPED`. Tightening a half-tightened screw again is a decision for the sequence.

## When the link is lost

```iecst
IF ParCfg.LinkReaction = E_LinkReaction.ABORT THEN
    _M_FaultDiag(Diag := d);
ELSE
    _M_HoldDiag(Diag := d);
END_IF
```

| `LinkReaction` | Effect on a running command |
|---|---|
| `HOLD` | Waits, shows the reason of the link, and finishes when the link is back |
| `ABORT` | Ends with a fault that carries the reason of the link |
| `MODE_STOP` | Holds, and sets `StopRequested` so that the Unit can stop after this cycle |

- In all three the enable output is off, and no run starts a second time.
- An idle module does not fault. It shows that the link is down, and the Unit
  refuses to start AUTO.
- After the link returns, the module asks for the result. A run that finished
  while nobody was listening still gives its result.
- The waiting time does not count as start or run time.

## Errors of the device

Every make has its own error list. Do not copy it into the PLC. The connector
sorts each number into a few groups that need different actions, and the module
gives each group one reason:

| Group | Reason | Why it has its own |
|---|---|---|
| Motor too hot | 20308 | The operator can wait |
| Sensor failed | 20309 | Maintenance must come; results cannot be trusted |
| Everything else | 20310 | Look the number up in the manual |

The original number stays visible in `OutImm.DeviceErrorCode`. An unknown number
falls into the last group; it is never ignored.

`RESET_DEVICE` clears the error in the controller. HOME calls it, so the
operator's way back is always the same: reset, HOME, AUTO.

## A connector for text

`FB_AsciiScrewdriverConnector` extends `FB_DeviceConnectorBase`, which owns the
session, the heartbeat, the time limit and the reconnection. `FB_AsciiLink` cuts
the received characters into lines and watches the time for an answer. What is
left is the protocol:

```text
request   STA | SEL,<program> | RUN,<runNo>,<T|L> | STP | RST
answer    <key>,OK  or  <key>,ERR,<code>
status    STA,OK,<ready>,<running>,<program>,<error>,<runNo>,<OK|NOK|->,<torque>,<angle>,<cause>
```

- **The status poll is the heartbeat.** One request serves both, and the status is
  never older than one poll.
- **One request at a time.** The next one waits until the last one is answered
  or given up. A stop goes first.
- **Late answers.** Each answer starts with the key of its request. An answer
  with another key is thrown away:

```iecst
IF key <> _onWire THEN                       // the late answer to a request already given up
    IF _onWire <> '' THEN
        _link.M_Rearm();
    END_IF
```

- **Nonsense.** A status that cannot be read ends the session with
  `DEVICE_PROTOCOL_ERROR`. The base then connects again.
- **After a lost link** nothing old is shown as current:

```iecst
IF NOT Linked THEN
    // Nothing is known about a controller nobody can hear.
    _status.Ready := FALSE;
    _status.Running := FALSE;
```

The address comes from the station's commissioning data, not from the connector.
To connect a real device, use the
[text channel over TCP](../../../FraktalCore/PLC/TwinCAT/Examples/TcpChannel/README.md)
in place of `FB_TcpChannelTc3`, which is an empty placeholder in the library.

## A connector for a fieldbus

`FB_BusScrewdriverConnector` offers the same interface. The mechanics differ:

| Need | Text | Fieldbus |
|---|---|---|
| Is it alive? | An answer to the status poll | A life counter that changes, and the state from the bus master |
| Is my request answered? | The key in the answer | `AnswerNo` equals `RequestNo` |
| New request | Send a line | Write the data and a new `RequestNo` together |
| Units | Text to number | Whole numbers, such as mN·m, converted once |

If your fieldbus does not guarantee that all data arrives together, write the
data first and the new `RequestNo` one cycle later.

## Use it in a Unit

`MAIN` is the only place that names a make. It declares the connector and gives
it to the Unit's `Setup`. AUTO tightens, loosens a bad screw once, tries again,
and then rejects the part:

```iecst
IF _screwdriver.OutCmd.Result.Verdict = E_Verdict.OK THEN
    _retVal := E_StepResult.ADVANCE;
ELSIF _attempts < _parCfg.MaxAttempts THEN
    _retVal := E_StepResult.JUMP1;
ELSE
    _retVal := E_StepResult.JUMP2;
END_IF
```

Torque and angle go into the part record with their limits, for good and bad
parts. A rejected part gives a message, not a fault, and the station goes on.

## Texts

The codes are 20301 to 20311, a block of the project range. The Unit registers
an action, a consequence and a priority for each one. All texts are in
`texts/project-texts.en.csv`, ready for the import in the HMI.
[Fault texts and events](CONTROL_MODULES.md#fault-texts-and-events) explains
both steps.

## Test it without the device

The simulated controller sits behind the byte channel and speaks the real
protocol. So the tests run the real connector, not a replacement for it.

| Test | Shows |
|---|---|
| Cable out during a run | Enable off, hold, one run only, result `STOPPED` |
| Silence, then the link returns | The finished result is collected |
| Wrong answer | The link is dropped with the protocol reason |
| Device forgets the run | `RESULT_LOST`, and no old result is left |
| Abort, then a new run | The new command gets the new result |
| Controller says OK, value above the limit | `NOK` with the right cause |
| Interlock lost during a run | Enable off, no second run |
| Program the controller does not have | Its own reason, not "device error" |
| The other connector | The same commands and the same reactions |

Write these tests for your device too. Most of them have nothing to do with
screws.

## The same device on Siemens

The design, the reason codes, the steps and the test scenarios are the same. What
differs is how the parts are connected. The source is in
`FraktalCore/PLC/Siemens/Examples/ScrewdriverDemo`; its
[README](../../../FraktalCore/PLC/Siemens/Examples/ScrewdriverDemo/README.md) says
how to import it. It compiles in TIA Portal V20 with no errors and no warnings, and
its 28 scenarios pass on a simulated S7-1500. No real screwdriver has been connected.

| Need | TwinCAT | Siemens |
|---|---|---|
| Interface between module and make | `I_ScrewdriverConnector` | The structure `ST_ScrewdriverLink`, an in-out of the module and of the connector |
| Hand over a request | A method of the interface | `F_ScrewdriverRequest` and `F_ScrewdriverStop`, which write into that structure |
| Session and reconnection | Inherited from the base | `FB_LinkSupervisor`, called by each connector |
| Texts and priority of a fault | Registered by the Unit | One function, `F_ScrewdriverFault` |
| Exchange the make | Another object in `Setup` | Another connector block in `Main` |

SCL has no interface that two blocks can implement for each other, so data takes
its place. The rule stays the same: the structure uses only words that every make
shares, and only the connector knows the protocol. A request is taken only while
none is pending:

```scl
FUNCTION "F_ScrewdriverRequest" : Bool
{ S7_Optimized_Access := 'TRUE' }
VERSION : 0.1
VAR_INPUT
    Job : DInt;
    ProgramNo : DInt;
    RunNo : DInt;
END_VAR
VAR_IN_OUT
    Link : "ST_ScrewdriverLink";
END_VAR
VAR CONSTANT
    PENDING : DInt := 1;
END_VAR
BEGIN
    #F_ScrewdriverRequest := #Link.Linked AND #Link.Status.Request <> #PENDING;
    IF #F_ScrewdriverRequest THEN
        #Link.Job := #Job;
        #Link.JobProgram := #ProgramNo;
        #Link.JobRunNo := #RunNo;
        #Link.Status.Request := #PENDING;
    END_IF;
END_FUNCTION
```

The run is judged by the same rule as above. A result counts only if it carries
the number of this run:

```scl
IF #Link.Status.Request = #PENDING THEN
    #Mark := #Link.Status.Updates;
ELSIF #Link.Status.Updates <> #Mark THEN    // a report made after the answer to the start
    IF #Link.Status.Result.RunNo = #RunNo THEN
        #Result := #Link.Status.Result;
        IF #Core.Command = #TIGHTEN THEN
            "F_ScrewdriverJudge"(Cfg := #ParCfg, Result := #Result);
        END_IF;
        "FRK_Complete"(Core := #Core, Status := #Status);
    ELSIF NOT #Link.Status.Running THEN     // neither running nor finished: nobody knows
        #FaultCode := 20307;
    END_IF;
END_IF;
```

One rule at the end of the block covers every way a command can end, and tells
the controller once:

```scl
IF #Core.Exec = 3 OR #Core.Exec = 4 THEN
    #Withdraw := TRUE;
END_IF;
IF #Withdraw OR #Core.Exec <> 1 THEN
    #Hal.EnableOut := FALSE;
END_IF;
IF #Withdraw AND NOT #StopSent THEN
    "F_ScrewdriverStop"(Link := #Link);
    #StopSent := TRUE;
END_IF;
```

Five points to know before you build your own:

- **Call order in `Main`:** inputs, connector, Unit, outputs. Call the connector in
  every scan, also when no command runs. Otherwise the link looks dead.
- **The example writes what to do into the fault text itself.** A project can also
  register an operator action and a consequence for each code, with
  [`FRK_ReasonRegister`](CONTROL_MODULES.md#siemens-tia-portal).
- **One jump per step.** The sequence step has one way forward and one jump. To
  retry or reject after a bad screw, AUTO chooses the target first and then jumps.
- **The part record belongs to the Unit.** The sequence only says what happened to
  the part, and the Unit writes torque, angle and verdict.
- **The TCP connection comes from the library.** `FB_TcpTextChannel`
  ([how to use it](../../../FraktalCore/PLC/Siemens/Library/RuntimeCandidate/TEXT_CHANNEL.md)) is tested
  against an independent program over TCP on a simulated CPU. It has not been connected
  to a real screwdriver controller.

## The same device on Allen-Bradley

The project is `FraktalCore/PLC/Allen-Bradley/Examples/ScrewdriverDemo`, one L5X
for Studio 5000; its
[README](../../../FraktalCore/PLC/Allen-Bradley/Examples/ScrewdriverDemo/README.md)
says how to open it. It extends the starter and does not change the released
library. The commands, reasons, results, protocols and simulated controller are the same.
Studio verifies the project with no errors and no warnings, and 70 checks pass on
an emulated controller. No real controller and no real screwdriver have been
connected.

### One device, three modules

The screwdriver needs four commands. Until library 0.2.10 a control module on
Allen-Bradley could have only two of its own, and this example was made then. An
equipment module may have up to eight, but it must not contain device logic. So
the device is divided:

| Module | Commands | Owns |
|---|---|---|
| `Cell.Screwdriver`, equipment module | `SELECT_PROGRAM`, `TIGHTEN`, `LOOSEN`, `RESET_DEVICE` | Only the order: `TIGHTEN` first selects the program, then runs |
| `Cell.Screwdriver.Controller`, control module | `SELECT_PROGRAM`, `RESET_DEVICE` | The connection, steps 20, 30, 60 and 70 |
| `Cell.Screwdriver.Spindle`, control module | `TIGHTEN`, `LOOSEN` | The enable output, steps 40 and 50, the verdict |

A Unit commands only the equipment module. In MANUAL you can command all three, but
only one at a time.

Today [one control module can have up to eight commands](CONTROL_MODULES.md#allen-bradley-studio-5000),
so a new device of this kind can also be a single module. The division still works
well: the connection and the motion are easier to test apart.

Each module has its own type, so the HMI shows "Screwdriver", "Screwdriver
controller" and "Screwdriver spindle".

### Where the parts are

| In this page | On Allen-Bradley |
|---|---|
| The interface | The tag `ScrewdriverDevice`. Both connectors fill it, and the modules read nothing else |
| `RequestProgram`, `RequestRun`, `RequestReset`, `RequestStop` | `Ask` with its data, and `StopAsk` |
| `Request`, `Updates` | The same names. 0 idle, 1 pending, 2 accepted, 3 program unknown, 4 refused, 5 unanswered |
| `FB_DeviceConnectorBase` | The Add-On Instruction `DeviceLinkV1`, one instance per connector |
| `ParCfg` and station settings | The tag `ScrewdriverCfg`. The HMI does not show or change it |
| `MAIN` chooses the make | `ScrewdriverCfg.ConnectorKind` |

The only place that knows the make is in the routine `ScrewdriverController`:

```iecst
CASE ScrewdriverCfg.ConnectorKind OF
    1:
        JSR(ScrewdriverText, 0);

    2:
        JSR(ScrewdriverBus, 0);
    ELSE
        ScrewdriverDevice.Linked := 0;
END_CASE;
```

### What is different in Logix

- **A held module keeps running its steps.** The kernel does not skip them for you.
  So the link and the area-safe condition are checked before the `CASE`, and the
  steps are in the `ELSE` branch.
- **Time limits use `ActiveMs`.** It stands still while the module is held, so a lost
  connection does not count as start or run time.
- **The output follows the module.** The kernel ends the command, but it does not know
  your output:

```iecst
IF (ScrewdriverWork.Withdraw <> 0) OR (NativeR1ScrewSpindleEnd.Busy = 0) THEN
    ScrewdriverEnableOut := 0;
END_IF;
```

- **Check characters before you convert them.** `STOD` raises a major fault on a number
  that is too large, and a major fault stops the controller. The connector checks the
  length and every character first. A line that fails is a protocol error.
- **I/O changes while the program runs.** For the fieldbus, copy the whole input image
  to `ScrewdriverBusIn` with one `CPS` before the connector runs, and copy
  `ScrewdriverBusOut` to the output image at the end.
- **There is no socket instruction in the connector.** The lines travel in the tag
  `ScrewdriverChannel`. Write the socket program for your Ethernet module separately
  and exchange the lines there. The example does not include or test one.
- **One instance per call.** Studio warns when two routines use the same instance of an
  Add-On Instruction, even if only one of them runs.
- **AUTO exists once, in ST.** The starter also has SFC and ladder copies of AUTO. The
  example removes them, because they would show the old sequence.
- **Torque and angle** are in `OutImm` of the equipment module. The example has no part
  record; the station counts good and rejected parts.

The other steps, such as registration, mailbox and fault texts, are the ones in
[Develop a control module](CONTROL_MODULES.md) and
[Develop an equipment module](EQUIPMENT_MODULES.md).

## Build your own from it

1. Copy the `Screwdriver` folder into your project and rename the types. In TwinCAT,
   also give every file a new object ID.
2. Fill in the design table above for your device.
3. Change the interface first. Keep `Request`, `Updates`, `Fault` and `ErrorCode`.
4. Change the module's steps. Keep steps 10 and 20, the link check and the rule for
   the output.
5. Reserve your own block of reason codes and write the texts.
6. Write the simulated controller from the manual of the real one, then the
   connector.
7. Run all tests against the simulation.
8. Connect the real device with its drive disabled. Compare every status field with
   the controller's display before you allow the first run.

## Reference

- [Develop a control module](CONTROL_MODULES.md)
- [Develop a Unit](UNITS.md)
- Core [§3.15 Device connectors](../../Fraktal_Core_Part_I.md#315-external-device-connector--link-supervision)
