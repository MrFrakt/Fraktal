# Build and run the TIA starter: comparison of starter 0.2.2 and 0.3.0

The pictures were taken with starter 0.2.2 (commit `c85b22cc9`). The chapter now describes starter 0.3.0 (commit `f5bcd1ee3`). 19 of its 63 pictures would look different and were taken again. This report says why the other 44 still show what a reader sees. Those pictures, and the starter version in their records, are left as they were taken.

## What changed

| Part | Difference |
|---|---|
| Starter project | The nameplate reads `starter-tia-v0.3.0`. `FB_CellUnit` makes four `FRK_UnitFrame...` calls instead of eight, and `FB_PusherEM` makes three lifecycle calls. What the HMI reads and how the station behaves are the same. |
| Runtime library | 170 source files instead of 161. Nine are new: `02_FRK_ModuleFrame.udt`, `02_FRK_ReasonRow.udt`, `02_FRK_UnitFrame.udt`, `02_ST_TextChannel.udt`, `05_FRK_Reasons.db`, `11_ReasonIndex.scl`, `14_ReasonRegister.scl`, `19_FrameEntry.scl` and `22_TcpTextChannel.scl`. Five changed: `12_CommandKernel.scl`, `13_UnitServices.scl`, `14_ConfigServices.scl`, `14_UnitConfig.scl` and `14_UnitFrame.scl`. |
| Block numbers | TIA Portal numbers the blocks itself. With the new blocks, `FB_CylinderSim` to `FB_CellUnit` and the data blocks from `CellAutoChart` on move up by one: `Station` is DB38 and `Cell` is DB39. |

The chapter's list of bound source files names the files that existed at the older commit. The nine new library files are therefore not in that list; they are named above.

## How the pictures were compared

The chapter was walked again on 31 December 2026 in TIA Portal V20, from adding the library sources (step 20) to the watch table (step 53), on a simulated CPU. Three things were not repeated by hand:

- Steps 1 to 19, the empty project with its CPU, modules and tag table. A script built the same hardware and tags for this walk.
- Step 47. A new simulated CPU does not show that dialog.
- Steps 54 to 63, the web server settings.

Those pictures were compared by source. The recognised text of every picture that stays was searched for versions, file counts, block numbers and the changed files.

The walk used a new simulated CPU; the older pictures 45 to 49 used one that already held a program. A new one shows a few things differently with either starter version: the search lists it as *CPUcommon* instead of *PLC_1*, the certificate message has one line more, the load preview has fewer rows, and *Start modules* first reads *No action*, so set it to *Start module* as step 49 shows.

The new pictures were taken with commit `f41a59150`. On 1 January 2027 a review led to corrections in six library files: `12_CommandKernel.scl`, `13_UnitServices.scl`, `14_ConfigServices.scl`, `14_ReasonRegister.scl`, `14_UnitFrame.scl` and `22_TcpTextChannel.scl`. No file and no block was added, removed or renamed, and the files of the starter that a picture shows did not change. Only `tia-starter-026` lists messages from these files. Its step was done again in TIA Portal with the corrected library: the same 283 errors, in the same order.

## Newer library files in the repository

On 1 January 2027 the repository's library folder received four ready devices: analog input, air pressure monitor, two-hand start and clamp. It now has 199 source files. The chapter does not use them. It tells the reader to take the repository at the public tag `library-tia-v0.2.0`, which has exactly the 170 files that the pictures show, and the same `Starter` folder as today. This was checked on the same day with the ZIP file of that tag from GitHub.

Of the files that the chapter's list binds, three changed in the newer version: `05_FRK_CfgRoute.db`, `12_CommandKernel.scl` and `14_UnitConfig.scl`. They received additions for the new devices. The list now names their newer content, so that a later change is noticed again. No picture was taken again, and no step changed: a reader who uses the tag has the older content of these three files, as the pictures do. TIA Portal was not opened for this check.

## Pictures taken again

| Step | Picture | What changed |
|---|---|---|
| `tia-starter-021` | Select the 170 library sources | The list of library files is longer, or its last file is another one. |
| `tia-starter-022` | Generate the first batch | The list of library files is longer, or its last file is another one. |
| `tia-starter-023` | Confirm the generation | The file list behind the dialog has more files. |
| `tia-starter-024` | Read the first result | The list of library files is longer, or its last file is another one. |
| `tia-starter-025` | Generate the second batch | The list of library files is longer, or its last file is another one. |
| `tia-starter-026` | Expect errors on the first pass | The first pass lists other errors, because the sources are others. The second pass still ends at 0. |
| `tia-starter-027` | Generate the second batch again | The list of library files is longer, or its last file is another one. |
| `tia-starter-029` | Add the Cell sources | Taken again together with the steps around them. |
| `tia-starter-030` | Add the Pusher sources | Taken again together with the steps around them. |
| `tia-starter-031` | Generate the starter types | The library files above the starter files are others. Step 32 now says to click the files in order. |
| `tia-starter-032` | Generate the chains | The library files above the starter files are others. Step 32 now says to click the files in order. |
| `tia-starter-034` | Import the LAD block | The project side shows the new block numbers and `FB_TcpTextChannel`. |
| `tia-starter-035` | Import the GRAPH block | The project side shows the new block numbers and `FB_TcpTextChannel`. |
| `tia-starter-036` | Generate the GRAPH wrapper and the Unit | The project side shows the new block numbers and `FB_TcpTextChannel`. |
| `tia-starter-037` | Generate the data blocks | The project side shows the new block numbers and `FB_TcpTextChannel`. |
| `tia-starter-038` | Generate Main | The project side shows the new block numbers and `FB_TcpTextChannel`. |
| `tia-starter-040` | Read the software result | The compile list shows the new block numbers. |
| `tia-starter-041` | Rebuild all hardware | The compile list shows the new block numbers. |
| `tia-starter-053` | Monitor the values | The software version reads `starter-tia-v0.3.0`. |

## Pictures that stay

| Step | Picture | Why it still holds |
|---|---|---|
| `tia-starter-001` | Create the project | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-002` | Open the project view | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-003` | Add a device | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-004` | Pick the CPU and its firmware | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-005` | Skip the confidential-data password | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-006` | Keep secure communication | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-007` | Open the access levels | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-008` | Choose Full access | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-009` | Finish the security wizard | The new project dialogs and the security wizard of TIA Portal. They do not depend on the starter. |
| `tia-starter-010` | See the CPU in the rack | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-011` | Confirm the access level | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-012` | Open the project properties | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-013` | Allow simulation | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-014` | Set the CPU address | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-015` | Choose the input module | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-016` | Insert the input module, choose the output module | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-017` | Check the I/O addresses | The CPU, its modules, addresses and project settings are the same for 0.3.0. No starter file is involved. |
| `tia-starter-018` | Add a tag table | The tag table and its four cylinder tags are the same in 0.3.0. |
| `tia-starter-019` | Enter the cylinder tags | The tag table and its four cylinder tags are the same in 0.3.0. |
| `tia-starter-020` | Add external source files | The entry in the project tree is the same. |
| `tia-starter-028` | Add the System sources | The System folder holds the same eight files. |
| `tia-starter-033` | Open the version control interface | The `src\Cell` folder holds the same files. Only the dates differ. |
| `tia-starter-039` | Rebuild all software | The context menu of TIA Portal is the same. |
| `tia-starter-042` | Read the hardware result | The hardware compile again ended with 0 errors and the same two warnings. The older list has one more information line, about a renewed certificate. |
| `tia-starter-043` | Start the simulated CPU | The simulator's own control panel. |
| `tia-starter-044` | Start the download | The context menu of TIA Portal is the same. |
| `tia-starter-045` | Find exactly one device | The same dialogs and the same choices. See the note above on a new simulated CPU. |
| `tia-starter-046` | Trust the identified CPU | The same dialogs and the same choices. See the note above on a new simulated CPU. |
| `tia-starter-047` | Replace an older program | The dialog appears only when the CPU holds another program. The data blocks it lists, DB1 to DB11, keep their numbers in 0.3.0. |
| `tia-starter-048` | Check the load preview | The same dialogs and the same choices. See the note above on a new simulated CPU. |
| `tia-starter-049` | Start the CPU | The same dialogs and the same choices. See the note above on a new simulated CPU. |
| `tia-starter-050` | Add a watch table | An empty watch table, and a download that ended with 0 errors and 0 warnings again. |
| `tia-starter-051` | Open the watch table | An empty watch table, and a download that ended with 0 errors and 0 warnings again. |
| `tia-starter-052` | Enter the watch entries | The same eight entries exist in 0.3.0. |
| `tia-starter-054` | Go offline | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-055` | Activate the web server | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-056` | Keep HTTPS only | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-057` | Check the interface | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-058` | Open the user management | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-059` | Give the user tag rights | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-060` | Set the user password | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-061` | Find the server certificate | Web server and user settings of the CPU. They belong to TIA Portal and the CPU, not to the starter sources. |
| `tia-starter-062` | Compile the hardware again | Hardware compile and download. The starter sources do not change the hardware; its compile still ends with 0 errors and the same two warnings. |
| `tia-starter-063` | Download the web server settings | Hardware compile and download. The starter sources do not change the hardware; its compile still ends with 0 errors and the same two warnings. |

## Limits

The walk covers TIA Portal V20 and S7-PLCSIM Advanced V7.0 with a simulated CPU 1516. It says nothing about a physical CPU or physical I/O.
