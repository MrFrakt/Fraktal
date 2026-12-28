# Build and run the Allen-Bradley starter: comparison of starter 0.2.12 and 0.2.13

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.13 (runtime 0.2.9, commit `6dd27624a`). None of its 37 pictures would look different. This report says why the 37 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

## What changed

### In the starter

The two `Starter.L5X` files were compared object by object: data types, tags, modules, tasks, the parts of every Add-On Instruction and every program routine, 373 objects in all. No object was added or removed. These differ:

| Object | Difference |
|---|---|
| Type `FRK_T_CanonicalCommandTimingS3bV61` | One new member at its end, `Truncated` (BOOL, read-only). Types that contain it grow by a few bytes. |
| `FRK_ModuleEndV1` and `FRK_M_CylinderR9RevL1`, Logic routine | Both set `Truncated` when a command has no timing row. |
| Revision note of all 16 Add-On Instructions | Names runtime 0.2.9 instead of 0.2.8. |
| Tag `Cell`, initial values | The nameplate's software version reads `starter-ab-v0.2.13`; the new member starts at 0. |
| Tag `FRK_Cell_CanonicalText` | One character of the manifest's text: the last digit of that version. |
| Program `FRK_NativeMailbox`, routine `Main` | One constant, derived from the manifest's text. |

The file's export and creation dates differ too. Every other routine, tag, type, task and module setting is identical, the whole of the station program `FRK_CellOwner` and the program `FRK_NativeRegistration` among them.

## How the pictures were compared

The comparison is by source. Starter 0.2.13 was also imported, downloaded to the same emulated controller and run on 28 December 2026: the import, the Download dialog, the result and Run mode were as this chapter describes, with 0 errors and 0 warnings. Those screens were read on the way to the retakes of the other chapters and not kept as pictures. The text recognised in each picture was searched for the versions, the new member and the changed constant; none of them appears.

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-starter-001` | Open the File menu | Studio menus and file dialogs. The file and project names are the same in 0.2.13. |
| `ab-starter-002` | Choose Starter.L5X | Studio menus and file dialogs. The file and project names are the same in 0.2.13. |
| `ab-starter-003` | Name the new project | Studio menus and file dialogs. The file and project names are the same in 0.2.13. |
| `ab-starter-004` | Import | The import messages and the project tree are the same: no program, instruction or type was added, removed or renamed. |
| `ab-starter-005` | Read the import result | The import messages and the project tree are the same: no program, instruction or type was added, removed or renamed. |
| `ab-starter-006` | Open the controller properties | Controller and task settings are identical in both files. |
| `ab-starter-007` | Check the controller | Controller and task settings are identical in both files. |
| `ab-starter-008` | Open the task properties | Controller and task settings are identical in both files. |
| `ab-starter-009` | Check the task period | Controller and task settings are identical in both files. |
| `ab-starter-010` | Check the program order | Controller and task settings are identical in both files. |
| `ab-starter-011` | Open the owner program | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-012` | Read Main | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-013` | Find the Unit call | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-014` | Open Pusher | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-015` | Find the command dispatch | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-016` | Follow the extend and dwell steps | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-017` | Follow the retract and completion | It shows the program `FRK_CellOwner`, whose routines are identical, line numbers included. |
| `ab-starter-018` | Find the library Add-On Instructions | It shows the names of the 16 Add-On Instructions, which are the same. Their revision notes and code are not open. |
| `ab-starter-019` | Find the published root | It shows the types and access of controller tags, which are the same. `Cell` is not expanded, and the changed initial values are not in this view. |
| `ab-starter-020` | Verify the controller | The menu is the same, and Verify on 0.2.13 also reports 0 errors and 0 warnings. |
| `ab-starter-021` | Read the verify result | The menu is the same, and Verify on 0.2.13 also reports 0 errors and 0 warnings. |
| `ab-starter-022` | Open the Network Browser | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-023` | Find the Echo driver | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-024` | Open the Echo controller | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-025` | Select the controller | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-026` | Open its device properties | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-027` | Check its identity | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-028` | Set the project path | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-029` | Check the download target | Studio menus and network dialogs. They show the emulated controller and its path, not the starter's contents. |
| `ab-starter-030` | Download | The download of 0.2.13 also ends with 0 errors and 0 warnings. The elapsed time differs at every download. |
| `ab-starter-031` | Return to Run | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-032` | Open the Watch pane | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-033` | Pin the Watch pane | Run mode and the empty Watch pane do not depend on the version. |
| `ab-starter-034` | Enter the watch entries | The eight entries exist unchanged in 0.2.13. None of them is the software version or the new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-035` | Read the eight values | The eight entries exist unchanged in 0.2.13. None of them is the software version or the new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-036` | Go offline | The eight entries exist unchanged in 0.2.13. None of them is the software version or the new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |
| `ab-starter-037` | Leave the controller running | The eight entries exist unchanged in 0.2.13. None of them is the software version or the new member, and `Cell.Nameplate.SerialNumber` is still SN-0001. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
