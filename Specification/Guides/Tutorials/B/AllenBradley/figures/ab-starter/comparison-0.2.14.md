# Build and run the Allen-Bradley starter: comparison of starter 0.2.12 and 0.2.14

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.14 (runtime 0.2.10, commit `f41a59150`). Two of its 37 pictures would look different and were taken again. This report says why the other 35 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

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

Starter 0.2.14 was imported, downloaded to the same emulated controller and run on 31 December 2026, with 0 errors and 0 warnings each time. Steps 1, 3 and 5 were compared with the old pictures pixel by pixel on the way; the others were compared by source. The text recognised in each picture was searched for the versions, the file size, the new and removed names and the changed constant; only the file size appears, in steps 2 and 4.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-starter-002` | Choose Starter.L5X | The file dialog shows the size and date of `Starter.L5X`. The file of 0.2.14 has 7,012 KB instead of 7,166 KB. |
| `ab-starter-004` | Import | The same file dialog is behind the import window. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-starter-001` | Open the File menu | Walked again: the same menu and the same dialog. |
| `ab-starter-003` | Name the new project | Walked again: the same menu and the same dialog. |
| `ab-starter-005` | Read the import result | Walked again: the same import messages and the same programs. Only the folder *Data Types* was open in the new frame, which depends on the last use of Studio. |
| `ab-starter-006` | Open the controller properties | Controller and task settings are identical in both files. |
| `ab-starter-007` | Check the controller | Controller and task settings are identical in both files. |
| `ab-starter-008` | Open the task properties | Controller and task settings are identical in both files. |
| `ab-starter-009` | Check the task period | Controller and task settings are identical in both files. |
| `ab-starter-010` | Check the program order | Controller and task settings are identical in both files. |
| `ab-starter-011` | Open the owner program | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-012` | Read Main | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-013` | Find the Unit call | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-014` | Open Pusher | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-015` | Find the command dispatch | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-016` | Follow the extend and dwell steps | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-017` | Follow the retract and completion | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. Its call of `FRK_ModuleEndV1` does not use the new outputs. |
| `ab-starter-018` | Find the library Add-On Instructions | It shows the names of the 16 Add-On Instructions, which are the same. Their parameters, revision notes and code are not open. |
| `ab-starter-019` | Find the published root | It shows the types and access of controller tags, which are the same. `Cell` is not expanded, and the changed initial values are not in this view. |
| `ab-starter-020` | Verify the controller | The menu is the same, and Verify on 0.2.14 also reports 0 errors and 0 warnings. |
| `ab-starter-021` | Read the verify result | The menu is the same, and Verify on 0.2.14 also reports 0 errors and 0 warnings. |
| `ab-starter-022` | Open the Network Browser | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-023` | Find the Echo driver | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-024` | Open the Echo controller | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-025` | Select the controller | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-026` | Open its device properties | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-027` | Check its identity | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-028` | Set the project path | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-029` | Check the download target | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-030` | Download | The download of 0.2.14 also ends with 0 errors and 0 warnings. The elapsed time differs at every download. |
| `ab-starter-031` | Return to Run | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-032` | Open the Watch pane | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-033` | Pin the Watch pane | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-034` | Enter the watch entries | The eight entries exist unchanged in 0.2.14. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-035` | Read the eight values | The eight entries exist unchanged in 0.2.14. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-036` | Go offline | The eight entries exist unchanged in 0.2.14. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-037` | Leave the controller running | The eight entries exist unchanged in 0.2.14. None of them is the software version or a new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
