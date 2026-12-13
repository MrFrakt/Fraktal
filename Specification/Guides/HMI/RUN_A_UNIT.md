# Run a Unit

A Unit runs a mode: a sequence of steps from Start to Stop. The mode rail on
the right of every module detail controls the Unit that owns the selected
module.

## Choose a mode

1. Open the mode menu at the top of the rail. It offers the modes the Unit
   supports, typically AUTO, MANUAL, HOME and CHANGEOVER.
2. Choose one. The PLC switches when the Unit is ready to.

A station can protect a mode switch: refuse it while the sequence runs, ask
for confirmation first (finish the cycle and then switch, or interrupt and
switch), or switch at once. The HMI follows what the PLC publishes for that
mode. Station config shows the setting as **Mode-switch protection**.

## Start and stop

- **Start** (the play button at the bottom of the rail) runs the mode's
  sequence. MANUAL has no sequence, so it shows no Start.
- While the sequence runs the button turns into a red **Stop**. Stop is
  graceful: the sequence finishes its cycle first. The button blinks and
  ignores presses until the cycle has ended.
- If Start is blocked, pressing it opens the release panel with every reason.
  See [Manual and held commands](MANUAL_COMMANDS.md#why-is-it-blocked).

## Step through a sequence

Where a mode allows it, a step toggle on the rail switches between continuous
running, single step and hold to run. In single step, a step button advances
one step at a time. In hold to run, the sequence runs only while the button is
held. A step the PLC marks as not steppable runs through.

Hold to run on a panel is not a safety function and is not a dead-man.

## What the Unit is doing

The **Current step** card on the Overview shows the step number and name, the
module or condition it waits for, each condition that is still missing, and
the expected time. If the step waits longer than that, it shows the wait as
pending, which is not a fault. If the awaited module faults, the Unit shows
that module's fault at once.

## Answer a decision

When a sequence needs an operator's choice, the **Operator decision** card
shows the question and its answers, published by the PLC. Choose one. The
sequence continues only on the PLC's acceptance.

## Follow guidance

A Unit may have **Operator guidance** tabs written by an administrator for
particular steps, for example a changeover or a cleaning routine. When the
sequence enters such a step, the guidance opens full screen with the live step
conditions, any decision and the instructions. Closing it does not complete
the step: only the PLC's conditions or your decision answer do.

## Change the model

Select the model on the Overview, or run the CHANGEOVER mode: choose
CHANGEOVER, select the new model, then Start. The live step and any decision
guide you through the changeover.

## Reference

- [Mode bar](../../HMI_CONTRACT.md#mode-bar-341342)
- [Unit detail view](../../HMI_CONTRACT.md#unit-detail-view-additional)
- [Sequence-triggered Unit guidance](../../HMI_CONTRACT.md#sequence-triggered-unit-guidance)
