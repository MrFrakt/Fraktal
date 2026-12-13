# Troubleshooting by symptom

Find what you see, then follow the link to the full procedure. The causes and
remedies come from the starter READMEs, the HMI manual and the deployment
guides; each row links its source. If your symptom is not here, check the
layers in order (the last section).

## Installing and building

| What you see | Likely cause and remedy | Brand | Details |
|---|---|---|---|
| Windows SmartScreen blocks `FraktalSetup.exe` | Unsigned alpha builds trigger SmartScreen. Choose **More info → Run anyway**. | All | [Windows quick start](../HMI/WINDOWS_QUICKSTART.md#troubleshooting) |
| `ads://` fails with a missing DLL error | The installer was built on a PC without the TwinCAT ADS SDK. Rebuild it with TwinCAT ADS installed, or connect over `opc.tcp://`. | TwinCAT 3 | [Windows quick start](../HMI/WINDOWS_QUICKSTART.md#troubleshooting) |
| The imported project appears one folder up, or *Path does not exist* | The project folder did not exist when you typed it. Create it first, then type it with a trailing backslash. | Allen-Bradley | [Starter troubleshooting](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting) |
| Studio offers a revision other than 38 | Keep **To** at 38 in **Save Imported Project As**: the starter is qualified on v38 only. | Allen-Bradley | [Starter troubleshooting](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting) |
| Verify reports errors | The project no longer matches the release (another revision, or edited). Import `Starter.L5X` again into a new project. | Allen-Bradley | [Starter troubleshooting](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting) |
| The second generation batch reports errors | Its blocks call blocks later in the batch. Generate the same selection again. | Siemens TIA Portal | [TIA Portal workflow](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |
| The hardware compile fails with "No certificate type is assigned to the Web server security" | On an S7-1200, set the web server's certificate type once in the editor. | Siemens TIA Portal | [TIA Portal workflow](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |

## Downloading to the simulated target

| What you see | Likely cause and remedy | Brand | Details |
|---|---|---|---|
| No `EmulateEthernet` driver, or no controller in the Network Browser | FactoryTalk Logix Echo is not running or has no controller. Add and start one in the Logix Echo Dashboard, then refresh. | Allen-Bradley | [Starter troubleshooting](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting) |
| The download refuses the mode change | The controller's key switch is not in Remote. | Allen-Bradley | [Starter troubleshooting](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting) |
| PLCSIM Advanced refuses the download | *Support simulation during block compilation* is off, or the PG/PC interface is not **PLCSIM**. | Siemens TIA Portal | [TIA Portal workflow](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |

## Connecting the HMI

| What you see | Likely cause and remedy | Brand | Details |
|---|---|---|---|
| The HMI stays on **Connecting to PLC** | Check the layers in order: network, transport, discovery. A successful ping proves only the network. For ADS, check the route and that the AMS Net ID and port are the runtime's. | All | [When it does not connect](../HMI/CONNECT.md#when-it-does-not-connect), [Windows quick start](../HMI/WINDOWS_QUICKSTART.md#troubleshooting) |
| The wizard or the gateway discovers no root Unit | The PLC publishes no Fraktal root, or the transport cannot see it. On Allen-Bradley, the controller is not in Run or registration has not finished; on TIA Portal, the root's data block has no top-level `Status` or the `roots` filter does not name it. | All | [When it does not connect](../HMI/CONNECT.md#when-it-does-not-connect), [Allen-Bradley](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting), [TIA Portal](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |
| The HMI cannot reach a PLCSIM instance | The instance runs on Softbus. Run it on its virtual Ethernet adapter, on an isolated network. | Siemens TIA Portal | [TIA Portal workflow](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |
| The connection fails naming another certificate fingerprint | The CPU presents a different certificate than the pinned one. Compare it with TIA Portal before re-pinning. | Siemens TIA Portal | [TIA Portal workflow](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |
| `Permission denied` | No session, or the CPU's web user lacks the right. Check *User management*. | Siemens TIA Portal | [TIA Portal workflow](../TIA_PORTAL_WORKFLOW.md#10-troubleshoot) |
| The browser page loads but stays Connecting | Check the browser console and the `/fraktal` upgrade, the exact `--allow-origin` and the proxy's WebSocket support. | Web HMI | [Gateway troubleshooting](../WEB_HMI_GATEWAY_DEPLOYMENT.md#10-fast-troubleshooting) |
| The installer tray says Running but not Ready | Open that instance's gateway log: its credentials, certificates or PLC access are incomplete. | Web HMI | [Gateway troubleshooting](../WEB_HMI_GATEWAY_DEPLOYMENT.md#10-fast-troubleshooting) |

## Operating the station

| What you see | Likely cause and remedy | Brand | Details |
|---|---|---|---|
| The web HMI shows the plant but refuses every command | The gateway instance is read-only: it has no write root. Give the instance browser commands and the root Unit's path (`--write-root`). | Web HMI, Allen-Bradley | [Security and write posture](../HMI/SECURITY.md#choose-the-posture), [Windows quick start](../HMI/WINDOWS_QUICKSTART.md#troubleshooting) |
| A button does nothing, or is greyed out | It is blocked. Pressing it opens the release panel, which lists every unmet condition and the module that owns each. | All | [Why is it blocked?](../HMI/MANUAL_COMMANDS.md#why-is-it-blocked) |
| The release panel says the PLC refused without reasons | A defect in the station's publication, not something to work around. | All | [Why is it blocked?](../HMI/MANUAL_COMMANDS.md#why-is-it-blocked) |
| No **Manual commands** card, or no Operations section on a module | Each section of a module has a minimum access level on the panel: log in. The Allen-Bradley starter shows Operations, with the manual commands, only to a logged-in Operator or above. Manual commands are accepted only in MANUAL. | All | [Panel access floors](../HMI/USERS_AND_ACCESS.md#panel-access-floors), [Allen-Bradley](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#connect-the-generic-hmi), [Run a manual command](../HMI/MANUAL_COMMANDS.md#run-a-manual-command) |
| Login is refused | Users and PINs live on the PLC, so a user must be registered there first; a wrong user or PIN gives one general message. On Allen-Bradley, a download clears the user table: register again. | All | [Users and access](../HMI/USERS_AND_ACCESS.md#log-in-and-out), [Allen-Bradley](../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#connect-the-generic-hmi), [TwinCAT](../../../FraktalCore/PLC/TwinCAT/Starter/README.md#connect-the-generic-hmi) |
| There is no Start button | MANUAL has no sequence, so it shows no Start. Choose AUTO or HOME. | All | [Run a Unit](../HMI/RUN_A_UNIT.md#start-and-stop) |
| A mode change is refused, or asks to finish the cycle first | The station protects mode switches while the sequence runs. Station config shows the setting as **Mode-switch protection**. | All | [Choose a mode](../HMI/RUN_A_UNIT.md#choose-a-mode) |
| Stop blinks and ignores presses | Stop is graceful: the sequence finishes its cycle first. | All | [Start and stop](../HMI/RUN_A_UNIT.md#start-and-stop) |
| The fault comes back right after a reset | A reset clears the latch, never the condition. Remove the cause first. | All | [Reset after a fault](../HMI/MANUAL_COMMANDS.md#reset-after-a-fault) |
| After a reset the station does not resume | By design. Select a mode, for example HOME, and Start again. | All | [Reset after a fault](../HMI/MANUAL_COMMANDS.md#reset-after-a-fault) |
| A command did not repeat after the browser reconnected | By design: commands are never replayed after an ambiguous disconnect. | Web HMI | [Gateway troubleshooting](../WEB_HMI_GATEWAY_DEPLOYMENT.md#10-fast-troubleshooting) |
| A permanent "Commissioning build" strip that cannot be dismissed | The station runs with an engineering gate, such as `USE_SIMULATION`. It disappears only after a production build is downloaded. | All | [Commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates) |

## Check the layers in order

When the symptom is not listed, check each layer before the next. Each brand's
deployment guide has the full table:
[TwinCAT 3](../FIRST_PROJECT_GUIDE.md#9-troubleshoot-by-layer),
[Siemens TIA Portal](../TIA_FIRST_DEPLOYMENT.md#10-troubleshoot-by-layer) (draft),
[Allen-Bradley](../AB_FIRST_DEPLOYMENT.md#8-troubleshoot-by-layer) (draft).

| Layer | What to check |
|---|---|
| Project | The compiler's or Verify's actual diagnostics, the selected target and its revision, the library versions |
| Download | The identified target, its connection path, its operating mode |
| Runtime | The PLC in Run, the task period and overruns, the loaded application |
| Transport | The route, endpoint or gateway address; certificates and the user's rights |
| Discovery | Each root Unit publishes its `Status`; the roots the HMI or gateway is told to read |
| Command | The request fields, the `Sequence` commit, the PLC's acknowledgment or named refusal |
| Device | The active release conditions, the first-out reason, the I/O feedback and who owns the outputs |

Once discovery works, diagnose a refused command through the request and its
acknowledgment: repeating connection tests cannot explain a PLC release
refusal. A reset releases latched control state; it cannot clear a condition
that is still active.
