# What's new

The milestones since the public revision of October 2026. The exact version of
every deliverable, and which combinations were run together, are in
[Versions and compatibility](../../COMPATIBILITY.md); this page links there
rather than repeating them.

## Starters for three PLC brands

Each brand now has a starter that builds the same small station, a Cell Unit
with a Pusher equipment module and a Cylinder control module, in the brand's
own engineering tool: TwinCAT 3 in XAE, Siemens TIA Portal from SCL sources on
S7-PLCSIM Advanced, and Allen-Bradley from `Starter.L5X` in Studio 5000 on
FactoryTalk Logix Echo. Each quick start runs it on a simulated target,
connects the generic HMI, and goes on to adding a module and renaming the root
by hand. Start at [Choose your PLC](../QUICK_START.md). How far each brand is
qualified is in
[Features by PLC brand](../../COMPATIBILITY.md#features-by-plc-brand).

## Less code in your own modules

On TwinCAT 3, a module registers its recipe and its command once in `Setup`,
and the base class loads the recipe and takes the manual commands. On Siemens, a
Unit needs four framework calls instead of eight, and an equipment module three.
On Allen-Bradley, a control module of your own has its own type name and up to
eight commands. Modules written before keep working on all three. The starters
that carry this are in [Versions and compatibility](../../COMPATIBILITY.md).

## Templates to copy

A control module, an equipment module and a Unit, small and complete, to copy
into your project and rename:
[TwinCAT 3](../../../FraktalCore/PLC/TwinCAT/Tests/Templates/README.md),
[Siemens](../../../FraktalCore/PLC/Siemens/Tests/Templates/README.md) and
[Allen-Bradley](../../../FraktalCore/PLC/Allen-Bradley/Templates/README.md).
Each set has its own tests and works as it is. On Allen-Bradley, two small
Python tools rename the copy, add a Unit to your station and make one more value
editable from the HMI.

## The Siemens library as one file

The Siemens runtime library is also a TIA Portal V20 global library, in one
file to open in TIA Portal instead of 170 sources to import. It matches starter
0.3.0. The [release](https://github.com/MrFrakt/Fraktal/releases/tag/library-tia-v0.2.0)
holds the file and the steps.

## Talk to a device over TCP

A text channel connects the PLC to a device that talks in lines of text, such as
a screwdriver controller or a scale. On
[TwinCAT 3](../../../FraktalCore/PLC/TwinCAT/Examples/TcpChannel/README.md) it is
a source file to copy, and it needs Beckhoff's TF6310. On
[Siemens](../../../FraktalCore/PLC/Siemens/Library/RuntimeCandidate/TEXT_CHANNEL.md)
it is part of the runtime library. Both were tested over TCP with a test program
in place of the device.

## Four ready devices for Siemens

The Siemens runtime library has an analog input, an air pressure monitor, a
two-hand start and a clamp with two cylinders. They use the command numbers,
reason codes and units of the TwinCAT devices. They were tested on a simulated
CPU, not on a physical one. Starter 0.3.0 and the one-file library 0.2.0 do not
contain them: take the sources from the repository.

## A ready analog input for Allen-Bradley

`AnalogInputV1` follows the TwinCAT analog input: scaling, adjustment at two points,
tare, filter, stability and range. It comes in a small station to copy, and it is not
in starter 0.2.14
([Analog input](../../../FraktalCore/PLC/Allen-Bradley/Templates/ANALOG_INPUT.md)).

## HMI without internet, and in Spanish

The browser HMI opens without internet: the gateway serves its drawing engine and
fonts. Since 0.2.2-alpha, the sentences and labels of the screens have a Spanish text,
as the fault reasons do. Mode names, module states and technical transport messages
stay in English. The Spanish has not been read by a native speaker yet. The language list
shows only languages that have texts. An imported Chinese, Japanese or Korean
translation still loads its fonts from the internet.

## Corrections after a code review

A review of the code found errors, and these are corrected in the sources:

- **TwinCAT 3:** a manual command now reaches every hook of a module in its first
  scan. A command to a cylinder or separator before `Setup` is refused; before, it
  stopped the PLC. A `SET` to an analog output before `Setup` is refused too; before,
  it reported `Done` without writing anything. Starter 0.2.6 has these corrections,
  with Core 0.29.2.0 and Modules 0.18.8.0. **Starter 0.2.5 does not have them.** To
  update a project, install Core first, then Modules, and rebuild; your own code stays
  as it is.
- **Siemens:** the text channel no longer sends its whole buffer for an empty line
  without a line end. A refused command in the scan of an abort raises one event
  instead of two. The register of project reasons refuses the codes that belong to
  the standard.
- **Allen-Bradley:** the example in
  [Develop a control module](../Station/CONTROL_MODULES.md) also withdraws its
  output when the interlock is lost after the command is done. Check the modules you
  copied from it.

## Three sequence languages on every brand

Every starter carries its AUTO chain in a text, a chart and a ladder form:
ST, SFC and LD on TwinCAT 3 and Allen-Bradley; SCL, S7-GRAPH and LAD on
Siemens TIA Portal. The steps, the flow chart and the stall diagnostics are the
same in each, and a parity check proves the renditions have the same steps and
transitions. A real station keeps the one its maintenance team reads
([Write sequences](../Station/SEQUENCES.md)).

## Operator login from the HMI

The TwinCAT 3 and Allen-Bradley starters register commissioning users from a
PIN typed in the engineering tool's online view; the PLC keeps only a salted
hash. An operator then logs in on the HMI and commands the station within the
PLC's access policy ([Users and access](../HMI/USERS_AND_ACCESS.md)).

## Versions and compatibility register

Every deliverable carries its own version and tag, and one register lists the
current versions, the requirements by brand, every combination that was run
together and the features by brand
([Versions and compatibility](../../COMPATIBILITY.md)). A combination that is
not listed has not been verified.

## Model-set load

On TwinCAT 3, a root loads a saved model set. Into another model, it is staged
and saved without touching what runs; into the running model, it is applied as
a changeover, never value by value. The HMI can also create a new model from a
saved set ([Configuration and parameter sets](../HMI/CONFIGURATION.md#parameter-sets),
[Configure and parametrize](../Station/CONFIGURE.md#parameter-sets)).

## HMI panel registry

On TwinCAT 3, a root can keep the table of HMI panels that take part in a
cluster, published to every attached root. Reviewing which panels are
registered, with which keys, is part of commissioning
([Acceptance and handover](../Develop/ACCEPTANCE.md#users-and-access-handed-over)).

## Develop a project

The documentation now follows a project in eight steps, from planning to
operation: start at [Plan the project](../Develop/PLAN.md).
