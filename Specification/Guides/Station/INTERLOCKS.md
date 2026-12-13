# Interlocks, permissives and derived state

A machine must refuse what is unsafe or pointless, and it must say why. In
Fraktal both come from the same records: each condition is declared once, with
a name and a reason code, and the gate that refuses an action and the
explanation the operator reads are built from that one declaration. They
cannot drift apart because there is no second copy.

## Permissive, interlock, held

- A **permissive** must be true to **start** an action.
- An **interlock** must be true to start **and stay** true throughout. When it
  drops mid-action, the affected outputs stop at once.

What happens after an interlock drops depends on why it dropped:

- If the operator or the process is **expected to restore** it, such as a
  two-hand control released or a guard opened on purpose, the module is
  **held**: it stays BUSY with its outputs withdrawn, publishes the condition
  at low severity, raises no alarm and resumes by itself when the condition
  returns.
- If the loss means a **defect**, such as lost feedback, a travel timeout or a
  value out of range, the module faults.

Neither case allows motion while the interlock is false.

## The condition container

Permissives and interlocks use one container, `PermIntlk`. Each condition is a
Boolean where TRUE means OK, plus a record declared once: an index, a
description key, a reason code and whether it may be bypassed. The container
derives the rest:

| Output | Meaning |
|---|---|
| `AllOk` | every condition is TRUE or bypassed |
| `FirstFailed` | the lowest index that is FALSE and not bypassed |
| `Diagnostic` | that condition as a first-out record |
| `AnyBypassed` | at least one bypass is active |

Declare the conditions once, then drive them every scan. The library cylinder
does both:

```iecst
// once, in setup
Intlk.Define(Index := 1, Description := 'std.interlock.areaSafe',
    Reason := E_Reason.INTERLOCK_DROPPED, Bypassable := FALSE);
Intlk.Define(Index := 2, Description := 'std.interlock.directionPermitted',
    Reason := E_Reason.INTERLOCK_DROPPED, Bypassable := FALSE);

// every scan
Intlk.Cond[1] := _areaSafe;
Intlk.Cond[2] := _extendPermit;
Intlk();
IF NOT Intlk.AllOk THEN
    _hal.ExtendOut := FALSE;              // withdraw the outputs
    _hal.RetractOut := FALSE;
    d := Intlk.Diagnostic;
    d.SourcePath := _name;                // the owner stamps its own path
    _M_HoldDiag(Diag := d);               // held, not faulted
    RETURN;
END_IF
```

How each condition is computed is your choice of language. A ladder rung of
contacts driving `Cond[n]` is the natural form for an interlock; ST or FBD
work the same, because the container does the rest.

Keep conditions separate. Summing "air OK and guard closed and part present"
into one Boolean destroys the one thing the operator needs: which of them is
false. Bypass is per condition, only for a condition declared bypassable, and
any active bypass is published so the HMI and alarms can show it.

## Who owns a condition

Declare each condition at the **lowest module that knows enough to name it and
act on it**.

- **Device conditions** belong in the reusable CM or EM: "direction permitted"
  is the cylinder's. A reusable type takes what it needs through its HAL, its
  parameters, its children or an explicit call; it never reads application
  globals or raw I/O.
- **Application conditions** reach a reusable module through its own method,
  not by writing its internals. The starter tells the library cylinder whether
  its area is safe:

  ```iecst
  Cell.Pusher.Cylinder.SetAreaSafe(Ok := NOT SimHoldCylinder,
      DescriptionKey := 'std.interlock.areaSafe');
  ```

- **Cross-module and mode-entry rules**, and anything else that is station
  policy, belong to the owning Unit's application branch, normally a
  `Release` folder beside its sequences. They are visible project code, never
  hidden inside a library.
- **Parents append records, they do not copy Booleans.** A parent that
  restates a child's condition under a new description creates a second source
  of truth. It appends the child's records instead, which keep the child's
  path.

A summary such as `CommonManRelease` or `AllStartConditionsOk` may exist for
convenience, but never as the only source: the records behind it must reach
the release report.

## Release reports: why is it blocked?

Every gated action, such as Start, a manual command or a changeover, publishes
a **release report**: the complete list of what currently prevents it, not
just the first item. Each reason carries a description key, a reason code, the
qualified path of the module that owns the condition, a kind (mode, access,
alarm, interlock, other) and whether it may be bypassed. Two cylinders with the
same condition text therefore stay distinguishable.

The report is not a second opinion. The action consumes the report's own
`Released` result as its gate, after the access check, so the action is
accepted exactly when the report is empty. A station never codes the condition
a second time beside the report. Asking for a report changes nothing, so the
HMI can show it live: pressing a blocked control only refreshes the panel, and
the operator watches the reasons clear one by one.

### What a Start report contains

- what the framework already knows: the mode and run state, access, blocking
  alarms and control-domain readiness;
- one common set of Start conditions for the Unit;
- the **active mode's entry conditions**: what the mode needs to begin, and the
  release conditions of any child the first step commands at once.

Waits that only a later step needs, such as a part arriving, an operator
confirmation or a downstream station being ready, are **not** Start
conditions. They belong to that step's record, where the stall message names
them. Gating Start on them only makes the machine refuse to begin something it
could have started.

A Unit adds its mode-entry conditions by appending them to the report. The
starter refuses AUTO until the pusher is home:

```iecst
METHOD PROTECTED _M_AppendInterlocks
VAR_IN_OUT
    Report : ST_ReleaseReport;
END_VAR
SUPER^._M_AppendInterlocks(Report := Report);
IF (ModeActive = E_Mode.AUTO) AND NOT Pusher.OutImm.Retracted THEN
    _M_AddReason(Report := Report, Text := 'project.starter.requiresHome',
        Reason := E_Reason.INTERLOCK_DROPPED, Kind := E_ReleaseKind.INTERLOCK);
END_IF
```

A station with a `PermIntlk` of mode-entry conditions appends all of its
failed conditions at once with `AppendFailed(SourcePath, Report)`.

### What a manual command report contains

Manual commands are accepted only with the Unit in MANUAL, through the module
itself, so its own interlocks still defend it. A manual report holds the
Unit's common manual conditions plus **only** the conditions of the selected
module and direction: extending a cylinder is not blocked by a condition that
only matters for retracting it. A Unit adds target-specific conditions in
`_M_AppendManualInterlocks(TargetPath, Value, Report)`.

Held manual actions, such as jogging, act only while the operator keeps
asking. When the requests stop arriving, for whatever reason, the action stops.
Holding a button on an HMI is never a safety enabling device.

## Derived state

A fact about the machine right now, such as "homed", "door closed" or "at the
load position", is **derived** every scan from what the modules underneath
report, and published with `_M_State`:

```iecst
OutImm.Retracted := _M_State(Idx := 1, Key := 'project.starter.retracted',
    Ok := Cylinder.OutImm.Retracted AND NOT Cylinder.OutImm.Extended);
```

The call returns the value, so it reads as a plain assignment. It also
publishes the flag's name and the time it last changed, which the HMI shows
without knowing the module type. Call it unconditionally, every scan: a flag
that stops being computed goes stale and reads FALSE, because state that nobody
computes is not a claim. Never put it behind an `IF`.

Derived state is then what conditions are made of: the starter's AUTO rule
above reads `Pusher.OutImm.Retracted`, not a latch set by HOME. A latch would
go on claiming "home" after someone moved the pusher by hand in MANUAL.

## Held is not a fault

When a running module loses a condition it is expected to get back, hold it.
Call `_M_Hold(Reason, Text)`, or `_M_HoldDiag(Diag)` with a ready-made
diagnostic, every scan the condition is missing, and withdraw the outputs
yourself, since only the device knows which are unsafe to leave on. The base
clears the hold on the first scan you stop asserting it. A parent adopts a
held child's reason the same way it adopts a fault, as information, so the
Unit says which module waits on which condition. An EM rolls up its children's
holds with `_M_RollupHold()`.

## Safety stays in the safety system

A standard PLC may **explain** a refusal with safety status: a guard demand, a
muting, a bridged key, control power off. It never grants a safe enable, an
unlock, a reset, muting, bridging or a safe output, and none of these may
appear as a bypassable condition. Certified safety logic owns them. See the
[safety and control power profile](../../SAFETY_AND_CONTROL_POWER_PROFILE.md).

## Commissioning gates

During commissioning a station may fence untested logic or use simulated I/O.
Each such gate is a **build constant**, never a variable, so changing it takes a
source change and a download. Declared gates are announced on the HMI for as
long as they are active, and they must all be off for acceptance. See
[System health and commissioning gates](../HMI/SYSTEM_HEALTH.md).

## Who may act

Machine conditions answer "may the machine do this?". Access levels answer
"may this user ask?". An action runs only when both allow it, and the PLC
checks both. See [Users and access](../HMI/USERS_AND_ACCESS.md).

## What the operator sees

Pressing a blocked control opens the release panel with every reason and its
owning module; the module's interlock conditions show on its own card. See
[Why is it blocked?](../HMI/MANUAL_COMMANDS.md#why-is-it-blocked).

## Testing

A module type proves its interlock reaction (output withheld, right reason)
in its own test suite, and a Unit that adds mode-entry conditions proves at
least one through its Start report. See [Test and verify a station](TEST_AND_VERIFY.md).

## Per brand

### TwinCAT 3

`FB_PermIntlk` with `Define`, `Cond[n]`, `AppendFailed`,
`SetBypass` and `ClearBypass`. `ReleaseReportStart`, `ReleaseReportManual`
and `ReleaseReportAction` fill a report you own (`VAR_IN_OUT`) and return its
`Released`, because the record is too large to return by value on a task
stack. Release logic may be drawn in ladder.
[Part II §5.7](../../Fraktal_TC3_Part_II.md#tc3-57-unit-test-framework--ci-runner),
[§7.5](../../Fraktal_TC3_Part_II.md#tc3-75-commissioning-gates-and-the-engineering-gate-register).

### Siemens TIA Portal

There is no `PermIntlk` block. The Unit's Start condition is one permit: the
project passes `Ok` and an `ST_Diagnostic` to `FRK_UnitSetPermit`, and
`FRK_UnitRelease` appends it to the release report as kind 3. In the starter it
is `#RequiresHome` in `FB_CellUnit`, reason 2003. Start is accepted only when
`FRK_UnitRelease` leaves the in-place `ST_ReleaseReport`'s `Released` TRUE;
there is no `ReleaseReportStart`. A module's manual conditions are
`FRK_ManualCondition` rows (slots 1-16) that `FRK_ManualApply` reports;
`FB_CylinderCM` declares `ExtendPermit` and `RetractPermit` this way. A permit
that drops mid-command holds the command through `FRK_HoldDiag` (severity 0)
instead of faulting it.
Part IV §7.

### Allen-Bradley Studio 5000

There is no `PermIntlk` object. The Start release is the generated routine
`FRK_<Root>_ReleaseStart`, which appends records (key, reason, source, kind) to
the root's release report; `Released` is derived from it. In the starter that
report carries one project condition, `project.starter.requiresHome`. A device's
own permit is its module AOI's `Permit`, `AreaSafe` and `HoldRequest` inputs,
which hold the command at INTERLOCK_DROPPED rather than fault it.
[Part III §7](../../Fraktal_AB_Part_III.md#ab-7--permissives-interlocks-access-and-mutation-surface),
[§7.8 Act-or-explain](../../Fraktal_AB_Part_III.md#ab-78-act-or-explain).

## Reference

- Core [§7.1 Definitions](../../Fraktal_Core_Part_I.md#71-definitions),
  [§7.2 The PermIntlk object](../../Fraktal_Core_Part_I.md#72-the-permintlk-object),
  [§7.2.1 Condition ownership](../../Fraktal_Core_Part_I.md#721-condition-ownership-and-provenance),
  [§7.3 Bypass](../../Fraktal_Core_Part_I.md#73-bypass-handling),
  [§7.4 Granularity](../../Fraktal_Core_Part_I.md#74-granularity)
- Core [§7.6 Manual release](../../Fraktal_Core_Part_I.md#76-manual-function-release-onmanrelease),
  [§7.6.1 Manual commands](../../Fraktal_Core_Part_I.md#761-manual-command-surface-discovery--gated-entry),
  [§7.6.1a Held actions](../../Fraktal_Core_Part_I.md#761a-held-manual-actions-jogging)
- Core [§7.8 Release reporting](../../Fraktal_Core_Part_I.md#78-release-reporting-why-is-this-blocked),
  [§7.7 Access levels](../../Fraktal_Core_Part_I.md#77-user-access-levels-gated-actions),
  [§7.5 Commissioning gates](../../Fraktal_Core_Part_I.md#75-commissioning-constants)
- Core [§6.1 Held](../../Fraktal_Core_Part_I.md#61-command-execution-model-plcopen-handshake),
  [§3.12 Derived state](../../Fraktal_Core_Part_I.md#312-standard-object-data-contract),
  [§9.8 Safety and control power](../../Fraktal_Core_Part_I.md#98-safety-and-control-power-profile)
