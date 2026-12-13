# Deploy a TIA station to a real CPU

> **Not yet verified on a real CPU.** Checked on 6 December 2026 against TIA Portal V20 and the starter on S7-PLCSIM Advanced only: the starter column of section 3, the `USE_SIMULATION` constant and the synthetic nameplate, the source checks and compiles of section 6, and, on simulated CPUs, the download dialogs of section 7 (search, one device, certificate trust, the load preview and *Start module*) and the web server settings of section 8. No step was walked on a physical CPU, and the guide is written for an S7-1500. Treat each step as a check to confirm on your hardware, and record what you find.

The quick start runs the starter on S7-PLCSIM Advanced with simulated feedback and every output held FALSE. This guide takes a station built from that starter to a physical S7-1500: its hardware, protection, I/O, web server and HMI connection. It assumes the station already passes its native tests in simulation. Requirements are in [Part I](../Fraktal_Core_Part_I.md) and Part IV; the engineering and connection mechanics are collected in the [TIA Portal and s7web workflow](TIA_PORTAL_WORKFLOW.md).

## 1. Record the deployment profile

Record, before anything is downloaded:

- the TIA Portal version and update, and every installed hardware support package (HSP);
- the CPU's article number and firmware, its I/O modules with their article numbers and versions, and whether it is an F-CPU;
- the Fraktal/TIA runtime library version and the station's source revision;
- the network the CPU sits on, the engineering workstation that downloads to it, and the HMI or gateway host that reads it;
- the approved I/O list, the users and roles, the languages, and the restart and retention policy.

The starter is qualified on a CPU 1516-3 PN/DP at firmware V3.0. Another S7-1500 at V3.0 or later is expected to work but is not yet qualified; S7-1200 support has the exclusions listed in Part IV Annex A, and S7-GRAPH sequences do not run on an S7-1200 at all. Every station on a line uses the same pinned versions (Part IV §2.1).

Replace the starter's synthetic nameplate (Example Machines, SN-0001) in `FB_CellUnit`'s setup with the machine's real manufacturer, model, serial number and software version.

## 2. Keep one station project

Create the TIA project for a station once, on the engineering workstation, and keep it for the station's life. The project holds the PLC communication certificate the CPU receives on download. A CPU that has received it accepts secure engineering access only from a project holding that certificate, so recreating the project per build locks you out of the CPU. Back the project up with the workstation; do not commit it to your source repository (Part IV §2.5).

Your sources are the reviewed artifact; the program inside the project is a build output. To change the program, edit the SCL, UDT and DB sources and generate the blocks again in file-name order, as the starter's build does.

## 3. Set protection and access

The starter uses settings that only suit an isolated simulator. For a real CPU, follow the site security plan (Part IV §2.4, §14):

| Setting | Starter on PLCSIM | Real CPU |
|---|---|---|
| Access level without password | Full access (no protection) | The level the site plan names, with passwords for the higher levels |
| Protection of confidential PLC configuration data | Off | On, with a password kept in the site's secret store |
| Only allow secure PG/PC and HMI communication | On | On |
| Permit access with PUT/GET communication | Off | Off |
| Support simulation during block compilation | On (PLCSIM refuses a download without it) | Needed only for PLCSIM; record whether the deployed project keeps it |

Keep every password out of the project folder you share, out of screenshots and out of commissioning records.

## 4. Wire the hardware boundary

1. Configure the machine's real I/O modules in the device view, and move the tag table's addresses with them. Every process tag name is the approved electrical tag, verbatim.
2. Keep all process tag access in one block. In the starter that is `F_StarterIo`: inputs before the Cell, outputs after it. Map each new terminal there; do not read or write process tags from a module or a chain (Part IV §10.2.1).
3. Select real I/O by editing the `USE_SIMULATION` build constant in `40_Main.scl` to `FALSE` and downloading. It is a source constant on purpose: it cannot be changed online. While it is `TRUE`, the CPU drives no output and the HMI shows a permanent simulation strip.

Before the first download with real I/O, have the responsible commissioning engineer confirm the wiring, the output polarity and which outputs may move. Verify the inputs first, with the machine in a state where nothing can move.

## 5. Plan restart, retention and time

- **Startup.** The deployed default is *Warm restart — RUN*. A test project uses *No restart (STOP)*, so a test image never starts by itself after power-up (Part IV §4.2).
- **Retention.** Only data declared retentive survives a power cycle. A download that reinitializes data gives instance data its start values; a change to a published or retained data layout is such a download. Plan those downloads with the CPU in STOP. On every path, commands, sequences and HMI requests start safe and do not resume by themselves (Part IV §2.8).
- **Time.** Configure the CPU's NTP client (an S7-1500 can also use PTP where the network provides it). Every Fraktal timestamp comes from the CPU's system time, and the published time quality reports unsynchronized until synchronization is established (Part IV §2.7).

Exercise a power cycle and a download with reinitialization before release, and check what the configuration restore reports afterwards.

## 6. Prove the program before it reaches the machine

Run the station's native tests on an isolated simulated CPU: for the starter, the S1–S9 harness in *Verify a changed copy*. Then remove the test call and the test blocks. No test image is ever downloaded to a machine. Run the standalone source checks from the Siemens binding directory as well:

```text
python tools/tia_lint.py Library/RuntimeCandidate/src Starter
python tools/tia_lint.py --project-only Starter/src
```

Compile with *Software (rebuild all)* and *Hardware (rebuild all)*: the software compile shows 0 errors and 0 warnings.

## 7. Download to the identified CPU

Downloading changes the controller. Do it only with current authorization for that CPU.

1. CPU → right-click → *Download to device*. Set *PG/PC interface* to the network adapter that reaches the machine network, never *PLCSIM*.
2. *Start search* must list the CPU you identified: check its name, article number, firmware and address. Cancel if it lists anything else.
3. On the first connection, TIA Portal may ask whether to trust the CPU's certificate. Accept it only after comparing it with what you expect for that CPU, and record the decision. A trust prompt on a routine download means the CPU or the project is not the one you think.
4. Answer each download question deliberately: a lower protection level, the CPU's user-management data and passwords. Never accept a lower protection level to make a download go through.
5. In the load preview, choose *Stop all* only when stopping the machine is safe (a CPU already in STOP shows no such row). After the download, start the module and check the CPU's diagnostics buffer.

## 8. Configure the web server for the HMI

The HMI reads the station through the CPU's web server (Part IV §11.1a). Configure it offline, then download:

1. CPU → *Properties → Web server*: activate it on the interface the HMI or gateway reaches. Serve HTTPS only where the CPU offers that switch; otherwise close port 80 at the network conduit.
2. Keep the server certificate TIA Portal creates for the station project. Replacing it is a deliberate act that re-pins every client.
3. Under *User management*, add one user for each HMI or gateway, with only **Read tags**, and **Write tags** if that client may command. A read-only station gives its client no write right, so the CPU itself refuses every write. Give the *Everybody* user no web rights.
4. Read the certificate's SHA-256 fingerprint, for example from your browser's certificate view of `https://<cpu>`, check that its subject is the certificate TIA Portal created (*Web server → Security*), and record it as the station's pin.

The embedded OPC UA server is an optional, licensed alternative (Part IV §11.1). Enable it only where the site uses it; then a missing runtime licence is a commissioning defect.

## 9. Connect the HMI

- **Native Windows HMI:** in the connection wizard, enter `s7web://<cpu>?pin=<fingerprint>` and the web user's login. Add `&batch=20` for an S7-1200. Tick *Remember on this device* only on an account that no one else shares.
- **Browser HMI:** run a gateway instance with `--plc-endpoint s7web://<cpu>?pin=<fingerprint>`, its CPU login from the installer's sealed login file (or the Linux credentials), and `--write-root` only for the roots that browser users may command. Follow the [Web HMI and gateway deployment guide](WEB_HMI_GATEWAY_DEPLOYMENT.md).

Accept the connection in layers, each a separate check (Part IV §11.1a): the CPU answers on port 443; its certificate matches the pin; the web user logs in; discovery finds exactly the deployed root Units; values read Good; only the roots' `HmiRequest` members accept writes; and a command returns a matching `HmiResponse.AckSequence`.

## 10. Troubleshoot by layer

| Layer | Check |
|---|---|
| Engineering | Compile result after *rebuild all*, generation order of the sources, pinned TIA Portal and HSP versions |
| Download | PG/PC interface, the identified CPU in *Start search*, certificate trust, protection questions |
| Runtime | CPU in RUN, diagnostics buffer, startup type |
| Web server | Activated on the right interface, HTTPS on 443, the certificate's fingerprint, the web user's rights |
| Transport | A pin mismatch names the certificate it received; `Permission denied` means no session or no right; a read-only member refuses writes by design |
| Discovery | Each root DB has a top-level `Status`; the endpoint's `roots` filter, if used, names them |
| Command | Request fields, the `Sequence` commit and the PLC's acknowledgment or diagnostic |
| Device | Active release conditions, first-out reason, HAL feedback and output authority |

Once discovery works, diagnose a refused command through the request and acknowledgment path; repeating connection tests cannot explain a PLC release refusal. A reset releases latched control state; it cannot clear a condition that is still active.

## 11. Release the station

Record the exact sources, library version, TIA Portal and firmware versions, compile result, CPU identity, protection settings, web server certificate fingerprint, HMI and gateway configuration, retention and restart tests, and HMI acceptance.

Safety stays with the certified safety system: STEP 7 Safety on an F-CPU with PROFIsafe F-I/O. The standard program reads safety status and never grants a safety function (Part IV §9). Fraktal/TIA does not yet claim the safety and control-power profile. Have the responsible commissioning engineer verify physical I/O, electrical authority and safety integration, and keep unverified outputs inhibited. Simulation, a physical test CPU and machine commissioning each carry their own scope.
