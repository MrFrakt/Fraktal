# Specification

The root of this directory contains the standard and its machine-readable contracts. Procedures live in `Guides/`, worked examples in `Annexes/`, and dated acceptance records in `Evidence/`.

| Document | Purpose |
|---|---|
| [Fraktal Core, Part I](Fraktal_Core_Part_I.md) | Platform-neutral requirements and module/command/diagnostic contracts |
| [TwinCAT binding, Part II](Fraktal_TC3_Part_II.md) | TwinCAT-specific implementation requirements |
| [HMI contract](HMI_CONTRACT.md) | Published symbols and generic UI behavior |
| [OPC UA and transport contract](OPCUA_TRANSPORT.md) | Discovery, read tiers, manifests and transport profiles |
| [Safety and control power](SAFETY_AND_CONTROL_POWER_PROFILE.md) | The ordinary-control interface to the station's safety/control-power design |
| [Localization and module content](LOCALIZATION_AND_MODULE_CONTENT.md) | Localization and content ownership |
| [Reason rationalization](reason_rationalization.json) | Machine-readable diagnostic reason policy |
| [Annexes](Annexes/) | Worked examples exercising the contracts |

The Allen-Bradley and Siemens draft bindings are deferred from Alpha 1 to Alpha 2, together with their public native-authoring models. Existing HMI/gateway transport code does not imply that a released PLC binding and starter for every transport are included.

Start deployment with [the first-project guide](Guides/FIRST_PROJECT_GUIDE.md), and contribution work with [the engineering rules](../ENGINEERING_RULES.md). Normative requirements remain in the standard; guides explain how to apply them.
See [HMI form authoring](Guides/HMI_FORM_AUTHORING.md) for custom forms and cards.

Evidence is append-only. Public summaries and their companion records preserve the bytes and hashes from their original runs. See [the evidence policy](Evidence/README.md) for scope and access to underlying records.
