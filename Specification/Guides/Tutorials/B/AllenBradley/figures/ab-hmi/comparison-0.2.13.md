# Operate the Allen-Bradley starter with the generic HMI: comparison of starter 0.2.12 and 0.2.13

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.13 (runtime 0.2.9, commit `6dd27624a`). One of its 43 pictures would look different and was taken again. This report says why the other 42 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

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

### In the HMI and gateway

The pictures of 0.2.12 show a build from commit `6d377b6f9`; the new binding is a build from `6dd27624a`. Four differences between them can reach a screen or a log:

- Text on a translucent card is judged against the surface behind it. This made the white note on the *Manual commands* card dark and readable. Only that card is affected in this tutorial.
- A row of the sequence chart whose number has not arrived yet shows `…` instead of `N0`. The row *N0 Start the sequence* is the real step 0 and stays.
- The HMI and the gateway step to version 0.2.0. No page in this tutorial shows it.
- The gateway can check by itself that the PLC answers before it reports ready. This is off for `cip://`, which this tutorial uses.

The rest is the clean-up of old cached files, the TwinCAT connection, installer scripts, documents and tests, which no picture shows.

## How the pictures were compared

35 of the 42 unchanged steps were walked again on 28 December 2026 with starter 0.2.13 and the new HMI and gateway, at the same window sizes, and each new frame was compared with the old one pixel by pixel. They show the same pages; only live values differ, as listed. The other seven were compared by source. The new frames were used for this comparison only and are not published.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-hmi-012` | Read discovery in the gateway | The gateway now publishes 4943 paths instead of 4941: the member `Truncated` of the Pusher and of its Cylinder. Every client also reads two more values on demand (2144 instead of 2142). The step text names the new count. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-hmi-001` | Start a read-only gateway | Walked again: the same command line. Only pixels at the window's edge differ, where the desktop behind it shows through. |
| `ab-hmi-002` | Read its first lines | Walked again: the same log lines. Only the clock offset and the round-trip time differ, as they do at every start. |
| `ab-hmi-003` | Open the Web HMI | Walked again: no difference in the page. |
| `ab-hmi-004` | Keep the appearance | Walked again: no difference in the page. |
| `ab-hmi-005` | Continue | Walked again: no difference in the page. |
| `ab-hmi-006` | Keep the panel access | Walked again: no difference in the page. |
| `ab-hmi-007` | Check the endpoint | Walked again: no difference in the page. |
| `ab-hmi-008` | Find the root Unit | Walked again: no difference in the page. |
| `ab-hmi-009` | Assign Cell | Walked again: no difference in the page. |
| `ab-hmi-010` | See the station | Walked again: no difference in the page. |
| `ab-hmi-011` | Check the three modules | Walked again: no difference in the page. |
| `ab-hmi-013` | Open Pusher | Walked again: no difference in the page. |
| `ab-hmi-014` | Open the mode menu | Walked again: no difference in the page. |
| `ab-hmi-015` | Try a mode change | Walked again: no difference in the page. |
| `ab-hmi-016` | Start the desktop HMI | Compared by source: the desktop HMI has the same pages, and neither the *Manual commands* card nor a sequence chart is in the picture. |
| `ab-hmi-017` | Enter the controller | Compared by source: the desktop HMI has the same pages, and neither the *Manual commands* card nor a sequence chart is in the picture. |
| `ab-hmi-018` | Find Cell | Compared by source: the desktop HMI has the same pages, and neither the *Manual commands* card nor a sequence chart is in the picture. |
| `ab-hmi-019` | Read-only by design | Compared by source: the desktop HMI has the same pages, and neither the *Manual commands* card nor a sequence chart is in the picture. |
| `ab-hmi-020` | Start a write-enabled gateway | Walked again: the same command line. Only pixels at the window's edge differ, where the desktop behind it shows through. |
| `ab-hmi-021` | Check the write root | Walked again: the same log lines. Only the clock offset and the round-trip time differ, as they do at every start. |
| `ab-hmi-022` | Connect the Web HMI again | Walked again: no difference in the page. |
| `ab-hmi-023` | Choose HOME | Walked again: no difference in the page. |
| `ab-hmi-024` | Start HOME | Walked again: no difference in the page. |
| `ab-hmi-025` | Open the mode menu | Walked again: no difference in the page. |
| `ab-hmi-026` | Choose AUTO | Walked again: no difference in the page. |
| `ab-hmi-027` | Start AUTO | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-028` | Watch it cycle | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-029` | Count good parts | Walked again: the same page. The number of good parts and the state dots follow how long AUTO ran. |
| `ab-hmi-030` | Stop gracefully | Walked again: no difference in the page. |
| `ab-hmi-031` | Prepare the fault | Compared by source: a Studio Watch list with three tags that are identical in 0.2.13. The fault was set and cleared again with the first of them, and the cylinder again reported 10102. |
| `ab-hmi-032` | Start AUTO | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-033` | Block the cylinder | Compared by source: a Studio Watch list with three tags that are identical in 0.2.13. The fault was set and cleared again with the first of them, and the cylinder again reported 10102. |
| `ab-hmi-034` | Read the diagnosis | Walked again: the same diagnosis, 10102 on the retract stroke. The faulted row blinks, so its tint depends on the moment. |
| `ab-hmi-035` | Follow it to the source | Walked again: the same diagnosis at the Cylinder, no difference in the page. |
| `ab-hmi-036` | Clear the cause | Compared by source: a Studio Watch list with three tags that are identical in 0.2.13. The fault was set and cleared again with the first of them, and the cylinder again reported 10102. |
| `ab-hmi-037` | Find Operator Reset | Walked again: the same diagnosis, 10102 on the retract stroke. The faulted row blinks, so its tint depends on the moment. |
| `ab-hmi-038` | Reset once | Walked again: no difference in the page. |
| `ab-hmi-039` | Home again | Walked again: no difference in the page. |
| `ab-hmi-040` | Start HOME | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-041` | AUTO again | Walked again: the same page and rows. The step time differs, and the state dots of Pusher and Cylinder follow the moment of the picture. |
| `ab-hmi-042` | Count again | Walked again: the same page. The number of good parts and the state dots follow how long AUTO ran. |
| `ab-hmi-043` | Stop and leave it idle | Walked again: no difference in the page. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
