# Get help

Most problems have a known cause. Look for yours first, then collect the facts
that let someone else reproduce it, and only then report it.

## 1. Find your symptom

- [Troubleshooting by symptom](TROUBLESHOOTING.md) lists what people see while
  installing, downloading, connecting the HMI and operating, with the cause
  and the page that has the full procedure.
- If your symptom is not there, check the layers in order: project, download,
  runtime, transport, discovery, command, device. Each brand's deployment guide
  has the full table ([TwinCAT 3](../FIRST_PROJECT_GUIDE.md#9-troubleshoot-by-layer),
  [Siemens TIA Portal](../TIA_FIRST_DEPLOYMENT.md#10-troubleshoot-by-layer),
  [Allen-Bradley](../AB_FIRST_DEPLOYMENT.md#8-troubleshoot-by-layer)).
- A station that looks broken may be telling you why: read the commissioning
  strip and the Unit's Events tab
  ([System health and commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates)).
- A refused command is explained by the release panel and the PLC's
  acknowledgement, not by repeating connection tests
  ([Why is it blocked?](../HMI/MANUAL_COMMANDS.md#why-is-it-blocked)).

## 2. Collect what someone needs

- **Versions.** The starter or station revision, the PLC library or runtime
  library versions, the engineering tool and runtime or firmware, the HMI and
  gateway versions, and the transport. Check whether the combination is listed
  in [Versions and compatibility](../../COMPATIBILITY.md#compatibility); one
  that is not has not been verified.
- **The target.** Simulated or physical, and which controller.
- **What you did and what you saw.** The steps, the exact message, the
  reason code and source path of the first-out, and a screenshot where it
  helps.
- **Logs.** The compiler's or Verify's actual diagnostics; for the HMI, the
  connection stages logged at startup; for the gateway, its instance log and
  its health endpoints
  ([gateway troubleshooting](../WEB_HMI_GATEWAY_DEPLOYMENT.md#10-fast-troubleshooting)).
- **Evidence of what passed.** Which checks you ran, with their counts: source
  checks, compile, tests, HMI acceptance. Say which you did not run.

Leave credentials and PINs out of everything you share, screenshots included.

## 3. Report it

Report a defect in the public Fraktal repository on GitHub, with what you
collected above, one problem per report. Say whether it also happens on the
unmodified starter of your brand. For contributions,
read [Contributing](../../../CONTRIBUTING.md).

Fraktal is not a safety controller. A question about a safety function belongs
to the certified safety system and its responsible engineer.
