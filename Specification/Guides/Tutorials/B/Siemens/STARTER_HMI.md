# Operate the TIA starter with the generic HMI

This chapter connects the Windows HMI straight to the TIA starter's CPU over its web server (`s7web://`, no gateway), then homes the Cell, runs AUTO, injects a cylinder fault, follows the diagnosis to its source, recovers with one reset and stops gracefully.

Before you start: finish the [starter chapter](STARTER.md) and *Connect the generic HMI* in the [starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md#connect-the-generic-hmi): the web server is on, a web user may read and write tags, and you have the certificate fingerprint. The HMI must reach the CPU over Ethernet: run the PLCSIM Advanced instance on its virtual Ethernet adapter (TCP/IP), on an isolated network, not over Softbus. Afterwards set PLCSIM's Online Access back to PLCSIM; the mode does not revert by itself.

Not covered here: the Pusher's manual Push and Retract, and the hold flag `"Station".SimHoldCylinder`.

The screenshots were taken with starter 0.2.1 on the qualified capture machine and are drafts pending human review. Nobody new to the project has followed this chapter yet. Click a picture to open it at full size.

## Run the connection wizard

<a id="tia-hmi-001"></a>

### 1. Choose the languages

**Do:** Start the Windows HMI. On Select HMI languages keep English and click Continue.

**Expect:** Step 1 of 5 lists the HMI languages; English is ticked and is the initial language.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-002"></a>

### 2. Choose a theme

**Do:** On Appearance keep Process Grey.

**Expect:** Step 2 of 5: Process Grey, an ISA-101 high-performance grey theme, is selected.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-003"></a>

### 3. Continue

**Do:** Scroll to the end of the page, keep Compact and click Continue.

**Expect:** Control size and Continue are at the end of the page.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-004"></a>

### 4. Keep the PLC policy

**Do:** On Access and permissions keep the defaults and click Continue.

**Expect:** Step 3 of 5: the panel adds no requirement of its own to the PLC policy for machine actions.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-005"></a>

### 5. Enter the CPU endpoint

**Do:** Enter the endpoint below with your CPU address and its web server certificate fingerprint, and click Save and connect.

**Enter:**

**PLC or gateway endpoint**

```text
s7web://169.254.212.59?pin=<SHA-256 fingerprint of the CPU web server certificate>
```

**Expect:** The endpoint names the CPU by address and pins its certificate. The web login fields stay empty here because this panel received the login through FRAKTAL_TIA_WEB_USER and FRAKTAL_TIA_WEB_PASSWORD; otherwise enter the CPU web user and password.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-006"></a>

### 6. The HMI finds the root Unit

**Do:** Wait for Select Unit modules.

**Expect:** Step 5 of 5 lists the one root Unit the CPU publishes, Cell.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-007"></a>

### 7. Assign the Cell

**Do:** Tick Cell and click Save assignment.

**Expect:** Cell is ticked and Save assignment is enabled.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

## Home the Cell

<a id="tia-hmi-008"></a>

### 8. The plant overview

**Do:** Wait for the plant overview.

**Expect:** The Cell tile shows model DEFAULT, MANUAL and Good 0. The strips say the program is a commissioning build and its simulation driver holds the physical outputs off.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-009"></a>

### 9. Open the Cell

**Do:** Click Cell in the tree.

**Expect:** The tree shows Cell, its Pusher and the Pusher's Cylinder. The Cell is READY in MANUAL.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-010"></a>

### 10. Open the mode menu

**Do:** Click the mode button on the right-hand rail.

**Expect:** The menu offers AUTO, MANUAL and HOME.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-011"></a>

### 11. Select HOME

**Do:** Click HOME.

**Expect:** The rail shows HOME and the green Start button.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-012"></a>

### 12. Start HOME

**Do:** Click Start, then open the Sequence tab.

**Expect:** HOME has run: N10, Retract the pusher, commanded Pusher.RETRACT, and the chain reached N999, Home position reached. The Cell is READY again.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

## Run AUTO and stop

<a id="tia-hmi-013"></a>

### 13. Select AUTO

**Do:** Open the mode menu and click AUTO.

**Expect:** The rail shows AUTO. Each mode builds its own step chart, so the HOME chart is gone.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-014"></a>

### 14. Start AUTO

**Do:** Click Start and open the Sequence tab.

**Expect:** The Cell is BUSY. The chart names AUTO's steps; N10 waits for Pusher retracted, and the active step, N20 Push and retract (Pusher.PUSH), is highlighted with its PLC-measured time.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

## Inject a fault and recover

<a id="tia-hmi-015"></a>

### 15. Block the cylinder feedback

**Do:** With AUTO running, set "Station".SimFeedbackBlocked TRUE in a TIA Portal watch table on your simulated CPU and wait for the stroke to time out.

**Enter:**

**Watch table**

```text
"Station".SimFeedbackBlocked := TRUE
```

**Expect:** The cylinder's timeout stops the Cell: the banner reads Cylinder not retracted and names Cell.Pusher.Cylinder, all three modules are in ERROR and the awaited step N20 is marked.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-016"></a>

### 16. Go to the source

**Do:** Click Cell.Pusher.Cylinder in the banner.

**Expect:** The HMI opens the module that raised the fault, Cell.Pusher.Cylinder, in ERROR.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-017"></a>

### 17. Read the overview

**Do:** Click the plant overview button in the toolbar.

**Expect:** The Cell tile is red and repeats the first-out text, Cylinder not retracted, under AUTO and the good-part count.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-018"></a>

### 18. Clear the condition, then reset once

**Do:** Set "Station".SimFeedbackBlocked FALSE in the watch table. Point at the reset button in the toolbar.

**Enter:**

**Watch table**

```text
"Station".SimFeedbackBlocked := FALSE
```

**Expect:** The tooltip says the button clears latched faults on every Unit shown on this HMI, and that a condition still present is reported again at once.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-019"></a>

### 19. Reset

**Do:** Click the reset button.

**Expect:** Reset accepted by 1 Unit(s). The tile and the tree are no longer red.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-020"></a>

### 20. Run AUTO again

**Do:** Open the Cell and click Start. The cylinder is already retracted, so AUTO starts directly; run HOME first if it is not.

**Expect:** The Cell is BUSY in AUTO again and the chart runs N20, Push and retract.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).

<a id="tia-hmi-021"></a>

### 21. Stop gracefully

**Do:** Click Stop.

**Expect:** The current cycle finishes and the Cell is READY in AUTO; the green Start button is back.

**Problem?** [TIA starter README](../../../../../FraktalCore/PLC/Siemens/Starter/README.md).
