# Module architecture and lifecycle

A Fraktal station is a tree of modules. Every module has the same small public
surface, and the lifecycle behind it (the command handshake, diagnostics,
abort, reset and what the HMI sees) is written once in the framework. You
write what your equipment does and nothing else.

The examples on this page come from the TwinCAT starter: a **Cell** Unit that
owns a **Pusher** Equipment Module, which owns one library **Cylinder** Control
Module.

## Three kinds of module

| Kind | Role | May contain |
|---|---|---|
| **Unit** | Owns a mode (AUTO, MANUAL, HOME, …) and runs that mode's sequence continuously between Start and Stop. | Units, Equipment Modules, Control Modules |
| **Equipment Module (EM)** | Offers a few discrete commands (PUSH, RETRACT) that each run to Done, Error or Aborted. It sequences its children and adds no device logic. | Control Modules and nested EMs, never a Unit |
| **Control Module (CM)** | One device bound to I/O: a cylinder, a valve, an axis. | nothing |

The one prohibition, no Unit inside an EM, keeps a continuous mode runner from
ever becoming subordinate to a command handler. A program may host several
**root Units**: independent peers with their own mode, cycle and active model.
There is no hidden super-root above them.

Split equipment by what has to be commanded on its own. A device bound to one
I/O channel is a CM. A group of devices that work together through a few named
commands is an EM. A station, or a part of it that has its own mode and runs
continuously, is a Unit.

## What every module publishes

Every module, whatever its kind, has the same four data sections and one status
record:

| Section | Holds | Changes |
|---|---|---|
| `ParCfg` | configuration and recipe data | at changeover or by a configuration write |
| `ParCmd` | the parameters of one command | latched when the command starts |
| `OutCmd` | the result of the last completed command | once, when a command completes |
| `OutImm` | live derived state | every scan |
| `Status` | name, state, first-out diagnostic, tile data | every scan, by the framework |

Ask what makes a value change. A value a command produced, which stays until
another command replaces it, is `OutCmd`. A value that is simply true right
now, recomputed from what the modules underneath report, is `OutImm`, and it
is never latched. `Homed` is the classic mistake: latched at the end of a HOME
sequence, it goes on claiming "homed" after someone jogs an axis off position
in MANUAL. The starter derives it instead:

```iecst
OutImm.Homed := _M_State(Idx := 1, Key := 'project.starter.homed',
    Ok := Pusher.OutImm.Retracted);
```

`_M_State` returns the value, publishes it with its name and the moment it last
changed, and marks it stale if it ever stops being computed. See
[Interlocks, permissives and derived state](INTERLOCKS.md#derived-state).

Commands use the PLCopen handshake: the caller sets `Execute`, the module
reports `Busy`, then `Done`, `Error` (with `ErrorID`) or `Aborted`, and returns
to READY when `Execute` drops. `State` is the single summary the HMI shows.

## The lifecycle is written once

A concrete module extends the framework base for its kind and overrides one
method, `_M_Dispatch`, with its device logic: a `CASE _step OF` that issues
commands to its children and calls `_M_Complete` or `_M_Fault`. The base does
everything else:

- edge handling and the reset when `Execute` drops;
- the ERROR, ABORTED and DONE states and the `ErrorID`;
- per-command timing and the timeout;
- the first-out diagnostic and the rollup of children's faults;
- abort routing and operator reset;
- the data the HMI reads.

Here is the Pusher's PUSH command, after the base has accepted it:

```iecst
CASE _step OF
    10:
        Cylinder.Abort := FALSE;
        Cylinder.Command := E_CylinderCommand.EXTEND;
        Cylinder.Execute := TRUE;
        _step := 20;
    20:
        IF Cylinder.Done THEN
            Cylinder.Execute := FALSE;
            _step := 30;
        END_IF
    // 30: dwell, 40: retract, 50: wait, then:
    //     OutCmd.Confirmed := TRUE; _M_Complete();
ELSE
    _M_Fault(E_Reason.STEP_STALLED, 'std.error.undefinedStep');
END_CASE
```

Nothing in it handles the handshake, timing, faults of the cylinder or the HMI:
the base adopts the cylinder's fault and reports it with the cylinder's own
path.

### Lifecycle hooks

When a module needs to react to a lifecycle event, it declares only that hook.
The framework's part always runs first; in TwinCAT an override calls
`SUPER^.OnX()` first and returns its result.

| Hook | Runs | Typical use |
|---|---|---|
| `OnInit` | once, on the first operational scan | one-time initialization |
| `OnCommandStart` | once per accepted command | reset command-local state; restart a chain |
| `OnCyclic` | every scan | publish derived state; never drive outputs |
| `OnModeChanged` | after a Unit's mode change commits | mode-specific limits |
| `OnModeExit` | while a Unit's mode change is pending | finish the cycle before yielding the mode |
| `OnAbort`, `OnAbortInError` | on abort | bring the device to a defined state |
| `OnOperatorReset` | on an operator reset | restart chains after a fault |

`OnModeExit` is the one exception to framework-first: calling the base is what
cancels, so a Unit that wants to stop gracefully calls it only when it is ready
to yield. By default a mode change aborts at once. Movement always stays in the
step chains, never in a hook.

## Faults, holds and reset

A module that cannot complete publishes **why** as its first-out diagnostic,
and its parent adopts that diagnostic verbatim, with the path of the module
that failed. The operator sees "Cell.Pusher.Cylinder: travel timeout", not
"Cell: error".

Not every stop is a fault. A condition the operator or process is expected to
restore, such as a two-hand control released mid-motion, puts the module in
**HELD**: still BUSY, outputs withdrawn, the reason published at low severity,
no alarm, and progress resumes by itself when the condition returns. Reserve
faults for defects. See
[Interlocks, permissives and derived state](INTERLOCKS.md#held-is-not-a-fault).

One operator reset must leave the machine restartable. It closes the
manual-reset events and releases the latched commands of the stopped chain, but
it never clears the condition itself: a cylinder that is still jammed stays
reported.

## Composing a station

Every module gets a name, and its children are registered once, in its setup:

```iecst
_M_SetName(Name);
_M_SetPresentation(DisplayNameKey := 'project.starter.cell',
    DescriptionKey := 'project.starter.cellDescription', TypeKey := 'project.moduleType.cell');
Ok := Pusher.Setup(Name := CONCAT(Name, '.Pusher'), HalRef := HalRef, Recipe := Recipe);
Ok := _M_Register(Child := Pusher) AND Ok;
```

- **Names are paths.** A module's local name equals its instance name, and its
  qualified name (`Cell.Pusher.Cylinder`) is what diagnostics, the HMI and the
  release reports use. `.` is the separator and is never part of a local name.
- **Display text is keys.** The PLC publishes localization keys
  (`project.starter.cell`), never prose; the HMI translates them.
- **A type key** (`TypeKey`) lets the HMI share one layout across every module
  of the same type.
- **The composition root** (`MAIN` in TwinCAT) creates the roots, injects the
  recipe provider and other services, selects real or simulated I/O and sets
  the scan order. It contains no channel assignments.
- **Raw I/O** lives in one hardware driver; CMs read and write a semantic HAL.
  See [I/O architecture and HAL](../IO_ARCHITECTURE.md).

Organize the application by the instance tree, not by artifact type: a
`00_System` folder for the composition root, driver and I/O, then one folder
per root Unit holding that Unit, its sequences, its release logic, its types
and its children. The starter's `01_Cell` folder is the pattern.

## Modes

A Unit declares which modes it supports and rejects the rest. When a parent
Unit changes mode, each child Unit follows only if it supports the mode, and is
stopped in a defined state otherwise. Whether an operator may leave a running
mode (interruptible, confirm, or blocked while running) and whether that stops
gracefully or at once is per-mode station configuration. EMs and CMs have no
modes: they answer the commands the active mode's sequence issues.

```iecst
METHOD PROTECTED _M_Supports : BOOL
_M_Supports := (Mode = E_Mode.MANUAL) OR (Mode = E_Mode.HOME) OR (Mode = E_Mode.AUTO);
```

Each mode's sequence is its own chain; `_M_Dispatch` on a Unit only routes to
the active one. See [Write sequences](SEQUENCES.md).

## Per brand

- **TwinCAT 3.** Modules extend `FB_ControlModuleBase`, `FB_EquipmentModuleBase`
  or `FB_UnitBase`; the function block body is the single inherited `Cyclic()`
  call. Hooks are protected virtual methods.
  [Part II §3.14](../../Fraktal_TC3_Part_II.md#tc3-314-lifecycle-extension-binding),
  [§3.3](../../Fraktal_TC3_Part_II.md#tc3-33-public-contract-variable-classes);
  the [starter](../../../FraktalCore/PLC/TwinCAT/Starter/README.md#start-your-own-station)
  lists which file owns what.
- **Siemens TIA Portal.** A module type is an FB whose lifecycle is a generated
  `FRK_Begin`/`FRK_End` composition around your device logic.
  Part IV §3.1,
  §3.14.
- **Allen-Bradley Studio 5000.** A module type is an Add-On Instruction with a
  generated `Begin`/`End` lifecycle around its device logic.
  [Part III §3.1](../../Fraktal_AB_Part_III.md#ab-31-the-module-type-form),
  [§3.14](../../Fraktal_AB_Part_III.md#ab-314-lifecycle-binding--generated-begin--end-composition).

## Next

- [Develop a control module](CONTROL_MODULES.md),
  [an equipment module](EQUIPMENT_MODULES.md) or [a Unit](UNITS.md): the complete
  way to a new type, with its fault texts, tests and release.
- [Reusable module catalog](../../../FraktalCore/PLC/TwinCAT/Framework/MODULE_CATALOG.md):
  the types the library already ships.

## Reference

- Core [§3.1 Overview](../../Fraktal_Core_Part_I.md#31-overview),
  [§3.3 Containment](../../Fraktal_Core_Part_I.md#33-containment-rules),
  [§3.4 Modes](../../Fraktal_Core_Part_I.md#34-mode-model-fb_unit),
  [§3.7 Mode cascade](../../Fraktal_Core_Part_I.md#37-mode-cascade-unit--child-unit)
- Core [§3.12 Data contract](../../Fraktal_Core_Part_I.md#312-standard-object-data-contract),
  [§6.1 Command handshake](../../Fraktal_Core_Part_I.md#61-command-execution-model-plcopen-handshake)
- Core [§3.14 Lifecycle extensions](../../Fraktal_Core_Part_I.md#314-module-lifecycle-extensions-framework-callbacks)
- Core [§4.2 Project structure](../../Fraktal_Core_Part_I.md#42-ownership-first-project-structure),
  [§4.8 Names and paths](../../Fraktal_Core_Part_I.md#48-local-segment-and-canonical-qualified-identity-rule)
- Worked examples: [Annex A, a CM](../../Annexes/Annex_A_Separator_ControlModule.md),
  [Annex B, an EM](../../Annexes/Annex_B_Clamp_EquipmentModule.md),
  [Annex C, a Unit](../../Annexes/Annex_C_Station_Unit.md)
