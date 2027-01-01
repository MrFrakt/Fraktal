# Deploy an Allen-Bradley station to a real controller

> **Partly verified — on FactoryTalk Logix Echo only.** On 2026-11-26 sections 5, 6.2–6.5 and 7 were walked with Studio 5000 Logix Designer v38 against an emulated 1756-L81E at revision 38.011, with `starter-ab 0.2.1`: verify and lint, the download dialog and the return to Remote Run, the gateway's discovery, the read-only refusal, a write-enabled gateway on loopback and the desktop HMI over `cip://` (evidence). The Network Browser identification of section 6.1 was walked on Echo on 2026-11-20 in the quick start. Nothing here has been walked on a physical controller: sections 1–4, physical I/O, retention and restart, CIP Sync, CIP Security, the key switch and the authenticated proxy are unverified. Treat each of those steps as a check to confirm on your controller, and record what you find.

The quick start runs the starter on an emulated controller with simulated feedback. This guide takes a station built from that starter to a physical Logix controller: its two mandatory decisions, its I/O, its download, and the gateway and HMI connection. It assumes the station already passes its checks on Echo. Requirements are in [Part I](../Fraktal_Core_Part_I.md) and [Part III](../Fraktal_AB_Part_III.md).

## 1. Answer two questions first

Every Allen-Bradley project answers these before anything else, and records the answers in its binding record (Part III §11.2.1). Neither has a default you may assume.

**Read-only or write-enabled?** A Fraktal/AB gateway ships read-only: it has no write root and refuses every operator command before the controller sees it. Enabling writes needs no download, only a gateway configuration change, but it changes the security obligations of the whole deployment at once: every command then comes from an authenticated principal with least-privilege roles, and nothing is written anonymously. A write-enabled deployment also re-runs the write verification on that deployment.

**Which controller baseline?** The recommended baseline is a CIP Security-capable CompactLogix 5380 or ControlLogix 5580 at firmware v37 or later. That is the only posture in which the controller itself authenticates its peer. An older family is supported only through a zone-and-conduit posture: the controller sits in a segregated zone, the gateway is the controlled conduit, and the binding record states that the transport itself is unauthenticated. Evidence measured on one family or revision does not transfer to another: a v37+ controller, for example, may offer data types that change the contract.

## 2. Record the deployment profile

Record, before anything is downloaded:

- the Studio 5000 Logix Designer version, and the controller's catalog number, firmware revision, chassis and slot;
- the controller's serial number: the gateway endpoint pins it;
- the I/O modules, the network and its owner, and the gateway and HMI hosts;
- the released runtime library version and the station's source revision;
- the users and roles, the languages, and the retention and restart policy.

The controller's firmware major revision and the Studio major version must match (Part III §2.4). The starter is qualified for a 1756-L81E at revision 38, in Studio v38, on Echo. A different catalog number or revision is a change to that qualified project: after changing the controller in Studio, verify the project again and read its capacity estimate. The starter uses a little over half of an L81E's memory; a smaller controller may not fit it.

Replace the starter's synthetic nameplate (Example Machines, SN-0001) with the machine's real manufacturer, model, serial number and software version: the initial values of `Cell.Nameplate`.

## 3. Wire the hardware boundary

1. Add the machine's I/O modules to the controller's I/O configuration. Every process tag and channel name is the approved electrical tag, verbatim.
2. Touch raw module tags in one place only: the station's I/O routine, which samples the inputs once before the root programs run and writes the outputs once after them (Part III §4.1, §10.2.1). Modules and chains read their HAL data, never module tags.
3. Select real I/O with the controller constant `USE_SIMULATION`. While it is TRUE, the simulated cylinder supplies feedback and the HMI shows the simulation notice. When it is FALSE, the starter's cylinder runs on real I/O: map its two end sensors and its area-safe condition in the *Real I/O* branch of `Main` in `FRK_CellOwner`, and copy its two coils, `OutExtend` and `OutRetract`, to the outputs at the end of `Main`. Until you do, the cylinder holds and both coils stay off, so a missing binding stops the machine rather than moving it. With both end sensors on during a move, the cylinder faults with reason 10103.

Before the first download with real I/O, have the responsible commissioning engineer confirm the wiring, the output polarity and which outputs may move. Verify the inputs first, with the machine in a state where nothing can move.

## 4. Plan startup, retention and time

- **Startup.** After any download, power cycle, Program→Run transition or fault recovery, the root Units stay not startable and every command output stays withdrawn until registration, manifest and provider validation have finished. Nothing resumes AUTO or an HMI request by itself (Part III §4.2).
- **Retention.** Configuration, access policy, lifetime counters and closed-event history are retained only where the project declares them, with a schema version. Everything else starts fresh (Part III §2.8). Decide before each download whether retained data is migrated or backed up.
- **Time.** Event timestamps come from the controller's wall clock. Set and check `WallClockTime` at commissioning. Timestamps are reported unsynchronized unless CIP Sync is commissioned and the controller reports itself synchronized; an application that compares event order across controllers needs that (Part III §2.7).

## 5. Prove the project before it reaches the machine

1. **Logic → Verify → Controller**: 0 errors and 0 warnings.
2. Export the project as L5X from Studio and run the public lint against the released library, from the repository root:

   ```text
   python FraktalCore/PLC/Allen-Bradley/tools/fraktal_ab_native_lint.py <your.L5X> FraktalCore/PLC/Allen-Bradley/Library/Fraktal_AB_Runtime_0.2.10.L5X
   ```

3. On an identified Echo controller, run discovery, the starter's operations, and its fault and recovery checks.

Echo grants no physical fit, retention, I/O, timing or CIP Security acceptance (Part III §2.1): each of those is proved again on the real controller. No test project is ever a controller's boot download.

## 6. Download to the identified controller

Downloading changes the controller. Do it only under the project's change procedure and with current authorization for that controller (Part III §4.2).

1. **Communications → Network Browser.** Under the EtherNet/IP driver that reaches the machine network, open the controller's chassis and select the controller in its slot. Read its serial number in **Device Properties** and compare it with the one you recorded. Then click **Set Project Path**.
2. Check that no I/O forces are enabled on the controller before replacing its program: Studio's online toolbar reads **No Forces**.
3. Click **Download**. Check the name, type, path and serial number under **Connected Controller** before you confirm. Cancel if any of them differs.
4. A controller's key switch must be in Remote for Studio to change its mode. After the download Studio asks whether to change the controller back to Remote Run; answer **Yes** only when starting the program is safe.
5. After the download, the starter registers its modules and seals its manifest in the first scans. Check the manifest through the gateway before any operator restarts the machine: when a client connects, the gateway logs `stage=discovery revision=<n> paths=<count>`, and the HMI lists exactly the deployed modules.

## 7. Connect the gateway and the HMI

1. Start one gateway instance for the controller, with `--plc-endpoint "cip://<host>?slot=<slot>&serial=<serial>"`. The serial pins the controller: a different controller at that address is refused. Follow the [Web HMI and gateway deployment guide](WEB_HMI_GATEWAY_DEPLOYMENT.md) for the instance, its port and origin, and the authenticated HTTPS proxy.
2. **Read-only:** give the instance no `--write-root`. At start-up the gateway warns that it is READ-ONLY. Check that an operator command is refused: a mode change in the HMI reports *Mode change blocked* ("This gateway is read-only for this Unit. It refuses commands before the PLC receives them.") and the mode does not change. The gateway refuses it before the controller is addressed and logs `stage=write-refused reason=scope root=<root>`. An HMI or gateway built before 2026-11-27 reports "The PLC transport or request acknowledgement is unavailable" instead and logs no line.
3. **Write-enabled:** add `--write-root` for each root that browser users may command — over `cip://` the root is the root tag's name, for example `--write-root Cell` (the gateway's read-only warning names this form; before 2026-11-27 it suggested a TwinCAT-style path) — behind the authenticated proxy, and map HMI users to least-privilege roles. The starter ships with an empty PLC user table and every PLC access gate at level 0, so on the starter all command authentication is the gateway's. The HMI shows a module's operating and diagnostic sections only to a logged-in Operator or above: register users with the starter's commissioning PIN tags (`FRK_<Root>_OperatorPin`, `_TechnicianPin`, `_AdminPin`) in Studio's online view, as the [starter README](../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#connect-the-generic-hmi) describes, and register them again after every download.
4. A desktop HMI can also read the controller directly over `cip://`. That connection is read-only unless it runs over a commissioned CIP Security session: the HMI marks itself **read-only**, shows no mode or Start controls and disables Login.

Accept the connection in layers, each a separate check: the controller answers at the endpoint with the recorded serial; discovery finds exactly the deployed root Units with their tiers; values read Good and current; the read-only refusal (or, write-enabled, the authenticated command and its matching acknowledgment) behaves as the binding record states. The CIP transport's behavior is specified in [the transport specification](../OPCUA_TRANSPORT.md#allen-bradley-cip-transport-fraktalab).

## 8. Troubleshoot by layer

| Layer | Check |
|---|---|
| Project | Verify result, controller type and revision, capacity estimate, the library's unchanged Add-On Instructions (the lint) |
| Download | Network Browser path, serial number under **Connected Controller**, key switch position, enabled forces |
| Runtime | Controller in Run, task period and overlaps, registration finished (each module's `Status.Name` reads its path) |
| Transport | Gateway endpoint host, slot and serial; the controller reachable from the gateway host |
| Discovery | Each root tag publishes `Status`; the manifest sealed; the gateway's read roots |
| Command | Gateway write root and role mapping, the `Sequence` commit, the PLC's acknowledgment or named refusal |
| Device | Active release conditions, first-out reason, HAL feedback and output authority |

Once discovery works, diagnose a refused command through the request and acknowledgment path; repeating connection tests cannot explain a PLC release refusal. A reset releases latched control state; it cannot clear a condition that is still active.

## 9. Release the station

Record the exact sources, library version, Studio and firmware versions, controller identity, the two decisions of section 1, the gateway configuration, the retention and restart tests, and HMI acceptance.

Safety stays with the certified safety system: GuardLogix with CIP Safety, in the safety task. The standard application reads safety tags and never writes one, requests a reset or presents a bridged or muted state as anything but read-only status (Part III §9). Have the responsible commissioning engineer verify physical I/O, electrical authority and safety integration, and keep unverified outputs inhibited. Echo, a physical test controller and machine commissioning each carry their own scope.
