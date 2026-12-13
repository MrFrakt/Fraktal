# Connect to a PLC

The HMI shows nothing of the machine until it has a live connection. The first
time it starts, and whenever its saved settings have never produced a live
connection, it opens the setup wizard. After that it reconnects on its own.

## The setup wizard

1. **Select HMI languages.** The device language is enabled. Enable every
   language operators may switch to, and choose the initial one.
2. **Appearance.** Choose the theme and the control size for this screen. A
   sunlit cabinet needs high contrast; a dense screen needs larger controls.
3. **Access and permissions.** Extra minimum levels this panel adds on top of
   the PLC's own policy. They can only make the panel stricter. The defaults
   add nothing.
4. **Connect Fraktal HMI.** Choose the connection type and enter the endpoint
   (see below), then **Save and connect**.
5. **Select Unit modules.** The wizard lists the root Units the PLC publishes.
   Tick the ones this HMI may display and command, and **Save assignment**.

The illustrated [HMI walkthrough](../Tutorials/B/Shared/STARTER_HMI.md) shows
each page against the TwinCAT starter.

## Choose the endpoint

The connection type is **PLC / gateway endpoint** for a real PLC, or **Built-in
simulation** for the demo plant. The endpoint names the transport:

| Endpoint | Use it for | Notes |
|---|---|---|
| `ads://<AmsNetId>:851` | TwinCAT, native HMI on Windows | Licence-free. Needs a TwinCAT route to the target. The AMS Net ID has six parts; 851 is the first PLC runtime. |
| `opc.tcp://<host>:4840` | TwinCAT with TF6100, or another OPC UA server | Needs TF6100 initialized and licensed. See its [commissioning access](../../OPCUA_TRANSPORT.md#tf6100-commissioning-access). |
| `s7web://<cpu>?pin=<SHA-256>` | Siemens S7 | Licence-free S7 Web API. The pin is the CPU certificate's fingerprint. The HMI asks for the CPU web login. |
| `cip://<controller>[?slot=<n>&serial=<hex>]` | Allen-Bradley Logix | Read-only on the desktop HMI. `slot` defaults to 0. The 8-digit `serial` pins the controller; it is optional here and required by the gateway. |
| `ws://` or `wss://<gateway>/fraktal` | The gateway | The Web HMI derives this from the page address itself. |

The [transport contract](../../OPCUA_TRANSPORT.md#platform-routing) lists
which transport each platform supports.

## Unit assignment

The assignment is both a display filter and a write boundary: this HMI shows
only the assigned root Units and their fieldbus channels, and refuses commands
outside them. An administrator can change it later with **Edit Unit
assignment** in Settings. If a saved Unit is no longer found, for example
after a rename, the HMI reopens the assignment page instead of guessing.

## Connection states

The connection indicator in the top bar shows **Live**, **Connecting**,
**Stale** or **Offline**.

- Only **Live** shows the operator screens.
- When the link stops being live, the HMI immediately replaces them with
  **Connecting to PLC**. No command is queued or replayed.
- After 30 seconds without a live link, **Edit connection settings** appears on
  that screen.
- Settings shows the endpoint in use. **Disconnect** closes the session and
  returns to the wizard, which is how you change the endpoint.

## When it does not connect

Check each layer in order; a successful ping proves only the network.

1. **Network.** The PLC or gateway is reachable from this computer.
2. **Transport.** For ADS, the route exists and the AMS Net ID and port are the
   runtime's (a usermode runtime may not answer on loopback). For OPC UA, TF6100
   is licensed and initialized; until then its namespace is empty. For S7, the
   certificate pin matches and the CPU web user may read and write.
3. **Discovery.** The wizard lists at least one root Unit. If it lists none,
   the PLC publishes no Fraktal root, or the transport cannot see it.
4. **Commands.** A refused command opens the release panel with its reasons.
   See [Manual and held commands](MANUAL_COMMANDS.md).

The native HMI logs each connection stage to its debug console with the prefix
`[Fraktal/Connection]`.

## Reference

- [Connection bootstrap](../../HMI_CONTRACT.md#connection-bootstrap-fail-closed)
- [Discovery](../../HMI_CONTRACT.md#discovery)
- [First run and administration](../../LOCALIZATION_AND_MODULE_CONTENT.md#3-first-run-and-administration)
- [Gateway troubleshooting](../WEB_HMI_GATEWAY_DEPLOYMENT.md#10-fast-troubleshooting)
