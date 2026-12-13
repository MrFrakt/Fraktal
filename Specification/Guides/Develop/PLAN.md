# Plan the project

Plan a station before anyone writes code: what it does, which PLC it runs on,
which facts you still need, and which modules already exist. Most of what goes
wrong later starts as an assumption nobody wrote down here. Mark an answer you
do not have yet as **unknown** rather than guessing it.

## Scope the station

- **The machine's job.** What the station does in AUTO, which other modes it
  needs (MANUAL, HOME, a changeover, cleaning), and how it starts and stops.
- **The module tree.** Break the station into root Units, equipment modules
  and control modules: a Unit owns modes and the sequence, an equipment module
  a bounded function with commands, a control module one device. A program may
  host several root Units side by side; each keeps its own mode and identity.
  [Module architecture and lifecycle](../Station/MODULE_ARCHITECTURE.md)
  explains the tiers.
- **What is shared.** A cage or cell whose safety and control power serves
  several Units is one control domain, not a parent Unit
  ([safety and control power](../../SAFETY_AND_CONTROL_POWER_PROFILE.md#2-control-domains-and-two-levels-of-energy-control)).
  Values shared along a production line are line data, not a Unit
  ([configure and parametrize](../Station/CONFIGURE.md)).
- **What the operator does.** Manual functions, the decisions a sequence asks
  the operator, and the conditions that must hold before each action.

## Choose a PLC brand

Fraktal has a starter and a binding for TwinCAT 3, Siemens TIA Portal and
Allen-Bradley Studio 5000. They are not at the same stage, and not every
feature exists on every brand. Check each feature your station needs in
[Features by PLC brand](../../COMPATIBILITY.md#features-by-plc-brand), and the
engineering tool, controller and licences in
[Requirements](../../COMPATIBILITY.md#requirements), before you commit to a
brand. A feature marked ◐ has a stated limit: read its note.

An Allen-Bradley project answers two more questions before anything else, and
records the answers: is the gateway **read-only or write-enabled**, and which
**controller baseline** does it target. Neither has a default
([Deploy an Allen-Bradley station](../AB_FIRST_DEPLOYMENT.md#1-answer-two-questions-first)).

## Collect the inputs

Collect these before implementation, or mark each one unknown:

| Area | What to collect |
|---|---|
| Platform | Engineering tool and runtime versions, controller model and firmware, operating system, runtime identity (for TwinCAT, the runtime and its ADS port) |
| I/O | The approved I/O list, terminal order and addresses, electrical tags, which signals are safety signals, and what happens when the fieldbus is lost |
| Model | The root Units and their modules, modes, commands, manual functions, recipes and the release conditions of each action |
| Safety | E-stops, guards, light curtains, two-hand controls, safe valve or drive outputs, and how reset, bridging and muting behave |
| Network and HMI | Network addresses and conduits, the PLC transport, the HMI platforms, the station's languages, and which root Units each HMI shows |
| Security | The target security level, the user roles, who owns credentials and certificates, and whether the work is commissioning or production |
| Retained data | Where it lives (a folder on the controller, retentive memory or an external store) and what the station does when a configuration is lost: start with defaults and say so, or block Start until someone acknowledges it |

An unknown mechanical or naming detail can wait behind configuration. An
unknown safety authority or an unclear output polarity stays fail-closed until
someone with the authority settles it.

## Check every device against the module catalog

For each device in the plan, look it up in the
[reusable module catalog](../../../FraktalCore/PLC/TwinCAT/Framework/MODULE_CATALOG.md).
A catalog type already carries the command handshake, its diagnostics and its
published data, so the project adds only sequences and wiring. The catalog's
brand columns say whether the same type exists on Siemens TIA Portal and
Allen-Bradley. A device with no type there needs a new module type, which is
written once and tested on its own ([Author a module](../../../FraktalCore/PLC/TwinCAT/scaffold/FB_TemplateCM/SKELETON.md)):
plan the time for it.

## Project checklist

- [ ] The machine's job, modes and operator functions are written down.
- [ ] The module tree is drawn: root Units, equipment modules, control modules.
- [ ] Shared control domains and line data are identified.
- [ ] The PLC brand is chosen, and every needed feature is ✔ or an accepted ◐ for it.
- [ ] Allen-Bradley only: the write posture and controller baseline are decided and recorded.
- [ ] Every input in the table is known or marked unknown, with an owner.
- [ ] Every device maps to a catalog type, or a new type is planned.
- [ ] The safety concept has a named owner outside the standard PLC program.

Next: [set up the engineering workstation](STEP_2_SETUP.md).
