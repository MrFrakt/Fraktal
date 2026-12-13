# Acceptance and handover

The last part of [deploying and commissioning](STEP_7_DEPLOY.md): prove the
station is what you deliver, record exactly what that is, and hand it to the
people who run and maintain it. Keep each check as its own record; a passing
compile, a simulated run and a commissioned machine are different claims.

## Commissioning gates passed

- [ ] The responsible commissioning engineer has verified physical I/O,
      electrical authority and safety-system integration. Unverified outputs
      stay inhibited.
- [ ] Every commissioning gate is off: no "Commissioning build" strip on the
      HMI, and no gate event on any Unit
      ([System health and commissioning gates](../HMI/SYSTEM_HEALTH.md#commissioning-gates)).
- [ ] No test application is the controller's boot project.
- [ ] Retention and restart behave on the real target as the station
      declares, including a deliberately lost configuration and how the
      station annunciates it ([Durability](../HMI/CONFIGURATION.md#durability)).
- [ ] The HMI connection passed each layer on its own: endpoint, discovery of
      exactly the deployed root Units, values, a command with its matching
      acknowledgement, link loss and recovery
      ([gateway acceptance evidence](../WEB_HMI_GATEWAY_DEPLOYMENT.md#8-layered-acceptance-evidence)).

## Versions recorded

Record the exact versions running on the machine, and compare them with
[Versions and compatibility](../../COMPATIBILITY.md#compatibility). A
combination that is not listed there has not been verified; say so in the
record rather than implying it was.

- [ ] Source revision of the station, and the PLC library or runtime library versions.
- [ ] Engineering tool, runtime or firmware, and the controller's identity.
- [ ] HMI and gateway versions, the transport and its security profile.
- [ ] The safety project, the I/O list and the configuration exports.

## Users and access handed over

- [ ] The PLC's access policy is reviewed: each gated action has the level
      the site wants, raised from the open default
      ([Users and access](../HMI/USERS_AND_ACCESS.md)).
- [ ] Users are provisioned on the PLC, and the people who will hold the
      Administrator role have them.
- [ ] Anonymous writes are off on every networked path; remote browsers reach
      the gateway only through the authenticated proxy
      ([Security and write posture](../HMI/SECURITY.md)).
- [ ] Where a root keeps an HMI panel registry, its registered panels and keys
      are reviewed.
- [ ] Credentials and certificates have a named owner and are not in the
      project sources, the evidence or any screenshot.

## Backups and evidence kept

- [ ] The station sources at the delivered revision, and, for Siemens TIA
      Portal, the station project that holds the CPU's certificate.
- [ ] The exported HMI customization bundle
      ([Share a customization](../HMI/SHARE_A_CUSTOMIZATION.md)).
- [ ] The gateway's configuration and the proxy's configuration and
      certificates, as the gateway guide lists
      ([Upgrade, rollback and backup](../WEB_HMI_GATEWAY_DEPLOYMENT.md#9-upgrade-rollback-and-backup)).
- [ ] The acceptance records: revision, versions, target, runner and counts,
      scope, and the result of each check. Records are append-only; a
      correction is a new record.
- [ ] The recovery procedure: how to restore the program, the retained data
      and the HMI customization.
