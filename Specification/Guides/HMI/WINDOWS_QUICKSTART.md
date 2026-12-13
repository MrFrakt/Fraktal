# HMI quick start (Windows installer)

Install the native **Fraktal HMI** desktop application, the **Fraktal Gateway + Web HMI**, or both on Windows using `FraktalSetup.exe`. You can explore the built-in 3-station plant simulation in a few minutes with no PLC, or connect directly to TwinCAT, Siemens TIA Portal, Allen-Bradley, or an OPC UA server.

This quick start installs per user with sensible defaults for a single PC or machine panel. For multi-PLC hosts, reverse-proxy HTTPS with Caddy, or Linux systemd units, continue with the [web gateway deployment guide](../WEB_HMI_GATEWAY_DEPLOYMENT.md).

## Choose what to install

| Component | Best for | Talks to the PLC through | Install location |
|---|---|---|---|
| **Fraktal HMI** | Operator panels and engineering PCs | Direct native ADS (`ads://`), OPC UA (`opc.tcp://`), S7 Web API (`s7web://`), read-only CIP (`cip://`), or built-in simulation | `%LOCALAPPDATA%\Programs\Fraktal HMI` |
| **Fraktal Gateway + Web HMI** | Opening the HMI in Chrome on this host or over LAN HTTPS | Headless gateway process (`http://127.0.0.1:8080/`) + Windows system tray service | `%LOCALAPPDATA%\Programs\Fraktal Gateway` |

- **Per-user install:** Setup runs under your signed-in Windows account and writes nothing to `Program Files`. No administrator prompt appears unless you opt in to the optional LAN HTTPS firewall rule.
- **Run under the target account:** Saved CPU web logins (DPAPI) and optional root CA trust bind to the Windows user running Setup.

### Get `FraktalSetup.exe`

- **Using a packaged installer:** Verify its signature or checksum according to site policy and jump straight to [Run Fraktal Setup](#run-fraktal-setup).
- **Building from source (Alpha `0.1.0` source tree):** On Windows x64 with Visual Studio (*Desktop development with C++* + CMake), Windows **Developer Mode** enabled, and the pinned **Flutter SDK 3.47.5** (plus TwinCAT ADS SDK if you want direct `ads://` support):

```powershell
cd FraktalCore\HMI
flutter pub get --enforce-lockfile
cd gateway
dart pub get
dart run tool/build_gateway.dart --clean
```

`build_gateway.dart` builds both the Web HMI and the native Windows HMI release, bundles `fraktal_ads.dll` when the TwinCAT ADS SDK is present, verifies pinned Caddy, and outputs `FraktalCore\HMI\build\gateway\installer\FraktalSetup.exe`.

## Run Fraktal Setup

Launch `FraktalSetup.exe`. On an unsigned development build, Windows SmartScreen may ask for confirmation before starting; once extracted, Setup unblocks the installed binaries automatically.

### 1. Select components

**Fraktal HMI** is selected by default. Keep it checked for a desktop operator window or built-in simulation, or add **Fraktal Gateway + Web HMI** if you also want browser access on `http://127.0.0.1:8080/`. Click **Next**.

### 2. Configure endpoints and browser commands

Setup checks the local TwinCAT router and pre-fills the detected `ads://<AmsNetId>:851` endpoint (falling back visibly to `ads://127.0.0.1.1.1:851` if no TwinCAT router is found).

- **Exploring with Built-in simulation?** Leave the pre-filled endpoint as-is and click **Install**—switching to the built-in simulation happens inside the HMI's own first-run wizard on first launch.
- **Installing Gateway locally?** Keep **Enable secure remote Web HMI** cleared for fast loopback access at `http://127.0.0.1:8080/` with no reverse-proxy password or UAC prompts.

### 3. Configure a PLC instance (Gateway only)

When **Fraktal Gateway + Web HMI** is selected, each PLC row defaults to **READ-ONLY** so browser visitors cannot drive hardware by accident. To allow operator commands from Chrome, select the row, click **Edit...**, tick **Allow operator commands from the browser**, and enter the published root Unit path (for example `Cell` on the TwinCAT starter over ADS, or `PLC1/MAIN/Cell` over TF6100 OPC UA).

### 4. Finish installation

Review the live setup log until the progress bar finishes and the header shows **Installation complete**. Keep **Launch Fraktal HMI when Setup closes** checked (or click **Open Web HMI** if you installed the Gateway) and click **Finish**.

## First launch: simulation or a live PLC

On first start, the native HMI opens its [setup wizard](CONNECT.md#the-setup-wizard) with your installer endpoint pre-filled:

1. **Languages & Appearance:** Pick the languages operators may switch to, choose an industrial ISA-101 or modern theme, and leave Panel access defaults open (the PLC stays authoritative).
2. **Connect Fraktal HMI:**
   - **No PLC yet:** Change **Connection type** to **Built-in simulation** and click **Save and connect** to explore `Station A`, `Conveyor B`, and `Packer C`. Demo logins: `op1`/`1111`, `tech1`/`4711`, `eng1`/`9999`, `admin1`/`2468`.
   - **Live or simulated PLC:** Keep **PLC / gateway endpoint** (`ads://...`, `opc.tcp://...`, `s7web://...?pin=...`, or `cip://...`) and click **Save and connect**. Wait for the top-bar status to show **Live**.
3. **Select Unit modules:** Tick the root Units this panel may display and command (such as `Cell` on the starter) and click **Save assignment**.

If you installed **Fraktal Gateway + Web HMI**, Setup also starts **Fraktal Gateway** in the Windows system tray and adds a Startup shortcut. Open `http://127.0.0.1:8080/` in Google Chrome (or check `http://127.0.0.1:8080/readyz`) to view the Web HMI.

## Upgrade, uninstall and silent install

- **Upgrades:** Re-running a newer `FraktalSetup.exe` stops running Fraktal processes cleanly, swaps application binaries in place, and **preserves** your HMI `connection.json`, gateway `gateway.args` instances, proxy CA/password hash, and logs.
- **Uninstall:** Open Windows **Settings → Apps → Installed apps** and uninstall **Fraktal HMI** and/or **Fraktal Gateway**. Site-owned configuration under `%APPDATA%\Fraktal\HMI` and `%LOCALAPPDATA%\Fraktal\Gateway` is intentionally preserved.
- **Unattended CLI install:** Deploy scripts can bypass the UI using `install_fraktal.cmd` or `fraktal_wizard.ps1` directly, for example:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\fraktal_wizard.ps1 -Components HMI -HmiEndpoint ads://127.0.0.1.1.1:851
```

Pass `Gateway`, `-WriteRoot Cell`, `-EnableRemoteAccess`, and `-PublicOrigin` when provisioning headless gateways; see the [gateway reference](../../../FraktalCore/HMI/gateway/DEPLOYMENT.md) for all flags.

## Troubleshooting

| Symptom | Cause and fix |
|---|---|
| `ads://` fails with a missing DLL error | `FraktalSetup.exe` was built on a PC without the Beckhoff TwinCAT ADS SDK (`TcAdsSdk`), so `fraktal_ads.dll` could not be compiled. Rebuild with TwinCAT ADS installed or connect via `opc.tcp://`. |
| Windows SmartScreen blocks `FraktalSetup.exe` | Unsigned source/alpha builds trigger SmartScreen. Choose **More info → Run anyway** (or sign with an Authenticode certificate before distribution). |
| HMI stays on `Connecting to PLC` | Verify the PLC runtime is active, check the six-part AMS Net ID and TwinCAT static route (or OPC UA port `4840` / certificate trust), and confirm the endpoint port matches runtime 1 (`851`). |
| Web HMI shows the plant, but refuses every command | The gateway instance is still in **READ-ONLY** posture. Re-run `FraktalSetup.exe`, click **Edit...** on the instance, enable browser commands, and enter the published root Unit path (`--write-root`). |
| Remote HTTPS setup aborts on certificate trust | The user root-store confirmation prompt timed out after 2 minutes. Re-run Setup and accept Windows' certificate prompt promptly, or uncheck CA trust and import the public root manually. |

## Next steps

- Follow the illustrated [HMI starter walkthrough](../Tutorials/B/Shared/STARTER_HMI.md) against the running TwinCAT starter.
- Learn operator workflows in [Navigate the plant](NAVIGATE.md) and [Connect to a PLC](CONNECT.md).
- Configure multi-PLC instances, Caddy TLS, and firewall rules in the [web gateway deployment guide](../WEB_HMI_GATEWAY_DEPLOYMENT.md) and [Security and write posture](SECURITY.md).
