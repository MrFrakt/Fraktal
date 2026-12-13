# Fraktal in five minutes

Fraktal is a standard and a toolkit for PLC equipment software. Its aim is to
bring a machine into service with as little application programming as
possible, so that what you still write is the part that is specific to your
machine. It is an alpha pre-release: read
[Features and development status](../../COMPATIBILITY.md#features-by-plc-brand)
for what each PLC brand can do today.

This page explains the model in plain terms. The words in **bold** are in the
[glossary](GLOSSARY.md).

## A machine is a tree of modules

Every station is built from three kinds of module, nested as a tree. They
follow the ISA-88 (IEC 61512) physical model.

| Module | Its job | In the starter |
|---|---|---|
| **Unit** | Owns a station: its modes (AUTO, MANUAL, HOME…) and the step sequence that runs from Start to Stop. A Unit may contain other Units. | `Cell` |
| **Equipment Module (EM)** | A bounded function with discrete commands, built from devices. | `Pusher`, with the command PUSH |
| **Control Module (CM)** | One device on one I/O channel: a cylinder, a valve, a sensor, a drive. The leaves of the tree. | `Cylinder` |

Every quick start builds this tree:

```text
Cell [Unit]
└─ Pusher [EM]
   └─ Cylinder [CM]
```

A larger machine is the same tree with more branches. A Unit with no parent
is a **root Unit**; one PLC may run several root Units side by side, one per
station or conveyor. See [Module architecture and lifecycle](../Station/MODULE_ARCHITECTURE.md)
and Core [§3.1](../../Fraktal_Core_Part_I.md#31-overview).

## What you write, and what you inherit

A module **type** (a cylinder, a clamp) is written and tested once and then
reused. Everything that is the same on every machine is defined once, at the
level that owns it, and every module inherits it.

| You inherit, from the module types | You write, for your machine |
|---|---|
| The command handshake (Execute, Busy, Done, Error, Abort), in PLCopen terms | The step sequence of each Unit, in ST, SFC or Ladder |
| Modes and the station state machine | Which modules the station contains, and how they are wired |
| First-out diagnostics and the "why is it blocked?" report | The interlocks and permissives specific to your process |
| Alarms, events, reset and shelving | The mapping of each device to its real I/O |
| Recipes and models, parameter sets, traceability | |
| The published data contract that the HMI reads | |

Core [§1.1](../../Fraktal_Core_Part_I.md#11-project-description--objectives)
states this as the project's first objective: standardisation is paid once per
reusable module type, never once per step, station or screen.

## The HMI finds your machine by itself

There are no HMI screens to draw. Every module publishes the same
self-describing contract, and one generic HMI connects to the PLC, reads that
contract and builds its views from it: the plant overview, the module tree,
each module's detail tabs and the mode rail. A module you add to the PLC
appears on the HMI without any HMI work.

The HMI never decides anything itself. Every command goes to the PLC, which
checks the mode, the user's access, the interlocks and the release conditions
again, and may refuse. See [What the HMI does](../HMI/WHAT_THE_HMI_DOES.md).

## How the HMI reaches the PLC

The HMI is the same for every brand; only the connection differs.

| PLC brand | Connection |
|---|---|
| TwinCAT 3 | ADS (`ads://`), directly from the Windows HMI |
| Siemens TIA Portal | The CPU's web server (`s7web://`), directly from the Windows HMI |
| Allen-Bradley | EtherNet/IP (`cip://`), through the Fraktal **gateway** |

The **gateway** is a headless Windows or Linux service. Each instance holds one
PLC session and can also serve the HMI to web browsers. An instance accepts
operator commands only when it was given a **write root**; without one it is
read-only and refuses every command before the PLC sees it. See
[Security and write posture](../HMI/SECURITY.md).

## Simulation first, real I/O later

Every starter runs on a simulated target first: a TwinCAT usermode runtime, an
S7-1500 in S7-PLCSIM Advanced, or a ControlLogix controller in FactoryTalk
Logix Echo. The modules run unchanged against simulated or real I/O through
the **HAL** (hardware abstraction layer).

Each starter selects simulation with the build constant `USE_SIMULATION`,
`TRUE` by default. It is declared as a **commissioning gate**, so while it is
active the HMI shows a permanent strip: "Commissioning build — this station is
not running its production software". Switching to real I/O is a change in
the source and a new download, never a click on the HMI, and it goes through
your brand's deployment guide. See
[System health and commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates).

## When something stops

Fraktal answers two questions automatically, without code written per step:

- **Why did it stop?** When a sequence waits too long, the Unit names the step,
  the module it waits for and that module's own **first-out** reason, for
  example *Step 200 Clamp stalled → awaiting ClampStation.CLAMP →
  InfeedUnit.ClampStation.CylB: cylinder did not reach extended*
  ([Annex C](../../Annexes/Annex_C_Station_Unit.md)). See Core
  [§6.9](../../Fraktal_Core_Part_I.md#69-step-diagnostic-contract-resolving-the-lean-vs-diagnosable-dilemma).
- **Why won't it start?** Pressing a blocked control opens the **release
  report**: every unmet condition at once, each naming the module that owns
  it. See [Why is it blocked?](../HMI/MANUAL_COMMANDS.md#why-is-it-blocked).

## Safety stays where it belongs

Fraktal is not a safety product. The certified safety system keeps every
safety function; the PLC application and the HMI read its state and never
reset, bridge, mute or bypass it. See Core
[§9.1](../../Fraktal_Core_Part_I.md#91-separation-of-safety-and-standard-logic).

## Where to go next

1. Look around the HMI without a PLC: the
   [browser demo](https://fraktalautomation.com/demo) simulates a richer plant.
2. Learn the words: the [glossary](GLOSSARY.md) maps Fraktal's terms to ISA-88,
   PLCopen and your PLC's own.
3. Build the starter for your PLC: [Quick start](../QUICK_START.md).
4. Stuck? Look up the symptom in [Troubleshooting](TROUBLESHOOTING.md).
