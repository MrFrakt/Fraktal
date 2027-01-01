# Copy templates

A small, complete module of each tier to copy into your project. Each one works as
it is: the `Fraktal_Tests` project compiles all three and runs their tests, so they
always match the current library.

| Folder | Holds | Copy also |
|---|---|---|
| `ControlModule` | A device with one output and one feedback: two commands, two faults, an interlock, an editable setting, a simulation | Nothing, but the project needs the `Fraktal_Modules` library for `FB_MoveTimer` |
| `EquipmentModule` | A job with two commands and a dwell time from the model data | `ControlModule`, or use a library CM as the child |
| `Unit` | MANUAL, HOME and AUTO, a start condition, one reset after a fault | `EquipmentModule`, or your own module as the child |

## Copy a template

1. Copy the folder into your project, under the module that owns it. Leave the
   `_Tests` file for your test project; the simulation is useful in both.
2. Replace the name everywhere, in file names and contents, with matching case.
   For a gripper: `TemplateDevice` becomes `Gripper` and `templateDevice` becomes
   `gripper`. The other two names are `TemplateGroup` and `TemplateStation`. In the
   sequences and texts, also rename `templateRun` and `templateHome`.
3. Give every object and method a new `Id`. In XAE, use **Add > Existing Item** and
   accept the new IDs. With a script, replace each GUID by a fresh one.
4. Take a free block of reason codes and replace 29001 and 29002. See
   [Reserve the reason codes](../../../../../Specification/Guides/Station/CONTROL_MODULES.md#reserve-the-reason-codes).
5. Add the files to the `.plcproj` and compile. The tests must still pass.
6. Now change the behaviour, and each test with it, one command at a time.
7. Copy the rows you need from [`texts.csv`](texts.csv), rename their keys, write
   your texts and import the file in the HMI.

A CM that you use directly under a Unit, or under your own EM, needs three things
from its parent: `Setup`, `_M_Register`, and the operator action of its codes
(`AlarmLog.RegisterMetaFull` in the root Unit).

## What each part is for

The guides explain every part and the choices behind it:
[control module](../../../../../Specification/Guides/Station/CONTROL_MODULES.md),
[equipment module](../../../../../Specification/Guides/Station/EQUIPMENT_MODULES.md),
[Unit](../../../../../Specification/Guides/Station/UNITS.md).

Two things are left out on purpose. A value of the model data (`ParCfg`) is not
editable on the HMI here; see
[Make a value editable](../../../../../Specification/Guides/Station/CONFIGURE.md#make-a-value-editable).
The sequences are in ST only; the starter shows the same chain in SFC and ladder.
