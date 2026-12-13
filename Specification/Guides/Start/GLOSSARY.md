# Glossary for automation engineers

Fraktal's words, in the terms a PLC programmer already knows. Where Fraktal
takes a term from a published standard (ISA-88, PLCopen, ISA-18.2), the entry
says so. The authoritative definitions are in Core
[§1.6 Definitions & abbreviations](../../Fraktal_Core_Part_I.md#16-definitions--abbreviations)
and the sections each entry links.

## The module model

| Term | Meaning | Defined in |
|---|---|---|
| Module | A function block that follows the Fraktal contract. Every module is one of three kinds: Unit, Equipment Module or Control Module. | [Core §3.1](../../Fraktal_Core_Part_I.md#31-overview) |
| Unit | The module that owns a station: its modes and the step sequence that runs from Start to Stop. It is the ISA-88 Unit, and it is recursive: a Unit may contain other Units. Fraktal folds the ISA-88 Process Cell into the top Unit. | [Core §3.1](../../Fraktal_Core_Part_I.md#31-overview) |
| Equipment Module (EM) | A bounded function with discrete commands, built from devices, for example a clamp or a pusher. It is the ISA-88 Equipment Module. Its commands can also be run one at a time in MANUAL. | [Core §3.1](../../Fraktal_Core_Part_I.md#31-overview) |
| Control Module (CM) | One device on one I/O channel: a cylinder, a valve, a sensor, a drive. It is the ISA-88 Control Module and the leaf of the tree. | [Core §3.1](../../Fraktal_Core_Part_I.md#31-overview) |
| Root Unit | A Unit with no parent. It represents one independently controlled station. | [Core §3.1](../../Fraktal_Core_Part_I.md#31-overview) |
| Forest | All root Units of one PLC program, with their trees. One PLC may run several stations side by side. | [Core §1.6](../../Fraktal_Core_Part_I.md#16-definitions--abbreviations) |
| Module type | A reusable module definition, written and tested once and then declared wherever it is needed. In TwinCAT 3 it is a function block that extends `FB_ControlModuleBase`, `FB_EquipmentModuleBase` or `FB_UnitBase`; in TIA Portal an FB with a generated `FRK_Begin`/`FRK_End` lifecycle; in Studio 5000 an Add-On Instruction with a generated `Begin`/`End` lifecycle. | [Module architecture](../Station/MODULE_ARCHITECTURE.md#per-brand) |
| Binding | How Fraktal is implemented on one PLC platform: TwinCAT 3, Allen-Bradley Logix or Siemens TIA Portal. Each binding has its own Part of the specification. | [Core §1.1](../../Fraktal_Core_Part_I.md#11-project-description--objectives) |
| Starter | The small example station each brand's quick start builds: `Cell` (Unit) → `Pusher` (EM) → `Cylinder` (CM). | [Quick start](../QUICK_START.md) |

## Commands, modes and sequences

| Term | Meaning | Defined in |
|---|---|---|
| Command handshake | How every command runs: `Execute` starts it, then `Busy`, and finally `Done`, `Error` or `Aborted`; `Abort` requests a controlled stop. The vocabulary is PLCopen's. | [Core §6.1](../../Fraktal_Core_Part_I.md#61-command-execution-model-plcopen-handshake) |
| `ExecState` | One derived state for a command or module: `READY`, `BUSY`, `DONE`, `ERROR` or `ABORTED`. The HMI shows it. | [Core §6.1](../../Fraktal_Core_Part_I.md#61-command-execution-model-plcopen-handshake) |
| Mode | What a Unit is doing, typically AUTO, MANUAL, HOME or CHANGEOVER. MANUAL has no sequence; a mode with a sequence runs it from Start until Stop. PackML's state model is an optional overlay, not the base model. | [Run a Unit](../HMI/RUN_A_UNIT.md), [Core §6.6](../../Fraktal_Core_Part_I.md#66-optional-packml-overlay) |
| Sequence (chain) | The steps a Unit's mode runs. You write it in ST, SFC or Ladder; all three meet the same contract. | [Write sequences](../Station/SEQUENCES.md), [Core §6.8](../../Fraktal_Core_Part_I.md#68-sequence-implementation-languages) |
| Manual command | A command an operator runs by hand from the HMI in MANUAL. It goes through the module, so its interlocks, diagnostics and timing still apply, unlike forcing an output. | [Manual and held commands](../HMI/MANUAL_COMMANDS.md) |
| Model | What a root Unit is set up to produce. Selecting a model (a changeover) loads the recipe of every module beneath that root. | [Core §3.1](../../Fraktal_Core_Part_I.md#31-overview), [Core §3.8](../../Fraktal_Core_Part_I.md#38-recipe--type-data-and-its-source) |
| Recipe (type data) | The parameters that shape a module's behaviour for one model. Their source can be local or remote. | [Core §3.8](../../Fraktal_Core_Part_I.md#38-recipe--type-data-and-its-source) |
| Parameter set | A whole machine's parametrization, saved, moved and restored as one named thing. | [Core §3.8b](../../Fraktal_Core_Part_I.md#38b-persistence-lifecycle-and-parameter-sets) |
| `ParCfg`, `ParCmd`, `OutCmd`, `OutImm` | The four structures every module exposes: configuration (`ParCfg`, applied on Start), command parameters (`ParCmd`, latched on `Execute`), command results (`OutCmd`, valid after `Done`) and cyclic status (`OutImm`, refreshed every scan). | [Core §3.12](../../Fraktal_Core_Part_I.md#312-standard-object-data-contract) |

## Conditions and diagnostics

| Term | Meaning | Defined in |
|---|---|---|
| Permissive | A condition that must be met to start an action. | [Core §7.1](../../Fraktal_Core_Part_I.md#71-definitions) |
| Interlock | A condition that must be met to start an action and stay met while it runs. If it drops, the output stops at once. | [Core §7.1](../../Fraktal_Core_Part_I.md#71-definitions) |
| Held | The state of a command whose interlock dropped for an expected reason the operator or the process can restore. It resumes when the same interlock returns. Held is not a fault. | [Core §7.1](../../Fraktal_Core_Part_I.md#71-definitions), [Interlocks](../Station/INTERLOCKS.md#held-is-not-a-fault) |
| First-out | The single first reason a module is not done, which every module computes each scan and publishes as `Status.Diagnostic`. | [Core §6.9](../../Fraktal_Core_Part_I.md#69-step-diagnostic-contract-resolving-the-lean-vs-diagnosable-dilemma) |
| Stall reason | What a Unit publishes when a step waits too long: the step, the module and command it awaits, and that module's first-out. It is generated, not written per step. | [Core §6.9](../../Fraktal_Core_Part_I.md#69-step-diagnostic-contract-resolving-the-lean-vs-diagnosable-dilemma) |
| Release report | The answer to "why is this blocked?": every unmet precondition of an action at once (mode, access, a blocking alarm, each failed interlock), each naming the module that owns it. The PLC uses the same report to decide, so the HMI cannot disagree with the machine. | [Core §7.8](../../Fraktal_Core_Part_I.md#78-release-reporting-why-is-this-blocked), [Why is it blocked?](../HMI/MANUAL_COMMANDS.md#why-is-it-blocked) |
| Reason code | The number behind every diagnostic, the PLCopen `ErrorID`, taken from the named `E_Reason` enumeration rather than typed by hand. The full diagnostic also carries the source module and a description. | [Core §8.8](../../Fraktal_Core_Part_I.md#88-reason-codes--message-generation) |
| Alarm and event | An entry that needs an operator action is an alarm; one without an operator action is an event, logged rather than annunciated. Alarms are rationalized as ISA-18.2 describes. | [Core §8.9](../../Fraktal_Core_Part_I.md#89-alarm-philosophy--rationalization) |
| Shelving | Silencing a known, standing alarm's annunciation for a while, so it does not bury new ones. The alarm stays in the list. | [Events, alarms and shelving](../HMI/EVENTS_AND_ALARMS.md#shelve-an-alarm), [Core §8.10](../../Fraktal_Core_Part_I.md#810-alarm-governance-and-optional-performance-profile) |
| Operator reset | Clears a latched fault and the commands left asserted on a Unit. It clears the latch, never the condition: a cause that is still there is reported again at once. | [Reset after a fault](../HMI/MANUAL_COMMANDS.md#reset-after-a-fault) |

## Commissioning and I/O

| Term | Meaning | Defined in |
|---|---|---|
| HAL | The hardware abstraction layer between a Control Module and its I/O. It lets every module run unchanged against simulated or real I/O. | [Core §1.6](../../Fraktal_Core_Part_I.md#16-definitions--abbreviations), [I/O architecture](../IO_ARCHITECTURE.md) |
| `USE_SIMULATION` | Each starter's build constant that selects simulated I/O. It is `TRUE` by default and is a commissioning gate. | [TwinCAT starter](../../../FraktalCore/PLC/TwinCAT/Starter/README.md#start-your-own-station) |
| Commissioning gate (engineering gate) | A deliberate, temporary departure from the production build, such as simulation or output forcing. It is a compile-time constant, never an HMI setting; the station lists every active gate in its engineering-gate register, and the HMI shows a permanent strip that cannot be dismissed or shelved. | [Core §7.5.1](../../Fraktal_Core_Part_I.md#751-engineering-gates-are-build-constants-and-they-are-declared), [Commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates) |
| Nameplate | A module's identity: manufacturer, product, serial number, versions and a documentation link. | [Core §3.10.1](../../Fraktal_Core_Part_I.md#3101-digital-nameplate-asset-identity) |

## The HMI and its connection

| Term | Meaning | Defined in |
|---|---|---|
| Self-Description Service | What a station publishes about itself: its modules, their values, quality, commands and acknowledgments. The generic HMI builds its views from it. | [Core §3.10](../../Fraktal_Core_Part_I.md#310-fraktal-self-description-service-and-flutter-auto-discovery) |
| Configuration manifest | The bounded, revisioned description of what a root Unit lets a client edit, served on demand rather than every scan. | [Core §3.10.2](../../Fraktal_Core_Part_I.md#3102-bounded-configuration-manifest-and-typed-write-capabilities) |
| Request mailbox | The only way the HMI writes to a PLC: a request to the root Unit, carrying a sequence number, that counts only when the PLC acknowledges that sequence. There is no generic tag write, and nothing is queued across a lost connection. | [Security and write posture](../HMI/SECURITY.md#what-the-hmi-can-write) |
| Gateway | A headless service that holds one PLC session and serves the protocol the web HMI uses; with a web root it also serves the web HMI itself. One instance per PLC. To command an Allen-Bradley controller, the HMI goes through a gateway; a direct desktop CIP connection is read-only. | [Gateway reference](../../../FraktalCore/HMI/gateway/DEPLOYMENT.md) |
| Write root (`--write-root`) | The root Unit a gateway instance may send operator commands to. Without one, the instance is read-only and refuses every command before it reaches the PLC. | [Security and write posture](../HMI/SECURITY.md#choose-the-posture) |
| Access level | Operator, Technician, Engineer or Administrator. The PLC keeps, for each gated action, the minimum level a user needs; users and their PINs live on the PLC, never in the HMI. | [Users and access](../HMI/USERS_AND_ACCESS.md), [Core §7.7](../../Fraktal_Core_Part_I.md#77-user-access-levels-gated-actions) |
