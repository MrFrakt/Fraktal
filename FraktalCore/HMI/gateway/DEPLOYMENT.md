# Fraktal gateway reference

The gateway is a headless Windows/Linux service that owns one native PLC
session and exposes the versioned `fraktal.opcua.gateway.v1` protocol on
loopback at `/fraktal`. With `--web-root` the same listener also serves the
compiled Flutter Web HMI, so the page and its WebSocket share one origin. One
process serves exactly one PLC; a host serving several controllers runs one
**instance** per PLC.

The gateway does not replace functional safety: HMI and standard-PLC requests
remain untrusted, and only TwinSAFE/certified safety logic may grant safe
motion, reset, unlock, muting, bridging or safe outputs.

This page is the reference for its endpoints, options and credentials.

- **Installing it** (the Windows installer, `gateway.args`, the tray, Linux
  systemd or Docker, remote HTTPS/WSS, acceptance, upgrade and troubleshooting): follow
  the [Web HMI and gateway deployment walkthrough](../../../Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md),
  which is also copied beside the binaries in every platform package.
- **Its protocol**, health replies, read tiers and reconnect behaviour: the
  [WebSocket gateway protocol](../../../Specification/OPCUA_TRANSPORT.md#websocket-gateway-protocol).

`fraktal_gateway --help` prints the same option list.

## PLC endpoints

`--plc-endpoint` selects one of four transports. All four emit the same gateway
protocol, so the Web HMI is identical whichever one a station uses.

| Endpoint | Transport | Platforms | Trust boundary |
|---|---|---|---|
| `ads://<AmsNetId>:851` | TwinCAT ADS, licence-free | Windows | the AMS route |
| `opc.tcp://<host>:4840` | OPC UA (TF6100 / multi-brand) | Windows, Linux | the [security profile](#security-profiles) |
| `s7web://<host>[:443][?pin=<SHA-256>]` | Siemens S7 Web API (JSON-RPC over HTTPS), licence-free | Windows, Linux | the pinned CPU certificate and the CPU web user |
| `cip://<host>[:44818]?slot=0&serial=<8 hex digits>` | Allen-Bradley CIP explicit messaging, licence-free | Windows, Linux | the serial pin and the authenticated proxy |

On Windows the raw executable defaults to `ads://127.0.0.1.1.1:851`;
`run_gateway.ps1` and FraktalSetup use the AMS Net ID the local TwinCAT router
reports. Linux has no ADS and defaults to OPC UA. Quote an endpoint that
contains `&` or `?` in a shell.

### `ads://`

The same fast path the desktop HMI uses. It needs `fraktal_ads.dll` beside the
gateway executable (bundled by the installer when built with the TwinCAT ADS
SDK) and an AMS route to the target. The **AMS route is the trust boundary**,
so the OPC UA security profile, certificates and `FRAKTAL_OPCUA_USERNAME` /
`PASSWORD` do not apply.

### `opc.tcp://`

Governed by the [security profile](#security-profiles) and the
[OPC UA credentials](#opc-ua-credentials-and-pki) below.

### `s7web://`

The licence-free Fraktal/TIA path (Part IV §11.1a). The CPU's web server
certificate is pinned either by its SHA-256 fingerprint in the endpoint
(`?pin=`, the form the native HMI and the Windows installer use) or by
`--plc-certificate <file>` (PEM or DER captured at commissioning). The gateway
trusts exactly that certificate, never system roots or "accept any". The
[CPU web login](#s7web-cpu-login) is never on a command line, in
`gateway.args` or a log, and the user's rights in the CPU (read/write process
data, nothing else) are the PLC-side write gate.

The CPU serves one request at a time, so `--webapi-batch` (default 20) bounds
the leaves per request and keeps a mailbox acknowledgement from queueing behind
a snapshot. One gateway holds one persistent TLS connection per CPU and keeps it
warm, because an S7-1200 handshake costs about 2.75 s. The OPC UA security
profile does not apply.

### `cip://`

Canonical Allen-Bradley Symbol/Template/manifest discovery, without a station
declaration. The serial pin is mandatory.

- With explicit `--write-root` values, the gateway opens a fresh dedicated
  connection for each typed payload/commit pair and closes it afterwards;
  otherwise every command is refused.
- A read connection the peer closed while idle is renewed against the original
  serial before the next guarded row starts. An interrupted read or command is
  never replayed.
- Configuration pages use the PLC-owned read-only view, other model banks
  included.
- The OPC UA security profile is ignored. Remote access uses the authenticated
  same-host HTTPS/WSS proxy; direct unsecured desktop CIP stays read-only, and
  this posture does not commission CIP Security.

For example, a write-enabled Echo bench instance uses
`--instance-name echo --plc-endpoint "cip://127.0.0.1?slot=0&serial=601FC87B" --port 8080 --write-root Press`,
and its separate read-only viewer `--instance-name echo-view --port 8081` with
the same endpoint and no write root. Decide and record the write posture of
each new station before enabling it.

## Options

| Option | Default | Meaning |
|---|---|---|
| `--plc-endpoint URI` | see above | the PLC and its transport |
| `--instance-name NAME` | none | this instance's label: 1–32 letters, digits, `.`, `_`, `-`; reported by `/healthz` and every log line, and the instance folder name |
| `--port PORT` | 8080 | loopback port; **unique per instance** |
| `--path PATH` | `/fraktal` | WebSocket path |
| `--web-root PATH` | none | serve the compiled Web HMI from this folder |
| `--allow-origin ORIGIN` | local origins only | add one exact remote Web origin; repeatable; **unique per published instance** |
| `--read-root BROWSE_PATH` | the upstream identity's reach | limit discovery and reads to this subtree; repeatable |
| `--write-root BROWSE_PATH` | none: read-only | allow operator commands for this root Unit; repeatable |
| `--allow-all-root-mailboxes` | off | commissioning override for every root mailbox; never a production scope |
| `--cluster-address HOST:PORT` | none: no part | take part in the [HMI cluster](#hmi-cluster) at this address of the site proxy |
| `--cluster-data PATH` | none | folder for the panel key, notes, layouts and media; needed with `--cluster-address`, one per instance |
| `--connect-timeout-ms MS` | 5000 | PLC connect timeout |
| `--security-profile NAME` | `production` | OPC UA [security profile](#security-profiles) |
| `--commissioning-ttl-minutes N` | 120 | auto-stop for `commissioning-anonymous`, 1–1440 |
| `--security-policy URI` | `Basic256Sha256` | OPC UA SecureChannel policy |
| `--application-uri URI` | `urn:fraktal:gateway:<COMPUTERNAME>` in `run_gateway.ps1` | must equal the URI in the client certificate |
| `--client-certificate PATH` | Windows PKI layout below | gateway application certificate (DER or PEM) |
| `--client-private-key PATH` | Windows PKI layout below | gateway private key |
| `--trust-list PATH` | Windows PKI layout below | trusted server/CA certificate file or directory |
| `--revocation-list PATH` | none | CRL file or directory |
| `--plc-certificate PATH` | none | `s7web`: the pinned CPU certificate, instead of `?pin=` |
| `--webapi-batch N` | 20 | `s7web`: leaves per Web API request |
| `--plc-login-file PATH` | none | `s7web` (Windows): the DPAPI-sealed CPU web login |
| `--seal-plc-login PATH` | — | write that file from standard input and exit |

### Write roots: who may command from a browser

Whether a **browser** may command a PLC is gateway configuration, not PLC code.
An instance with no `--write-root` is a read-only viewer: the Web HMI shows
everything the PLC publishes, and the gateway refuses every operator command
(mode changes, start/stop, manual commands) before it reaches the PLC, names the
refusal to the HMI (`code: writeScope`) and logs
`stage=write-refused reason=scope root=<root>`. That is a
supported deployment, and the installer wizard confirms it rather than letting
it happen by default. The PLC cannot make this distinction itself, because a
request carries no transport identity.

The scope's shape follows the transport: over ADS a root Unit is
`PneumaticPress`, over TF6100 OPC UA the same Unit is
`PLC1/MAIN/PneumaticPress`. Repeat `--read-root` and `--write-root` for a
multi-root HMI, and add a `--read-root` for any standalone published subtree the
assigned Units consume (for example a fieldbus topology). Gateway writes are
limited to published `HmiRequest` fields, the native desktop HMI is unaffected,
and the PLC re-checks its own §7.6/§7.7 release and access gates regardless —
the gateway scope only ever narrows what a browser may attempt. Each health
reply reports the effective `writeAccess`.

### HMI cluster

With `--cluster-address` and `--cluster-data` the gateway takes part in the
station's [HMI cluster](../../../Specification/Guides/HMI/CLUSTER.md) for the
browsers it serves. An ADMIN switches it on in the Web HMI. On Windows the
installer writes both options for every instance with a public origin; on Linux
set `FRAKTAL_GATEWAY_CLUSTER_ADDRESS`, and systemd provides the folder.

- The site proxy shall pass `/fraktal/peer/v1/` on **without a login**: the other
  panels have none. The gateway itself answers there only what a panel of the
  controller's list has signed; `/fraktal/peer/v1/info` gives anybody its name,
  its public key and two content hashes. Everything else, `/fraktal/cluster/v1/`
  included, stays behind the proxy's login. In Caddy:

  ```text
  @operators not path /fraktal/peer/v1/*
  basic_auth @operators argon2id {
  ```

- The proxy's certificate may be renewed or replaced at any time. The gateway
  reads the one served at `--cluster-address` and signs it for the panels, so it
  must reach that address itself.
- The folder holds the private key: sealed with DPAPI for the Windows user, on
  Linux readable by the service user only. Back the folder up with that in mind,
  and never copy it to a second gateway. Media may take 2 GiB.
- A read-only gateway cannot be switched on by a browser. Enter it as a fixed
  row in the PLC instead, with the `panelId` and `peerKey` its log prints at
  `stage=ready`.

## Security profiles

These apply to `opc.tcp://` only. The selected profile is printed at startup and
reused unchanged after every OPC UA reconnect. A failed secure connection never
falls back to Anonymous or `SecurityPolicy=None`.

| Profile | OPC UA channel | User token | Intended use |
|---|---|---|---|
| `production` (default) | trusted certificate, `SignAndEncrypt` | dedicated TF6100 user | every network-connected production deployment |
| `secure-anonymous` | trusted certificate, `SignAndEncrypt` | Anonymous | short commissioning where encryption and application trust are ready but the user mapping is not |
| `commissioning-anonymous` | `SecurityPolicy=None` | Anonymous | troubleshooting and initial commissioning; conspicuous warning and automatic stop after `--commissioning-ttl-minutes` |
| `isolated-anonymous` | `SecurityPolicy=None` | Anonymous | explicit permanent exception for one physically isolated, unrouted PLC/HMI cell |

`isolated-anonymous` has no timer, so its required controls are physical: no
route to a plant, office or public network, restricted switch ports, local
service access, and a documented exception owner. Neither anonymous `None`
profile may carry a password. All insecure profiles log `stage=security-warning`;
remove temporary Anonymous namespace and write rights after commissioning if the
PLC is network-connected. A clean exit at the end of the commissioning TTL stays
stopped: tray supervision does not restart it.

## OPC UA credentials and PKI

Provision each gateway as its own OPC UA application:

1. Issue a unique client certificate and private key. Its application URI must
   be stable and exactly equal `--application-uri`.
2. Put the TF6100 server certificate or its issuing CA in the trust list. Add
   CRLs with `--revocation-list` when the plant PKI uses revocation. Do not
   enable automatic trust in production.
3. Trust the gateway client certificate in TF6100.
4. Create a dedicated TF6100 data-access user. Grant namespace Browse,
   ReadAttribute and ReadValue; grant Write only to the assigned root Unit's
   `HmiRequest` subtree. Do not use the Configurator administrator account.
5. Enable a matching TF6100 `SignAndEncrypt` endpoint.
6. Protect the private key and credentials with the service account's OS ACLs.

Windows defaults to this layout:

```text
%ProgramData%\Fraktal\Gateway\pki\own\certs\fraktal-gateway.der
%ProgramData%\Fraktal\Gateway\pki\own\private\fraktal-gateway.pem
%ProgramData%\Fraktal\Gateway\pki\trusted\certs\
```

The user and passwords come only from the gateway's protected process
environment, never the command line, `gateway.args` or HMI settings. Production
refuses to start without them:

| Variable | Meaning |
|---|---|
| `FRAKTAL_OPCUA_USERNAME` | the dedicated TF6100 user |
| `FRAKTAL_OPCUA_PASSWORD` | its password |
| `FRAKTAL_OPCUA_PRIVATE_KEY_PASSWORD` | only for an encrypted PEM key |
| `FRAKTAL_OPCUA_LIBRARY` | optional absolute path of the native bridge library |

For example, from the Windows package directory:

```powershell
$env:FRAKTAL_OPCUA_USERNAME = 'fraktal_gateway'
$env:FRAKTAL_OPCUA_PASSWORD = '<from protected deployment secret>'
.\run_gateway.ps1 `
  -SecurityProfile production `
  -PlcEndpoint opc.tcp://plc-cell-01:4840 `
  -ApplicationUri urn:fraktal:gateway:cell-01 `
  -ReadRoot PLC1/MAIN/PneumaticPress `
  -WriteRoot PLC1/MAIN/PneumaticPress
```

`run_gateway.sh` takes the same options in their `--long` form.

## s7web CPU login

The first source found wins:

1. `FRAKTAL_TIA_WEB_USER` and `FRAKTAL_TIA_WEB_PASSWORD`. They apply to the
   whole process, so use them only on a host serving one PLC.
2. `--plc-login-file <path>` (Windows): the login sealed with DPAPI for the
   Windows user that runs the tray. The installer wizard asks for it on an
   `s7web://` instance and stores `instances\<name>\plc_login.json` by piping
   it to `fraktal_gateway --seal-plc-login <path>` (user and password as two
   lines on standard input); blank fields on an upgrade keep the stored login.
   A file sealed by another Windows user does not open: run setup again as the
   tray's user.
3. systemd credentials `tia-web-user` and `tia-web-password` (Linux), from
   `LoadCredentialEncrypted=` in a per-instance drop-in; see
   `fraktal-gateway-s7web-login.conf.example`.

## Native HMI credentials for `wss://`

A native Windows, Linux or Android HMI validates a `wss://` gateway through the
platform trust store and can present a device identity. These come only from the
protected process environment, are rejected on `ws://`, and are never stored in
the HMI's connection settings:

| Variable | Meaning |
|---|---|
| `FRAKTAL_WSS_CLIENT_CERTIFICATE` | device mTLS certificate chain |
| `FRAKTAL_WSS_CLIENT_PRIVATE_KEY` | its private key |
| `FRAKTAL_WSS_CLIENT_KEY_PASSWORD` | optional key password |
| `FRAKTAL_WSS_TRUSTED_CA` | optional plant Web CA, when the proxy certificate does not chain to the platform store |
| `FRAKTAL_GATEWAY_BEARER_TOKEN` | a bearer token where mTLS is unavailable |

Browser authentication is the reverse proxy's job.

## Installer command line

`FraktalSetup.exe` is a per-user, self-extracting installer (IExpress and a
PowerShell WinForms wizard) with two independent components:

- **Fraktal HMI**, the native desktop app, which connects ADS-direct on a
  TwinCAT host. It installs to `%LOCALAPPDATA%\Programs\Fraktal HMI` with a
  Start Menu shortcut and no autorun. On first install its endpoint is seeded
  into `%APPDATA%\Fraktal\HMI\connection.json`; the app still runs its own
  first-run wizard with the endpoint filled in.
- **Fraktal Gateway + Web HMI**, installed to
  `%LOCALAPPDATA%\Programs\Fraktal Gateway`, with one `gateway.args` per
  instance.

The same choices are available silently through `install_fraktal.cmd`, for
Group-Policy or AppLocker hosts:

```cmd
install_fraktal.cmd -Components HMI,Gateway -HmiEndpoint ads://5.1.2.3.1.1:851 -GatewayEndpoint ads://5.1.2.3.1.1:851
```

For a multi-PLC host, pass `-GatewayInstance` once, with every PLC in it,
instead of `-GatewayEndpoint`. A repeated field starts the next PLC. Only `endpoint` is required; `name` defaults to
`default`, `instance2`, … and `port` to 8080, 8081, …:

```cmd
install_fraktal.cmd -Components Gateway ^
  -GatewayInstance "name=press;endpoint=ads://5.1.2.3.1.1:851;port=8080;writeroot=PneumaticPress;name=oven;endpoint=opc.tcp://192.168.1.9:4840;port=8081"
```

| Spec key or switch | Meaning |
|---|---|
| `writeroot=` | makes an instance commandable; omit it for a read-only viewer |
| `-WriteRoot` | the single-instance shorthand beside `-GatewayEndpoint` |
| `origin=` / `-PublicOrigin` | the instance's published HTTPS origin |
| `webuser=` | an `s7web` instance's CPU web user, with the password in `FRAKTAL_TIA_WEB_PASSWORD` |
| `-EnableRemoteAccess`, `-ProxyUsername`, `-ConfigureFirewall`, `-TrustProxyCaForCurrentUser` | the secure remote Web HMI; the proxy password comes only from `FRAKTAL_PROXY_PASSWORD` |

A silent run carries the whole instance set: instances missing from it are
retired. The remote-access form is in
[the walkthrough](../../../Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md#7-remote-httpswss-browser-deployment).
The installer is unsigned in a developer build; sign it with the organization's
Authenticode certificate before production distribution.

## Fraktal/AB host adapter

A Fraktal/AB controller whose manifest is V6.11 asks a host to serve its
configuration sets and live documents. An instance runs
`fraktal_host_adapter.exe` for that PLC when its folder holds a
`host_adapter.args` beside `gateway.args` (see `host_adapter.args.example`).

- The tray starts it with the gateway, restarts it on its own capped backoff,
  and logs it to `logs\<name>\host_adapter.log`. A failing adapter shows in the
  instance's status but never stops the gateway.
- No `host_adapter.args` means no adapter, which is right for a
  PLC-memory-only station.
- It keeps sets in `%LOCALAPPDATA%\Fraktal\ConfigSets\<serial>-<root>`
  (overridden by `FRAKTAL_AB_CONFIG_SET_DIR`), with live documents in its
  `live` folder. When the controller publishes more than one root, each root
  keeps its own `<serial>-<root>` folder under the override as well, so roots
  never share a set store. A root name that is not a single Logix tag name is
  refused rather than used as a folder name.
- It delivers the controller's host events, at least once, to
  `events\host_events.jsonl` there, with its acknowledged cursor in
  `events\cursor.json`. A consumer deduplicates by each record's
  `idempotencyKey`.
- A restore runs under the logged-in operator's authority: the adapter gains
  no login and no write path that operator does not have, and never resends a
  request the controller did not acknowledge.
