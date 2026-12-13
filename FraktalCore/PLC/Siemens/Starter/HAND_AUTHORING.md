# Add PartPresent and rename the TIA starter root

Start with the [TIA starter](README.md) and its 0.2.0 runtime source candidate. Work in a copy of the station project.

## Add the digital input

1. In `Station`, declare `PartPresentHal : "ST_DigitalInputHal";` alongside `CylinderHal`. Give it the same external access attributes as the cylinder HAL.
2. In `FB_CellUnit`, add `PartPresentHal : "ST_DigitalInputHal";` to `VAR_IN_OUT` and `PartPresent : "FB_DigitalInputCM";` to the static declarations. After the Pusher call, apply the shared release and scan the new child once.

   ```scl
   "FRK_ChildRelease"(Core := #PartPresent.Core, Execute := #PartPresent.Execute);
   #PartPresent(ParentIndex := #Core.RegIndex, Startup := #Startup, Hal := #PartPresentHal);
   ```

3. Pass `PartPresentHal := "Station".PartPresentHal` in Main's Unit call. In an isolated simulation, set the HAL's `Value` and `Quality` to `TRUE` ahead of the Unit call. To add a physical input to a separately commissioned project, declare the Bool tag `_PartPresent` at the chosen terminal, for example `%I0.2` on the starter DI. Map the tag to the new HAL through the input branch of `F_StarterIo` and provide the input quality there.
4. Rebuild software. Verify `OutImm.Value` and `OutImm.Quality` on the new child and check that the Pusher still owns the Cylinder.

## Rename the project root

1. Rename the Unit instance DB from `Cell` to `Line`. With external sources, update the DB header in `31_Cell.db` and rename the source to `31_Line.db`. Delete the old instance from the copied project if regenerating the DB leaves it behind.
2. Update Main to call `"Line"` and pass both HAL arguments; keep `AutoChart := "CellAutoChart"`. `GetInstancePath` supplies the module paths. Keep `FB_CellUnit`, the type keys and command IDs to preserve the type's identity.
3. Rebuild and inspect `Line.Pusher`, `Line.Pusher.Cylinder` and `Line.PartPresent`. Address manual requests to the new instance paths. When reusing a retained store, restore settings under the new paths before operating the renamed project.
4. Run the standalone Python checks from the Siemens binding directory. Keep process tag access in an `IoDriver` or `F_…Io` block.

   ```text
   python tools/tia_lint.py Library/RuntimeCandidate/src Starter
   python tools/tia_lint.py --project-only Starter/src
   ```
