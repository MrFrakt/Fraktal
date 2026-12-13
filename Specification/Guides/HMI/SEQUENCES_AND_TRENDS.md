# Sequences, trends and performance

## The sequence chart

A Unit, or another module that publishes a sequence, has a **Sequence** tab.
It lists the steps of the running mode's chain: each row's number (`N100`),
name, the module or command it awaits, and its time against its expected time
(`1.4 s / 2.0 s`).

- The running step is highlighted. In a parallel branch, every running leg is
  highlighted, each indented under its fork with a `∥` badge.
- A step that outruns its expected time blinks.
- A step that raised an error is red, whether or not it still runs. A step
  that reported a handled condition carries a steady amber mark and an info
  marker; nothing stopped.
- Steps the chain has not reached yet are dimmed. The chart shows what the
  chain has actually done, so a step that has never run is not listed yet.
- Tap a row to open the module it awaits, or the module that raised its error
  or message. A row with no module opens the step's details.

The chart belongs to the running mode. When the mode changes, it empties and
fills again as the new chain runs.

## Cycle timing

The **Statistics** tab and the Overview show how the Unit spends its time:

- **Cycle-time trend**: one bar per cycle, split into work and waiting, with
  the best cycle marked.
- **Cycle Gantt**: the last cycle's steps on a time axis, coloured by time
  class.
- **Step Pareto**: each step's average time with its maximum, longest first.

Each chart has legend chips to hide time classes and **Show all** to bring them
back. Hiding a class changes only that chart; the totals the PLC publishes stay
complete.

## Counters, OEE and shifts

- **Counters**: good, NOK and rework parts, and the cycle time with the best
  cycle.
- **OEE**: availability, performance and quality with the overall figure and a
  short trend. A factor the PLC cannot compute shows a dash and is left out;
  it is never assumed to be 100 %. Resetting OEE needs data-write access and
  is logged.
- **Shifts**, when the Unit belongs to a line with a calendar: the current
  shift, its next boundary, good parts against the production target, and the
  closed shifts with their own targets and results.

## Your own trends

An administrator can add trend charts to a custom tab: up to eight numeric
values each, sampled while the chart is on screen. The viewer can toggle
series, freeze the window, pan and jump back to live. A quality loss breaks
the line instead of drawing a guess. These samples live on the panel for the
session; they are not a historian. See [Customize tabs and
cards](CUSTOMIZE_TABS_AND_CARDS.md).

## Reference

- [Sequence flow chart](../../HMI_CONTRACT.md#sequence-flow-chart-313)
- [Unit detail view](../../HMI_CONTRACT.md#unit-detail-view-additional):
  the cycle waterfall, Pareto and counters.
- [OEE](../../HMI_CONTRACT.md#oee-851)
- [Line calendar and shift history](../../HMI_CONTRACT.md#line-calendar-and-shift-history-core-38e--852)
