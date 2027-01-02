# Add a sensor and rename the starter

Use a copy of the native starter and keep its runtime library revision pinned.
The example adds a passive commissioning sensor beneath the Pusher, so the
existing HOME and AUTO routines have no new conditions to satisfy. It then
renames the root instance from `Cell` to `Line`. The two names have four bytes
each. Studio tag renames update operands, while published strings and literal
character bytes require their own edits.

## Add a passive control module in Studio 5000

1. In `FRK_T_PusherEm`, add a read-only member `PartPresent` using the released
   `FRK_T_CanonicalLeafTypedCommands0V61S3b` type. In the root tag, initialize
   `Cell.Pusher.PartPresent.Status.Name` to `Cell.Pusher.PartPresent`,
   `DisplayNameKey` to `project.module.partPresent`, `TypeKey` to
   `std.moduleType.digitalInput` and `ModuleType` to `3`. Its command count is zero.
2. Create the controller-scope tags below.

   | Tag | Data type | External access |
   |---|---|---|
   | `NativeR1PartPresent` | `FRK_M_DigitalInputR8RevL1` | None |
   | `NativeModule4` | `FRK_NativeRegisterModuleV1` | None |
   | `FRK_Cell_HeaderRevision3` | DINT | Read Only |
   | `FRK_Cell_PartPresentInput` | DINT | Read/Write |

3. Add the sensor call to the end of the `Pusher` routine in `FRK_CellOwner`.
   The scan revision opened by the root covers this call.

   ```iecst
   NativeR1PartPresent.RawValue := 0;
   NativeR1PartPresent.RawQuality := 0;
   IF USE_SIMULATION THEN
       NativeR1PartPresent.RawValue := FRK_Cell_PartPresentInput;
       NativeR1PartPresent.RawQuality := 1;
   END_IF;
   FRK_M_DigitalInputR8RevL1(NativeR1PartPresent, Cell.Pusher.PartPresent,
       FRK_Cell_HeaderRevision3, FRK_Cell_CanonicalGeneration);
   ```

4. In `FRK_NativeRegistration.Main`, move the view registrar to the next
   stage and update its successor. In the new stage `6`, register the sensor
   using the empty catalogue and advance to stage `7` on `Done` or `Error`.
   `Error` leaves the manifest truncated and the seal refuses it.

   ```iecst
   FRK_NativeRegisterModuleV1(NativeModule4, NativeManifest, FRK_Cell_MfLocalization,
       Cell.Pusher.PartPresent.Status, NativeEmptyCatalog, 0, FRK_TaskPeriodUs);
   IF (NativeModule4.Done <> 0) OR (NativeModule4.Error <> 0) THEN
       NativeRegistrationStage := 7;
   END_IF;
   ```

   Stage `0` sets each registrar's `Restart`, so a return from Program to Run
   registers it again from its first phase. Add the sensor's registrar after
   `NativeView1.Restart := 1;`:

   ```iecst
   NativeModule4.Restart := 1;
   ```

5. Verify the controller and export a new L5X. Run the native lint on that
   export. On a qualified Echo target, confirm that discovery shows four
   modules, set the simulation input to `1`, check the instance's
   `OutImm_Value` and `OutImm_Quality` in Studio, then return the input to
   zero. Confirm the existing Pusher modes and configuration still work.

## Rename the root instance

1. In the exported L5X, rename project symbols from `Cell` to `Line` with case
   matching. Keep the Unit's type names `FRK_T_CellUnit` and `ST_CellParCfg`
   and its type key `project.moduleType.cell`. Verify the scheduled
   program, owned routines and all operands refer to the new symbols.
2. Change every root-qualified initial `Status.Name` and the read view's
   `RootIdentity` to the new root. The two names occupy the same byte width,
   so the lengths of the decorated strings stay valid.
3. In `FRK_Line_CanonicalText`, change each root span
   `[67, 101, 108, 108]` to `[76, 105, 110, 101]`. Preserve array indexes and
   slice offsets. This updates the paths used by the configuration and
   audit services.
4. In the root owner's publisher, update the same four initial character
   assignments in each root-qualified `AlarmLog.Active[*].SourcePath`,
   `AlarmLog.Ring[*].SourcePath` and `ConfigPersist.LostPath` literal.
   Keep later parts of each path and its length. The starter has seven such
   literals.
5. Verify and lint the imported copy. On Echo, require discovery under
   `Line`, a valid manifest, a successful configuration read and authorized
   Dwell edit. Verify the simulation alarm source is `Line`. The
   `FRK_Line_ConfigAudit` record stores accepted configuration writes by
   capability and revision.

These steps describe the fixed-width example. A different-length rename also
changes StringFamily lengths, text-pool offsets and slice lengths. For a station
under your own names, start from the [copy templates](../Templates/README.md):
their tool does all of that.
