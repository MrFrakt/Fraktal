# Register a first user and command the Pusher: comparison of starter 0.2.12 and 0.2.15

The pictures of this chapter were taken with starter 0.2.12 (runtime 0.2.8, commit `b62e75c8c`). The chapter now describes starter 0.2.15 (runtime 0.2.10, commit `45683f360`). Three of its 11 pictures would look different and were taken again. This report says why the other 8 still show what a reader sees. The pictures themselves, and the starter version in their step records, are left as they were taken.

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

The whole chapter was walked again on 1 January 2027 with starter 0.2.15 and the published HMI and gateway 0.2.2. The HMI frames were compared with the old ones pixel by pixel. The three Studio steps gave the same results in a differently sized Watch pane, so they were compared by source and by value. The new frames of the unchanged steps were used for this comparison only and are not published.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `ab-first-user-008` | Open the Pusher | The note "No I/O signals assigned to this module." on the *Manual commands* card was white on light blue. It is now dark and readable. |
| `ab-first-user-009` | Push | The same card, with the same note. |
| `ab-first-user-010` | Retract | The same card, with the same note. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `ab-first-user-001` | Watch the user table | The three tags are identical in 0.2.15. Registering the example PIN again gave Result 1 and Count 1 and cleared the PIN tag. |
| `ab-first-user-002` | Type a PIN | The three tags are identical in 0.2.15. Registering the example PIN again gave Result 1 and Count 1 and cleared the PIN tag. |
| `ab-first-user-003` | Read the result | The three tags are identical in 0.2.15. Registering the example PIN again gave Result 1 and Count 1 and cleared the PIN tag. |
| `ab-first-user-004` | Open the Web HMI | Walked again: the same page. Only the number of good parts differs, which follows how long AUTO ran before. |
| `ab-first-user-005` | Open the Login dialog | Walked again: the same page. Only the number of good parts differs, which follows how long AUTO ran before. |
| `ab-first-user-006` | Enter the user and PIN | Walked again: the same page. The number of good parts and the blinking cursor differ. |
| `ab-first-user-007` | Log in | Walked again: the same page. Only the number of good parts differs, which follows how long AUTO ran before. |
| `ab-first-user-011` | Log out | Walked again: no difference in the page. |

## Limits

The comparison covers the emulated controller this chapter uses. It says nothing about a physical controller or physical I/O.
