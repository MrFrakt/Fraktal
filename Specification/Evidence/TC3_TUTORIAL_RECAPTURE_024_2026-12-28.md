# TwinCAT tutorial recapture at starter-tc3-v0.2.4, 2026-12-28 UTC

All pictures of the four TwinCAT tutorial chapters were retaken for starter 0.2.4.

| Chapter | Pictures | Chapter check |
|---|---:|---|
| `tc3-starter` | 71 | 0 errors |
| `tc3-rename` | 28 | 0 errors |
| `tc3-languages` | 8 | 0 errors |
| `hmi-starter` | 54 | 0 errors |

- **Source.** `dbfc467f3aaa0bdf2efae844a655bb7ec415ca75`: starter-tc3-v0.2.4, Core 0.29.0.0,
  Modules 0.18.6.0. The HMI is a Windows release build of the same commit. The check was
  repeated on `97aededdd`; every pinned source input is unchanged there.
- **Target.** The local TwinCAT usermode runtime, port 851, simulated I/O only. The activation
  dialog showed project Starter, target `<Local>` and Autostart off. The download did not update
  the boot application. The build finished with 2 succeeded, 0 failed. Afterwards the PLC was
  stopped and the runtime returned to Config mode.
- **Host.** The host of `TC3_CAPTURE_HOST_QUALIFICATION_2026-12-08.md`. The first 96 pictures
  were taken on a 3440x1440 display and the last 65 on the 1920x1200 laptop display. For those
  65 the owner approved switching the Windows app theme to light; it is dark again.
- **Redaction.** The AMS Net ID is covered in `tc3-starter-035`, `tc3-starter-037` and
  `hmi-starter-003`. The File Explorer navigation pane is covered in the frames that show it.
- **Short states.** `hmi-starter` 009, 011, 013, 016, 019, 020, 022, 029, 034 and 035 come
  from rapid capture sequences, because the state lasts less than a second.
- **Fault exercise.** The missing-feedback write must land in the extending stroke for the fault
  to read "Cylinder not extended." Two attempts landed in the retracting stroke and reported
  "Cylinder not retracted." Those frames were discarded and the run was repeated.
- **Changed highlights.** Boxes moved with the layout or a later state in the frame:
  `tc3-starter` 018, 020, 026c, 026d, 026g, 027a, 030, 034a, 034, 038, 041, 044; `tc3-rename`
  010, 012, 013, 021, 023, 026; `tc3-languages` 001, 002, 003, 005, 008; `hmi-starter` 004a,
  018, 021, 033, 036.

Open: no picture has a human approval yet, so the four manifests are `status: draft`.

## Addendum, 2026-12-28: approval

The owner (MrFrakt) approved all 161 pictures on 2026-12-28 at 06:45 UTC, after a review page
showing each one with its step text. Each capture record now carries that approval, bound to the
image hash, and the four manifests are `status: release`. The text above is unchanged.
