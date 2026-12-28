# Navigate the plant

## The plant overview

The overview opens after the connection is live. It shows one tile per root
Unit this HMI is assigned. A tile always has the same layout: the Unit's name,
model, mode and state chips, its counters and its current message. An
administrator may add up to three metrics and two status badges to a tile, but
never moves its fixed parts, so a row of tiles can be compared at a glance.

Tap a tile to open that Unit. The dashboard button in the top bar, or the
Fraktal logo at its left, returns to the overview. An administrator can
replace that logo with the panel's own image or name
([Themes and appearance](THEMES.md#the-top-bar-logo)).

## The module tree

The left side lists every assigned root Unit with its modules nested beneath:
Units, Equipment Modules and Control Modules, as the station is built, with
each module's state dot. Tap a module to open its detail. On a narrow screen
the tree moves into a drawer.

A module with an active event tints its row, and so does every row above it
up to the root, strongest at the source. The tint follows the event's
severity. A fault deep inside a station is therefore visible from the root.

**Modules** and **Fieldbus** in the top bar switch between this tree and the
physical bus. See [Fieldbus, I/O identity and forcing](FIELDBUS_AND_IO.md).

## The banners

- **The event banner** shows the single worst active event across the
  assigned plant and the module that raised it. Tap it to select that module.
  A count shows how many more events are active. Shelved alarms are left out.
- **The commissioning strip** appears while the PLC runs a commissioning
  build. It lists every open commissioning gate and cannot be dismissed. See
  [System health and commissioning gates](SYSTEM_HEALTH.md).

## A module's detail

The header shows the module's qualified name, its state (READY, BUSY, DONE,
ERROR or ABORTED) and its current message: the first-out diagnostic, with the
electrical tag of the input or output involved where the PLC names one.

**HELD**, drawn as a ring, means the module is busy but waits for a condition that is
expected to return, such as a released two-hand control. The message names it. Nothing
needs a reset; the movement goes on by itself when the condition is back.

Below it are the module's tabs. The built-in ones are **Overview**,
**Hardware**, **Statistics** (Units only), **Events**, **Description** and,
when the module has editable values, **Configuration**. A module that
publishes a sequence adds **Sequence**; modules that publish motion, vision,
code-reader or RFID data add their own tab. Custom and guidance tabs are
added by an administrator. A tab with nothing to show is left out.

The Overview tab carries the cards that matter most for operation, such as:

- **State chips**: derived facts the module publishes, such as "At home
  position", with how long each has held. A fact the PLC stopped publishing
  shows as unknown, never as off.
- **Nameplate**: manufacturer, product, serial number and versions. It is
  identity, not configuration, and has no edit controls. A documentation link
  opens the manufacturer's page.
- **Command timing**: for each command, how often it ran and its last,
  shortest, average and longest time.

## Reference

- [Held state](../../HMI_CONTRACT.md#held-state-and-system-health)
- [Per-tile bindings](../../HMI_CONTRACT.md#per-tile-bindings-every-module)
- [Tree and theming](../../HMI_CONTRACT.md#tree--theming-client-behaviour)
- [Digital nameplate](../../HMI_CONTRACT.md#digital-nameplate-3101)
- [Derived state flags](../../HMI_CONTRACT.md#derived-state-flags-312)
- [The station tile](../../LOCALIZATION_AND_MODULE_CONTENT.md#75-the-station-tile)
