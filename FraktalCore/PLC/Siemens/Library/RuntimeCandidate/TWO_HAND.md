# Start a cycle with two hands on Siemens

`FB_TwoHandStartCM` turns the result of a two-hand control into one start pulse.

> **This is not a safety function.** A certified two-hand control, for example a safety relay or
> a block of the safety program, decides whether both buttons were pressed correctly. This module
> only reads its result to start a cycle. It doesn't check that both hands pressed at the same
> time, and it must never release a dangerous movement. That belongs in the safety circuit.

## Use it

1. Add it as a child of your equipment module or Unit, as
[Add the digital input](../../Starter/HAND_AUTHORING.md#add-the-digital-input) shows for
another type: a HAL of type `ST_TwoHandHal`, the instance,
   `FRK_ChildRelease`, and one call in every scan:

   ```scl
   "FRK_ChildRelease"(Core := #TwoHand.Core, Execute := #TwoHand.Execute);
   #TwoHand(ParentIndex := #Core.RegIndex, Startup := #Startup, Abort := #Abort OR #Unit.AbortReq, Hal := #TwoHandHal);
   ```

2. Fill the HAL in your I/O block:

   | Member | Set it to |
   |---|---|
   | `SafeActive` | The result of the certified two-hand control |
   | `LeftPressed`, `RightPressed` | The two buttons. They are for display and for the release rule only. |
   | `FieldbusHealthy` | TRUE while the connection to the safety device works. FALSE blocks every start. |

3. Use `#TwoHand.OutImm.StartPulse` where your sequence waits for the operator. It is TRUE for
   **one scan**, so read it in every scan after the module's call.

## When a pulse comes

- `SafeActive` changes to TRUE while the connection is healthy, **and**
- both buttons and the safe result were off at least once since the last pulse. `Armed` shows
  that. A button that somebody holds or blocks gives no second start.

To allow a new start without that release, set `#TwoHand.ParCfg.RequireReleaseBetweenCycles` to FALSE in the code of
the parent. The certified device still applies its own rule.

After a lost connection nothing starts until both buttons were released again.
The module has no command, no fault and no value to edit in the HMI.

It was tested on a simulated CPU 1516 only. Test it on your own hardware before you
rely on it.
