# Operate the TIA starter with the generic HMI: comparison of starter 0.2.2 and 0.3.0

The pictures were taken with starter 0.2.2 (commit `c85b22cc9`). The chapter now describes starter 0.3.0 (commit `f5bcd1ee3`). One of its 21 pictures would look different and was taken again. This report says why the other 20 still show what a reader sees. Those pictures, and the starter version in their records, are left as they were taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate reads `starter-tia-v0.3.0`. `FB_CellUnit` makes four `FRK_UnitFrame...` calls instead of eight, and `FB_PusherEM` makes three lifecycle calls. What the HMI reads and how the station behaves are the same. |
| Runtime library | 170 source files instead of 161. Nine are new: `02_FRK_ModuleFrame.udt`, `02_FRK_ReasonRow.udt`, `02_FRK_UnitFrame.udt`, `02_ST_TextChannel.udt`, `05_FRK_Reasons.db`, `11_ReasonIndex.scl`, `14_ReasonRegister.scl`, `19_FrameEntry.scl` and `22_TcpTextChannel.scl`. Five changed: `12_CommandKernel.scl`, `13_UnitServices.scl`, `14_ConfigServices.scl`, `14_UnitConfig.scl` and `14_UnitFrame.scl`. |
| Block numbers | TIA Portal numbers the blocks itself. With the new blocks, `FB_CylinderSim` to `FB_CellUnit` and the data blocks from `CellAutoChart` on move up by one: `Station` is DB38 and `Cell` is DB39. |
| HMI, commit `e012a8a66` to `f41a59150` | The language page lists only languages that have texts, English and Spanish. More Spanish texts. A step whose number has not arrived yet reads an ellipsis instead of `N0`. Text on a translucent tint is black where it was white. A symbol font for the browser, named only as a fallback on the sequence page in Windows. Changes to the gateway, which this chapter does not use. |
| HMI, commit `f41a59150` to `f5bcd1ee3` | Video notes and a fixed-width font in a browser. The Windows HMI records and looks as before. One new text, for a project reason that the controller refused at startup; the starter has none. |

The chapter binds the starter's files, not the HMI's. Picture 1 was taken with the Windows HMI built from `f41a59150`.

## How the pictures were compared

All pictures were compared by source. Only the first picture was taken again, with an HMI that had no saved settings; the walk with a running CPU was not repeated in the Windows HMI. An automatic test on 31 December 2026 ran the HMI's own connection code against starter 0.3.0 on a simulated CPU: discovery of the three modules, HOME, AUTO cycles and a graceful Stop behaved as this chapter describes.

None of the 20 pictures shows a software version, a block number or a changed file. The step names and numbers come from `28_CellChains.scl`, which is the same file in both versions. The colour change concerns the card for manual commands, which no picture shows; the chips, rows and buttons in the pictures have opaque fills.

The new pictures were taken with commit `f41a59150`. On 1 January 2027 a review led to corrections in six library files: `12_CommandKernel.scl`, `13_UnitServices.scl`, `14_ConfigServices.scl`, `14_ReasonRegister.scl`, `14_UnitFrame.scl` and `22_TcpTextChannel.scl`. No file and no block was added, removed or renamed, and the files of the starter that a picture shows did not change. No picture of this chapter shows them.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `tia-hmi-001` | Choose the languages | The language page lists English and Spanish only. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `tia-hmi-002` | Choose a theme | The wizard page is the same; only the language page changed. |
| `tia-hmi-003` | Continue | The wizard page is the same; only the language page changed. |
| `tia-hmi-004` | Keep the PLC policy | The wizard page is the same; only the language page changed. |
| `tia-hmi-005` | Enter the CPU endpoint | The wizard page is the same; only the language page changed. |
| `tia-hmi-006` | The HMI finds the root Unit | The root Unit is still `Cell`, with the same Pusher and cylinder below it. |
| `tia-hmi-007` | Assign the Cell | The root Unit is still `Cell`, with the same Pusher and cylinder below it. |
| `tia-hmi-008` | The plant overview | The root Unit is still `Cell`, with the same Pusher and cylinder below it. |
| `tia-hmi-009` | Open the Cell | The module names, the description and the three modes are the same. |
| `tia-hmi-010` | Open the mode menu | The module names, the description and the three modes are the same. |
| `tia-hmi-011` | Select HOME | The module names, the description and the three modes are the same. |
| `tia-hmi-012` | Start HOME | The same step names, numbers and time limit. The running time differs at every run. |
| `tia-hmi-013` | Select AUTO | The same step names, numbers and time limit. The running time differs at every run. |
| `tia-hmi-014` | Start AUTO | The same step names, numbers and time limit. The running time differs at every run. |
| `tia-hmi-015` | Block the cylinder feedback | The blocked feedback gives the same fault text and the same source, `Cell.Pusher.Cylinder`. |
| `tia-hmi-016` | Go to the source | The blocked feedback gives the same fault text and the same source, `Cell.Pusher.Cylinder`. |
| `tia-hmi-017` | Read the overview | The overview, the reset button and its message are the same. |
| `tia-hmi-018` | Clear the condition, then reset once | The overview, the reset button and its message are the same. |
| `tia-hmi-019` | Reset | The overview, the reset button and its message are the same. |
| `tia-hmi-020` | Run AUTO again | The same step names, numbers and states. The running time differs at every run. |
| `tia-hmi-021` | Stop gracefully | The same step names, numbers and states. The running time differs at every run. |

## Limits

The pictures show a simulated CPU 1516 on its virtual Ethernet adapter. Nothing was compared on a physical CPU.
