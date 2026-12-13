# Design the machine model

Turn the plan into a model the program can be written from: every module, what
it publishes, what it commands, which conditions guard it and which I/O it
owns. The design is the same on every PLC brand.

## Inputs

- The module tree, inputs table and catalog check from [step 1](PLAN.md).
- A workstation that builds the starter ([step 2](STEP_2_SETUP.md)).

## Actions

1. **Fix the tiers.** For each module, decide Unit, equipment module or control
   module, and give it its local name: the instance name and the schematic
   name, never containing `.`
   ([Module architecture and lifecycle](../Station/MODULE_ARCHITECTURE.md)).
2. **Reuse before you write.** Map every device to a type from the
   [reusable module catalog](../../../FraktalCore/PLC/TwinCAT/Framework/MODULE_CATALOG.md);
   list the new types the station needs.
3. **Define each module's data.** Its configuration (`ParCfg`), its command
   parameters and results, and its current derived state (`OutImm`). A value
   that is simply true right now is derived every scan, never latched.
4. **List each Unit's modes** and, per mode, the sequence steps, the waits and
   the decisions it asks the operator.
5. **Name the conditions.** For every action, the permissives and interlocks,
   and which module owns each. Decide for each interlock whether losing it is a
   **hold** (the operator or process restores it; the module waits without an
   alarm) or a **fault** (a defect)
   ([Interlocks, permissives and derived state](../Station/INTERLOCKS.md#permissive-interlock-held)).
6. **Draw the I/O boundary.** Raw I/O in one hardware driver, a semantic HAL for
   each control module, and electrical tags kept verbatim
   ([I/O architecture and HAL](../IO_ARCHITECTURE.md)).
7. **Place safety and control power.** Decide the control domains and their
   power groups, one `FB_PowerGroupCM` per group, and whether **Control On**
   gates Start. The standard PLC only requests and observes; the certified
   safety system grants every safe function
   ([Safety and control power](../../SAFETY_AND_CONTROL_POWER_PROFILE.md)).

## Deliverable

A model document, reviewed before programming starts: the module tree with
tiers and names, each module's data and commands, each mode's steps, the
named conditions with their owner and hold-or-fault decision, the I/O map, the
control domains and power groups, and the list of new module types.

Next: [build the PLC program](STEP_4_PROGRAM.md).
