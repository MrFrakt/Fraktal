# Deploy and commission

Move the tested station from the simulated target to the real controller and
the real machine, connect the HMI in its production posture, and hand the
station over. Each of these is a separate check with its own record:
simulation, a physical test controller and machine commissioning each carry
their own scope.

## Inputs

- A station verified on the simulated target, with its records ([step 5](STEP_5_TEST.md)).
- A connected, customized HMI and its exported bundle ([step 6](STEP_6_HMI.md)).
- The deployment profile: controller identity, I/O list, network, users, and
  the retention and restart policy.

## Actions

1. Record the deployment profile before anything is downloaded, and replace
   the starter's synthetic nameplate with the machine's own.
2. Wire the hardware boundary: raw I/O in one place, electrical tags verbatim.
   Have the responsible commissioning engineer confirm the wiring, the output
   polarity and which outputs may move; verify inputs first, with nothing able
   to move.
3. Download only to the identified controller, under the project's change
   procedure and with current authorization.
4. Choose the write posture and set it up: native HMI on the machine network,
   Web HMI on the gateway's computer, remote browsers behind an authenticated
   proxy, or a read-only viewer
   ([Security and write posture](../HMI/SECURITY.md);
   [Web gateway deployment](../WEB_HMI_GATEWAY_DEPLOYMENT.md)).
5. Accept the connection in layers: endpoint, discovery, values, then a
   command and its acknowledgement.
6. Prove retention and restart on the real target, as the station declares them.
7. Turn every commissioning gate off: the "Commissioning build" strip must be
   gone ([System health and commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates)).
8. Complete [acceptance and handover](ACCEPTANCE.md).

Safety stays with the certified safety system. The standard program reads
safety status and never grants a safety function; keep unverified outputs
inhibited.

## Per brand

### TwinCAT 3

[First TwinCAT project and deployment](../FIRST_PROJECT_GUIDE.md): the target
build, the ADS route or TF6100 commissioning, and release.

### Siemens TIA Portal

[Deploy a TIA station to a real CPU](../TIA_FIRST_DEPLOYMENT.md) (draft, not
yet walked on a physical CPU): protection and access, the web server
certificate and the `s7web://` connection.

### Allen-Bradley

[Deploy an Allen-Bradley station to a real controller](../AB_FIRST_DEPLOYMENT.md)
(draft, walked on FactoryTalk Logix Echo only): the two recorded decisions,
the download to the identified controller and the gateway.

## Deliverable

A station running on the real machine with all gates off, an HMI in its
production posture, and the completed acceptance and handover record.

Next: [operate and maintain](STEP_8_OPERATE.md).
