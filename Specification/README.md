# Specification

The root of this directory contains the standard and its machine-readable contracts. Procedures live in `Guides/`, worked examples in `Annexes/`, and dated acceptance records in `Evidence/`.

| Document | Purpose |
|---|---|
| [Fraktal Core, Part I](Fraktal_Core_Part_I.md) | Platform-neutral requirements and module/command/diagnostic contracts |
| [TwinCAT binding, Part II](Fraktal_TC3_Part_II.md) | TwinCAT-specific implementation requirements |
| [Allen-Bradley binding, Part III](Fraktal_AB_Part_III.md) | Studio 5000 implementation requirements |
| [Siemens binding, Part IV](Fraktal_TIA_Part_IV.md) | TIA Portal implementation requirements |
| [HMI contract](HMI_CONTRACT.md) | Published symbols and generic UI behavior |
| [OPC UA and transport contract](OPCUA_TRANSPORT.md) | Discovery, read tiers, manifests and transport profiles |
| [Safety and control power](SAFETY_AND_CONTROL_POWER_PROFILE.md) | The ordinary-control interface to the station's safety/control-power design |
| [Localization and module content](LOCALIZATION_AND_MODULE_CONTENT.md) | Localization and content ownership |
| [Reason rationalization](reason_rationalization.json) | Machine-readable diagnostic reason policy |
| [Reason catalog](REASON_CATALOG.md) | Every reason code with its cause and remedy |
| [Versions and compatibility](COMPATIBILITY.md) | Released versions, tested combinations and features per brand; also as [JSON](compatibility.json) |
| [Annexes](Annexes/) | Worked examples exercising the contracts |

Start with [the Quick Start](Guides/QUICK_START.md), which leads to the starter of each PLC brand, and contribution work with [the engineering rules](../ENGINEERING_RULES.md). Normative requirements remain in the standard; guides explain how to apply them.
See [HMI form authoring](Guides/HMI_FORM_AUTHORING.md) for custom forms and cards.

Evidence is append-only. Public summaries and their companion records preserve the bytes and hashes from their original runs. See [the evidence policy](Evidence/README.md) for scope and access to underlying records.
