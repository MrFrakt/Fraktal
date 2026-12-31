# Add PartPresent and rename the TIA starter root

Start with the [TIA starter](README.md) and its 0.2.0 runtime source candidate. Work in a copy of the station project.

A project built from starter 0.2.2 or earlier has the longer list of framework calls. That list still works, also in one program with blocks of the new form, so such a project needs no change. In an old Unit, `FRK_UnitFrameSetsBegin` goes after `FRK_UnitFrameResolve` and `FRK_UnitFrameSetsEnd` after `FRK_UnitFrameConfig`.

## Add the digital input

The sensor belongs to the Pusher, so it becomes `Cell.Pusher.PartPresent`.

1. In `Station`, declare `PartPresentHal : "ST_DigitalInputHal";` alongside `CylinderHal`. Give it the same external access attributes as the cylinder HAL.
2. In `FB_PusherEM`, add `PartPresentHal : "ST_DigitalInputHal";` to `VAR_IN_OUT` and `PartPresent : "FB_DigitalInputCM";` to the static declarations, with the attributes of `Cylinder`. Just before the cylinder's `FRK_ChildRelease`, apply the shared release and scan the new child once.

   ```scl
   "FRK_ChildRelease"(Core := #PartPresent.Core, Execute := #PartPresent.Execute);
   #PartPresent(ParentIndex := #Core.RegIndex, Startup := #Startup, Hal := #PartPresentHal);
   ```

3. In `FB_CellUnit`, add the same `PartPresentHal` to `VAR_IN_OUT` and pass `PartPresentHal := #PartPresentHal` in the Pusher call. Pass `PartPresentHal := "Station".PartPresentHal` in Main's Unit call. In an isolated simulation, set the HAL's `Value` and `Quality` to `TRUE` ahead of the Unit call. To add a physical input to a separately commissioned project, declare the Bool tag `_PartPresent` at the chosen terminal, for example `%I0.2` on the starter DI. Map the tag to the new HAL through the input branch of `F_StarterIo` and provide the input quality there.
4. Rebuild software. Verify `OutImm.Value` and `OutImm.Quality` on the new child and check that the Pusher still owns the Cylinder.

## Rename the project root

1. Rename the Unit instance DB from `Cell` to `Line`. With external sources, update the DB header in `31_Cell.db` and rename the source to `31_Line.db`. Delete the old instance from the copied project if regenerating the DB leaves it behind.
2. Update Main to call `"Line"`, to set `"Line".Access.ProviderEnabled`, and to pass both HAL arguments; keep `AutoChart := "CellAutoChart"`. `GetInstancePath` supplies the module paths. Keep `FB_CellUnit`, the type keys and command IDs to preserve the type's identity.
3. Rebuild and inspect `Line.Pusher`, `Line.Pusher.Cylinder` and `Line.Pusher.PartPresent`. Address manual requests to the new instance paths. When reusing a retained store, restore settings under the new paths before operating the renamed project.
4. Run the standalone Python checks from the Siemens binding directory. Keep process tag access in an `IoDriver` or `F_…Io` block.

   ```text
   python tools/tia_lint.py Library/RuntimeCandidate/src Starter
   python tools/tia_lint.py --project-only Starter/src
   ```

## Add an optional service

The runtime library also carries five Unit services the starter does not use. Each is one or two calls in `FB_CellUnit` between the four `FRK_UnitFrame...` calls it already makes. TIA Portal lists each call's parameters and their types when you insert it; declare a member of the same name and type in `VAR` for each in-out parameter. Members whose type starts with `ST_` are what the HMI reads: give them `ExternalWritable := 'False'`. Hide the `FRK_...Book` members and the settings like `Core`.

| Service | Call, and where it goes | Also needed |
|---|---|---|
| Signal tower | `FRK_UnitFrameTower`, last before `FRK_UnitFrameFinish` | Production figures, for `MachineState`. Settings in `TowerConfig`. Drive your lamps from `SignalTower` in the I/O block. |
| Controller health, with the forced-I/O warning | `FRK_UnitFrameHealth`, right after `FRK_UnitFrameEnd` | In Main, before the Unit: `"FRK_S7HealthProbe"(Startup := #Initial_Call);`. Limits in `HealthConfig`. The CPU cannot say whether its clock is synchronized, so the station reads unhealthy with a time event until you set `HealthConfig.RequireTimeSync := FALSE`. |
| Production figures: machine state and OEE | `FRK_UnitFrameProduction`, after the health call | `IdealCycleMs` of the station; `0` leaves performance unknown. |
| Shifts of a line | `FRK_UnitFrameShift`, right after the production call | Production figures. `LineId` names the line, up to 40 characters; Units with the same name share its calendar. |
| HMI panel list, for the [HMI cluster](../../../../Specification/Guides/HMI/CLUSTER.md) | `FRK_UnitFramePanels`, after the signal tower and before `FRK_UnitFrameFinish` | `Panels` of type `ST_HmiPanels` in the Unit, readable and not writable from the HMI. One list per CPU, up to eight panels; the first root Unit that calls it owns the list. |
| Named parameter sets | `FRK_UnitFrameSetsBegin` right after `FRK_UnitFrameOpen`, with `ModePolicy := #Frame.ModePolicy`, and `FRK_UnitFrameSetsEnd` right after `FRK_UnitFrameAfterChildren` | `ConfigSetStore : Array[1..4] of "FRK_SetPayload"` in a `VAR RETAIN` section. |

A limit on reject parts is not a call in the frame. Call `FRK_SetNokPolicy` once at startup with the number of consecutive rejects, or of rejects within a window of parts, that stops the Unit with reason 2028.

These services compile in TIA Portal V20 and pass their checks on a simulated CPU 1516. They have not run on a physical CPU yet, so test them on yours before relying on them.
