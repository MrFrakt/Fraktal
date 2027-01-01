# Add a module to the Allen-Bradley starter by hand: comparison of starter 0.2.12 and 0.2.14

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.14 (runtime 0.2.10, commit `f41a59150`). One of its 37 pictures would look different and was taken again. This report says why the other 36 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

## What changed

### In the starter

The two `Starter.L5X` files were compared object by object: data types, tags, modules, tasks, the parts of every Add-On Instruction and every program routine, 373 objects in all. Nothing was removed and one type was added. These differ:

| Object | Difference |
|---|---|
| Type `FRK_T_CanonicalLeafTypedCommands8V61S3b` | New: the record of a control module with up to eight commands. No tag of the starter has this type. |
| Type `FRK_T_CanonicalCommandTimingS3bV61` | One new member at its end, `Truncated` (BOOL, read-only). Types that contain it grow by a few bytes. |
| Type `FRK_T_NativeAnnotationSeedV1` | `TypeKey` is replaced by `CatalogSize`. Only the library uses this type. |
| `FRK_ModuleEndV1`, parameters and Logic routine | Three new outputs, `OutputPermit`, `WithdrawOutputs` and `ParentWithdraw`; it also sets `Truncated` when a command has no timing row. |
| `FRK_M_CylinderR9RevL1`, Logic routine | It sets `Truncated` when a command has no timing row. |
| `FRK_NativeRegisterModuleV1`, parameters, local tags and Logic routine | One new output, `ErrorCode`, and the seeds of the new type. |
| Revision note of all 16 Add-On Instructions | Names runtime 0.2.10 instead of 0.2.8. |
| Tag `Cell`, initial values | The nameplate's software version reads `starter-ab-v0.2.14`; the new member starts at 0. |
| Tags `NativeModule1` to `NativeModule3` and `NativeR1PusherEnd`, initial values | They follow the two Add-On Instructions that gained outputs. |
| Tag `FRK_Cell_CanonicalText` | One character of the manifest's text: the last digit of that version. |
| Program `FRK_NativeMailbox`, routine `Main` | One constant, derived from the manifest's text. |

The file is smaller (7,012 KB instead of 7,166 KB), and its export and creation dates differ. Every other routine, tag, type, task and module setting is identical, the whole of the station program `FRK_CellOwner` and the program `FRK_NativeRegistration` among them.

## How the pictures were compared

The comparison is by source. Step 2 was also walked again on the way to the retake and shows the same picture. The text recognised in each picture was searched for the versions, the size of the type, the new and removed names and the changed constant; of these, only the size appears, in step 3. The guide `Starter/HAND_AUTHORING.md`, which this chapter also binds, gained a pointer to the copy templates and no change to these steps. The hand-authored project itself was not built again on 0.2.14.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-hand-authoring-003` | Open the type | Studio shows the size of the type `FRK_T_PusherEm`. It grew from 5448 to 5456 bytes, because its member `Timing` and the one inside `Cylinder` gained `Truncated`. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-hand-authoring-001` | Open your Starter project | The project tree lists the same programs and instructions. The one new type is above the visible part of the list. |
| `ab-hand-authoring-002` | Select the Pusher type | The project tree lists the same programs and instructions. The one new type is above the visible part of the list. |
| `ab-hand-authoring-004` | Name the member and its type | The type editor shows the same member names and types. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-005` | Confirm the row | The type editor shows the same member names and types. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-006` | Open External Access | The type editor shows the same member names and types. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-007` | Make it Read Only | The type editor shows the same member names and types. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-008` | Apply the change | The type editor shows the same member names and types. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-009` | Accept | It shows the project tree only, without the new type. |
| `ab-hand-authoring-010` | Open the controller tags | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-011` | Find Cell.Pusher | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-012` | Open its Status | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-013` | Enter the name | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-014` | Enter the other values | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-015` | Create the sensor instance | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-016` | Create its registrar | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-017` | Create its header revision | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-018` | Create the simulated input | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-019` | Check the four tags | Controller tags and the New Tag dialogs. The names, types and values in view are the same; `Timing`, the nameplate and the tags with changed initial values are not expanded. |
| `ab-hand-authoring-020` | Open the Pusher routine | The Pusher routine is identical in 0.2.14, line numbers included. |
| `ab-hand-authoring-021` | Add the sensor call | The Pusher routine is identical in 0.2.14, line numbers included. |
| `ab-hand-authoring-022` | Open the registration | The registration routine is identical in 0.2.14. It does not use the new output `ErrorCode`. |
| `ab-hand-authoring-023` | Insert stage 6 | The registration routine is identical in 0.2.14. It does not use the new output `ErrorCode`. |
| `ab-hand-authoring-037` | Restart the sensor's registrar | The registration routine is identical in 0.2.14. It does not use the new output `ErrorCode`. |
| `ab-hand-authoring-024` | Open Logic | Studio menus, dialogs and result lines. They do not show the version. |
| `ab-hand-authoring-025` | Verify the controller | Studio menus, dialogs and result lines. They do not show the version. |
| `ab-hand-authoring-026` | Read the result | Studio menus, dialogs and result lines. They do not show the version. |
| `ab-hand-authoring-027` | Save, then export | Studio menus, dialogs and result lines. They do not show the version. |
| `ab-hand-authoring-028` | Export an L5X | Studio menus, dialogs and result lines. They do not show the version. |
| `ab-hand-authoring-029` | Check the export | Studio menus, dialogs and result lines. They do not show the version. |
| `ab-hand-authoring-030` | Download | The download steps name the emulated controller and the project name, which are the same. The elapsed time differs at every download. |
| `ab-hand-authoring-031` | Check the target | The download steps name the emulated controller and the project name, which are the same. The elapsed time differs at every download. |
| `ab-hand-authoring-032` | Return to Remote Run | The download steps name the emulated controller and the project name, which are the same. The elapsed time differs at every download. |
| `ab-hand-authoring-033` | Online | The download steps name the emulated controller and the project name, which are the same. The elapsed time differs at every download. |
| `ab-hand-authoring-034` | Watch the registration | The Watch list shows the registration stage and the sensor's tags. The registration routine and the sensor's instruction logic are identical in 0.2.14. |
| `ab-hand-authoring-035` | Set the simulated input | The Watch list shows the registration stage and the sensor's tags. The registration routine and the sensor's instruction logic are identical in 0.2.14. |
| `ab-hand-authoring-036` | Set it back | The Watch list shows the registration stage and the sensor's tags. The registration routine and the sensor's instruction logic are identical in 0.2.14. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
