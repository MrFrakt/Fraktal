# Fraktal

A standard and reference implementation for composing PLC equipment from reusable Control Modules, Equipment Modules and Units. A generic operator HMI discovers their published contracts and renders the module forest, commands, diagnostics and sequence views.

Documentation and tutorials: **[fraktalautomation.org](https://fraktalautomation.org)**.

**Alpha 1.** This repository contains the TwinCAT libraries and three-module starters for [TwinCAT 3](FraktalCore/PLC/TwinCAT/Starter/README.md), [Siemens TIA Portal](FraktalCore/PLC/Siemens/Starter/README.md) and [Allen-Bradley Studio 5000](FraktalCore/PLC/Allen-Bradley/Starter/README.md), with native tests and the generic HMI/gateway. [Versions and compatibility](Specification/COMPATIBILITY.md) lists what each starter has passed. Dated evidence states the scope actually built and run.

## Start here

1. Read [the Core model](Specification/Fraktal_Core_Part_I.md) and [TwinCAT binding](Specification/Fraktal_TC3_Part_II.md).
2. Follow [the first-project guide](Specification/Guides/FIRST_PROJECT_GUIDE.md) and [TwinCAT build instructions](FraktalCore/PLC/TwinCAT/README.md).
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
| `FraktalCore/PLC/TwinCAT/scaffold/` | Copy template for implementing a new CM type |
| `FraktalCore/PLC/TwinCAT/tools/` | Public source checks, graph readers and native verification helpers |
| `FraktalCore/HMI/` | Flutter HMI, native transport adapters, gateway and packaging |
| `tools/` | Cross-artifact consistency checks |

The Allen-Bradley and Siemens draft PLC bindings are deferred to Alpha 2 with their public hand-authoring models. Existing transport adapters in the HMI/gateway have their own qualified scope; they do not constitute a released starter/runtime for either binding.

## Verify a checkout

Use the commands in [ENGINEERING_RULES.md](ENGINEERING_RULES.md), selecting the public check profile for a public checkout. The CI source is `.github/workflows/ci.yml`. Hosted source/HMI/gateway jobs and licensed native PLC compilation/runtime acceptance are distinct; a skipped native job does not establish PLC qualification.

Build/install Core before Modules and reload application placeholders. For HMI work use the Flutter SDK pinned by CI and enforce the committed lockfile. Native loopback TLS tests generate their own temporary identity with OpenSSL; see [the test fixture guide](FraktalCore/HMI/test/fixtures/tls/README.md).

## Acceptance and limitations

The [evidence summaries](Specification/Evidence/) identify compiler/runtime versions, source revisions, results and raw-file hashes. They distinguish a native object check, a usermode runtime test and physical commissioning. Records are append-only; corrections get superseding records.

Fraktal is not a safety controller. Physical output authority, electrical mappings and safety-system integration require station-specific commissioning. Simulation and ordinary HMI hold-to-run do not validate those functions.

## License

Fraktal is licensed under the GNU Affero General Public License v3 (AGPLv3). See [LICENSE](LICENSE), [NOTICE](NOTICE) and [LICENSING.md](LICENSING.md) for the applicable version grant, source-distribution requirements and third-party terms. Public release licensing changes require their own reviewed notices; this documentation update does not change a grant.
