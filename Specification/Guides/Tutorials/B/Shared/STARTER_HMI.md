# Operate the starter with the generic HMI

This shared chapter operates the same three-module starter through the real PLC connection. Finish [the TwinCAT native checkpoint](../TwinCAT/STARTER.md) before starting. Other brands can reuse the HMI actions after their own native authoring and connection profiles are released.

The browser demo is a richer Dart simulation. Its pictures do not prove that a native PLC performed these commands. Captures for this chapter must use the production HMI connected to the identified isolated starter, with the version and source kind recorded.

The native acceptance suite separately verifies functional abort and unsupported-command behavior. This chapter demonstrates normal operation, graceful Stop, a simulated missing-feedback fault and one-reset recovery. Keep the injection disabled outside that exercise. End with the simulated machine idle and the isolated PLC stopped.

## Set up and connect the HMI

<a id="hmi-starter-001"></a>

### 1. Start the generic HMI

**Do:** Launch the matched generic Windows HMI and keep the detected language.

**Expect:** The first-run wizard opens at its language page, with English enabled.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-001a"></a>

### 2. Keep the default theme

**Do:** Keep the default Process Grey theme.

**Expect:** The appearance page offers the industrial themes; Process Grey (ISA-101) is selected.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-001b"></a>

### 3. Continue past appearance

**Do:** Scroll to the end of the appearance page and continue.

**Expect:** The control size stays Compact.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-001c"></a>

### 4. Keep the access defaults

**Do:** Keep the panel access defaults and continue.

**Expect:** The panel adds no requirement of its own; the PLC policy decides every command.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-002"></a>

### 5. Choose the ADS transport

**Do:** Choose the TwinCAT ADS connection path.

**Expect:** The connection type is PLC / gateway endpoint, which accepts an ads:// endpoint.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-003"></a>

### 6. Enter the isolated endpoint

**Do:** Enter the endpoint from the verified isolated runtime record.

**Enter:**

**Endpoint**

```text
ads://<confirmed-six-part-AMS-Net-ID>:851
```

**Expect:** The displayed endpoint matches that record; do not copy an address from an unrelated screenshot.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004"></a>

### 7. Connect to the starter

**Do:** Save and connect.

**Expect:** The HMI connects and lists the discovered root Unit, Cell.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004a"></a>

### 8. Assign Cell to this HMI

**Do:** Tick Cell.

**Expect:** Cell is assigned to this HMI.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004b"></a>

### 9. See the plant before login

**Do:** Save the assignment.

**Expect:** The plant overview shows Cell in MANUAL. Nobody is logged in, so the HMI only displays.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Register an operator and log in

<a id="hmi-starter-004c"></a>

### 10. Open the commissioning variables

**Do:** In XAE, still logged in to the running starter, open GVL_StarterCommissioning.

**Expect:** The online view lists OperatorPin, TechnicianPin and AdminPin, all empty.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004d"></a>

### 11. Prepare an operator PIN

**Do:** Prepare a PIN for OperatorPin. Choose your own; the picture uses 1111.

**Enter:**

**GVL_StarterCommissioning.OperatorPin**

```text
'<your PIN>'
```

**Expect:** The PIN is prepared but not yet written.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004e"></a>

### 12. Register the operator

**Do:** Press Write Values.

**Expect:** MAIN registers user operator with a salted hash of the PIN and clears OperatorPin in the same scan.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004f"></a>

### 13. Open the login dialog

**Do:** In the HMI, press Login.

**Expect:** The login dialog opens with an on-screen keyboard.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004g"></a>

### 14. Enter the operator credentials

**Do:** Enter user operator and the PIN.

**Enter:**

**User**

```text
operator
```

**PIN**

```text
<your PIN>
```

**Expect:** The PIN is masked.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-004h"></a>

### 15. Log in as operator

**Do:** Confirm with Login.

**Expect:** The header shows operator (operator).

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Command the modules in MANUAL

<a id="hmi-starter-005"></a>

### 16. Inspect the root Unit

**Do:** Select Cell in the module tree.

**Expect:** Cell is a Unit in MANUAL with the synthetic SN-0001 nameplate and a commissioning notice.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-006"></a>

### 17. Expand the EM

**Do:** Find Pusher beneath Cell in the tree.

**Expect:** Cell is already expanded; Pusher is its only child.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-007"></a>

### 18. Expand the CM leaf

**Do:** Expand Pusher in the tree.

**Expect:** Cylinder appears beneath Pusher; there are exactly three modules.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-008"></a>

### 19. Open the Pusher manual card

**Do:** Open Pusher in MANUAL.

**Expect:** The generic command card offers PUSH and RETRACT.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-009"></a>

### 20. Run a manual PUSH

**Do:** Press PUSH on the Pusher command card.

**Expect:** Pusher becomes Busy while the cylinder extends, dwells and retracts.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-010"></a>

### 21. Observe manual completion

**Do:** Wait for Pusher to become Ready.

**Expect:** The cylinder is retracted; the confirmed result and command timing are available.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-011"></a>

### 22. Run a manual RETRACT

**Do:** Press RETRACT on the Pusher command card.

**Expect:** The retract command is accepted and completes.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Home the Cell

<a id="hmi-starter-011a"></a>

### 23. Return to Cell

**Do:** Select Cell in the tree.

**Expect:** Cell is READY in MANUAL, with Pusher command timing.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-012"></a>

### 24. Open the mode menu

**Do:** Open the mode menu on the right-hand rail.

**Expect:** The menu offers AUTO, MANUAL and HOME.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-012a"></a>

### 25. Select HOME

**Do:** Choose HOME.

**Expect:** The PLC acknowledges HOME mode and offers Start.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-013"></a>

### 26. Start HOME

**Do:** Press Start for Cell.

**Expect:** The HOME chain commands RETRACT.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-014"></a>

### 27. Observe HOME completion

**Do:** Wait for Cell to report Done.

**Expect:** HOME has completed and the current Homed state is true.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Run AUTO and stop gracefully

<a id="hmi-starter-015"></a>

### 28. Open the mode menu

**Do:** Open the mode menu again.

**Expect:** The menu offers AUTO, MANUAL and HOME.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-015a"></a>

### 29. Select AUTO

**Do:** Choose AUTO.

**Expect:** The PLC acknowledges AUTO mode.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-016"></a>

### 30. Start AUTO

**Do:** Press Start for Cell.

**Expect:** Repeated PUSH cycles begin.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-017"></a>

### 31. Open the sequence chart

**Do:** Open the Sequence tab for Cell.

**Expect:** The generic chart shows named starter steps.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-018"></a>

### 32. Observe ten completed cycles

**Do:** Observe GoodCount advance through at least ten complete cycles.

**Expect:** The counter advances and the PLC retains completed step durations.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-019"></a>

### 33. Request graceful Stop

**Do:** Press Stop while a PUSH cycle is running.

**Expect:** The stop remains pending until the current cycle ends.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-020"></a>

### 34. Verify graceful completion

**Do:** Wait for Cell to become Ready.

**Expect:** The current cycle has finished and the cylinder is retracted.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Inject a fault and read the diagnosis

<a id="hmi-starter-021"></a>

### 35. Resume AUTO for the fault exercise

**Do:** Press Start in AUTO with the cylinder retracted.

**Expect:** AUTO begins from its normal start release.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-022"></a>

### 36. Watch the extending stroke

**Do:** Inspect MAIN.Hal.ExtendOut in XAE while AUTO runs.

**Expect:** ExtendOut is TRUE during the simulated extending stroke.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-023"></a>

### 37. Prepare the feedback block

**Do:** Prepare TRUE for MAIN.SimFeedbackBlocked.

**Enter:**

**MAIN.SimFeedbackBlocked**

```text
TRUE
```

**Expect:** TRUE is prepared, not yet written. Each double-click on the Prepared cell moves it on; repeat until it reads TRUE.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-023a"></a>

### 38. Withhold simulated feedback

**Do:** Press Write Values during an extending stroke.

**Enter:**

**MAIN.SimFeedbackBlocked**

```text
TRUE
```

**Expect:** Both simulated end-position feedbacks are withheld.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-024"></a>

### 39. Inspect the first-out fault

**Do:** Open Cell diagnostics in the HMI after the travel timeout.

**Expect:** Cell and Pusher report Error; the first-out source is Cell.Pusher.Cylinder.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-025"></a>

### 40. Inspect the faulted chart row

**Do:** Open the Cell sequence chart.

**Expect:** The awaited PUSH row carries an error mark and drill-down link.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Recover with one reset

<a id="hmi-starter-026"></a>

### 41. Prepare the feedback restore

**Do:** Prepare FALSE for MAIN.SimFeedbackBlocked.

**Enter:**

**MAIN.SimFeedbackBlocked**

```text
FALSE
```

**Expect:** FALSE is prepared, not yet written. Repeat the double-click until the Prepared cell reads FALSE.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-026a"></a>

### 42. Restore simulated feedback

**Do:** Press Write Values.

**Enter:**

**MAIN.SimFeedbackBlocked**

```text
FALSE
```

**Expect:** The injected cause is removed; the command and event latches still need the normal reset.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-027"></a>

### 43. Reset once

**Do:** Press Operator Reset once for Cell.

**Expect:** The command and manual-reset event latches release; missing position conditions remain authoritative.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-028"></a>

### 44. Open the mode menu for recovery

**Do:** Open the mode menu.

**Expect:** The menu offers AUTO, MANUAL and HOME.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-028a"></a>

### 45. Select recovery HOME

**Do:** Choose HOME.

**Expect:** HOME mode is acknowledged; nothing is blocking Start after the single reset.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-029"></a>

### 46. Start recovery HOME

**Do:** Press Start for Cell in HOME.

**Expect:** The cylinder retracts normally without a second reset.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-030"></a>

### 47. Observe recovery HOME completion

**Do:** Wait for Cell to report Done.

**Expect:** The current retracted/Homed condition is restored.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-031"></a>

### 48. Open the mode menu

**Do:** Open the mode menu again.

**Expect:** The menu offers AUTO, MANUAL and HOME.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-031a"></a>

### 49. Select recovery AUTO

**Do:** Choose AUTO.

**Expect:** AUTO mode is acknowledged.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-032"></a>

### 50. Restart AUTO

**Do:** Press Start for Cell in AUTO.

**Expect:** A fresh cycle runs after that single reset.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-033"></a>

### 51. Verify a recovered cycle

**Do:** Observe GoodCount advance again.

**Expect:** The recovered automatic cycle completes with no fault.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

## Stop and clean up

<a id="hmi-starter-034"></a>

### 52. Stop before cleanup

**Do:** Press Stop for Cell.

**Expect:** A graceful stop is requested; the active cycle may finish.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-035"></a>

### 53. Verify graceful stop

**Do:** Observe Cell until its current cycle finishes.

**Expect:** Cell becomes idle with the cylinder retracted.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).

<a id="hmi-starter-036"></a>

### 54. Stop the isolated PLC

**Do:** Use PLC Stop in XAE after graceful machine Stop.

**Expect:** The isolated PLC is stopped: Start is offered again and its boot autostart remains disabled.

**Problem?** [Deployment and troubleshooting](../../../FIRST_PROJECT_GUIDE.md).
