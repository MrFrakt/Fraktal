# Hand-author a TwinCAT starter copy

Start with the [TwinCAT starter](README.md) running on the isolated simulator. Copy the whole
`Starter` directory before making changes. Build and test after each exercise so a source or
path error is easy to locate. Keep the pinned Fraktal library references.

## Add a passive PartPresent input

Start with the root still named `Cell`. This exercise observes an input through the generic HMI.
It does not change the AUTO sequence or gate motion.

1. In `01_Cell/Pusher/FB_PusherEM`, add `PartPresent : FB_DigitalInputCM` beside `Cylinder`
   in `VAR_OUTPUT`. Add `PartPresentHalRef : REFERENCE TO ST_DigitalInputHal` to its `Setup`
   inputs. After the cylinder registration, set the debounce and register the new child.

   ```iecst
   PartPresent.ParCfg.DebounceTime := T#100MS;
   Ok := PartPresent.Setup(Name := CONCAT(Name, '.PartPresent'),
       HalRef := PartPresentHalRef, DisplayNameKey := 'project.state.partPresent',
       DescriptionKey := '') AND Ok;
   Ok := _M_Register(Child := PartPresent) AND Ok;
   ```

2. Add the same reference input to `FB_CellUnit.Setup` and pass it through to `Pusher.Setup`.
   In `MAIN`, declare `PartPresentHal : ST_DigitalInputHal` and `SimPartPresent : BOOL := TRUE`.
   Pass `PartPresentHalRef := PartPresentHal` to `Cell.Setup`. In the simulation branch, assign
   `PartPresentHal.Value := SimPartPresent` and `PartPresentHal.Quality := TRUE` before
   calling Cell. Keep the default bad quality in a copy with no wired input. If you later map
   a physical input, put its raw symbol in `GVL_StarterIO` and its value and quality mapping in
   the I/O driver.
3. Update the linked test fixture too. Declare a `PartPresentHal` of the same type in
   `StarterTests/FB_Starter_Tests`, set its value and quality TRUE before Setup, and pass it
   to `Cell.Setup`. Add a check for `Cell.Pusher.PartPresent` and its derived input value once
   the 100 ms debounce interval has passed. Registration gives the child its cyclic call.
   `StarterTests/FB_StarterRendition_Tests` sets up two more Cells, one per AUTO rendition:
   declare one `PartPresentHal` there too and pass it to both `Setup` calls. A Cell set up
   without it holds an invalid reference and faults the test PLC on its first scan.
4. Set `_plate.SoftwareVersion := 'first-change-tc3-v0.2.3'` for this exercise. Build
   `Starter.slnx` (or `Starter.sln` in the TwinCAT XAE Shell) and, separately,
   `StarterTests.slnx`. The test solution has no `.sln` wrapper, so open it in Visual Studio
   with the TwinCAT integration. On the isolated simulator the HMI
   should discover `Cell.Pusher.PartPresent` as a CM with good quality. Change
   `MAIN.SimPartPresent` online and check that the value follows after the debounce.
   The opt-in HMI check in the [starter README](README.md#verify-a-changed-copy) uses
   `FRAKTAL_STARTER_PROFILE=first-change` for this checkpoint.

## Rename the project and the root

1. Close the test solution and follow the [illustrated project and file rename](../../../../Specification/Guides/Tutorials/B/TwinCAT/RENAME.md).
   Save and close the app before reopening the test solution.
2. Open `StarterTests.plcproj` as XML. Replace the leading `Fraktal_Starter` folder in the
   **16** linked `Compile Include` paths and the **six** `Folder Include` entries with the
   renamed folder, for example `MyMachine_PLC`. Keep the logical `Link` labels. If you also
   rename the on-disk `01_Cell` branch, update the directory portion of the linked paths
   and folder entries in both PLC manifests. Check each linked file exists before opening
   `StarterTests.slnx`.
3. In `MAIN`, rename the OPC UA marked root instance `Cell` to `Line`, including its uses,
   and call `Line.Setup(Name := 'Line', ...)`. The existing Setup calls derive
   `Line.Pusher.Cylinder` and `Line.Pusher.PartPresent` from that name. Keep the
   `'OPC.UA.DA' := '1'` attribute on the instance. The `FB_CellUnit` type can keep its
   original name.
4. Apply the same instance, Setup name, and expected qualified paths to
   `FB_Starter_Tests`. In particular update manual command targets, the release-report
   expectations, first-out identity and any configuration write target.
   Keep stable localization keys, recipe keys and type names. Update HMI connection
   settings and write scope to the new root where applicable.
5. Check All Objects and build each solution separately. Run the native tests and inspect the
   HMI tree for one `Line` root. The `first-change` HMI profile checks the earlier `Cell`
   checkpoint, so save that proof before the rename. Stop the test PLC and check that
   autostart remains disabled when finished.
