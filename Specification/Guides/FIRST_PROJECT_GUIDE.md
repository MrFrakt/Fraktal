# First TwinCAT project and deployment

This human-facing guide describes the checks needed to bring up a Fraktal application. Use [Part I](../Fraktal_Core_Part_I.md) and [Part II](../Fraktal_TC3_Part_II.md) for requirements, and [the XAE workflow](TWINCAT_XAE_WORKFLOW.md) for compiler/runtime mechanics. The single-Unit starter and illustrated tutorials remain release work; the current public example is a two-root smoke application.

## 1. Select the deployment profile

Record the compiler/runtime builds, controller model, platform, runtime identity, ADS port, transport and HMI platform. Identify the approved I/O list, network owner, user roles, languages, persistence medium and restore policy. Mark unknown physical safety mappings and output authority as unconfirmed.

## 2. Model the application

Choose the root Units and their EM/CM children. Preserve a separate mode and identity per root. Define configuration records, commands/results, current derived states, sequence steps, named waits and release conditions. Reuse the framework lifecycle, diagnostics, providers and publication contract.

## 3. Wire the hardware boundary

Declare raw mapped symbols in an application I/O list and access them through one hardware driver. Wire semantic HAL data to the CMs. Preserve approved electrical tags, polarity and channel ownership. Simulation uses a separate driver with an explicit visible build policy; it does not validate physical wiring.

## 4. Configure persistence and recipes

Select controller files, retained memory or a commissioned external medium according to the project profile. Check configuration versions before applying data. Exercise the declared lost/corrupt-data restore policy and make it visible to the operator. Store secrets separately from exported configuration and source packages.

## 5. Prove behavior in simulation

Test healthy operation, a failed feedback, held recovery, normal Stop, Abort and a single operator reset followed by a restart. Verify Execute-drop recovery through the whole command chain. Add meaningful tests for the application's behavior and run the framework tests required by a library change.

## 6. Build and select the isolated target

Build/install Core before Modules, then reload consumer placeholders. Run native compilation on the affected application and record the result. Verify the target's exact identity and boot policy before activation, login/download or Run. Keep compiler success and target execution as separate acceptance checks.

## 7. Commission the selected transport

ADS and OPC UA require different connection setup. For ADS, verify the route and runtime/port. For TF6100, generate the application's TMC and configure the intended PLC data source and namespace. Mark deployed root instances for publication, and exclude implementation-only references without hiding child modules.

### 7.0 TF6100 first initialization

TF6100 5.x requires its first initialization before the PLC Data Access namespace is available. Connect the OPC UA Configurator to the intended server with the required secured endpoint and administrator account. On a restricted usermode server, arrange the OS administrator account before initialization when the server cannot create it itself. Preserve certificate ownership and trust decisions in the commissioning record.

After initialization, verify the configured user/token policies explicitly; do not assume that anonymous access or prior trust remains enabled. Inspect the server namespace and intended PLC source. A server exposing only its own initialization objects has not yet established Fraktal discovery. A trial server/license state and a PLC symbol-source error are different faults.

Production access uses the commissioned authenticated, encrypted profile and least privilege. A commissioning exception must be explicit and must not silently become the production security policy. See the transport contract and XAE workflow for the applicable profile.

## 8. Configure the HMI

Select the transport, endpoint and trust/authentication information in the connection wizard. Select the discovered root Units for this HMI, then its languages and appearance. Confirm the intended tree and current quality before enabling operation. Browser command access is governed by the gateway's configured write roots as well as the PLC's own releases.

For a browser installation, follow [WEB_HMI_GATEWAY_DEPLOYMENT.md](WEB_HMI_GATEWAY_DEPLOYMENT.md). A running web page does not establish a healthy PLC session.

## 9. Troubleshoot by layer

| Layer | Check |
|---|---|
| Compiler | Actual diagnostics, selected platform and installed library versions |
| Runtime | Exact target/runtime identity, PLC state and loaded application |
| Transport | ADS route/port or OPC UA endpoint/session and certificate trust |
| Publication | TMC/data source, namespace authorization and deployed root markers |
| Discovery | Intended root/module paths, required contracts and current quality |
| Command | Request fields, commit identity and PLC acknowledgment/diagnostic |
| Device | Active release conditions, first-out reason, HAL feedback and output authority |

Once discovery works, diagnose a rejected control through the request/acknowledgment path. Repeating connectivity tests cannot explain a PLC release rejection. A reset releases the latched control state; it cannot clear a still-active process condition.

## 10. Release the station

Record exact sources, library versions, native results, target, transport/security profile, persistence tests and HMI acceptance. Have the responsible commissioning engineer verify physical I/O, electrical authority and safety-system integration. Keep unverified outputs inhibited. Simulation, native usermode execution and physical commissioning carry separate scope.

## 11. Initial bring-up quick paths

For a local development PC: verify the pinned XAE/XAR/platform; use an isolated runtime; install Core and Modules; build the example/tests; start only the intended application; establish ADS or initialized TF6100; discover roots; inspect a command acknowledgment; run the expected tests; then stop/logout and record the final state.

For a new remote controller: verify identity and network reachability; arrange routes/accounts/certificates; install required runtime/server components through the site's approved process; deploy the compiled application with outputs inhibited; verify actual inputs and diagnostics; establish persistence and HMI scope; commission physical output authority separately.

For either path, keep credentials outside screenshots and evidence payloads, preserve the source revision and raw-result hashes, and describe unresolved checks precisely.
