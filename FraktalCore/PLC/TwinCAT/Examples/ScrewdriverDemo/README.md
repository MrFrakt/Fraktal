# Screwdriver example

A complete control module for a complex device: a screwdriver whose controller is
on the network, returns measured results, has its own errors and can lose its
connection. [Worked example: a networked device](../../../../../Specification/Guides/Station/DEVICE_EXAMPLE.md)
explains it step by step.

| Folder or file | Content |
|---|---|
| `Fraktal_Screwdriver/01_Cell/Screwdriver` | The module, its reason codes and its types |
| `.../Connectors` | The interface to a controller and two connectors behind it: text over TCP, and fieldbus |
| `.../Simulation` | A simulated controller for each connector |
| `Fraktal_Screwdriver/01_Cell` | A Unit with AUTO (one retry, then reject) and HOME |
| `ScrewdriverTests` | 24 tests of the module and connectors, 4 of the Unit |
| `texts/project-texts.en.csv` | Every text of the example, for the import in the HMI |

- `ScrewdriverDemo.slnx` opens the application, `ScrewdriverTests.slnx` the tests.
  Do not load both in one solution: they share the same source files.
- The application starts with `USE_SIMULATION` set to `TRUE` and needs no hardware.
- Both protocols are made up for this example. Replace the connector with one for
  your controller; the module stays as it is.
- To connect a real controller over TCP, use the [text channel](../TcpChannel/README.md)
  for `Channel` in `MAIN`. The `FB_TcpChannelTc3` declared there is an empty placeholder.
