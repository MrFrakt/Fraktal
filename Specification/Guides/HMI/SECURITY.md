# Security and write posture

The HMI can ask the PLC to do a short, fixed list of things. The PLC checks
every request again and may refuse it. Security therefore has two parts: who
may reach the PLC through the HMI at all, and what the PLC allows the person
who did.

## What the HMI can write

Only these: a module's command and its Execute/Abort, a decision answer, a
Unit's mode, run style, Start, Stop, step and hold, manual commands, the lamp
test, alarm reset and shelving, model and configuration changes, the PLC access
policy, and channel forcing when a commissioning build allows it. Every request
goes through the root Unit's request mailbox, carries a sequence number, and
counts only when the PLC acknowledges that exact sequence. Nothing is queued
across a lost connection.

There is no generic tag write. A layout an administrator draws cannot create a
new write path either: its buttons can only use the commands the PLC publishes.

## Choose the posture

| Posture | Who can command | Set up |
|---|---|---|
| Native HMI on the machine's own network | The logged-in user, as the PLC's access policy allows | The transport's own boundary: the TwinCAT route, the S7 web user's rights, the OPC UA user |
| Web HMI on the gateway's computer | The same, from a browser on that computer | The gateway on loopback |
| Web HMI from other computers | Users the reverse proxy authenticates, then the PLC's policy | An authenticated HTTPS/WSS reverse proxy on the gateway's computer |
| A read-only viewer | Nobody: every command is refused before it reaches the PLC | A gateway instance with no `--write-root` |

Whether a browser may command a PLC is gateway configuration, never PLC code:
the gateway refuses every operator command unless the instance was given a
`--write-root` for that root. The native HMI is not affected by that setting.
Direct desktop CIP to an Allen-Bradley controller is always read-only.

## Remote browsers

The gateway listens on loopback only. A browser on another computer reaches it
through a reverse proxy on the same computer that terminates TLS and
authenticates the user. The Windows installer can set one up. Each PLC needs
its own origin (its own host name or port), because the Web HMI derives its
WebSocket address from the page address. See
[remote HTTPS/WSS deployment](../WEB_HMI_GATEWAY_DEPLOYMENT.md#7-remote-httpswss-browser-deployment).

A native HMI that connects to a `wss://` gateway can present a device
certificate or a bearer token. These come from the process environment, never
from the saved connection settings.

## OPC UA

TF6100 needs a one-time initialization over a secured endpoint before it
publishes the PLC's namespace. That initialization disables anonymous access.
A plain `opc.tcp://` connection without security, from the native HMI, is a
logged exception for commissioning, troubleshooting or a physically isolated
PLC, and the gateway offers the same only in its `commissioning-anonymous`
profile. See the [gateway reference](../../../FraktalCore/HMI/gateway/DEPLOYMENT.md)
for its security profiles.

## What the HMI never does

- It never resets, bridges, mutes or unlocks a safety function. It shows the
  certified safety system's state read-only.
- Hold-to-run on a panel is not a dead-man and is not a safety function.
- A bound "visible" or "enabled" condition on an authored control is
  presentation. The PLC re-checks the request whatever the screen showed.

## Reference

- [Write surface](../../HMI_CONTRACT.md#write-surface-deliberately-narrow-14)
- [Access levels](../../HMI_CONTRACT.md#access-levels-77--how-the-flutter-client-behaves)
- [WebSocket gateway protocol](../../OPCUA_TRANSPORT.md#websocket-gateway-protocol)
- [Set up an HMI cluster](CLUSTER.md): which panels may exchange changes, and how
  they prove who they are.
- [Users and access](USERS_AND_ACCESS.md)
