# Screwdriver example for TIA Portal

A complete control module for a complex device: a screwdriver whose controller is
on the network, returns measured results, has its own errors and can lose its
connection. [Worked example: a networked device](../../../../../Specification/Guides/Station/DEVICE_EXAMPLE.md)
explains it step by step.

| Folder or file | Content |
|---|---|
| `src/Cell/Screwdriver` | The module `FB_ScrewdriverCM`, its fault texts and its types |
| `src/Cell/Screwdriver/Connectors` | Two connectors for two makes: text over TCP, and fieldbus |
| `src/Cell/Screwdriver/Simulation` | A simulated controller for each connector |
| `src/Cell` | A Unit with AUTO (one retry, then reject) and HOME |
| `src/System` | `Main`, the instances, the I/O block and its tag table |
| `tests` | 24 tests of the module and connectors, 4 of the Unit |
| `texts/project-texts.en.csv` | Every text of the example, for the import in the HMI |

- Import the runtime library first, then `src`, as described for the
  [starter](../../Starter/README.md). The numbers in the file names give the order.
- `Main` starts with `USE_SIMULATION` set to `TRUE` and needs no hardware.
- To run the tests, also import `tests` and add
  `"F_ScrewdriverTests"(Startup := #Initial_Call);` at the end of `Main`. The
  results are in `GDB_ScrewdriverTest`. Use a simulated CPU, never a machine.
- Both protocols are made up for this example. Replace the connector with one for
  your controller; the module stays as it is.
- The TCP connection is `FB_TcpTextChannel` of the runtime library
  ([how to use it](../../Library/RuntimeCandidate/TEXT_CHANNEL.md)). It is tested against an independent
  program over TCP on a simulated CPU, not against a real screwdriver controller. Set the
  address in the data block `Station`.
