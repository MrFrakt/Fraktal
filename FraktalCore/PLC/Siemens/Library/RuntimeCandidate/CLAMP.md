# Clamp with two cylinders on Siemens

`FB_ClampEM` is an equipment module that moves two cylinders together and confirms the
position of both. The cylinders, `CylA` and `CylB`, are the library's `FB_CylinderCM`.

| Command | What it does |
|---|---|
| `CLAMP` (1) | Extends both cylinders, waits the settling time and confirms that both are extended |
| `UNCLAMP` (2) | Retracts both, in the same way |

## Use it

1. Add it as a child of your equipment module or Unit, as
[Add the digital input](../../Starter/HAND_AUTHORING.md#add-the-digital-input) shows for
another type: a HAL of type `ST_ClampEMHal`, the instance,
   `FRK_ChildRelease`, and one call in every scan:

   ```scl
   "FRK_ChildRelease"(Core := #Clamp.Core, Execute := #Clamp.Execute);
   #Clamp(ParentIndex := #Core.RegIndex, Startup := #Startup, Abort := #Abort OR #Unit.AbortReq, Hal := #ClampHal);
   ```

2. Fill `ClampHal.CylA` and `ClampHal.CylB` in your I/O block as for a single cylinder: two
   feedbacks, two permits with their diagnostics, two coils.
3. In a sequence, call the functions of `22_ClampApi.scl`. `F_Clamp` and `F_Unclamp` start the
   command and are TRUE when it is done. `F_ClampSequenceLease` goes before and after the steps,
   where the starter's chains call `FRK_SeqLease`.

   ```scl
   #Ready1 := "F_Clamp"(Seq := #Seq, Target := #Clamp);
   "FRK_SeqReady"(Seq := #Seq, Ok1 := #Ready1, Ok2 := TRUE, Ok3 := TRUE, Ok4 := TRUE, Ok5 := TRUE);
   ```

## What stops it

| What happens | The clamp |
|---|---|
| A cylinder has no permit | Is **held** and names that cylinder. It goes on by itself when the permit is back. |
| A cylinder has a fault | Takes over the fault with the path of the cylinder and switches both off |
| Somebody aborts one cylinder | Aborts at once and switches both off |
| A position is lost during the settling time | Fault **11001**, *not confirmed after settling* |
| Neither position arrives | The cylinder reports its own timeout |

`OutImm.Clamped` and `OutImm.Unclamped` follow the sensors of both cylinders all the time.
`OutCmd.Confirmed` belongs to the last command.

## Settings

| `ParCfg` | Default | Meaning |
|---|---|---|
| `SettleTime` | 150 ms | From the last feedback to the confirmation |
| `Timeout` | 10 s | For the whole command. Keep it longer than the time limit of a cylinder (`cylinder.moveTimeout`), so that the fault names the cylinder. TwinCAT has no such limit. |

The owner sets them in the call; the HMI doesn't edit them. Each cylinder adds its own move
time limit to the editable values.

The clamp uses three of the 16 modules of a CPU: itself and two cylinders. The cylinder has no valve timing (settling,
pulsing, minimum output), unlike the one on TwinCAT.

It was tested on a simulated CPU 1516 only. Test it on your own hardware before you
rely on it.
