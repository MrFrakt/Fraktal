# Operate the Allen-Bradley starter with the generic HMI: comparison of starter 0.2.12 and 0.2.15

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.15 (runtime 0.2.10, commit `45683f360`). Three of its 43 pictures would look different and were taken again. This report says why the other 40 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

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

### In the HMI and gateway

The pictures of 0.2.12 show a build from commit `6d377b6f9`; the new ones come from the published HMI 0.2.2, built from `833655cde`. These differences between them can reach a screen or a log:

- The first-run wizard offers the languages that have texts, English and Spanish, instead of nine. This changes the first page of the wizard only.
- Text on a translucent card is judged against the surface behind it. This made the white note on the *Manual commands* card dark and readable. Only that card is affected in this tutorial.
- The Web HMI carries a small font for symbols such as arrows, so it needs no internet. In the endpoint field of the wizard the text sits two pixels lower.
- A row of the sequence chart whose number has not arrived yet shows `…` instead of `N0`. The row *N0 Start the sequence* is the real step 0 and stays.
- The HMI and the gateway step to version 0.2.2. No page in this tutorial shows it.
- Every sentence on the screens now has a Spanish text. The English pages of this tutorial read the same.
- The browser HMI can record field notes as MP4 video. This tutorial does not use it.
- The gateway can check by itself that the PLC answers before it reports ready. This is off for `cip://`, which this tutorial uses.

The rest is Spanish texts, the clean-up of old cached files, the TwinCAT connection, a Linux container, installer scripts, documents and tests, which no picture shows.

## How the pictures were compared

37 of the 40 unchanged steps were walked again on 1 January 2027 with starter 0.2.15 and the published HMI and gateway 0.2.2, the desktop HMI included, at the same window sizes, and each new frame was compared with the old one pixel by pixel. They show the same pages; only live values differ, as listed. The other three are Studio steps, compared by source and by value. The new frames of unchanged steps were used for this comparison only and are not published.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-hmi-003` | Open the Web HMI | The wizard offers two languages, English and Spanish, instead of nine, so the page is shorter. The frames around the language and the button moved with them. |
| `ab-hmi-012` | Read discovery in the gateway | The gateway publishes 4943 paths instead of 4941: the member `Truncated` of the Pusher and of its Cylinder. Every client also reads two more values on demand (2144 instead of 2142). The new tags of 0.2.15 are internal and add no path. |
| `ab-hmi-016` | Start the desktop HMI | The desktop HMI opens the same wizard page with two languages. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-hmi-001` | Start a read-only gateway | Walked again: the same command line. Only pixels at the window's edge differ, where the desktop behind it shows through. |
| `ab-hmi-002` | Read its first lines | Walked again: the same log lines. Only the clock offset and the round-trip time differ, as they do at every start. |
| `ab-hmi-004` | Keep the appearance | Walked again: no difference in the page. |
| `ab-hmi-005` | Continue | Walked again: no difference in the page. |
| `ab-hmi-006` | Keep the panel access | Walked again: no difference in the page. |
| `ab-hmi-007` | Check the endpoint | Walked again: the same page and the same endpoint. The text in the field sits two pixels lower. |
| `ab-hmi-008` | Find the root Unit | Walked again: no difference in the page. |
| `ab-hmi-009` | Assign Cell | Walked again: no difference in the page. |
| `ab-hmi-010` | See the station | Walked again: no difference in the page. |
| `ab-hmi-011` | Check the three modules | Walked again: no difference in the page. |
| `ab-hmi-013` | Open Pusher | Walked again: no difference in the page. |
| `ab-hmi-014` | Open the mode menu | Walked again: no difference in the page. |
| `ab-hmi-015` | Try a mode change | Walked again: no difference in the page. |
| `ab-hmi-017` | Enter the controller | Walked again: the same page and the same endpoint. Only the blinking cursor differs. |
| `ab-hmi-018` | Find Cell | Walked again: no difference in the page. |
| `ab-hmi-019` | Read-only by design | Walked again: no difference in the page. |
| `ab-hmi-020` | Start a write-enabled gateway | Walked again: the same command line. Only pixels at the window's edge differ, where the desktop behind it shows through. |
| `ab-hmi-021` | Check the write root | Walked again: the same log lines. Only the clock offset and the round-trip time differ, as they do at every start. |
| `ab-hmi-022` | Connect the Web HMI again | Walked again: no difference in the page. |
| `ab-hmi-023` | Choose HOME | Walked again: no difference in the page. |
| `ab-hmi-024` | Start HOME | Walked again: no difference in the page. |
| `ab-hmi-025` | Open the mode menu | Walked again: no difference in the page. |
| `ab-hmi-026` | Choose AUTO | Walked again: no difference in the page. |
| `ab-hmi-027` | Start AUTO | Walked again: no difference in the page. |
| `ab-hmi-028` | Watch it cycle | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-029` | Count good parts | Walked again: the same page. The number of good parts follows how long AUTO ran. |
| `ab-hmi-030` | Stop gracefully | Walked again: no difference in the page. |
| `ab-hmi-031` | Prepare the fault | Compared by source: a Studio Watch list with three tags that are identical in 0.2.15. The fault was set and cleared again with the first of them, and the cylinder again reported 10102. |
| `ab-hmi-032` | Start AUTO | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-033` | Block the cylinder | Compared by source: a Studio Watch list with three tags that are identical in 0.2.15. The fault was set and cleared again with the first of them, and the cylinder again reported 10102. |
| `ab-hmi-034` | Read the diagnosis | Walked again: the same diagnosis, 10102 on the retract stroke. The faulted row blinks, so its tint depends on the moment. |
| `ab-hmi-035` | Follow it to the source | Walked again: the same diagnosis at the Cylinder, no difference in the page. |
| `ab-hmi-036` | Clear the cause | Compared by source: a Studio Watch list with three tags that are identical in 0.2.15. The fault was set and cleared again with the first of them, and the cylinder again reported 10102. |
| `ab-hmi-037` | Find Operator Reset | Walked again: the same diagnosis, 10102 on the retract stroke. The faulted row blinks, so its tint depends on the moment. |
| `ab-hmi-038` | Reset once | Walked again: no difference in the page. |
| `ab-hmi-039` | Home again | Walked again: no difference in the page. |
| `ab-hmi-040` | Start HOME | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-041` | AUTO again | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-042` | Count again | Walked again: the same page. The number of good parts follows how long AUTO ran. |
| `ab-hmi-043` | Stop and leave it idle | Walked again: no difference in the page. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
