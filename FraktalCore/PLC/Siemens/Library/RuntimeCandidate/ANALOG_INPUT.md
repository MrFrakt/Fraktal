# Measure with an analog input on Siemens

`FB_AnalogInputCM` turns the raw number of an analog input into an engineering value. It
scales, filters and subtracts a tare, checks the signal, and waits for a stable value when
you ask for a measurement.

**A bad signal or a wrong setting publishes `Valid` = FALSE and `Value` = 0**, never the last good
value. Always look at `Valid` before you use `Value`.

## Use it

1. Add it as a child of your equipment module or Unit, as
[Add the digital input](../../Starter/HAND_AUTHORING.md#add-the-digital-input) shows for
another type: a HAL of type `ST_AnalogInputHal`, the
   instance, its parameters, `FRK_ChildRelease`, and one call in every scan:

   ```scl
   "FRK_ChildRelease"(Core := #Force.Core, Execute := #Force.Execute);
   #Force(ParCfg := #ForceCfg, ParentIndex := #Core.RegIndex, Startup := #Startup,
       Abort := #Abort OR #Unit.AbortReq, Hal := #ForceHal);
   ```

2. Fill the HAL in your I/O block: `Raw` is the number from the module as an `LReal`, for example
   `INT_TO_LREAL(_Force)`, and `Quality` is FALSE when the module reports a wire break or has failed.
3. Set the scaling in `ParCfg`. A Siemens analog module gives 0 to 27648 for its nominal range:

   | `ParCfg` | Default | Meaning |
   |---|---|---|
   | `RawMin`, `RawMax` | 0, 32767 | Raw values of the two ends. They may be swapped. |
   | `EngMin`, `EngMax` | 0, 100 | Engineering values of the same ends. They may be swapped. |
   | `UnitCode` | 0 | Engineering unit, a number of `E_EngUnit` |
   | `UnderRange`, `OverRange` | 0, 100 | Limits of a good measurement, after the tare |
   | `FilterTime` | 0 | Time constant of the filter, up to 10 s. 0 is no filter. |
   | `StableBand`, `StableTime` | 0, 0 | The value is stable when it stayed in the band for this time. Band 0 doesn't wait. |
   | `MeasureTimeout` | 5 s | How long MEASURE waits for a stable value. Must be longer than `StableTime`. |

## Measure

`OutImm` is current in every scan: `Value`, `Gross` (before the tare and the filter), `Raw`,
`Valid`, `InRange` and `Stable`. To judge a part, use the command **MEASURE** (1). It waits for a
stable value, checks it against the limits and writes `OutCmd.Value`. It ends in a fault when:

| Code | Reason |
|---|---|
| 10701 | The value is below `UnderRange` |
| 10702 | The value is above `OverRange` |
| 10703 | The signal or `ParCfg` is invalid |
| 10704 | The two-point adjustment no longer fits the scaling |
| 10705 | The value was not stable within `MeasureTimeout` |

## Adjust and tare in the HMI

Each analog input adds five station values to the HMI. They are kept over a restart and are the
same for every product: two references, the two raw values measured at them, and the tare. The
Unit must be ready to change them.

The adjustment is off while the two references are equal, or the two measured values are.
To adjust a sensor:

1. Set **both** references to the upper known value, for example 50. The adjustment is off now.
2. Apply the lower known load, read `Raw` and enter it as *measured 1*.
3. Apply the upper known load, read `Raw` and enter it as *measured 2*.
4. Enter the lower known value as *reference 1*. The adjustment is on.

The PLC refuses a pair whose gain isn't between 0.5 and 2 times the nominal one: then a
value is mistyped or the scaling is wrong. Nothing changes after a refusal.

For a tare, enter the `Gross` value of the empty fixture. The PLC can also take the measured
values and the tare from the live signal (request *capture*). The HMI has no button for it yet.

## Limits

- **Five of the 32 editable values of a CPU** belong to each analog input.
- A parameter set that somebody loads isn't checked for the adjustment first. If its pair doesn't fit,
  the input publishes invalid and MEASURE names 10704.

## Different from TwinCAT

- `OutImm` has no I/O tag name.
- There is no separate set-up step that refuses a wrong `ParCfg`. A wrong one publishes invalid and MEASURE
  gives 10703.
- While `ParCfg` is invalid, no station value is accepted.

It was tested on a simulated CPU 1516 only. Test it on your own hardware before you
rely on it.
