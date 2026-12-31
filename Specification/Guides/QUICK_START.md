# Quick start: choose your PLC

Every Fraktal quick start builds the same small station from a starter project for one PLC brand: one Unit, one equipment module and one control module.

```text
Cell [Unit]
└─ Pusher [EM]
   └─ Cylinder [CM]
```

You copy the starter, build it in your PLC's own engineering tool, run it on a simulated target, connect the generic HMI and operate it. Then you start your own station from the copy, and later deploy it to real hardware.

## Choose your PLC brand

| Brand | Engineering tool | Simulated target | The HMI connects over | Quick start |
|---|---|---|---|---|
| TwinCAT 3 | TwinCAT XAE | A TwinCAT usermode runtime on the engineering PC | ADS (`ads://`), directly from the Windows HMI | [TwinCAT starter](../../FraktalCore/PLC/TwinCAT/Starter/README.md) |
| Siemens TIA Portal | TIA Portal | An S7-1500 in S7-PLCSIM Advanced | The CPU's web server (`s7web://`), directly from the Windows HMI | [TIA starter](../../FraktalCore/PLC/Siemens/Starter/README.md) (preview, sources only) |
| Allen-Bradley | Studio 5000 Logix Designer | A ControlLogix controller in FactoryTalk Logix Echo | EtherNet/IP (`cip://`), through the Fraktal gateway; read-only unless you enable writes | [Allen-Bradley starter](../../FraktalCore/PLC/Allen-Bradley/Starter/README.md) (preview) |

Each brand has its own starter, engineering tool and version. Which versions a quick start applies to, and which combinations were run together, is listed in [Versions and compatibility](../COMPATIBILITY.md); what each brand needs installed is in its *Install and prerequisites* topic.

## The same topics for every brand

Each brand's quick start is grouped by topic, in this order:

1. Install and prerequisites
2. Open and build the starter project
3. Run it on a simulated target
4. Connect the generic HMI
5. Operate the example
6. Start your own station
7. Verify a changed copy

The Allen-Bradley quick start adds a troubleshooting topic for the Studio import and download.

Three steps follow the topics, for every brand:

| Next step | TwinCAT 3 | Siemens TIA Portal | Allen-Bradley |
|---|---|---|---|
| Add a module and rename the root | [Hand-authoring](../../FraktalCore/PLC/TwinCAT/Starter/HAND_AUTHORING.md) | [Hand-authoring](../../FraktalCore/PLC/Siemens/Starter/HAND_AUTHORING.md) | [Hand-authoring](../../FraktalCore/PLC/Allen-Bradley/Starter/HAND_AUTHORING.md) |
| Deploy to real hardware | [First project and deployment](FIRST_PROJECT_GUIDE.md) | [Deploy to a real CPU](TIA_FIRST_DEPLOYMENT.md) (draft) | [Deploy to a real controller](AB_FIRST_DEPLOYMENT.md) (draft) |
| See every step illustrated | [Starter chapter](Tutorials/B/TwinCAT/STARTER.md) | [TIA chapter](Tutorials/B/Siemens/STARTER.md) | [Allen-Bradley chapter](Tutorials/B/AllenBradley/STARTER.md) |

The HMI is the same for every brand; only the connection differs. Install it with the [Windows installer quick start](HMI/WINDOWS_QUICKSTART.md), or follow its illustrated [shared HMI chapter](Tutorials/B/Shared/STARTER_HMI.md), which connects to TwinCAT so far. [What the HMI does](HMI/WHAT_THE_HMI_DOES.md) introduces the HMI manual.

The [browser demo](https://fraktalautomation.com/demo) is a simulation of a richer plant. Use it to explore the HMI; use a native starter to prove PLC behavior.

> **Tutorial status:** the TwinCAT, TIA and Allen-Bradley chapters and the shared HMI chapter are released, with every picture approved. The TIA chapters show starter 0.2.2; with the current 0.3.0 the library has 164 source files instead of 161 (135 in the first batch and 29 in the second), and the code of `FB_PusherEM` and `FB_CellUnit` is shorter. The Allen-Bradley chapters show starter 0.2.13. Five of their 128 pictures were taken with it; a written comparison covers the other 123, taken with 0.2.12. No second person has repeated a chapter on a clean machine yet. The Allen-Bradley chapters were captured on a development host; the three TIA chapters were captured on the qualified capture machine. Neither deployment guide has been walked on physical hardware: the TIA guide is checked on TIA Portal V20 and S7-PLCSIM Advanced only, the Allen-Bradley guide on FactoryTalk Logix Echo only. Each says so at its top.

## Siemens TIA Portal

The Siemens starter is distributed as sources only: the starter's blocks and the Fraktal/TIA runtime library, as SCL, UDT and DB source files, plus two SimaticML (`.xml`) blocks, the GRAPH and LAD renditions of the AUTO chain. There is no TIA project archive to download. You create your own project in TIA Portal, add the runtime library sources and then the starter sources as external source files, and generate the blocks from them; the two `.xml` blocks are imported through the *Version control interface*. The starter is qualified on an isolated simulated CPU 1516-3 PN/DP in S7-PLCSIM Advanced.

The [illustrated TIA chapter](Tutorials/B/Siemens/STARTER.md) shows every step from the new project to a first look in a watch table, where the nameplate shows the starter's software version. The [starter README](../../FraktalCore/PLC/Siemens/Starter/README.md) continues with the generic HMI. TIA Portal reaches the simulated CPU over PLCSIM (Softbus); the HMI cannot, and connects through the instance's isolated TCP/IP adapter. Its first check writes a Pusher dwell of 400 ms, reads it back, and compares GoodCount with the completed AUTO cycles. The [TIA Portal and s7web workflow](TIA_PORTAL_WORKFLOW.md) collects the engineering and connection mechanics in one place; its banner says which parts are verified. Two companion chapters illustrate [operating the starter with the generic HMI](Tutorials/B/Siemens/STARTER_HMI.md) and [adding a module and renaming the root by hand](Tutorials/B/Siemens/HAND_AUTHORING.md).

## Allen-Bradley

The Allen-Bradley starter is distributed as `Starter.L5X` only. You import it in Studio 5000 Logix Designer, and Studio creates your own `.ACD` project from it. The [illustrated Allen-Bradley chapter](Tutorials/B/AllenBradley/STARTER.md) shows every step from the import to the starter running on an emulated FactoryTalk Logix Echo controller; the [starter README](../../FraktalCore/PLC/Allen-Bradley/Starter/README.md) continues with the generic HMI.

Every Allen-Bradley project records two decisions before its first download: whether the gateway is read-only or write-enabled, and which controller baseline it targets. The starter's *Install and prerequisites* topic asks both.

## After the quick start

[Build a station](Station/MODULE_ARCHITECTURE.md) explains the module model the starter uses, then how to [write sequences](Station/SEQUENCES.md) in ST, SFC and ladder, [interlocks and permissives](Station/INTERLOCKS.md), [configuration](Station/CONFIGURE.md) and [testing](Station/TEST_AND_VERIFY.md). Move to physical I/O only through your brand's deployment guide in the table above.
