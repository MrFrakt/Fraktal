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
