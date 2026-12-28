# System health, clock, signal tower and commissioning gates

These cards appear on a Unit's **Hardware** tab (and its Overview) when the
PLC publishes them.

## System health

The **System health** card summarizes the controller: its overall state, the
task's cycle time, jitter and overruns, and, where the platform measures them,
CPU load, memory, IPC temperature, fans, storage and the fieldbus master and
distributed clocks. A value the platform does not provide is left out of
the card, which is different from zero.

## Clock quality

The first item in the card is the clock: its source (for example PTP) and
offset. Event times depend on it. A clock that is unavailable, not
synchronized, or outside the station's tolerance is shown prominently, and
events stamped while it was untrusted are marked as such in the history.

## Signal tower and lamp test

The card draws the station's signal tower: red, amber, green, blue, white and
horn, as the PLC drives them.

**Lamp test** lights every lamp for a short time. It needs the access level
for manual operation and an idle Unit, and is disabled while a test runs. The
PLC ends the test itself, so a lost connection never leaves the lamps on.

## Commissioning gates

A commissioning build is one compiled with engineering switches, such as the
simulation driver or output forcing. While any gate is active, a
warning-coloured strip below the top bar reads "Commissioning build — this
station is not running its production software" and lists each gate. It:

- cannot be dismissed or shelved;
- is separate from the event banner, so the many alarms of commissioning
  cannot bury it;
- disappears only when the PLC stops reporting gates, which means a new
  download of a production build.

Each gate is also an event on the Unit's **Events** tab.

## Reference

- [System health, clock quality and signal tower](../../HMI_CONTRACT.md#system-health-clock-quality-and-signal-tower-27812813)
- [Commissioning gates](../../HMI_CONTRACT.md#commissioning-gates-75)
