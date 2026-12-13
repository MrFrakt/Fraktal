# Safety, control power, device tabs, curves and part genealogy

## Safety

A module that mirrors the certified safety system has a **Safety** card on its
Hardware tab: the overall state and one row per safety device (emergency stop,
guard door, light curtain, safety valve…) with its state, demand, safe-state
feedback, reset-required, fault and the zones it affects. Muting and keyed
bridging are shown conspicuously.

The card is read-only. The HMI never resets, bridges, mutes or unlocks a
safety function; the certified safety system and its own controls do that.

## Control power

The **Control power** card shows the control domain a Unit belongs to, the
Units that share it, and each power group with its request, feedback, safety
permit, bus health and whether it needs to be re-armed.

- **Control On** and **Control Off** send the request to the PLC, which
  checks the access level and the safety permits.
- Start is unavailable while the Unit's control domain is not ready.
- After a safety trip or a lost connection, power is never switched on again
  by itself: someone must press Control On.

Two Units that share a domain show the same domain; it is one power control,
not two.

## Device link

A module that talks to an external device (a robot controller, a camera, a
code reader) shows a **Device link** card: whether the link is up, when the
device was last seen, and the link's diagnostic when it is down.

## Device tabs

Modules that publish the matching data get extra tabs automatically:

- **Motion**: actual and target position, speed, homed state and axis state.
- **Vision**: judgement, result and trigger, with an image where published.
- **Code Reader**: decoded value, no-read and match state, link state and a
  trigger.
- **RFID**: the tag's identifier, tag present and read quality, link state and
  a read action.

These come from the data, not from the device's make; a missing value shows as
unavailable.

## Curves

A module that judges a measured curve, for example a press force over stroke,
offers a read-only **Curve** tab for the last finished curve: the measured
points, the windows and envelopes it was judged against in pass or fail
colour, where it first left an envelope, and the PLC's verdict. Nothing is
recomputed on the panel.

## Part genealogy

A Unit that tracks parts has a **Part** card: the part's identifier, its
measured values against their limits, its verdict and, where the PLC records
them, the components it was built from, each selectable. The PLC owns this
record; the HMI does not collect its history.

## Reference

- [Safety and control-power facets](../../HMI_CONTRACT.md#safety-and-control-power-facets-98)
- [Connector sub-tile](../../HMI_CONTRACT.md#connector-sub-tile)
- [Curve record](../../HMI_CONTRACT.md#curve-record-modules-st_curverecord)
- [Part genealogy](../../HMI_CONTRACT.md#part-genealogy-core-316)
- [Safety and control power profile](../../SAFETY_AND_CONTROL_POWER_PROFILE.md)
