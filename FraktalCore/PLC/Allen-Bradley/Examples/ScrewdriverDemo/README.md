# Screwdriver example

A complete complex device on Allen-Bradley: a screwdriver whose controller is on the network, returns
measured results, has its own errors and can lose its connection.
[Worked example: a networked device](../../../../../Specification/Guides/Station/DEVICE_EXAMPLE.md#the-same-device-on-allen-bradley)
explains it.

| File | Content |
|---|---|
| `ScrewdriverDemo.L5X` | The project, exported by Studio 5000. It extends starter 0.2.14 and uses the released library 0.2.10 unchanged. |
| `texts/project-texts.en.csv` | The texts that this example adds, for the import in the HMI |

| Routine in `FRK_CellOwner` | Content |
|---|---|
| `Screwdriver` | The equipment module: four commands, sequenced over its two control modules |
| `ScrewdriverController` | Control module: the connection, `SELECT_PROGRAM` and `RESET_DEVICE` |
| `ScrewdriverSpindle`, `ScrewdriverJudge` | Control module: the enable output, `TIGHTEN`, `LOOSEN`, and the verdict |
| `ScrewdriverText`, `ScrewdriverTextAnswer`, `ScrewdriverTextStatus` | The connector for a text protocol |
| `ScrewdriverBus` | The connector for a fieldbus |
| `ScrewdriverSim`, `ScrewdriverSimReply` | The simulated controller behind either connector |

- Open the L5X with **File > Open** in Studio 5000 at revision 38. An `.ACD` file is not supplied.
- `USE_SIMULATION` is 1 and the project needs no hardware. Do not download it to a machine.
- `ScrewdriverCfg.ConnectorKind` selects the connection: 1 is text, 2 is fieldbus. Change it only while the
  station is stopped.
- Both protocols are made up for this example. The project contains no socket or `MSG` instruction: the text
  lines travel in the tag `ScrewdriverChannel`, and you connect it to your own socket program.
- Like the starter, the project has no HMI accounts. Add yours as the starter's
  [README](../../Starter/README.md) describes.
- AUTO exists once, in ST. The starter's SFC and ladder copies were removed, because they would show the old
  sequence.
