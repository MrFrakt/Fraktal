# Fraktal Web HMI and Gateway Deployment Walkthrough

This walkthrough takes a deployed, TF6100-published Fraktal PLC from OPC UA to
a local or remote browser HMI. It covers the shipped Windows installer and the
Linux systemd package or container. Follow [the first-project guide](FIRST_PROJECT_GUIDE.md) through Section 7
first; this document does not replace PLC, TF6100, or functional-safety
commissioning.

The gateway also supports native ADS (`ads://`), Siemens HTTPS (`s7web://`)
and canonical Allen-Bradley CIP (`cip://`); see
[Other PLC transports](#other-plc-transports).

## 1. Resulting topology

The gateway is the only component that talks to the PLC: licence-free TwinCAT
ADS by default on a Windows TwinCAT host, or OPC UA (TF6100 / multi-brand, the
secured path drawn below). It also serves the compiled Flutter Web HMI, so a
separate static web server is not required.

```text
same-host browser
    http://127.0.0.1:8080/
              |
              v
Fraktal gateway on loopback ---- opc.tcp/SignAndEncrypt ---- TF6100 ---- PLC
    | static Web HMI
    | /fraktal WebSocket
    | /livez /readyz /healthz

remote browser
    https://hmi-cell-01.example/
              |
      authenticated TLS reverse proxy
              |
              v
    http://127.0.0.1:8080/ + ws://127.0.0.1:8080/fraktal
```

The gateway always binds to loopback. Remote access therefore has one explicit
security boundary: a same-host reverse proxy authenticates the browser,
terminates TLS, and forwards ordinary HTTP plus the WebSocket upgrade.

One gateway process owns one PLC session. A host that serves several
controllers runs one **instance** per PLC, each with its own loopback port, its
own published origin, and its own supervision — so an unreachable controller or
a stalled router takes down that PLC's gateway and nothing else:

```text
https://cell.example         -> 127.0.0.1:8080  instance "press"  -> PLC A
https://cell.example:8443    -> 127.0.0.1:8081  instance "oven"   -> PLC B
        (one reverse proxy, one site block and one origin per instance)
```

Each instance needs a whole origin, not a path: a release Web HMI derives its
WebSocket endpoint from the page origin, so `https://cell.example/press` cannot
be made to reach a second gateway. Ports and origins are therefore unique per
instance, and the installer refuses a set that repeats either.

## 2. Choose a deployment path

| Target | Recommended path | Starts automatically | Web HMI included |
|---|---|---|---|
| Windows kiosk/engineering HMI user | `FraktalSetup.exe` | At that user's sign-in, as a tray application | Yes |
| Windows without an interactive login | Headless package + Task Scheduler under a dedicated account | At boot/task trigger | Yes |
| Linux IPC | Packaged gateway + supplied systemd unit | At boot | Yes |
| Linux server with Docker | [Container image + Compose file](#61-with-docker-instead-of-systemd), login proxy included | At boot | Yes |
| Development only | `flutter run -d chrome` + packaged/source gateway | No | Chrome debug server; gateway on port 8080 |

The tray installer is ideal for a dedicated kiosk or auto-logon account. Use a
service/task identity when the gateway must run before login or while nobody is
logged in.

## 3. Prerequisites and recorded inputs

Do not install the HMI layer until these checkpoints are known:

- PLC target identity, runtime name, ADS port, and active `Port_<ADS port>.tmc`;
- TF6100 initialized, licensed, and publishing the PLC Data Access namespace;
- authorized browse showing `PLC1/MAIN/<Root>/Status`, `HmiRequest`, and
  `HmiResponse`;
- chosen gateway profile and owner: `production`, `secure-anonymous`,
  `commissioning-anonymous`, or `isolated-anonymous`;
- exact root browse paths assigned to this gateway, for example
  `PLC1/MAIN/PneumaticPress`;
- for a multi-PLC host: the instance name, PLC endpoint, loopback port, and
  public origin of **every** controller this host serves, decided before
  installation — each is a separate gateway process;
- production gateway application URI, client certificate/private key, server
  trust list, dedicated TF6100 username/password, and their provisioning owner;
- local-only or remote-browser URL and, for remote access, the reverse proxy's
  TLS certificate and authentication method.

Production shall use a trusted OPC UA client certificate, `SignAndEncrypt`, and
a dedicated TF6100 user. Anonymous/None is limited to bounded commissioning or
a documented physically isolated exception.

### Other PLC transports

Besides OPC UA, the same package reaches a PLC over native ADS (`ads://`),
Siemens HTTPS (`s7web://`) and canonical Allen-Bradley CIP (`cip://`).

For Allen-Bradley, use
`--plc-endpoint "cip://<host>?slot=0&serial=<8 hex digits>"`; the serial is
mandatory and no station declaration is loaded. A read-only instance has no
write root. After the owner chooses a write-enabled station, add its exact
`--write-root <published-root>` and retain the authenticated reverse proxy.
Configuration browsing uses the PLC's read-only view, without mailbox queries.
The OPC UA security profile does not apply to CIP; direct unsecured desktop
CIP remains read-only.

Echo S5 qualification passes all C1–C13 cases, including
the fresh owner Chrome checklist, native commanding, exact configuration
restoration and stable two-client detail reads. Genealogy and its five original
documents are restored; an unchanged retry passes all 31 baseline cases after
a recorded START refusal. Physical-controller and CIP Security acceptance
remain separate. See the
[transport contract](../OPCUA_TRANSPORT.md).

An Echo bench pair uses `echo` on port 8080 with `--write-root Press` and
`echo-view` on port 8081 with no write root. Both use the same serial-pinned
endpoint; each remote instance receives a separate authenticated origin.

## 4. Build one gateway + Web HMI package

The packaging command builds the Flutter Web release first, then the native
gateway and bridge. It copies the exact Web output into the platform package.

```powershell
cd C:\Projects\Fraktal\FraktalCore\HMI
flutter pub get
flutter analyze
flutter test

cd gateway
dart pub get
dart run tool/build_gateway.dart --clean
```

Windows outputs:

```text
HMI\build\gateway\windows-x64\
  fraktal_gateway.exe
  fraktal_gateway_tray.exe
  fraktal_opcua.dll
  WEB_HMI_GATEWAY_DEPLOYMENT.md
  web\index.html
  ...

HMI\build\gateway\installer\FraktalSetup.exe  # includes verified Caddy
```

Linux outputs the equivalent `linux-x64` package with `fraktal_gateway`,
`libfraktal_opcua.so`, `web/`, the single-PLC systemd unit, the templated
`fraktal-gateway@.service` for a multi-PLC host, and both environment examples.
Build on the target operating system; the native gateway is not cross-compiled.
Windows needs Visual Studio C++ Build Tools and CMake; Linux needs a C/C++
toolchain, CMake and the Dart SDK. The pinned open62541 and Mbed TLS sources are
built locally; the gateway does not need the Flutter engine. The option and
endpoint reference is [`gateway/DEPLOYMENT.md`](../../FraktalCore/HMI/gateway/DEPLOYMENT.md).

Sign the Windows installer and binaries with the organization's Authenticode
certificate before production distribution. Record release hashes with the
PLC/TMC and configuration exports.

## 5. Windows installer walkthrough

### 5.1 Install

1. Sign or verify the supplied installer according to site policy.
2. Run `FraktalSetup.exe` as the Windows account that will own the tray.
3. In the wizard, select **Fraktal Gateway + Web HMI**. The installer asks the
   local TwinCAT router for its configured AMS Net ID and seeds
   `ads://<detected-AmsNetId>:851`. If router discovery is unavailable, the
   wizard visibly falls back to `ads://127.0.0.1.1.1:851`; confirm it before
   installation.
4. Fill in the **gateway instance list — one row per PLC**. A fresh install
   starts with one instance named `default` on port 8080; an upgrade shows the
   instances already installed. **Use the HMI / local PLC endpoint for the first
   Gateway instance** is checked by default, so row one mirrors the HMI/local
   value; clear it only when that instance must use a different ADS runtime or
   an OPC UA endpoint. **Add PLC…** appends a row with the next free port and a
   suggested origin; give each its own name, endpoint, port, and — when it is
   published — its own HTTPS origin. The wizard refuses duplicate names, ports,
   and origins before writing anything.
5. Decide, per instance, whether the **browser** may command that PLC.
   **Allow operator commands from the browser** writes `--write-root`; cleared,
   the instance is a read-only viewer and the gateway refuses every operator
   command before it reaches the PLC. The scope is the published root Unit and
   its shape follows the transport — `PneumaticPress` over ADS,
   `PLC1/MAIN/PneumaticPress` over TF6100 OPC UA — comma-separated for a
   multi-root HMI. The wizard confirms any read-only instance before installing,
   because "every command is refused" is otherwise discovered at commissioning
   with no obvious cause. The native HMI is unaffected, and the PLC re-checks
   its own release/access gates either way.
   A Siemens TIA station uses `s7web://<CPU>?pin=<SHA-256 fingerprint of the CPU
   web server certificate>`, the same endpoint the native HMI takes. For such an
   instance the dialog also asks for the **CPU web user and password** (TIA
   Portal: CPU properties → Web server → User management on a V3.0 CPU). Before
   installing, the wizard seals that login with DPAPI for the Windows user
   running setup — which must be the user the tray runs as — in
   `instances\<name>\plc_login.json`, and the installer adds `--plc-login-file`.
   The password never reaches the instance list, `gateway.args` or the log, and
   the browser never sees it. Blank fields on an upgrade keep the stored login.
6. For remote browsers, tick **Enable secure remote Web HMI** (optional and
   cleared on a fresh install for local loopback use; checked and preserved when
   upgrading an existing HTTPS proxy) and enter one proxy account/password for
   the host; every instance that has an origin is published as its own HTTPS site
   under that account. Allow the local-subnet Windows Firewall rule, which covers
   every published port. For same-host-only use, leave that option cleared (or
   leave an instance's origin blank to keep just that PLC local).
7. The installer writes program files to
   `%LOCALAPPDATA%\Programs\Fraktal Gateway` and one arguments file per instance
   under `%LOCALAPPDATA%\Fraktal\Gateway\instances\<name>\gateway.args`, each
   carrying its `--instance-name`, `--plc-endpoint`, numeric `--port`,
   `--web-root`, and — when published — its exact `--allow-origin`. It preserves
   site data under `%LOCALAPPDATA%\Fraktal\Gateway`, creates Start Menu and
   Startup shortcuts (one configuration shortcut per instance), and starts the
   tray.
8. The remote option configures the bundled, checksum-pinned Caddy executable
   at `%LOCALAPPDATA%\Fraktal\Gateway\proxy\Caddyfile`, one site block per
   published instance. It hashes the password through Caddy's stdin, stores only
   the Argon2id hash, generates an internal LAN CA, validates the Caddyfile
   before publishing it, and exposes only the selected HTTPS ports from
   Domain/Private profiles and the local subnet. The checked **Trust this
   gateway CA** option installs the public root into the current Windows user's
   Root store on the gateway PC only. Accept Windows' visible
   certificate-security confirmation when prompted; the installer aborts that
   step after two minutes rather than waiting invisibly forever.
9. Upgrades replace binaries and the Web HMI but preserve every instance's
   `gateway.args`, the proxy password hash, proxy CA, OPC UA PKI, and logs when
   both new password fields are left blank — including when the upgrade adds a
   PLC, because the routing is regenerated from the stored account. A
   pre-instances installation's single `gateway.args` is migrated into
   `instances\<first>\` with its site scoping intact, and the original is kept
   as `gateway.args.migrated`. An instance removed in the wizard is retired to
   `gateway.args.removed` rather than deleted, and re-adding the same name
   restores it. Uninstall also preserves those site-owned files intentionally.

### 5.2 Configure `gateway.args`

Each instance owns one arguments file, and that file is the only place its
settings live — there is no separate index to keep in step:

```text
%LOCALAPPDATA%\Fraktal\Gateway\instances\press\gateway.args
%LOCALAPPDATA%\Fraktal\Gateway\instances\oven\gateway.args
%LOCALAPPDATA%\Fraktal\Gateway\logs\press\gateway.log
```

The folder name is the instance name (1–32 letters, digits, `.`, `_`, `-`). The
tray runs every subfolder that has a `gateway.args`, so an instance can be added
or retired by hand and picked up with **Reload instances** — but let the wizard
do it when the proxy is involved, since the routing must change with it.

The file uses one option or value per line. Environment variables are expanded.
The installed production template already includes the Web root:

```text
--instance-name
press
--plc-endpoint
ads://5.1.2.3.1.1:851
--port
8080
--path
/fraktal
--web-root
%LOCALAPPDATA%\Programs\Fraktal Gateway\web
--allow-origin
https://192.168.100.126
--security-profile
production
--security-policy
http://opcfoundation.org/UA/SecurityPolicy#Basic256Sha256
--application-uri
urn:fraktal:gateway:CELL-01
--client-certificate
%LOCALAPPDATA%\Fraktal\Gateway\pki\own\certs\fraktal-gateway.der
--client-private-key
%LOCALAPPDATA%\Fraktal\Gateway\pki\own\private\fraktal-gateway.pem
--trust-list
%LOCALAPPDATA%\Fraktal\Gateway\pki\trusted\certs
--read-root
PLC1/MAIN/PneumaticPress
--write-root
PLC1/MAIN/PneumaticPress
```

Repeat `--read-root` and `--write-root` for a multi-root deployment. Add a
separate `--read-root` for standalone published data such as
`PLC1/GVL_PressFieldbus/Topology`. Without `--read-root`, the upstream OPC UA/ADS
identity remains the read boundary; without `--write-root`, the gateway is
deliberately read-only. Never use `--allow-all-root-mailboxes` as the production
scope.

Do not put passwords in `gateway.args`. Provision these for the gateway process
identity through the site's protected Windows credential/process-environment
mechanism:

```text
FRAKTAL_OPCUA_USERNAME
FRAKTAL_OPCUA_PASSWORD
FRAKTAL_OPCUA_PRIVATE_KEY_PASSWORD   # only for an encrypted private key
```

Restart the tray after changing process credentials. Use the tray menu to edit
gateway/proxy configuration, open logs, restart supervised processes, open the
Web HMI, or inspect gateway health — per instance under its own submenu once
there is more than one, plus Start/Stop/Restart all. The tray icon aggregates
and leads with failure: with three PLCs configured it reads `2 of 3 ready`, and
never `Ready`, while one is unreachable.

The reverse-proxy password is separate from
`FRAKTAL_OPCUA_PASSWORD`: one authenticates the browser at HTTPS/WSS; the other
authenticates the gateway to TF6100. Neither belongs in `gateway.args`.

### 5.3 Local acceptance

Repeat every step **per instance**, on that instance's own port:

1. Restart the gateway from the tray (its own submenu on a multi-PLC host).
2. Confirm the tray reaches **Ready**, not merely **Running - PLC unavailable**.
3. Open `http://127.0.0.1:8080/healthz`; expect protocol
   `fraktal.opcua.gateway.v1`, status `ready`, `plcReady: true`, and the
   `instance` field naming the PLC you meant to test.
4. Open `http://127.0.0.1:8080/`. The Web HMI and WebSocket now share one origin.
5. On first run, select languages and Units. A release Web build derives
   `ws://127.0.0.1:8080/fraktal` from that page automatically. The endpoint
   remains editable for diagnostics.

An instance's Unit assignment is stored per browser origin, so each PLC is
commissioned separately in the browser as well as in the gateway.

For an expiring local commissioning session, explicitly change the profile to
`commissioning-anonymous` and add `--commissioning-ttl-minutes 120`. A clean TTL
shutdown remains stopped; tray supervision does not restart it. Restore the
production profile and remove temporary TF6100 Anonymous rights afterward.

## 6. Linux systemd walkthrough

Build the package on Linux, then install it using a dedicated non-login account:

```sh
sudo useradd --system --home /nonexistent --shell /usr/sbin/nologin fraktal-gateway
sudo install -d -o root -g fraktal-gateway -m 0750 /opt/fraktal-gateway
sudo cp -a build/gateway/linux-x64/. /opt/fraktal-gateway/
sudo chown -R root:fraktal-gateway /opt/fraktal-gateway
sudo chmod 0750 /opt/fraktal-gateway/fraktal_gateway

sudo install -d -o root -g fraktal-gateway -m 0750 /etc/fraktal
sudo install -m 0600 -o root -g root \
  /opt/fraktal-gateway/fraktal-gateway.env.example \
  /etc/fraktal/fraktal-gateway.env
sudo install -m 0644 /opt/fraktal-gateway/fraktal-gateway.service \
  /etc/systemd/system/fraktal-gateway.service
```

Edit `/etc/fraktal/fraktal-gateway.env`, replace every placeholder, and protect
the private key/trust material with the service account's ACLs. Edit the unit's
`--plc-endpoint`, add one `--read-root` per assigned Unit/shared data subtree,
and add one `--write-root` per assigned Unit. The supplied unit
already serves `/opt/fraktal-gateway/web`.

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now fraktal-gateway
systemctl status fraktal-gateway --no-pager
curl --fail http://127.0.0.1:8080/livez
curl --fail http://127.0.0.1:8080/readyz
```

Open `http://127.0.0.1:8080/` locally or add the remote reverse proxy described
next. Under systemd, Linux uses the site proxy/service policy; the bundled proxy
comes with the Windows installer and the [container](#61-with-docker-instead-of-systemd). systemd restarts process failures; OPC UA/WebSocket
reconnect is handled inside the application and never replays an HMI write.

For several PLCs on one Linux host, use the templated unit instead of the plain
one — one systemd instance per controller, each with its own environment file:

```sh
sudo install -m 0644 /opt/fraktal-gateway/fraktal-gateway@.service \
  /etc/systemd/system/fraktal-gateway@.service
sudo install -d -o root -g fraktal-gateway -m 0750 /etc/fraktal/instances
sudo install -m 0640 -o root -g fraktal-gateway \
  /opt/fraktal-gateway/fraktal-gateway-instance.env.example \
  /etc/fraktal/instances/press.env      # repeat per PLC: oven.env, ...

# Set FRAKTAL_PLC_ENDPOINT and a unique FRAKTAL_GATEWAY_PORT in each file.
sudo systemctl daemon-reload
sudo systemctl enable --now fraktal-gateway@press fraktal-gateway@oven
curl --fail http://127.0.0.1:8080/healthz   # "instance": "press"
curl --fail http://127.0.0.1:8081/healthz   # "instance": "oven"
```

Shared credentials and PKI stay in `/etc/fraktal/fraktal-gateway.env`, which the
template reads first; per-PLC overrides go in the instance file, which wins. Do
not enable both `fraktal-gateway.service` and `fraktal-gateway@<name>` for the
same PLC, and never give two instances the same port. The site proxy publishes
one origin per instance, exactly as the Windows profile does.

An `s7web://<CPU>?pin=<SHA-256>` instance also needs its CPU web login, kept
out of every environment file as systemd credentials. Install
`fraktal-gateway-s7web-login.conf.example` as a drop-in for that instance and
seal the user and password with `systemd-creds encrypt` as the file describes;
systemd decrypts them into the service's private credentials directory at start.

### 6.1 With Docker instead of systemd

The folder `FraktalCore/HMI/gateway/deploy/docker` holds a Dockerfile for the
gateway with the Web HMI, and a Compose file that runs it behind an HTTPS login
proxy (Caddy, the version the Windows installer bundles). It needs an x86-64
Linux server with Docker Engine and Compose 2.30 or later. Docker Desktop is not
a target. No image is published; you build it.

ADS needs Windows, so a container reaches a TwinCAT PLC over OPC UA (TF6100)
only. `s7web://` and `cip://` work as on any Linux gateway.

The containers use the server's own network (`network_mode: host`). The gateway
therefore still listens on loopback only, and the proxy is the one way in from
the network. Ports 443 and 8080 must be free, and the server's firewall applies.

1. Build the image from the repository root. The build downloads the pinned
   Flutter SDK and takes several minutes.

   ```sh
   docker build -f FraktalCore/HMI/gateway/deploy/docker/Dockerfile -t fraktal-gateway .
   ```

   For a server without the source or without internet, build elsewhere and
   carry both images over. The browsers need no internet either:

   ```sh
   docker pull caddy:2.11.4
   docker save fraktal-gateway caddy:2.11.4 | gzip > fraktal-images.tar.gz
   sudo docker load -i fraktal-images.tar.gz      # on the server
   ```

2. Copy the folder to the server and create the PLC's settings file. Set its
   endpoint and, for OPC UA, the certificate paths and the TF6100 user.

   ```sh
   sudo cp -r FraktalCore/HMI/gateway/deploy/docker /opt/fraktal
   cd /opt/fraktal
   sudo install -m 0600 gateway.env.example press.env
   sudo install -d pki secrets
   ```

   Certificates go in `pki/`, which the container sees as `/etc/fraktal/pki`.
   The gateway runs as user 10001: give it the private key with
   `sudo chown 10001` and `sudo chmod 0400`. An `s7web://` PLC needs its CPU web
   login in `secrets/tia-web-user` and `secrets/tia-web-password`, protected the
   same way, and the two `secrets` blocks in `compose.yaml` enabled.

3. Put the address that browsers open in two places: `--allow-origin` in
   `compose.yaml`, and the site at the end of `Caddyfile`. Add `--write-root`
   only if browsers may command this PLC.

4. Create the browser login. The command asks for a password and prints its
   hash. Put the user name, a space and the hash on one line in `accounts`.

   ```sh
   sudo docker run --rm -it caddy:2.11.4 caddy hash-password --algorithm argon2id
   sudo install -m 0600 /dev/null accounts
   sudo nano accounts                             # fraktal $argon2id$v=19$...
   ```

5. Start it, and check the gateway on the server itself:

   ```sh
   sudo docker compose up -d
   curl --fail http://127.0.0.1:8080/livez
   curl --fail http://127.0.0.1:8080/readyz
   sudo docker compose logs press
   ```

   The gateway ends when it cannot reach the PLC at start, and Docker starts it
   again until it can. Until then, `/livez` does not answer either.

6. Export the proxy's public root certificate, and install it on every device
   that opens the HMI, as [section 7](#7-remote-httpswss-browser-deployment)
   describes. Then record the [acceptance evidence](#8-layered-acceptance-evidence).

   ```sh
   sudo docker compose cp proxy:/data/caddy/pki/authorities/local/root.crt FraktalGatewayRootCA.crt
   ```

For another PLC, copy the `press` service in `compose.yaml` and the site in
`Caddyfile`, and give the copy its own name, settings file, port, volume and
origin. After a change to `Caddyfile` or `accounts`, run
`sudo docker compose restart proxy`; after a change to the settings file or
`compose.yaml`, run `sudo docker compose up -d`.

When the time limit of `commissioning-anonymous` is over, the container stays up
but idle and becomes unhealthy, so that no restart policy opens a new unsecured
session. Restart it by hand for another session.

## 7. Remote HTTPS/WSS browser deployment

Use one public origin **per instance**, for example `https://192.168.100.126`
for the first PLC and `https://192.168.100.126:8443` for the second. Add that
exact origin to that instance's configuration:

```text
--allow-origin
https://hmi-cell-01.example
```

On Windows, select **secure remote Web HMI** in `FraktalSetup.exe`; the wizard
performs this configuration and writes the corresponding `--allow-origin` into
each published instance. It also creates these site-owned artifacts:

```text
%LOCALAPPDATA%\Fraktal\Gateway\proxy\Caddyfile          # one site block per instance
%LOCALAPPDATA%\Fraktal\Gateway\proxy\basic-auth.txt     # account name + Argon2id hash
%LOCALAPPDATA%\Fraktal\Gateway\proxy\FraktalGatewayRootCA.crt
%LOCALAPPDATA%\Fraktal\Gateway\proxy\storage\   # includes the private CA key
```

`basic-auth.txt` holds the same account name and hash the Caddyfile already
contains — no recoverable password — so adding a PLC later can regenerate the
routing without re-entering the browser password. One account serves every
published instance; per-instance accounts are a site-PKI/SSO adapter.

Copy `FraktalGatewayRootCA.crt` through the commissioning trust channel and
install it as a trusted root on every authorized remote HMI device. For example,
on a managed Windows HMI account:

```powershell
certutil -user -addstore -f Root .\FraktalGatewayRootCA.crt
```

Trust on the gateway PC does not propagate over the network. A browser opened
on an engineering laptop, panel PC, or mobile device remains untrusted until
that same public root is installed through the site's managed trust process.
The installer log distinguishes **exported** from **trusted** so creation of a
certificate is never mistaken for client trust.

Do not distribute anything below `proxy\storage`; it contains the CA private
key. A site PKI certificate may replace `tls internal` in the Caddyfile, in
which case every client must trust that site chain instead. Restart the tray
after a reviewed manual Caddyfile change.

Linux or a site-managed Windows proxy shall equivalently:

- listen on HTTPS with a certificate trusted by every HMI device;
- authenticate access to both the static HMI and the WebSocket upgrade;
- proxy ordinary HTTP paths to `http://127.0.0.1:8080`;
- proxy `/fraktal` as WebSocket to `ws://127.0.0.1:8080/fraktal`;
- pass `/fraktal/peer/v1/` on without a login if the gateway takes part in the
  HMI cluster ([gateway reference](../../FraktalCore/HMI/gateway/DEPLOYMENT.md#hmi-cluster));
- preserve `Origin` and WebSocket upgrade headers/control frames;
- use an idle timeout comfortably above the 2 s heartbeat;
- apply connection/rate limits and audit access;
- avoid publicly exposing health endpoints unless an authenticated monitoring
  policy requires them.

The bundled Windows profile uses HTTP Basic authentication only inside TLS.
Managed-browser SSO, mTLS client identity, centralized account lifecycle, and
cross-host/load-balanced proxying remain site deployment adapters; replace the
generated Caddy authentication block when those policies are required.

Do not bind the Fraktal gateway directly to a LAN interface and do not treat
Origin checking as authentication. Expose only the reverse proxy's HTTPS port
through the host/network firewall.

For scripted Windows installation, provide the password only in the child
process environment; it is consumed and cleared after hashing:

```powershell
$env:FRAKTAL_PROXY_PASSWORD = '<from protected deployment secret>'
.\install_fraktal.cmd `
  -Components Gateway `
  -GatewayEndpoint ads://5.1.2.3.1.1:851 `
  -EnableRemoteAccess `
  -PublicOrigin https://192.168.100.126 `
  -ProxyUsername fraktal `
  -ConfigureFirewall `
  -TrustProxyCaForCurrentUser
Remove-Item Env:FRAKTAL_PROXY_PASSWORD
```

For several PLCs, replace `-GatewayEndpoint`/`-PublicOrigin` with one
`-GatewayInstance` that lists every controller; a repeated field starts the next
one (`name`, `port`, and `origin` all
default sensibly; only `endpoint` is required):

```powershell
$env:FRAKTAL_PROXY_PASSWORD = '<from protected deployment secret>'
.\install_fraktal.cmd `
  -Components Gateway `
  -GatewayInstance "name=press;endpoint=ads://5.1.2.3.1.1:851;port=8080;origin=https://192.168.100.126;name=oven;endpoint=opc.tcp://192.168.1.9:4840;port=8081;origin=https://192.168.100.126:8443" `
  -EnableRemoteAccess `
  -ProxyUsername fraktal `
  -ConfigureFirewall `
  -TrustProxyCaForCurrentUser
Remove-Item Env:FRAKTAL_PROXY_PASSWORD
```

A silent run carries the whole instance set: instances missing from it are
retired. Pass every PLC the host should serve, not only the one being added.

When opened from HTTPS, a release Web HMI automatically derives
`wss://hmi-cell-01.example/fraktal`. Changing the public origin creates a new
browser storage origin, so language/Unit assignment must be commissioned again
or migrated deliberately.

## 8. Layered acceptance evidence

Record each checkpoint separately:

| Checkpoint | Command/observation | Pass evidence |
|---|---|---|
| Process | `GET /livez` | HTTP 200, `status: live` |
| PLC readiness | `GET /readyz` | HTTP 200 after an observed good OPC UA operation |
| Command policy | any health endpoint | `writeAccess` matches the approved mutation scope; no credentials returned |
| Static HMI | `GET /` | Flutter page loads from the intended origin |
| WebSocket | Browser connection log | channel opens at same-origin `/fraktal` |
| Fraktal discovery | Unit selector | expected root paths; no truncation/aliases presented as roots |
| Scope | saved Unit assignment | only approved roots visible/writable |
| Mailbox commit | HMI request log | one commit-last batch, new sequence |
| PLC acknowledgement | `HmiResponse` | matching `AckSequence`, `Accepted`, `Diagnostic` |
| State effect | published contract | expected mode/status changes |
| Link loss | unplug/stop proxy/gateway | shell disappears immediately; no write queued/replayed |
| Recovery | restore path | fresh snapshot returns `LIVE`; operator reissues command |

`/healthz` is a compatibility summary. `/livez` is for process supervision;
`/readyz` is for PLC availability and returns 503 after an observed OPC UA
failure. An open connection is not enough: at start it returns 503 until the
gateway has read the PLC, and the gateway tries every 10 seconds while no
browser reads. A successful process or TCP probe is not a successful Fraktal session.

## 9. Upgrade, rollback, and backup

Before an upgrade, record hashes and back up:

- Windows: `%LOCALAPPDATA%\Fraktal\Gateway`;
- Linux: `/etc/fraktal`, PKI paths, unit overrides, and the current
  `/opt/fraktal-gateway` release;
- Docker: `/opt/fraktal`, the `fraktal_` volumes (the proxy's holds the private
  CA key), and the current image under a second tag, so that a rollback has it;
- reverse-proxy configuration/certificates;
- browser URL and assigned Unit paths;
- PLC/TMC, TF6100 export, and gateway/HMI version.

The Windows installer stops the existing tray/gateway, atomically replaces the
compiled Web directory, preserves site data, and restarts the tray. On Linux,
stage the new package in a versioned directory or backup the old package before
copying, then restart and repeat all acceptance checkpoints. Rollback restores
the matching gateway + Web HMI pair; do not mix arbitrary UI and gateway
protocol versions.

## 10. Fast troubleshooting

| Symptom | First check |
|---|---|
| Browser cannot load `/` | Gateway/tray process, `--web-root`, `web/index.html`, then reverse-proxy HTTP route |
| Page stays blank, or shows icons but no text | A Web HMI built without `--no-web-resources-cdn`, which includes the 0.2.0-alpha installer, loads its engine and fonts from the internet. Install a newer package, or build it with `tool/build_gateway.dart` |
| Chinese, Japanese or Korean texts show empty boxes | Their fonts are too large to package: the browser loads them from `fonts.gstatic.com` and needs internet for them |
| Page loads but stays Connecting | Browser developer console and `/fraktal` upgrade; check exact `--allow-origin` and proxy WebSocket support |
| Local works, remote fails | HTTPS certificate/authentication, firewall, proxy upgrade headers, public origin |
| `/livez` works, `/readyz` is 503 | OPC UA endpoint/profile/certificate/user, then TF6100 namespace authorization |
| Unit selector empty | Namespace URI/browse rights, TMC root marker, truncated snapshot—not static hosting |
| Control rejected | `HmiResponse.AckSequence`, `Accepted`, and `Diagnostic`; do not restart at ping |
| Browser reconnects but command did not repeat | Correct fail-safe behavior; commands are never replayed after an ambiguous disconnect |
| Installer tray is Running but not Ready | Open that instance's gateway log; production credentials/PKI or PLC access are incomplete |
| Tray says `2 of 3 ready` | Open the failing instance's submenu and log; the other instances are unaffected by design |
| A new PLC's page shows another PLC's data | Two instances share an origin or a port; `/healthz` `instance` names which one actually answered |
| A configured instance never starts | Its folder must contain `gateway.args` and a name of 1–32 letters/digits/`.`/`_`/`-`; then **Reload instances** |

For deeper PLC/TF6100 diagnosis, return to the layered table in
`FIRST_PROJECT_GUIDE.md` Section 9.
