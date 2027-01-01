# Open and run the TwinCAT starter: comparison of starter 0.2.4 and 0.2.5

The pictures of this chapter were taken with starter 0.2.4 (commit `dbfc467f3`). The chapter now describes starter 0.2.5. 11 of its 71 pictures would look different and were taken again. This report says why the other 60 still show what a reader sees. Those pictures, and the starter version in their records, are left as they were taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate text in `MAIN` reads `starter-tc3-v0.2.5`. The project names Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. No other line of the starter's code changed. |
| Library Fraktal_Core 0.29.0.0 to 0.29.1.0 | `FB_ModuleBase` and `FB_CompositeModuleBase` take over recipe loading and manual commands that each module repeated before. Two TCP device modules follow; the starter does not use them. |
| Library Fraktal_Modules 0.18.6.0 to 0.18.7.0 | The modules use those shared services. The starter uses only `FB_CylinderCM`; its two commands and its timing did not change. |

## How the pictures were compared

The unchanged pictures were compared by source: the files that each one shows are the same in both versions, or it shows only XAE itself. The recorded text of every picture was searched for the old version numbers, and a sample was looked at. The walk was not repeated for these steps.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `tc3-starter-012` | Open Library Manager | Library Manager shows Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. |
| `tc3-starter-013` | Verify the Core resolution | Library Manager shows Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. |
| `tc3-starter-014` | Verify the Modules resolution | Library Manager shows Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. |
| `tc3-starter-015` | Return to the source tree | Library Manager shows Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. |
| `tc3-starter-016` | Expand the system folder | Library Manager shows Fraktal_Core 0.29.1.0 and Fraktal_Modules 0.18.7.0. |
| `tc3-starter-017` | Open MAIN | The code of `MAIN` shows `starter-tc3-v0.2.5`. |
| `tc3-starter-018` | Inspect the deployed root | The code of `MAIN` shows `starter-tc3-v0.2.5`. |
| `tc3-starter-019` | Inspect simulation selection | The code of `MAIN` shows `starter-tc3-v0.2.5`. |
| `tc3-starter-020` | Inspect one-time setup | The code of `MAIN` shows `starter-tc3-v0.2.5`. |
| `tc3-starter-044` | Verify the idle station | The code of `MAIN` shows `starter-tc3-v0.2.5`. |
| `tc3-starter-044a` | Expand the Cell Unit | The code of `MAIN` shows `starter-tc3-v0.2.5`. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `tc3-starter-001` | Launch the engineering IDE | The start of the XAE Shell, before any project is open. |
| `tc3-starter-002` | Find the open-solution command | The start of the XAE Shell, before any project is open. |
| `tc3-starter-003` | Open the solution picker | The start of the XAE Shell, before any project is open. |
| `tc3-starter-004` | Enter the starter solution path | The dialog and the solution names are the same in 0.2.5. |
| `tc3-starter-005` | Open the starter solution | The dialog and the solution names are the same in 0.2.5. |
| `tc3-starter-006a` | Open the configuration list | The build settings on the toolbar, which the project does not change. |
| `tc3-starter-006` | Select Debug configuration | The build settings on the toolbar, which the project does not change. |
| `tc3-starter-007a` | Open the platform list | The build settings on the toolbar, which the project does not change. |
| `tc3-starter-007` | Select the x64 target platform | The build settings on the toolbar, which the project does not change. |
| `tc3-starter-008` | Expand the PLC branch | The project tree has the same nodes. |
| `tc3-starter-009` | Expand the PLC container | The project tree has the same nodes. |
| `tc3-starter-010` | Expand the IEC project | The project tree has the same nodes. |
| `tc3-starter-011` | Locate References | The project tree has the same nodes. |
| `tc3-starter-021` | Inspect the raw I/O boundary | The file shown did not change. |
| `tc3-starter-022` | Inspect the hardware driver | The file shown did not change. |
| `tc3-starter-022a` | Show the driver methods | The file shown did not change. |
| `tc3-starter-022b` | Open the output method | The file shown did not change. |
| `tc3-starter-023a` | Expand the Cell folder | The file shown, or the tree around it, did not change. |
| `tc3-starter-023` | Inspect the project Unit | The file shown, or the tree around it, did not change. |
| `tc3-starter-023b` | Show the Unit methods | The file shown, or the tree around it, did not change. |
| `tc3-starter-023c` | Open the Unit logic | The file shown, or the tree around it, did not change. |
| `tc3-starter-024a` | Expand the Pusher folder | The file shown, or the tree around it, did not change. |
| `tc3-starter-024` | Inspect the project EM | The file shown, or the tree around it, did not change. |
| `tc3-starter-024b` | Show the EM methods | The file shown, or the tree around it, did not change. |
| `tc3-starter-024c` | Open the EM logic | The file shown, or the tree around it, did not change. |
| `tc3-starter-025a` | Expand the sequences folder | The file shown, or the tree around it, did not change. |
| `tc3-starter-025b` | Expand the mode chains | The file shown, or the tree around it, did not change. |
| `tc3-starter-025` | Inspect the HOME chain | The file shown, or the tree around it, did not change. |
| `tc3-starter-025c` | Show the HOME chain methods | The file shown, or the tree around it, did not change. |
| `tc3-starter-025d` | Open the HOME steps | The file shown, or the tree around it, did not change. |
| `tc3-starter-026` | Inspect the AUTO chain | The file shown, or the tree around it, did not change. |
| `tc3-starter-026a` | Show the AUTO chain methods | The file shown, or the tree around it, did not change. |
| `tc3-starter-026b` | Open the AUTO steps | The file shown, or the tree around it, did not change. |
| `tc3-starter-026c` | Open the AUTO chart | The file shown, or the tree around it, did not change. |
| `tc3-starter-026d` | Find the editor options | An XAE menu or option page; the chart behind it did not change. |
| `tc3-starter-026e` | Open the SFC editor settings | An XAE menu or option page; the chart behind it did not change. |
| `tc3-starter-026f` | Show step comments | An XAE menu or option page; the chart behind it did not change. |
| `tc3-starter-026g` | Read the step comments | The file shown, or the tree around it, did not change. |
| `tc3-starter-027` | Verify task timing | The task and project settings did not change. |
| `tc3-starter-027a` | Open the task settings | The task and project settings did not change. |
| `tc3-starter-028` | Verify boot autostart | The task and project settings did not change. |
| `tc3-starter-029` | Open the PLC project menu | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-030a` | Point at Check all objects | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-030` | Check all PLC objects | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-031` | Inspect compiler diagnostics | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-032a` | Open the Build menu | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-032` | Build the whole solution | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-033` | Open compiler output | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-034a` | Open the output source list | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-034` | Inspect the full build output | The check and the build end the same: 0 errors, 0 warnings. Starter 0.2.5 was built with that result. |
| `tc3-starter-035` | Open target selection | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-036` | Select the isolated simulator | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-037` | Verify target identity | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-038` | Activate the identified configuration | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-039` | Complete the isolated restart | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-039a` | Wait for Run mode | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-040` | Recheck boot autostart | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-041` | Log in to the PLC application | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-042` | Download the application | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |
| `tc3-starter-043` | Start the simulated PLC | An XAE dialog, toolbar or project page that shows no version. The steps are the same. |

## Source change after the new pictures

The new pictures were taken with commit `85b9019e9`. The chapter is now bound to commit `1ad26dcc5`. Between the two, four library files of the chapter's list changed. The libraries still read 0.29.1.0 and 0.18.7.0, so the Library Manager pictures stay.

| File | Change | Why no picture changes |
|---|---|---|
| `FB_TcpChannelTc3` | Only its opening comment: the block is a placeholder. | The starter does not use it. |
| `FB_ModuleBase` | A manual command is copied before the hooks run. A refused recipe is reported after an earlier fault too. A recipe's working copy must not be the live record. | The chapter sends no command and loads no faulty recipe. It never opens this block. |
| `FB_CylinderCM`, `FB_SeparatorCM` | A command before `Setup` is refused. Before, it stopped the PLC. | `MAIN` calls `Setup` first. The chapter opens neither block. |

The starter project itself did not change. No library was built from the new commit for this report; the reasons come from the source. All 71 pictures stay.

## Limits

Nothing was compared on a physical controller. The pictures come from a development PC with a local usermode runtime and a simulated cylinder.
