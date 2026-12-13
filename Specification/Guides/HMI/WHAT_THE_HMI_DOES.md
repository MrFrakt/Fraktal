# What the HMI does

The Fraktal HMI is one generic operator interface for every Fraktal station. It
has no screens drawn for a particular machine. It connects to a PLC, reads what
the PLC publishes about itself, and builds its views from that data. A station
that adds a module gets that module on the HMI without any HMI work.

## What you see

- **The plant overview.** One tile per root Unit, with its state, mode, model,
  counters and current message.
- **The module tree.** Every root Unit with its Equipment Modules and Control
  Modules, nested as the station is built. A module's events tint its path in
  the tree, so a fault deep in the tree is visible from the top.
- **The module detail.** Tabs for the selected module: Overview, Hardware,
  Statistics, Events, Description and Configuration, plus Sequence for a module
  that publishes a sequence and device tabs (motion, vision, code reader, RFID)
  for modules that publish that kind of data.
- **The mode rail.** On the right: the owning Unit's mode, Start and Stop, and
  the step controls where the mode allows them.
- **The fieldbus view.** The physical bus as a second tree, with every channel
  named by its electrical tag.
- **Banners.** The single worst active event across the plant, and a separate,
  permanent strip while the station runs a commissioning build.

## Where its knowledge comes from

The HMI treats every published record that carries the standard module
`Status` as a module, and its declared parent decides where it sits in the
tree. Everything else it shows comes from the data that module publishes: a
card appears when its data is present and is absent when it is not. Strings
come from translation catalogues keyed by the PLC, never from prose in the
PLC.

## What it does not do

- **It does not decide.** Every command goes to the PLC, which checks mode,
  access, interlocks and releases again and may refuse. The HMI shows the
  refusal and its reasons.
- **It is not a safety device.** It shows the certified safety system's state
  read-only. It never resets, bridges, mutes or unlocks safety functions, and
  hold-to-run on a panel is not a dead-man.
- **It does not queue commands.** When the link is lost the interactive views
  close; nothing is replayed on reconnect.
- **It does not keep plant history.** It shows the bounded histories the PLC
  keeps. Long-term retention belongs to a historian.

## Where it runs

The same HMI runs as a native Windows application and in a browser through the
gateway. Linux, Android and iOS targets exist in the source but have not been
built yet. Start on Windows with the
[Windows installer quick start](WINDOWS_QUICKSTART.md), or see
[Install the HMI](INSTALL.md) and the
[system requirements](../../COMPATIBILITY.md#requirements).

## Try it

The HMI carries a built-in simulation of a three-station plant. Choose
**Built-in simulation** as the connection type in the first-run wizard to
explore every view without a PLC. The illustrated
[HMI walkthrough](../Tutorials/B/Shared/STARTER_HMI.md) operates the TwinCAT
starter project on a real PLC runtime.

## Reference

- [Discovery](../../HMI_CONTRACT.md#discovery): how the HMI finds modules.
- [Tabbed module detail](../../HMI_CONTRACT.md#tabbed-module-detail-and-administrator-customization):
  the built-in tabs and how an administrator arranges them.
- [Write surface](../../HMI_CONTRACT.md#write-surface-deliberately-narrow-14):
  everything the HMI can ask the PLC to do.
- [Localization and module content](../../LOCALIZATION_AND_MODULE_CONTENT.md):
  where every string comes from.
