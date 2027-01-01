# Watch the air supply on Siemens

`FB_AirPressureMonitorCM` reads the two pressure switches of an air supply and tells your
station whether the operating pressure is there. It has no command and no output.

## Use it

1. Add it as a child of your equipment module or Unit, as
[Add the digital input](../../Starter/HAND_AUTHORING.md#add-the-digital-input) shows for
another type: a HAL of type `ST_AirPressureHal`, the
   instance, `FRK_ChildRelease`, and one call in every scan:

   ```scl
   "FRK_ChildRelease"(Core := #Air.Core, Execute := #Air.Execute);
   #Air(ParentIndex := #Core.RegIndex, Startup := #Startup, Abort := #Abort OR #Unit.AbortReq, Hal := #AirHal);
   ```

2. Fill the HAL in your I/O block:

   | Member | Set it to |
   |---|---|
   | `LowPressure` | TRUE while the switch for low pressure is active |
   | `OperatingPressure` | TRUE while the switch for operating pressure is active |
   | `Quality` | FALSE when the input module or the network has failed. TRUE unless you write it. |

3. Use `#Air.OutImm.PressureOk` as a start condition or as an interlock. Low pressure is a
   state, not a fault: an interlock holds the station until the pressure is back.

## What it publishes

| `OutImm` | TRUE when |
|---|---|
| `PressureOk` | Operating pressure is active, low pressure isn't, and the quality is good |
| `LowPressure`, `OperatingPressure`, `Quality` | The HAL member is TRUE |
| `Contradictory` | Both switches have been active for longer than the conflict time |

**Fault 10601:** both switches stayed active for longer than the conflict time. That is a
wiring or sensor defect. The fault stays until the condition is gone and somebody resets it.

## Settings

The HMI shows one value, *conflict time* (`airPressure.conflictTime`), from 0 to 10 s, 0.5 s
by default. Both switches may be active for a moment while the pressure rises, so don't
set it to 0 without a reason.

## Different from TwinCAT

The conflict time is a parameter (`ParCfg`) here and a station value (`StationCfg`) there. It is kept
over a restart and is the same for every product on both.

It was tested on a simulated CPU 1516 only. Test it on your own hardware before you
rely on it.
