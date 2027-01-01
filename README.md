# Fraktal

A standard and reference implementation for composing PLC equipment from reusable Control Modules, Equipment Modules and Units. A generic operator HMI discovers their published contracts and renders the module forest, commands, diagnostics and sequence views.

Documentation and tutorials: **[fraktalautomation.org](https://fraktalautomation.org)**.

**Alpha 1.** This repository contains the TwinCAT libraries, the Siemens and Allen-Bradley runtime libraries, and three-module starters for [TwinCAT 3](FraktalCore/PLC/TwinCAT/Starter/README.md), [Siemens TIA Portal](FraktalCore/PLC/Siemens/Starter/README.md) and [Allen-Bradley Studio 5000](FraktalCore/PLC/Allen-Bradley/Starter/README.md), with native tests and the generic HMI/gateway. [Versions and compatibility](Specification/COMPATIBILITY.md) lists what each starter has passed. Dated evidence states the scope actually built and run.

## Start here

1. Follow [the Quick Start](Specification/Guides/QUICK_START.md): it opens the starter of your PLC brand and connects the HMI. The starters are for [TwinCAT 3](FraktalCore/PLC/TwinCAT/Starter/README.md), [Siemens TIA Portal](FraktalCore/PLC/Siemens/Starter/README.md) and [Allen-Bradley Studio 5000](FraktalCore/PLC/Allen-Bradley/Starter/README.md).
2. Read [the Core model](Specification/Fraktal_Core_Part_I.md) and the binding of your brand: [TwinCAT](Specification/Fraktal_TC3_Part_II.md), [Allen-Bradley](Specification/Fraktal_AB_Part_III.md) or [Siemens](Specification/Fraktal_TIA_Part_IV.md). On TwinCAT, [the first-project guide](Specification/Guides/FIRST_PROJECT_GUIDE.md) takes you from the starter to your own machine.
3. Install, connect and operate [the HMI](Specification/Guides/HMI/WHAT_THE_HMI_DOES.md), or follow [the web gateway deployment guide](Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md). To build or change the HMI itself, read [its developer README](FraktalCore/HMI/README.md).
4. Read [the engineering rules](ENGINEERING_RULES.md) before changing the framework and [the contribution terms](CONTRIBUTING.md) before submitting work.

## The model

| Tier | Owns | May contain |
|---|---|---|
| Unit | Mode and continuous operation | Units, EMs, CMs |
| Equipment Module | Bounded commands | EMs and CMs |
| Control Module | Device behavior at a HAL boundary | No modules |

Every module presents configuration, command parameters, command results and current derived status through one data contract. The shared base classes own the command handshake, lifecycle, diagnostics and recovery. Application code supplies device behavior, sequence steps, named interlocks, I/O wiring and configuration.

The HMI uses the published model, so adding an equipment module does not require a new station-specific screen. The PLC remains the authority for command releases, regardless of the client's display or transport.

## Public source layout

| Location | Content |
|---|---|
| `Specification/` | Standard, contracts, worked examples and human guides |
| `Specification/Evidence/` | Curated acceptance summaries and companion records |
| `FraktalCore/PLC/TwinCAT/Framework/` | Core and Modules source libraries |
| `FraktalCore/PLC/TwinCAT/Tests/` | Aggregate framework TcUnit project |
| `FraktalCore/PLC/TwinCAT/Starter/` | One Cell Unit, Pusher EM and library Cylinder CM; separate native acceptance tests |
| `FraktalCore/PLC/TwinCAT/Tests/Templates/` | Copy templates for a new control module, equipment module or Unit |
| `FraktalCore/PLC/TwinCAT/tools/` | Public source checks, graph readers and native verification helpers |
| `FraktalCore/PLC/Siemens/Library/` | TIA Portal runtime sources (SCL) |
| `FraktalCore/PLC/Siemens/Starter/` | The TIA Portal starter: the same Cell, Pusher and Cylinder, with its tests and hand-authoring guide |
| `FraktalCore/PLC/Siemens/Tests/Templates/` | Copy templates for a new control module, equipment module or Unit in TIA Portal |
| `FraktalCore/PLC/Siemens/tools/` | The standalone TIA source lint |
| `FraktalCore/PLC/Allen-Bradley/Library/` | The released Allen-Bradley runtime library (L5X) |
| `FraktalCore/PLC/Allen-Bradley/Starter/` | The Studio 5000 starter (L5X) and its hand-authoring guide |
| `FraktalCore/PLC/Allen-Bradley/Templates/` | Copy templates for Studio 5000 (L5X): a control module, an equipment module and a Unit |
| `FraktalCore/PLC/Allen-Bradley/tools/` | The public L5X lint, and the tools that rename the templates, add a Unit and make one more value editable |
| `FraktalCore/HMI/` | Flutter HMI, native transport adapters, gateway and packaging |
| `tools/` | Cross-artifact consistency checks |

The Siemens TIA Portal and Allen-Bradley starters ship in Alpha 1 with their runtime libraries and hand-authoring guides; each was qualified on the simulated target that [Versions and compatibility](Specification/COMPATIBILITY.md) names (S7-PLCSIM Advanced, FactoryTalk Logix Echo). Their bindings are younger than TwinCAT's: each starter's README lists what is qualified and what is still open. A physical controller is commissioned with your own checks.

## Verify a checkout

Use the commands in [ENGINEERING_RULES.md](ENGINEERING_RULES.md), selecting the public check profile for a public checkout. The CI source is `.github/workflows/ci.yml`. Hosted source/HMI/gateway jobs and licensed native PLC compilation/runtime acceptance are distinct; a skipped native job does not establish PLC qualification.

Build/install Core before Modules and reload application placeholders. For HMI work use the Flutter SDK pinned by CI and enforce the committed lockfile. Native loopback TLS tests generate their own temporary identity with OpenSSL; see [the test fixture guide](FraktalCore/HMI/test/fixtures/tls/README.md).

## Acceptance and limitations

The [evidence summaries](Specification/Evidence/) identify compiler/runtime versions, source revisions, results and raw-file hashes. They distinguish a native object check, a usermode runtime test and physical commissioning. Records are append-only; corrections get superseding records.

Fraktal is not a safety controller. Physical output authority, electrical mappings and safety-system integration require station-specific commissioning. Simulation and ordinary HMI hold-to-run do not validate those functions.

## Downloads

Each file on a [release page](https://github.com/MrFrakt/Fraktal/releases) has a published SHA-256. [VERIFY.md](VERIFY.md) shows how to check it on Windows, Linux and macOS, and how to rebuild a starter archive from this repository.

## License

Fraktal is licensed under the GNU Affero General Public License v3 (AGPLv3). See [LICENSE](LICENSE), [NOTICE](NOTICE) and [LICENSING.md](LICENSING.md) for the applicable version grant, source-distribution requirements and third-party terms. Public release licensing changes require their own reviewed notices; this documentation update does not change a grant.
