# Copy the starter and rename it as your machine: comparison with starter 0.2.6

The kept pictures were taken with starter 0.2.4 (commit `dbfc467f3`). The chapter now describes starter 0.2.6 (commit `2999c8b48`). None of its 28 pictures would look different. This report says why. Those pictures, and the versions in their records, are left as they were taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate text in `MAIN` reads `starter-tc3-v0.2.6`. The project names Fraktal_Core 0.29.2.0 and Fraktal_Modules 0.18.8.0, and its own project version is 0.2.6.0. No other line of the starter's code changed. |
| Library Fraktal_Core, 0.29.0.0 to 0.29.2.0 | `FB_ModuleBase` and `FB_CompositeModuleBase` take over recipe loading and manual commands that each module repeated before. A manual command is copied before the hooks run, and a refused recipe is reported after an earlier fault too. TCP device modules were added; the starter does not use them. 0.29.2.0 is a new number for the corrections made after 0.29.1.0. |
| Library Fraktal_Modules, 0.18.6.0 to 0.18.8.0 | The modules use those shared services. A cylinder or separator command before `Setup` is refused. An analog output without its hardware connection refuses the command. The starter uses only `FB_CylinderCM`, and `MAIN` calls its `Setup` first; its two commands and its timing did not change. |
| TwinCAT | The chapter now names TwinCAT 3.1.4026.29. Its pictures show 3.1.4026.24. Two differences are visible in XAE: the toolbar names the build, 4026.29 or 4026.24, and 4026.29 on this PC does not show the `Visualization` menu. No step uses that menu or asks the reader to look at the build. The capture profile keeps its name, `tc3-4026.24-x64-ads`, because the kept records carry it. |

## How the pictures were compared

All pictures were compared by source. No picture shows a version number or a file that changed, and the recorded text of every picture was searched for the old version numbers. The walk was not repeated.

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `tc3-rename-001` | Close the starter solution | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-002` | Save pending changes | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-004` | Go to the downloaded starter | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-005` | Copy the Starter folder | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-006` | Go to your machines folder | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-007` | Paste the copy | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-008` | Type the machine name | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-009` | Confirm the folder name | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-010` | Look inside the copy | File Explorer with folder and file names, which are the same in 0.2.6. |
| `tc3-rename-011` | Open the solution picker | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-012` | Enter the copied solution path | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-013` | Check the copy is open | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-014` | Start renaming the solution | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-015` | Type the solution name | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-016` | Confirm the solution name | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-017` | Start renaming the TwinCAT project | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-018` | Type the project name | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-019` | Confirm the project name | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-020` | Expand the PLC branch | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-021` | Start renaming the PLC project | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-022` | Type the PLC project name | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-023` | Accept the rename warning | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-024` | Check the PLC project name | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-025` | Save everything | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-026` | Check the saved tree | XAE menus, dialogs and project names; no version and no changed file is open. |
| `tc3-rename-027` | Build the renamed solution | The build ends the same and shows no version. |
| `tc3-rename-028` | Read the build result | The build ends the same and shows no version. |
| `tc3-rename-029` | Check the files on disk | File Explorer with folder and file names, which are the same in 0.2.6. |

## Limits

Nothing was compared on a physical controller. The pictures come from a development PC with a local usermode runtime and a simulated cylinder.
