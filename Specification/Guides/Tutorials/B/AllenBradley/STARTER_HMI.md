# Operate the Allen-Bradley starter with the generic HMI

This chapter connects the generic HMI to the Allen-Bradley starter running on your Echo controller. It first runs a read-only gateway and shows it refusing a command, then reads the controller directly from the desktop HMI, then runs a write-enabled gateway to home the Cell, run AUTO, stop gracefully, inject a cylinder fault, read the diagnosis and recover with one reset.

Before you start: finish *Build and run the Allen-Bradley starter*, so the starter runs on your Echo controller and you know its serial number. Build or install the gateway and the HMI (the gateway folder holds `fraktal_gateway.exe` and the Web HMI in `web`).

Write access is a gateway setting, not PLC code. This chapter enables it only for the emulated Echo controller on your own computer, on loopback. A real controller needs the authenticated same-host proxy and least-privilege roles first (Part III §11.2.1); decide and record that posture per station.

Not covered here: the Pusher's manual Push and Retract. They need a login, and the starter ships with no PLC users. *Register a first user and command the Pusher* adds a user and walks them.

Every action below has a stable capture ID. The screenshots were taken on a development host, not on the qualified capture machine, and are drafts pending human review. Nobody new to the project has followed this chapter yet. Click a picture to open it at full size.

## Start a read-only gateway

<a id="ab-hmi-001"></a>

### 1. Start a read-only gateway

**Do:** In PowerShell, in the gateway folder, enter the command below with your controller's address, slot and serial number.

**Enter:**

**Command**

```text
.\fraktal_gateway.exe --instance-name echo-view --plc-endpoint "cip://127.0.0.1?slot=0&serial=601FC87B" --port 8081 --web-root .\web
```

**Expect:** The command names the controller by address, slot and serial number, a port of its own and the Web HMI folder. It has no --write-root.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-002"></a>

### 2. Read its first lines

**Do:** Press Enter.

**Expect:** The gateway warns that it is READ-ONLY and every HMI command will be refused, connects to the controller by its serial number (stage=connected transport=cip) and listens on 127.0.0.1:8081.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Connect the Web HMI

<a id="ab-hmi-003"></a>

### 3. Open the Web HMI

**Do:** Open http://127.0.0.1:8081/ in a browser.

**Expect:** The gateway serves the HMI. Its first-run wizard asks for the operator languages; the device language is ticked.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-004"></a>

### 4. Keep the appearance

**Do:** Click Continue.

**Expect:** Step 2 of 5 offers the themes; Process Grey is selected.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-005"></a>

### 5. Continue

**Do:** Scroll to the end of the page.

**Expect:** Control size and Continue are at the end of the page.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-006"></a>

### 6. Keep the panel access

**Do:** Click Continue.

**Expect:** Step 3 of 5: the panel can only add requirements on top of the PLC's own access policy. Keep the defaults.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-007"></a>

### 7. Check the endpoint

**Do:** Click Continue.

**Expect:** Step 4 of 5 fills the endpoint from the page's own origin: ws://127.0.0.1:8081/fraktal.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-008"></a>

### 8. Find the root Unit

**Do:** Click Save and connect.

**Expect:** Discovery found one root Unit, Cell.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-009"></a>

### 9. Assign Cell

**Do:** Tick Cell.

**Expect:** Save assignment is enabled.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-010"></a>

### 10. See the station

**Do:** Click Save assignment.

**Expect:** Cell is in MANUAL with good count 0. The simulation notice (a commissioning gate) is shown and cannot be dismissed.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-011"></a>

### 11. Check the three modules

**Do:** Expand Pusher in the tree and select Cell.

**Expect:** Exactly Cell, Pusher and Cylinder. Cell is READY in MANUAL.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-012"></a>

### 12. Read discovery in the gateway

**Do:** Look at the gateway window.

**Expect:** One client is connected; discovery revision 1 published 4941 paths.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## A read-only gateway refuses commands

<a id="ab-hmi-013"></a>

### 13. Open Pusher

**Do:** Select Pusher in the tree.

**Expect:** Cell.Pusher is READY.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-014"></a>

### 14. Open the mode menu

**Do:** Click MANUAL on the right-hand rail.

**Expect:** The menu offers AUTO, MANUAL and HOME.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-015"></a>

### 15. Try a mode change

**Do:** Choose HOME.

**Expect:** Mode change blocked: the read-only gateway refused it before the controller saw it, and the mode stays MANUAL. The HMI names the cause: this gateway is read-only for this Unit and refuses commands before the PLC receives them.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Read the controller directly from the desktop HMI

<a id="ab-hmi-016"></a>

### 16. Start the desktop HMI

**Do:** Start the desktop HMI (fraktal_hmi.exe) on the same computer.

**Expect:** A new installation opens the same first-run wizard. Continue through languages, appearance and access as in the Web HMI.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-017"></a>

### 17. Enter the controller

**Do:** Click Continue three times (scroll the appearance page to its end first). At Step 4 of 5, replace the proposed endpoint with your controller's.

**Enter:**

**Endpoint**

```text
cip://127.0.0.1?slot=0&serial=601FC87B
```

**Expect:** The endpoint names address, slot and serial number: cip://127.0.0.1?slot=0&serial=601FC87B.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-018"></a>

### 18. Find Cell

**Do:** Click Save and connect.

**Expect:** The desktop HMI discovered Cell itself, with no gateway.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-019"></a>

### 19. Read-only by design

**Do:** Tick Cell, click Save assignment and expand Pusher.

**Expect:** The top bar says read-only: no mode rail, no Start button, Login disabled. Direct desktop CIP only reads; commands go through a write-enabled gateway.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Command the starter through a write-enabled gateway

<a id="ab-hmi-020"></a>

### 20. Start a write-enabled gateway

**Do:** Close the desktop HMI. Stop the read-only gateway (Ctrl+C) and start one that may command Cell.

**Enter:**

**Command**

```text
.\fraktal_gateway.exe --instance-name echo --plc-endpoint "cip://127.0.0.1?slot=0&serial=601FC87B" --port 8080 --web-root .\web --write-root Cell
```

**Expect:** The same command, now on port 8080, with --write-root Cell.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-021"></a>

### 21. Check the write root

**Do:** Press Enter.

**Expect:** writeRoots=Cell, connected by serial number, listening on 127.0.0.1:8080. Only your own Echo controller may be commanded this way; a real controller also needs the authenticated proxy.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-022"></a>

### 22. Connect the Web HMI again

**Do:** Open http://127.0.0.1:8080/, finish the wizard as before and expand Pusher.

**Expect:** The same three modules, now through the write-enabled gateway.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Home the Cell

<a id="ab-hmi-023"></a>

### 23. Choose HOME

**Do:** Select Cell, open the mode menu and choose HOME.

**Expect:** The rail shows HOME and a Start button appears. No login is needed: the starter's PLC user table is empty and its access gates are level 0, so authentication is the gateway's.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-024"></a>

### 24. Start HOME

**Do:** Click Start.

**Expect:** HOME retracts the cylinder and Cell reports DONE.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Run AUTO and stop gracefully

<a id="ab-hmi-025"></a>

### 25. Open the mode menu

**Do:** Click HOME on the rail.

**Expect:** AUTO, MANUAL and HOME.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-026"></a>

### 26. Choose AUTO

**Do:** Choose AUTO.

**Expect:** Cell is READY in AUTO.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-027"></a>

### 27. Start AUTO

**Do:** Click Start, then open the Sequence tab.

**Expect:** Cell is BUSY. The chart lists N0, N100 Push (Pusher.PUSH) and N999, with the active step and its time.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-028"></a>

### 28. Watch it cycle

**Do:** Watch the chart.

**Expect:** Step 100 repeats; its time is measured by the PLC.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-029"></a>

### 29. Count good parts

**Do:** Click the overview button in the top bar.

**Expect:** Cell in AUTO with Good 38: at least ten complete cycles.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-030"></a>

### 30. Stop gracefully

**Do:** Select Cell, open Sequence and click Stop while a cycle runs.

**Expect:** The running cycle finishes; Cell is READY, the cylinder retracted.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Inject a fault and read the diagnosis

<a id="ab-hmi-031"></a>

### 31. Prepare the fault

**Do:** In Studio, go online with your project and add the tags below to a Quick Watch.

**Enter:**

**Tags**

```text
FRK_Cell_FaultCylinder, NativeR1PusherCylinder.Busy, NativeR1PusherCylinder.ErrorID
```

**Expect:** FRK_Cell_FaultCylinder is 0 and the cylinder is idle.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-032"></a>

### 32. Start AUTO

**Do:** In the HMI, click Start in AUTO.

**Expect:** Cell is BUSY at step 100.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-033"></a>

### 33. Block the cylinder

**Do:** In Studio, set FRK_Cell_FaultCylinder to 1 while the cycle runs.

**Enter:**

**FRK_Cell_FaultCylinder**

```text
1
```

**Expect:** The simulated cylinder stops moving; after its travel timeout it reports ErrorID 10101 (not extended).

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-034"></a>

### 34. Read the diagnosis

**Do:** Look at the HMI.

**Expect:** Cylinder not extended, source Cell.Pusher.Cylinder: the cylinder's first-out, adopted by Pusher and Cell. The awaited row N100 is marked.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-035"></a>

### 35. Follow it to the source

**Do:** Select Cylinder in the tree.

**Expect:** Cell.Pusher.Cylinder is in ERROR.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Recover with one reset

<a id="ab-hmi-036"></a>

### 36. Clear the cause

**Do:** In Studio, set FRK_Cell_FaultCylinder back to 0.

**Expect:** The cause is gone; the latched fault stays until a reset.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-037"></a>

### 37. Find Operator Reset

**Do:** Select Cell in the HMI.

**Expect:** Cell is still in ERROR; the reset button at the top right is red.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-038"></a>

### 38. Reset once

**Do:** Click the reset button once.

**Expect:** Reset accepted by 1 Unit(s). Cell is READY.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-039"></a>

### 39. Home again

**Do:** Choose HOME in the mode menu.

**Expect:** Cell in HOME, READY.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-040"></a>

### 40. Start HOME

**Do:** Click Start.

**Expect:** Retract to home runs and Cell reports DONE.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-041"></a>

### 41. AUTO again

**Do:** Choose AUTO and click Start.

**Expect:** Cell is BUSY in AUTO.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-042"></a>

### 42. Count again

**Do:** Click the overview button.

**Expect:** Good 84: production resumed after one reset.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-hmi-043"></a>

### 43. Stop and leave it idle

**Do:** Select Cell and click Stop.

**Expect:** The cycle finishes and Cell is READY. Stop the gateway with Ctrl+C when you are done.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).
