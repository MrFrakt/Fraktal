# Copy templates

A small, complete module of each tier to copy into your TIA project. Each one works
as it is and is written on the framework calls of starter 0.3.0.

| Folder | Holds | Copy also |
|---|---|---|
| `ControlModule` | A device with one output and one feedback: two commands, two faults, an interlock, editable settings, a simulation | |
| `EquipmentModule` | A job with two commands and a dwell time that belongs to the product model | `ControlModule`, or use a library CM as the child |
| `Unit` | MANUAL, HOME and AUTO, a start condition, one reset after a fault | `EquipmentModule`, or your own module as the child |
| `tests` | A test program with 43 checks: its own `Main`, the instance data blocks and the tests | |

## Copy a template

1. Copy the folder next to the other sources of your station.
2. Replace the name everywhere, in file names and contents, with matching case.
   For a gripper: `TemplateDevice` becomes `Gripper` and `templateDevice` becomes
   `gripper`. The other two names are `TemplateGroup` and `TemplateStation`. In the
   sequences and texts, also rename `templateRun` and `templateHome`.
3. Take a free block of reason codes and replace 29001 and 29002. See
   [Reserve the reason codes](../../../../../Specification/Guides/Station/CONTROL_MODULES.md#reserve-the-reason-codes).
4. Check the sources from the Siemens folder:
   `python tools/tia_lint.py --project-only <your source folder>`.
5. Run the renamed copy with its tests, as described below. They must still pass.
6. Now change the behaviour, and each test with it, one command at a time.
7. Copy the rows you need from [`texts.csv`](texts.csv), rename their keys, write
   your texts and import the file in the HMI.

What the owner of the copy must do:

| Copy | Its owner |
|---|---|
| CM or EM | Declares it, calls `FRK_ChildRelease` and the module once per scan with `ParentIndex := #Core.RegIndex`, and passes its abort on. `FB_TemplateGroupEM` shows it. |
| Unit | Needs an instance data block and its lines in `Main`: `Access.ProviderEnabled`, `FRK_ConfigModelRegister` and the call. The [starter](../../Starter/README.md) has the complete `Main`, with real I/O and users. |

## Run the tests

Use a simulated CPU only.

1. Create a TIA project with an S7-1500 CPU, as in the [starter README](../../Starter/README.md).
   No I/O modules are needed.
2. Import the runtime library sources, then all sources of the four folders here in
   the order of their file names, and generate the blocks.
3. Compile with **Rebuild all**: 0 errors and 0 warnings.
4. Download to PLCSIM Advanced and open `GDB_TemplateStationTest`. After about half a
   minute `Done` is TRUE, `Checks` is 43 and `Failures` is 0. `Failed` names a check
   that did not pass, and `Stuck` the phase that did not end in time.

## What each part is for

The guides explain every part and the choices behind it:
[control module](../../../../../Specification/Guides/Station/CONTROL_MODULES.md#siemens-tia-portal),
[equipment module](../../../../../Specification/Guides/Station/EQUIPMENT_MODULES.md#siemens-tia-portal),
[Unit](../../../../../Specification/Guides/Station/UNITS.md#siemens-tia-portal).

Two things are left out on purpose. No template calls `FRK_ReasonRegister`, which gives a
project fault its operator action and consequence; each fault text says what to check, and
the control module guide shows the call.
The sequences are in SCL only; the starter shows the same chain in GRAPH and ladder.
