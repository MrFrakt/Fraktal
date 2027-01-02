# Copy templates

A small, complete station to copy: one module of each tier, with its faults, an
interlock, editable values, a simulation and texts in English and Spanish. It
opens in Studio 5000 as it is and uses the released library 0.2.10 unchanged.

| Module | Holds |
|---|---|
| `Device`, a control module | One output and one feedback: two commands, two faults, an interlock, an editable time limit, a simulation |
| `Group`, an equipment module | `RUN` (on, dwell, off) and `CLEAR`, with an editable dwell time |
| `Tmpl`, the Unit | MANUAL, HOME and AUTO, a start condition, one reset after a fault |

| File | Content |
|---|---|
| `Templates.L5X` | The project, exported by Studio 5000 at revision 38 |
| `texts.csv` | Its texts, for the import in the HMI |
| `AnalogInput.L5X`, `analog_input_texts.csv` | The same station with a ready [analog input](ANALOG_INPUT.md) |

Take the [starter](../Starter/README.md) when a library cylinder, or the same
chain in SFC and ladder, is closer to your machine. Take this when you need a
module of your own.

## Make your station

Studio renames a tag, but not the names that the station publishes as text. This
tool changes both. It needs Python 3 and nothing else. From the repository root:

```powershell
python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_template_copy.py FraktalCore/PLC/Allen-Bradley/Templates/Templates.L5X Press.L5X --unit Press --em Gripper --cm Jaw --not-on 20001 --not-off 20002 --texts FraktalCore/PLC/Allen-Bradley/Templates/texts.csv Press.csv
```

1. Choose three names. A name starts with a capital and has letters and digits
   only. The Unit's name has at most 11 characters, because Studio allows 40 in a
   tag name.
2. Take two free reason codes of your project. See
   [Reserve the reason codes](../../../../Specification/Guides/Station/CONTROL_MODULES.md#reserve-the-reason-codes).
3. Open the new file with **File > Open** in Studio 5000, revision 38, and verify
   the controller: 0 errors and 0 warnings.
4. Run the [lint](../Starter/README.md#verify-a-changed-copy) on it.
5. Now change the behaviour, one command at a time. The routine `Jaw` in
   `FRK_PressOwner` is the control module and `Gripper` the equipment module.
6. Write your texts in the new text file and import it in the HMI.
7. Add your HMI accounts as the [starter's guide](../Starter/README.md) describes.

### Copy the analog input

`AnalogInput.L5X` is copied in the same way. Leave the two reason codes out,
because all its reasons are in the standard:

```powershell
python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_template_copy.py FraktalCore/PLC/Allen-Bradley/Templates/AnalogInput.L5X Scale.L5X --unit Scale --em Weigher --cm LoadCell --texts FraktalCore/PLC/Allen-Bradley/Templates/analog_input_texts.csv Scale.csv
```

With `--into Station.L5X` it becomes the next Unit of a station you have, and
brings its instruction along. The [analog input page](ANALOG_INPUT.md) says how to
connect and adjust it.

## Connect the real device

The project ships with `USE_SIMULATION` = 1. For real I/O, edit `Main` in the
owner program: map the feedback and the area-safe condition where the comment
says so, and copy `FRK_<Unit>_<CM>Output` to the output. Until you do, `SWITCH_ON`
holds and the output stays off. This interlock is ordinary PLC code. It is not a
safety function.

To try the faults in the simulation, write 1 in Studio's online view:

| Tag | Effect |
|---|---|
| `FRK_Tmpl_FaultDevice` | The feedback stops: the running command faults at its time limit |
| `FRK_Tmpl_HoldDevice` | The area is not safe: `SWITCH_ON` holds, and goes on when you write 0 |

## Add a Unit to a station you have

The same tool adds the copy to an exported project as its next Unit, with its
registration, mailbox and program:

```powershell
python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_template_copy.py FraktalCore/PLC/Allen-Bradley/Templates/Templates.L5X Both.L5X --unit Press --em Gripper --cm Jaw --not-on 20001 --not-off 20002 --into Station.L5X
```

- The station must use library 0.2.10, as the starter does. The first Unit stays as
  it was. The two Units share `USE_SIMULATION`.
- The library takes up to 4 top-level Units, and up to 32 modules and configuration
  views together. The tool refuses a station that would exceed them.
- Add-On Instructions of your own in the station are no problem.
- Check the size: the starter with one more Unit takes 86% of a 1756-L81E.
- **Measure the scan time.** On the emulator the longest scan of the starter with
  one more Unit was 5.10 ms in the 10 ms task, without an overrun. That passed our
  test limit for two Units, 6 ms. It had failed the 5 ms that we set for one Unit.
  [Period and size](../../../../Specification/Guides/Station/UNITS.md#allen-bradley-period-and-size)
  says what to do when a station needs more.
- A station from a starter before 0.2.15 does not read its period from the task.
  The new Unit does. Your first Unit still counts in 10 ms, so leave the period there.
- Give the new Unit its own HMI accounts, and start the gateway with a second
  `--write-root`.
- The tool changes nothing in the file you name. It writes a new one, or refuses
  with the reason.

## Make one more value editable

A value that the HMI may change is listed in several tables, and several routines
count them. This tool changes them all, in the starter or in a copy of the
templates:

```powershell
python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_add_value.py Station.L5X New.L5X --like pusher.dwell --member Pause --key pusher.pause --label project.config.pause --minimum 0 --maximum 5000 --initial 100
```

1. `--like` names an editable value of the same module. The new one is a whole
   number like it (DINT), and takes over its access levels.
2. Open the new file in Studio and verify it.
3. Use the value in your code: here `NativeR1PusherParCfg.Pause`. The tool only
   makes it editable.
4. Add a text for the label key, and import it in the HMI.

Three more options:

| Option | Effect |
|---|---|
| `--decimals 3` | The HMI shows and takes up to three decimals. The DINT holds thousandths, so 1.5 is 1500 in your code. Give the limits as the HMI shows them |
| `--record MyTag` | The value is a DINT member that your own tag already has. It is published as station data |
| `--capture MyTag.Live MyTag.Valid OutImm/Live` | The HMI can take the value over from the first tag, in MANUAL, without a fault, and while the second tag is not 0. The third part is the name it shows |

A new mode is a short edit by hand:
[Units, Allen-Bradley](../../../../Specification/Guides/Station/UNITS.md#allen-bradley-studio-5000).

## Add only the module to a station you have

The routine is the smaller part. Copy the routine `Device` and its tags, then
follow the table of edits in
[control modules, Allen-Bradley](../../../../Specification/Guides/Station/CONTROL_MODULES.md#allen-bradley-studio-5000)
for registration, manual commands, abort and alarms. The routine `Group` shows
the parent's side: it stops its child after a fault or an abort, and holds with it.

The guides explain the choices behind each part:
[control module](../../../../Specification/Guides/Station/CONTROL_MODULES.md),
[equipment module](../../../../Specification/Guides/Station/EQUIPMENT_MODULES.md),
[Unit](../../../../Specification/Guides/Station/UNITS.md).
