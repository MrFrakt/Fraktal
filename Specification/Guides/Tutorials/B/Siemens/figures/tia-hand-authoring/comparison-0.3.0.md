# Change the TIA starter by hand: comparison of starter 0.2.2 and 0.3.0

The pictures were taken with starter 0.2.2 (commit `c85b22cc9`). The chapter now describes starter 0.3.0 (commit `f5bcd1ee3`). 19 of its 20 pictures would look different and were taken again. This report says why the other one still shows what a reader sees. That picture, and the starter version in its record, are left as it was taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate reads `starter-tia-v0.3.0`. `FB_CellUnit` makes four `FRK_UnitFrame...` calls instead of eight, and `FB_PusherEM` makes three lifecycle calls. What the HMI reads and how the station behaves are the same. |
| Runtime library | 170 source files instead of 161. Nine are new: `02_FRK_ModuleFrame.udt`, `02_FRK_ReasonRow.udt`, `02_FRK_UnitFrame.udt`, `02_ST_TextChannel.udt`, `05_FRK_Reasons.db`, `11_ReasonIndex.scl`, `14_ReasonRegister.scl`, `19_FrameEntry.scl` and `22_TcpTextChannel.scl`. Five changed: `12_CommandKernel.scl`, `13_UnitServices.scl`, `14_ConfigServices.scl`, `14_UnitConfig.scl` and `14_UnitFrame.scl`. |
| Block numbers | TIA Portal numbers the blocks itself. With the new blocks, `FB_CylinderSim` to `FB_CellUnit` and the data blocks from `CellAutoChart` on move up by one: `Station` is DB38 and `Cell` is DB39. |

The chapter's list of bound source files names the files that existed at the older commit. The nine new library files are therefore not in that list; they are named above.

## How the pictures were compared

The chapter was walked again on 31 December 2026 in TIA Portal V20, on a copy of the project that the starter chapter had built, up to the download and the watch table on a simulated CPU. Both compiles ended with 0 errors and 0 warnings. Opening the copy showed the same start page as step 1.

The new pictures were taken with commit `f41a59150`. On 1 January 2027 a review led to corrections in six library files: `12_CommandKernel.scl`, `13_UnitServices.scl`, `14_ConfigServices.scl`, `14_ReasonRegister.scl`, `14_UnitFrame.scl` and `22_TcpTextChannel.scl`. No file and no block was added, removed or renamed, and the files of the starter that a picture shows did not change. No picture of this chapter shows the code of these files.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `tia-hand-authoring-002` | Open the Station data block | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-003` | Insert a row | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-004` | Declare the PartPresent HAL | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-005` | Match the cylinder HAL's access | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-006` | Open the Pusher's interface | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-007` | Add the HAL parameter to the Pusher | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-008` | Add the PartPresent module | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-009` | Find the cylinder's release | The code of `FB_PusherEM` changed: other line numbers and calls. |
| `tia-hand-authoring-010` | Scan the new child | The code of `FB_PusherEM` changed: other line numbers and calls. |
| `tia-hand-authoring-011` | Pass the HAL through the Unit | The code of `FB_CellUnit` changed, and the tree shows the new block numbers. |
| `tia-hand-authoring-012` | Extend the Pusher call | The code of `FB_CellUnit` changed, and the tree shows the new block numbers. |
| `tia-hand-authoring-013` | Wire Main | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-014` | Compile the software | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-015` | Rename the root | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-016` | Type the new name | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-017` | Check Main | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-018` | Compile again | The title, the tree or the tabs show the new block numbers. |
| `tia-hand-authoring-019` | Download to the simulated CPU | Taken again together with the steps around it. |
| `tia-hand-authoring-020` | Check the renamed station online | A tab in the older picture showed `Station` as DB37; it is DB38 now. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `tia-hand-authoring-001` | Open your copy of the starter | The start page after the copy is opened. It shows no block, number or version. |

## Limits

The walk covers TIA Portal V20 and S7-PLCSIM Advanced V7.0 with a simulated CPU 1516. It says nothing about a physical CPU or physical I/O.
