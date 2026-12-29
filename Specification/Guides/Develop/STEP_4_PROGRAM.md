# Build the PLC program

Write the program the model describes, starting from your brand's starter.
The lifecycle, the command handshake, the diagnostics and the HMI data are
inherited; what you write is device logic, sequences, conditions and wiring.

## Inputs

- The reviewed model document from [step 3](STEP_3_MODEL.md).
- A workstation with the pinned libraries ([step 2](STEP_2_SETUP.md)).

## Actions

1. **Start from a copy of the starter**, then add a module and rename the root
   by hand, as your brand's hand-authoring page shows
   ([TwinCAT 3](../../../FraktalCore/PLC/TwinCAT/Starter/HAND_AUTHORING.md),
   [Siemens TIA Portal](../../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md),
   [Allen-Bradley](../../../FraktalCore/PLC/Allen-Bradley/Starter/HAND_AUTHORING.md)).
2. **Write each new module type**, reason band first and tests first:
   [control module](../Station/CONTROL_MODULES.md),
   [equipment module](../Station/EQUIPMENT_MODULES.md) or
   [Unit](../Station/UNITS.md). Include its fault texts and names.
   A type overrides only its device logic; never re-implement the lifecycle.
3. **Write the sequences** in ST, SFC or ladder. Every chain records its steps
   the same way, so the operator sees the same flow chart and stall message in
   any language ([Write sequences](../Station/SEQUENCES.md)).
4. **Register the editable values** with their bounds, decide model data versus
   station data, and choose where retained data lives
   ([Configure and parametrize](../Station/CONFIGURE.md)).
5. **Declare the conditions** once each, in the module that owns them, and feed
   the Unit's one release report. Hold what the operator or process restores;
   fault only on a defect
   ([Interlocks, permissives and derived state](../Station/INTERLOCKS.md)).
6. **Wire safety and control power** as status and requests only: Control On,
   one `FB_PowerGroupCM` per power group, safety devices mirrored read-only.
   Never present a bridge or a muting as a bypassable condition
   ([Safety and control power](../../SAFETY_AND_CONTROL_POWER_PROFILE.md)).
7. **Keep commissioning switches as build constants**, such as the simulation
   driver: they show on the HMI until a production build replaces them
   ([Commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates)).
8. Run the source checks and compile after every change; never commit code
   you have not compiled.

## Deliverable

A program that compiles with no errors and no warnings in the pinned
engineering tool, passes the source checks, and runs on the simulated target
with simulated I/O. Every new module type has its test suite.

Next: [test and verify](STEP_5_TEST.md).
