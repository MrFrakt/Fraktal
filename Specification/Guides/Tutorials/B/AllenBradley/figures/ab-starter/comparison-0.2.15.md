# Build and run the Allen-Bradley starter: comparison of starter 0.2.12 and 0.2.15

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.15 (runtime 0.2.10, commit `45683f360`). Five of its 37 pictures would look different and were taken again. This report says why the other 32 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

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

Starter 0.2.15 was imported, downloaded to the same emulated controller and run on 1 January 2027, with 0 errors and 0 warnings each time. Steps 1, 3, 5 and 19 were walked again on the way, and steps 1, 3 and 5 were compared with the old pictures pixel by pixel; the others were compared by source.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-starter-002` | Choose Starter.L5X | The file dialog shows the size and date of `Starter.L5X`. The file of 0.2.15 has 7,014 KB instead of 7,166 KB. |
| `ab-starter-004` | Import | The same file dialog is behind the import window. |
| `ab-starter-012` | Read Main | Lines 10 to 12 of `Main` are new, so the simulation inputs start at line 13 and the sensor choice at line 22. The text of the step follows. |
| `ab-starter-013` | Find the Unit call | Every line moved down by three; the manual commands follow from line 38. The text of the step follows. |
| `ab-starter-014` | Open Pusher | Line 3 of `Pusher` ends with `FRK_TaskPeriodMs` instead of 10. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-starter-001` | Open the File menu | Walked again: the same menu and the same dialog. |
| `ab-starter-003` | Name the new project | Walked again: the same menu and the same dialog. |
| `ab-starter-005` | Read the import result | Walked again: the same import messages and the same programs. Which folders of the tree are open depends on the last use of Studio. |
| `ab-starter-006` | Open the controller properties | Controller and task settings are identical in both files. |
| `ab-starter-007` | Check the controller | Controller and task settings are identical in both files. |
| `ab-starter-008` | Open the task properties | Controller and task settings are identical in both files. |
| `ab-starter-009` | Check the task period | Controller and task settings are identical in both files. |
| `ab-starter-010` | Check the program order | Controller and task settings are identical in both files. |
| `ab-starter-011` | Open the owner program | It shows the list of the routines of `FRK_CellOwner`, which is the same. |
| `ab-starter-015` | Find the command dispatch | It shows later lines of `Pusher`. They are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-016` | Follow the extend and dwell steps | It shows later lines of `Pusher`. They are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-017` | Follow the retract and completion | It shows later lines of `Pusher`. They are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-018` | Find the library Add-On Instructions | It shows the names of the 16 Add-On Instructions, which are the same. Their parameters, revision notes and code are not open. |
| `ab-starter-019` | Find the published root | Walked again: the same types and access. The three new tags are further down the list, out of view. |
| `ab-starter-020` | Verify the controller | The menu is the same, and Verify on 0.2.15 also reports 0 errors and 0 warnings. |
| `ab-starter-021` | Read the verify result | The menu is the same, and Verify on 0.2.15 also reports 0 errors and 0 warnings. |
| `ab-starter-022` | Open the Network Browser | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-023` | Find the Echo driver | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-024` | Open the Echo controller | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-025` | Select the controller | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-026` | Open its device properties | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-027` | Check its identity | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-028` | Set the project path | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-029` | Check the download target | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-030` | Download | The download of 0.2.15 also ends with 0 errors and 0 warnings. The elapsed time differs at every download. |
| `ab-starter-031` | Return to Run | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-032` | Open the Watch pane | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-033` | Pin the Watch pane | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-034` | Enter the watch entries | The eight entries exist unchanged in 0.2.15. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-035` | Read the eight values | The eight entries exist unchanged in 0.2.15. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-036` | Go offline | The eight entries exist unchanged in 0.2.15. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-037` | Leave the controller running | The eight entries exist unchanged in 0.2.15. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
