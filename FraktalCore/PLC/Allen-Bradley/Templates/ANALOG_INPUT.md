# Analog input

`AnalogInputV1` is one Add-On Instruction for a plain signal, a measuring sensor
and a scale. The differences are configuration. It scales the raw value, applies a
two-point adjustment and a tare, filters, checks the range, and waits until the
value is stable. It behaves as TwinCAT's `FB_AnalogInputCM`, with the
[differences below](#differences-from-twincat).

| File | Content |
|---|---|
| `AnalogInput.L5X` | A small station that uses it, exported by Studio 5000 at revision 38 |
| `analog_input_texts.csv` | The station's texts in English and Spanish, for the import in the HMI |

The station uses the released library 0.2.10 unchanged. Its routine `Device` holds
the instruction. `Group` waits and then measures, and `Tmpl` is the Unit.

## Make your station

Give the station your names with the
[same tool as the copy templates](README.md#copy-the-analog-input). It can also add
the station to a project you have, as its next Unit.

Then open the new file in Studio 5000, verify the controller, and run the
[lint](../Starter/README.md#verify-a-changed-copy).

## Connect the channel

The project ships with `USE_SIMULATION` = 1. For real I/O, edit `Main` in the owner
program where the comment says so:

1. Copy the channel's data to `FRK_<Unit>_<CM>Raw`, a REAL.
2. Set `FRK_<Unit>_<CM>Quality` to 1 while the module is connected and the channel
   reports no fault, and to 0 otherwise. Until you do, the signal is invalid.
3. Write the channel's tag and address in `IoTag` and `IoAddress` of the
   configuration. The HMI shows them when the signal is invalid.

To try it in the simulation, write in Studio's online view: a raw value in
`FRK_Tmpl_DeviceSimRaw`, or 1 in `FRK_Tmpl_FaultDevice` for a lost signal.

## Configure it

Set these in Studio, in the tag `NativeR1<EM><CM>ParCfg`. The three times can be
changed on the HMI too.

| Member | Meaning | In the example |
|---|---|---|
| `RawMin`, `RawMax` | The raw values of the two ends of the scale. They may be inverted | 0, 32767 |
| `EngMin`, `EngMax` | The engineering values of these two ends | 0, 100 |
| `UnderRange`, `OverRange` | The accepted range, after the tare | 0, 100 |
| `FilterTime` | First-order filter in ms, 0 = none, at most 10000 | 100 |
| `StableBand` | The value is stable while it stays within this band. 0 = do not wait | 0.5 |
| `StableTime` | For how long, in ms. It must be shorter than `MeasureTimeout` | 200 |
| `MeasureTimeout` | The time limit for a stable value, in ms | 5000 |

A configuration that makes no sense is refused: the value is invalid, not clamped.

## Adjust it on the HMI

Five values belong to the installed sensor. They are station data, with up to three
decimals:

| Value | Meaning |
|---|---|
| `Ref1`, `Ref2` | The true value at each of two points |
| `Meas1`, `Meas2` | The raw value at the same points. The HMI can take them over from the live signal |
| `Tare` | Subtracted from the result. The HMI can take it over from the value before the tare |

The adjustment replaces the configured scale as soon as the two references differ
and the two raw values differ. Its gain must lie between half and double the
configured gain. While you enter the second point, the module can report 10704;
this ends when both points are in.

Taking a value over needs MANUAL mode, no fault and a valid signal.

The PLC holds these five values as whole thousandths, in `NativeR1<EM><CM>StationCfg`.

## Use the result

`MEASURE`, command 1, waits for a stable value inside the range and ends with it.
Read these outputs of the tag `NativeR1<CM>`:

| Output | Meaning |
|---|---|
| `Result` | The value of the last `MEASURE` that ended well |
| `Value` | The live value: scaled, adjusted, tared and filtered |
| `Gross` | The live value before the tare and the filter |
| `Valid`, `InRange`, `Stable` | 1 while it is so |

An invalid signal publishes 0, never the last good value. Check `Valid` before you
use a live value.

| Reason | `MEASURE` ended because |
|---|---|
| 10701 | The value is below `UnderRange` |
| 10702 | The value is above `OverRange` |
| 10703 | The signal is invalid, or the configuration is refused |
| 10704 | The two-point adjustment is implausible |
| 10705 | The value did not become stable within `MeasureTimeout` |

## Differences from TwinCAT

- **The HMI's module page does not show the live value** or the flags `Valid`,
  `InRange` and `Stable`. Library 0.2.10 publishes no place for them. Your PLC code
  can read them.
- An implausible adjustment is not refused when it is entered. The module reports
  10704 and publishes no value until it is corrected.
- The five station values go from -2,000,000 to 2,000,000. A larger raw value cannot
  be an adjustment point.
- The scale and the range are set in Studio, not on the HMI.

This is ordinary PLC code. It is not a safety function.
