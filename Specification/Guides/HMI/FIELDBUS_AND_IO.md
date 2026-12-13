# Fieldbus, I/O identity and forcing

## The fieldbus view

**Fieldbus** in the top bar switches the tree to the physical bus: the master,
then its couplers, terminals and drives, each named by its reference
designation and coloured by its state. A healthy node is neutral; a node in
SAFEOP, PREOP or with a link warning is amber; a faulted or offline node is
red, and its tint rises to every node above it.

Select a node to see its channels. Each channel shows:

- the **electrical tag** exactly as on the wiring diagram and I/O list, in a
  fixed-width font, never translated;
- its description, translated;
- the terminal and channel it is wired to;
- its direction, its value (ON/OFF, or a value with its unit), its quality,
  and forced and fault marks;
- the module that owns it. Select that to open the module.

If the station's I/O mapping is invalid, the view says so. It never shows an
empty, healthy-looking bus instead.

## One fault, two views

A module's fault and a bus fault are two views of the same event. When a
cylinder does not reach its position, the module's message names the sensor's
tag, for example `=A1+S1-B41`, and the same tag is highlighted on its terminal
in the fieldbus view. A module's own inputs and outputs are also listed on its
**Manual commands** card.

## Force an output

Forcing drives an output by hand, bypassing the module. It is a
commissioning tool, so it is only possible when all of these hold:

- the PLC runs a commissioning build with output forcing enabled. The
  commissioning strip then says "Output forcing enabled". On a production
  build there is no force control at all;
- the channel is one the station allows to be forced. Control-power and
  safety-related outputs never are;
- the owning Unit is idle in MANUAL, and your access level permits it.

To force: select the channel, press its force button, set the value in
**Force output**, and press **Force**. The channel shows FORCED and the PLC
logs it. To end it, clear the force. Starting the Unit or leaving MANUAL ends
every force at once; a force never outlives that state.

Use a [manual command](MANUAL_COMMANDS.md) instead whenever one exists: it
goes through the module, so its interlocks still apply.

## Reference

- [Fieldbus and I/O identity](../../HMI_CONTRACT.md#fieldbus-and-io-identity)
- [Fieldbus channel state](../../HMI_CONTRACT.md#fieldbus-channel-state-1051)
- [I/O architecture and HAL](../IO_ARCHITECTURE.md)
