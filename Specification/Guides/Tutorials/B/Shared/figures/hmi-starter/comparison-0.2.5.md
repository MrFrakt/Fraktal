# Operate the starter with the generic HMI: comparison of starter 0.2.4 and 0.2.5

The pictures of this chapter were taken with starter 0.2.4 (commit `dbfc467f3`). The chapter now describes starter 0.2.5. 28 of its 54 pictures would look different and were taken again. This report says why the other 26 still show what a reader sees. Those pictures, and the starter version in their records, are left as they were taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate text in `MAIN` reads `starter-tc3-v0.2.5`. The project names Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. No other line of the starter's code changed. |
| Library Fraktal_Core 0.29.0.0 to 0.29.1.0 | `FB_ModuleBase` and `FB_CompositeModuleBase` take over recipe loading and manual commands that each module repeated before. Two TCP device modules follow; the starter does not use them. |
| Library Fraktal_Modules 0.18.6.0 to 0.18.7.0 | The modules use those shared services. The starter uses only `FB_CylinderCM`; its two commands and its timing did not change. |
| HMI 0.2.0 to 0.2.1 | The language page lists only languages that have texts, English and Spanish here. More Spanish texts. One English help text, on a settings page, got a second sentence. Three English texts that nothing used were removed. A symbol font is used in the browser; the Windows HMI names it only as a fallback, on the sequence chart. |

## How the pictures were compared

The chapter was walked again on 1 January 2027 with starter 0.2.5 and the released HMI 0.2.1-alpha, on a local usermode runtime. Pages that looked the same keep their old picture. The steps done in XAE were compared by source only: in the new walk the PIN and the blocked feedback were written another way.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `hmi-starter-001` | Start the generic HMI | The language page lists English and Spanish only. |
| `hmi-starter-005` | Inspect the root Unit | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-006` | Expand the EM | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-007` | Expand the CM leaf | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-011a` | Return to Cell | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-012` | Open the mode menu | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-012a` | Select HOME | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-013` | Start HOME | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-014` | Observe HOME completion | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-015` | Open the mode menu | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-015a` | Select AUTO | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-016` | Start AUTO | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-018` | Observe ten completed cycles | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-019` | Request graceful Stop | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-020` | Verify graceful completion | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-021` | Resume AUTO for the fault exercise | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-024` | Inspect the first-out fault | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-027` | Reset once | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-028` | Open the mode menu for recovery | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-028a` | Select recovery HOME | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-029` | Start recovery HOME | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-030` | Observe recovery HOME completion | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-031` | Open the mode menu | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-031a` | Select recovery AUTO | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-032` | Restart AUTO | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-033` | Verify a recovered cycle | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-034` | Stop before cleanup | The nameplate shows `starter-tc3-v0.2.5`. |
| `hmi-starter-035` | Verify graceful stop | The nameplate shows `starter-tc3-v0.2.5`. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `hmi-starter-001a` | Keep the default theme | Walked again: no visible difference. |
| `hmi-starter-001b` | Continue past appearance | Walked again: no visible difference. |
| `hmi-starter-001c` | Keep the access defaults | Walked again: no visible difference. |
| `hmi-starter-002` | Choose the ADS transport | Walked again: no visible difference. |
| `hmi-starter-003` | Enter the isolated endpoint | Walked again: no visible difference. |
| `hmi-starter-004` | Connect to the starter | Walked again: no visible difference. |
| `hmi-starter-004a` | Assign Cell to this HMI | Walked again: no visible difference. |
| `hmi-starter-004b` | See the plant before login | Walked again: no visible difference. |
| `hmi-starter-004c` | Open the commissioning variables | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-004d` | Prepare an operator PIN | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-004e` | Register the operator | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-004f` | Open the login dialog | Walked again: no visible difference. |
| `hmi-starter-004g` | Enter the operator credentials | Walked again: no visible difference. |
| `hmi-starter-004h` | Log in as operator | Walked again: no visible difference. |
| `hmi-starter-008` | Open the Pusher manual card | Walked again: no visible difference. |
| `hmi-starter-009` | Run a manual PUSH | Walked again: no visible difference. |
| `hmi-starter-010` | Observe manual completion | Walked again: no visible difference. |
| `hmi-starter-011` | Run a manual RETRACT | Walked again: no visible difference. |
| `hmi-starter-017` | Open the sequence chart | Walked again: no visible difference. |
| `hmi-starter-022` | Watch the extending stroke | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-023` | Prepare the feedback block | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-023a` | Withhold simulated feedback | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-025` | Inspect the faulted chart row | Walked again: no visible difference. |
| `hmi-starter-026` | Prepare the feedback restore | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-026a` | Restore simulated feedback | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |
| `hmi-starter-036` | Stop the isolated PLC | Compared by source: XAE shows variables of `MAIN` or `GVL_StarterCommissioning`, and neither their names nor the code lines in view changed. |

## Source change after the new pictures

The new pictures were taken with HMI 0.2.1-alpha, built from commit `85b9019e9`. The chapter is now bound to commit `1ad26dcc5`. Between the two, nine files of the chapter's list changed. None of these changes is in HMI 0.2.1-alpha.

| Files | Change | Why no picture changes |
|---|---|---|
| `camera_capture_screen.dart`, `capture_scratch_stub.dart` | The camera of the field notes: MP4 video in a browser, memory released after a capture, two messages with Spanish text. | The chapter never opens the field notes. |
| `app_theme.dart`, `custom_module_tabs.dart`, `fieldbus_tree.dart`, `module_io_signals.dart` | A browser build brings its own fixed-width font. | The Windows HMI uses the same font as before. |
| `language_settings.dart`, `localization_controller.dart` | An imported language is shown as chosen and its box is locked. Removing the active language's texts switches to another language. | The chapter imports no language. |
| `default_catalogs.dart` | Three new texts in English and Spanish: two for the camera, one for a Siemens startup event. | No step shows them. |

The TwinCAT library changed as well: it now handles a manual command in the first scan correctly in every hook. The cylinder already checked its command again before it moved, so steps 009 and 011 end as shown. No new HMI was built for this report; the reasons come from the source. All 54 pictures stay.

## Limits

Nothing was compared on a physical controller. The pictures come from a development PC with a local usermode runtime and a simulated cylinder.
