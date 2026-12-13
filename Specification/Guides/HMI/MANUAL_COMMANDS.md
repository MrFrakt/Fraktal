# Manual and held commands, why-blocked and reset

## Run a manual command

1. Put the module's Unit into MANUAL with the mode rail. Manual commands are
   accepted only in MANUAL, and only for a user whose access allows them.
2. Open the module. Its **Manual commands** card has one button per command
   the module publishes, for example Push and Retract on a pusher.
3. Press a button. The module runs the command and its state shows BUSY, then
   READY. The status line confirms "Manual command accepted and logged."

A manual command goes *through* the module: its interlocks, its first-out
diagnostics and its command timing still apply. That is the difference from
forcing an output on the fieldbus, which bypasses the module and exists only
in a commissioning build (see [Fieldbus, I/O identity and
forcing](FIELDBUS_AND_IO.md)). The two are drawn differently so they are not
confused.

The same card lists the module's own inputs and outputs, read-only: each
signal's electrical tag, description and current value, with forced and fault
marks. A signal whose value is unknown shows as unavailable, never as off.

## Held commands

A command the PLC publishes as held, such as a jog, runs only while you hold
its button. It stops when you release it, when the press is cancelled, when
you leave the view, or when the command stops being available. This is a
convenience, not a safety function.

## Why is it blocked?

A blocked button never does nothing silently. Pressing Start, Stop, a manual
command, a reset or a mode change while it is blocked opens the release panel
at the bottom of the screen:

- It first shows "Checking release conditions", then every unmet condition at
  once: the mode, the access level, an active alarm, each failed interlock.
  Each line names the module that owns the condition.
- It refreshes while it stays open and shows "now released" when the action
  becomes possible.
- If the PLC refused without giving reasons, the panel says so. That is a
  defect in the station's publication, not something to work around.

The PLC computes the same answer it uses to decide, so the panel cannot
disagree with the machine.

## Reset after a fault

A fault that needs an operator latches until someone resets it. The Unit's
Overview then shows "Blocked — a manual-reset event awaits operator
intervention" with an **Operator reset** button.

- **Operator reset** clears the latch on that Unit: the event and the commands
  that were left asserted. One press leaves the Unit restartable.
- **Reset faults** in the top bar sends the same reset to every Unit this HMI
  shows.

A reset clears the latch, never the condition. If the cause is still there,
the fault is reported again at once. After a reset the station does not resume
by itself: select a mode, for example HOME, and Start again. A station may
also need control power switched on again first.

## Reference

- [Manual commands](../../HMI_CONTRACT.md#manual-commands-761)
- [Show why blocked](../../HMI_CONTRACT.md#show-why-blocked-760)
- [Release panel](../../HMI_CONTRACT.md#release-panel-78--why-is-this-blocked)
- [Fieldbus and I/O identity](../../HMI_CONTRACT.md#fieldbus-and-io-identity):
  the module's own inputs and outputs.
