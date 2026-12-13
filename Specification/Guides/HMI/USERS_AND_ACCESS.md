# Users and access

Access is decided by the PLC. Each root Unit keeps a policy: for every gated
action (manual operation, start and stop, mode change, alarm reset and
shelving, data writes, parameter sets, control power and so on) the minimum
level a user must hold. The levels are Operator, Technician, Engineer and
Administrator, and none.

The shipped default is fully open: every action needs no login. A station
raises the levels it wants.

## Users

Users and their PINs live on the PLC, never in the HMI. A station provisions
them in its own way. The TwinCAT starter, for example, registers `operator`,
`tech` and `admin` from a PIN written in XAE's online view; the PLC keeps only
a salted hash. See the starter's
[connect the generic HMI](../../../FraktalCore/PLC/TwinCAT/Starter/README.md#connect-the-generic-hmi)
section.

## Log in and out

1. Press **Login** in the top bar.
2. Enter the **User** and the **PIN**, and confirm.

The header then shows the user and level. A wrong user or PIN gives one
general message that does not say which was wrong. The session ends after the
idle time the policy sets, or when you log out. Until someone logs
in, a station with a raised policy shows its data but not its operations.

## Blocked controls

A control above your level stays visible. Pressing it opens the release panel,
which names the access level it needs; it never sends the request. See
[Why is it blocked?](MANUAL_COMMANDS.md#why-is-it-blocked).

## Edit the PLC policy

**Settings, PLC access policy** edits the selected root Unit's policy: the
level for each action, the session timeout, and the read and write levels of
the station's data classes. The PLC applies it only if your session meets the
policy's own threshold, and refuses a change that would lock you out.

## Panel access floors

**Settings, Panel access floors** adds stricter levels on this panel only, for
example to keep a hallway panel from commanding. They can only make the panel
stricter than the PLC, never more permissive.

The minimum levels for each section of a module (Information, Operations,
Diagnostics, Configuration, Documentation, History), for tabs and for cards
are panel settings an administrator edits. They decide what this panel shows;
they are not secrecy, because the data can be read by other clients. Read
restrictions belong to the transport or gateway.

## Reference

- [Access levels](../../HMI_CONTRACT.md#access-levels-77--how-the-flutter-client-behaves)
- [Per-module section access](../../LOCALIZATION_AND_MODULE_CONTENT.md#5-per-module-section-access)
- [Security and write posture](SECURITY.md)
