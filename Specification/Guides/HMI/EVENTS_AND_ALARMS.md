# Events, alarms and shelving

## Where events appear

- **The event banner** at the top of every screen: the single worst active
  event in the plant this HMI shows.
- **The module tree**: a module with an active event, and every module above
  it, is tinted by the event's severity.
- **The Events tab** of a module: **Active events**, then **Event history**.

## Read an active event

Each row gives the event's text, its severity (high, medium or low), the
module that raised it, and, for an input or output, the electrical tag of that
signal exactly as on the wiring diagram. For a registered reason it also says
what to do and what happens if nobody acts. The text, the priority and the
advice come from the
[reason and alarm code catalog](../../REASON_CATALOG.md); a station does not
write them by hand.

A row marked "cleared, awaiting reset" is an alarm whose cause has gone but
that still needs an operator reset. It still blocks Start. See
[Reset after a fault](MANUAL_COMMANDS.md#reset-after-a-fault).

An event with no operator action is information, not an alarm.

## Read the history

**Event history** lists closed events, newest first, with each event's reset
class and how long it lasted. Filter it by severity. A record whose time stamp
came from an unsynchronized clock is marked, not hidden. The PLC keeps a
bounded history; long-term retention belongs to a historian.

## Shelve an alarm

Shelving silences an alarm's annunciation for a while. It is for a known,
standing alarm that would otherwise bury new ones.

1. On the alarm's row, press the shelve button.
2. The alarm stays in the list, de-emphasized, and leaves the banner.

What shelving does not do:

- It does not change control. A shelved alarm still blocks Start, and every
  interlock and release report still applies.
- It is not offered for safety alarms, or for reasons the station has not
  rationalized.
- It does not last: the PLC ends the shelf after a set time.

Shelving needs the access level for alarm shelving, and the PLC logs every
shelve, unshelve and expiry.

## Reference

- [Alarm shelving and rationalization](../../HMI_CONTRACT.md#alarm-shelving--rationalization-89810)
- [Unit detail view](../../HMI_CONTRACT.md#unit-detail-view-additional):
  the alarm list, the history and the blocking banner.
- [Reason and alarm code catalog](../../REASON_CATALOG.md)
