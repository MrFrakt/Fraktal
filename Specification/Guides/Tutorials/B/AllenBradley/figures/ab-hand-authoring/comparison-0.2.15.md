# Add a module to the Allen-Bradley starter by hand: comparison of starter 0.2.12 and 0.2.15

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.15 (runtime 0.2.10, commit `45683f360`). Fourteen of its 37 pictures would look different and were taken again. This report says why the other 23 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

## What changed

### In the starter

The two `Starter.L5X` files were compared object by object: data types, tags, modules, tasks, the parts of every Add-On Instruction and every program routine, 373 objects in 0.2.12 and 377 in 0.2.15. Nothing was removed; one type and three tags were added. These differ:

| Object | Difference |
|---|---|
| Tags `FRK_TaskPeriodUs` and `FRK_TaskPeriodMs` | New: the period of `MainTask`, read from the task itself. |
| Program `FRK_NativeRegistration`, routine `Main` | Seven new lines at the top read the period. The registration calls take `FRK_TaskPeriodUs` instead of the number 10000, and the call for the root is now two lines long. The stages are the same. |
| Program `FRK_CellOwner`, routine `Main` | Three new lines, 10 to 12, give the period to the Unit and the cylinder. Every later line moves down by three. |
| Program `FRK_CellOwner`, routine `Pusher` | Line 3 ends with `FRK_TaskPeriodMs` instead of 10. The other 152 lines are identical, with the same numbers. |
| Program `FRK_CellOwner`, routines `FRK_CellAutoLd` and `FRK_Cell_SequenceMarkStep` | The step time counts with the period instead of 10. The ladder routine has one more rung and uses the new tag `FRK_Cell_LdScanCap`. No picture shows these two routines. |
| Type `FRK_T_CanonicalLeafTypedCommands8V61S3b` | New: the record of a control module with up to eight commands. No tag of the starter has this type. |
| Type `FRK_T_CanonicalCommandTimingS3bV61` | One new member at its end, `Truncated` (BOOL, read-only). Types that contain it grow by a few bytes. |
| Type `FRK_T_NativeAnnotationSeedV1` | `TypeKey` is replaced by `CatalogSize`. Only the library uses this type. |
| `FRK_ModuleEndV1`, parameters and Logic routine | Three new outputs, `OutputPermit`, `WithdrawOutputs` and `ParentWithdraw`; it also sets `Truncated` when a command has no timing row. |
| `FRK_M_CylinderR9RevL1`, Logic routine | It sets `Truncated` when a command has no timing row. |
| `FRK_NativeRegisterModuleV1`, parameters, local tags and Logic routine | One new output, `ErrorCode`, and the seeds of the new type. |
| Revision note of all 16 Add-On Instructions | Names runtime 0.2.10 instead of 0.2.8. |
| Tag `Cell`, initial values | The nameplate's software version reads `starter-ab-v0.2.15`; the new member starts at 0. |
| Tags `NativeModule1` to `NativeModule3` and `NativeR1PusherEnd`, initial values | They follow the two Add-On Instructions that gained outputs. |
| Tag `FRK_Cell_CanonicalText` | One character of the manifest's text: the last digit of that version. |
| Program `FRK_NativeMailbox`, routine `Main` | One constant, derived from the manifest's text. |

The file is smaller (7,014 KB instead of 7,166 KB), and its export and creation dates differ. Every other routine, tag, type and module setting is identical, and so is the task: `MainTask` still runs every 10 ms, so every time in this tutorial is the same.

## How the pictures were compared

The whole chapter was built again by hand on 1 January 2027, from the starter 0.2.15 to the download on the same emulated controller. Verify and the export reported 0 errors and 0 warnings, the native lint exited 0 and listed the four modules, registration reached stage 8 without an error, and the sensor followed its simulated input. Steps 2 to 21 were compared with the old pictures pixel by pixel. The guide `Starter/HAND_AUTHORING.md`, which this chapter also binds, gained a pointer to the copy templates and uses `FRK_TaskPeriodUs` in the registration call.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-hand-authoring-003` | Open the type | Studio shows the size of the type `FRK_T_PusherEm`. It grew from 5448 to 5456 bytes, because its member `Timing` and the one inside `Cylinder` gained `Truncated`. |
| `ab-hand-authoring-022` | Open the registration | The picture shows the registration routine, which now reads the task period at the top and uses it in the calls. |
| `ab-hand-authoring-023` | Insert stage 6 | The call of the new stage ends with `FRK_TaskPeriodUs` instead of 10000. The step now also lists the lines to type. |
| `ab-hand-authoring-037` | Restart the sensor's registrar | The picture shows the registration routine, which now reads the task period at the top and uses it in the calls. |
| `ab-hand-authoring-024` | Open Logic | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-025` | Verify the controller | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-026` | Read the result | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-027` | Save, then export | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-028` | Export an L5X | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-029` | Check the export | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-030` | Download | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-031` | Check the target | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-032` | Return to Remote Run | The registration routine is open behind the menu, dialog or result of this step. |
| `ab-hand-authoring-033` | Online | The registration routine is open behind the menu, dialog or result of this step. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-hand-authoring-001` | Open your Starter project | The project tree lists the same programs and instructions. The one new type is above the visible part of the list. |
| `ab-hand-authoring-002` | Select the Pusher type | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-004` | Name the member and its type | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-005` | Confirm the row | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-006` | Open External Access | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-007` | Make it Read Only | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-008` | Apply the change | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-009` | Accept | Walked again: no difference in the editor or the tree. While a change is not applied, Studio shows `??` as the size, so no number is in the picture. |
| `ab-hand-authoring-010` | Open the controller tags | Walked again: the same tags, types and values. A different folder of the project tree was open. |
| `ab-hand-authoring-011` | Find Cell.Pusher | Walked again: the same tags, types and values. A different folder of the project tree was open. |
| `ab-hand-authoring-012` | Open its Status | Walked again: the same tags, types and values. A different folder of the project tree was open. |
| `ab-hand-authoring-013` | Enter the name | Walked again: the same dialogs and entries. At most the blinking cursor differs. |
| `ab-hand-authoring-014` | Enter the other values | Walked again: the same dialogs and entries. At most the blinking cursor differs. |
| `ab-hand-authoring-015` | Create the sensor instance | Walked again: the same dialogs and entries. At most the blinking cursor differs. |
| `ab-hand-authoring-016` | Create its registrar | Walked again: the same dialogs and entries. At most the blinking cursor differs. |
| `ab-hand-authoring-017` | Create its header revision | Walked again: the same dialogs and entries. At most the blinking cursor differs. |
| `ab-hand-authoring-018` | Create the simulated input | Walked again: the same dialogs and entries. At most the blinking cursor differs. |
| `ab-hand-authoring-019` | Check the four tags | Walked again: the four new tags are at the end of the list as before. `FRK_TaskPeriodUs` and the other new tags of 0.2.15 are further up, out of view. |
| `ab-hand-authoring-020` | Open the Pusher routine | Walked again: the same lines with the same numbers. The one changed line of this routine is line 3, out of view. |
| `ab-hand-authoring-021` | Add the sensor call | Walked again: the same lines with the same numbers. The one changed line of this routine is line 3, out of view. |
| `ab-hand-authoring-034` | Watch the registration | Walked again with the same five tags in a differently sized Watch pane, so they were compared by value: stage 8, no error, and the value follows the input from 0 to 1 and back with quality 1. |
| `ab-hand-authoring-035` | Set the simulated input | Walked again with the same five tags in a differently sized Watch pane, so they were compared by value: stage 8, no error, and the value follows the input from 0 to 1 and back with quality 1. |
| `ab-hand-authoring-036` | Set it back | Walked again with the same five tags in a differently sized Watch pane, so they were compared by value: stage 8, no error, and the value follows the input from 0 to 1 and back with quality 1. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
