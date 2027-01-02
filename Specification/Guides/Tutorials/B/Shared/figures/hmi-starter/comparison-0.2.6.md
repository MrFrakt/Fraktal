# Operate the starter with the generic HMI: comparison with starter 0.2.6

The kept pictures were taken with starter 0.2.4 (commit `dbfc467f3`) and, for `hmi-starter-001`, with starter 0.2.5 and HMI 0.2.1-alpha (commit `85b9019e9`). The chapter now describes starter 0.2.6 (commit `2999c8b48`). 27 of its 54 pictures would look different and were taken again. This report says why the other 27 still show what a reader sees. Those pictures, and the versions in their records, are left as they were taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate text in `MAIN` reads `starter-tc3-v0.2.6`. The project names Fraktal_Core 0.29.2.0 and Fraktal_Modules 0.18.8.0, and its own project version is 0.2.6.0. No other line of the starter's code changed. |
| Library Fraktal_Core, 0.29.0.0 to 0.29.2.0 | `FB_ModuleBase` and `FB_CompositeModuleBase` take over recipe loading and manual commands that each module repeated before. A manual command is copied before the hooks run, and a refused recipe is reported after an earlier fault too. TCP device modules were added; the starter does not use them. 0.29.2.0 is a new number for the corrections made after 0.29.1.0. |
| Library Fraktal_Modules, 0.18.6.0 to 0.18.8.0 | The modules use those shared services. A cylinder or separator command before `Setup` is refused. An analog output without its hardware connection refuses the command. The starter uses only `FB_CylinderCM`, and `MAIN` calls its `Setup` first; its two commands and its timing did not change. |
| TwinCAT | The new pictures were taken with TwinCAT XAE and runtime 3.1.4026.29. The kept pictures show 3.1.4026.24. Two differences are visible in XAE: the toolbar names the build, 4026.29 or 4026.24, and 4026.29 on this PC does not show the `Visualization` menu. No step uses that menu or asks the reader to look at the build. The capture profile keeps its name, `tc3-4026.24-x64-ads`, because the kept records carry it. |
| HMI, source `dbfc467f3` to 0.2.2 | The language page lists only languages that have texts, English and Spanish here. The sentences and labels of the screens now have a key and a Spanish text; the English wording that this chapter shows was kept. The camera, the browser fonts and the import of a language changed too. |

## How the pictures were compared

The chapter was walked again with starter 0.2.6 and the released HMI 0.2.2-alpha, on a local usermode runtime. Pages that looked the same keep their old picture. The steps done in XAE were compared by source only: in the new walk the PIN and the blocked feedback were written another way.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `hmi-starter-005` | Inspect the root Unit | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-006` | Expand the EM | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-007` | Expand the CM leaf | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-011a` | Return to Cell | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-012` | Open the mode menu | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-012a` | Select HOME | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-013` | Start HOME | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-014` | Observe HOME completion | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-015` | Open the mode menu | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-015a` | Select AUTO | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-016` | Start AUTO | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-018` | Observe ten completed cycles | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-019` | Request graceful Stop | The nameplate shows `starter-tc3-v0.2.6`. The pointer is no longer on the Stop button, so its tooltip, `Stopping — finishing sequence`, is not in the new picture; the grey button and `BUSY` show that the stop is pending. |
| `hmi-starter-020` | Verify graceful completion | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-021` | Resume AUTO for the fault exercise | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-024` | Inspect the first-out fault | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-027` | Reset once | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-028` | Open the mode menu for recovery | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-028a` | Select recovery HOME | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-029` | Start recovery HOME | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-030` | Observe recovery HOME completion | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-031` | Open the mode menu | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-031a` | Select recovery AUTO | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-032` | Restart AUTO | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-033` | Verify a recovered cycle | The nameplate shows `starter-tc3-v0.2.6`. |
| `hmi-starter-034` | Stop before cleanup | The nameplate shows `starter-tc3-v0.2.6`. The pointer is no longer on the Stop button, so its tooltip, `Stopping — finishing sequence`, is not in the new picture; the grey button and `BUSY` show that the stop is pending. |
| `hmi-starter-035` | Verify graceful stop | The nameplate shows `starter-tc3-v0.2.6`. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `hmi-starter-001` | Start the generic HMI | The language page still lists English and Spanish, and its English text did not change. |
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

## HMI source files that changed

| Files | Change | Why no kept picture changes |
|---|---|---|
| `default_catalogs.dart` and 26 files under `lib/ui` | Each sentence on the screens is now looked up by a key and has a Spanish text. | The chapter runs in English. The English texts in these pictures are the same words as before. |
| `localization_controller.dart`, `language_settings.dart` | An imported language is shown as chosen and its box is locked. Removing the active language's texts switches to another language. An older translation file still applies to texts that got a key later. | The chapter imports no language. |
| `camera_capture_screen.dart`, `capture_scratch_stub.dart` | The camera of the field notes: MP4 video in a browser, and memory released after a capture. | The chapter never opens the field notes. |
| `app_theme.dart`, `custom_module_tabs.dart`, `fieldbus_tree.dart`, `module_io_signals.dart`, `sequence_module_tab.dart` | A browser build brings its own fonts. | The Windows HMI uses the same fonts as before; on the sequence chart it names the symbol font only as a fallback. |

## Newer HMI source in the repository

On 1 January 2027, after the release of HMI 0.2.2-alpha, the repository's HMI source received an automatic line as its built-in simulation. On 2 January 2027 two corrections followed: edits of HMI panels that share their settings are no longer lost, and two setup pages fit a narrow phone. The chapter does not use that source. It uses the released HMI 0.2.2-alpha and says so, and that release shows what the pictures show. No picture was taken again, and no step changed.

21 files that the chapter's list binds changed. The list now names their newer content, so that a later change is noticed again. They were compared by reading the code. The two setup pages were also drawn at 1280 pixels wide before and after the correction, in English and Spanish, and every pixel was the same. The newer source was not run with the starter.

| Files | Change | With the TwinCAT starter |
|---|---|---|
| `sim_repository.dart`, `sim_sequence.dart`, `repository_factory.dart` | The built-in simulation shows the automatic line. | Not used: the chapter connects to a PLC. |
| `content_store_web.dart`, `connection_settings_store_web.dart`, `catalog_store_web.dart` | The online demo keeps its data under names of its own. | Not used: the chapter runs the Windows HMI. |
| `connection_bootstrap.dart` | Settings of the older simulation move to the new one. | No difference for a PLC connection. |
| `default_catalogs.dart` | New texts for the line. No existing text changed. | No difference in the existing texts. |
| `content_sync.dart`, `module_content_cluster.dart`, `module_content_controller.dart`, `localization_controller.dart` | An edit made on one HMI panel while it takes over another panel's change is kept and sent on. | Not used: the chapter runs one HMI, and nothing is shared with another panel. |
| `access_setup.dart`, `appearance_setup.dart`, `settings_dialog.dart`, `theme_picker.dart`, `theme_surfaces.dart` | Below 600 pixels of width, a long choice takes two lines and the three control sizes stand one under the other. | No difference: the pictures are 1440 pixels wide. The chapter does not open the settings dialog. |
| `app_state.dart`, `mode_bar.dart`, `held_manual_button.dart` | The mode bar and the manual buttons follow the nearest Unit above the selected module, not the root. | No difference: `Cell` is the root and the only Unit. |
| `module_detail.dart` | As above. In addition, the current step on the Overview page gets a closed row, `MES trace history`, when the PLC has published events for a host. | **A difference is expected.** The library publishes such an event at each change of mode, so the row should appear on the Overview page of `Cell` once a mode was changed. |

A reader who builds the HMI from the newer source should therefore expect that extra row on the Overview page of `Cell`, from step `hmi-starter-012a` on. This follows from the code and was not seen on a screen. When an HMI release contains it, those pictures need a new look.

## Limits

Nothing was compared on a physical controller. The pictures come from a development PC with a local usermode runtime and a simulated cylinder.
