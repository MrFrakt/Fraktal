# Register a first user and command the Pusher

The Pusher's manual Push and Retract are behind a login, and the starter ships with an empty PLC user table. This chapter registers a first user from Studio, logs in from the HMI and commands the Pusher by hand.

Before you start: finish *Operate the Allen-Bradley starter with the generic HMI*, with starter 0.2.2 or later running on your Echo controller.

The starter has three PIN tags: FRK_Cell_OperatorPin, FRK_Cell_TechnicianPin and FRK_Cell_AdminPin. They have no external access, so only Studio online can write them. The PLC turns a PIN into a salted hash, clears the tag and files the user under the fixed name operator, tech or admin. Writing a tag again replaces that user's PIN. A download replaces the user table, so register again after each download.

Every action below has a stable capture ID. The screenshots were taken on a development host, not on the qualified capture machine, and are drafts pending human review. Nobody new to the project has followed this chapter yet. Click a picture to open it at full size.

## Watch the user table

<a id="ab-first-user-001"></a>

### 1. Watch the user table

**Do:** With Studio online to your controller, add FRK_Cell_AdminPin, FRK_Cell_AccessCommission.Result and FRK_Cell_AccessUsers.Count to the Quick Watch.

**Expect:** FRK_Cell_AdminPin is empty, Result is 0 and Count is 0: the starter ships with no PLC users.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Register an admin

<a id="ab-first-user-002"></a>

### 2. Type a PIN

**Do:** Click the Value cell of FRK_Cell_AdminPin, click the … button and type a PIN of 1 to 32 characters.

**Enter:**

**PIN**

```text
2468 (an example: choose your own)
```

**Expect:** The String Browser shows the PIN you typed. It travels no further than this controller.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-first-user-003"></a>

### 3. Read the result

**Do:** Click OK, then click another row.

**Expect:** FRK_Cell_AdminPin is empty again: the PLC copied the PIN and cleared the tag in the same scan. Result is 1 and Count is 1: user admin is registered at level Admin. The PLC keeps only a salted hash.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Log in from the HMI

<a id="ab-first-user-004"></a>

### 4. Open the Web HMI

**Do:** Start the write-enabled gateway from *Operate the Allen-Bradley starter with the generic HMI* and open http://127.0.0.1:8080/. That chapter leaves Cell in AUTO: select Cell, choose MANUAL in the mode menu, then click the overview button.

**Expect:** Cell is in MANUAL. Login is at the top right.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-first-user-005"></a>

### 5. Open the Login dialog

**Do:** Click Login.

**Expect:** The Login dialog asks for a user and a PIN.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-first-user-006"></a>

### 6. Enter the user and PIN

**Do:** Type admin and your PIN.

**Enter:**

**User**

```text
admin
```

**PIN**

```text
the PIN you registered
```

**Expect:** The PIN is masked.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-first-user-007"></a>

### 7. Log in

**Do:** Click Login.

**Expect:** The dialog closes and the top bar shows admin (admin). The PLC checked the PIN against its hash.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Command the Pusher

<a id="ab-first-user-008"></a>

### 8. Open the Pusher

**Do:** Expand Cell and select Pusher.

**Expect:** Overview now shows Manual commands with Push and Retract. Without a login the card is not shown.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-first-user-009"></a>

### 9. Push

**Do:** Click Push.

**Expect:** The HMI reports Manual command accepted and logged. The cylinder extends, waits the Dwell (250 ms) and retracts; Pusher is READY again about a second later.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

<a id="ab-first-user-010"></a>

### 10. Retract

**Do:** Select Cell, select Pusher again, then click Retract.

**Expect:** Manual command accepted and logged again. The cylinder is already retracted, so Pusher completes at once.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).

## Log out

<a id="ab-first-user-011"></a>

### 11. Log out

**Do:** Click admin (admin) at the top right.

**Expect:** The session ends at once. Login is back and Pusher shows only its description: Manual commands need a logged-in Operator or above.

**Problem?** [AB starter troubleshooting](../../../../../FraktalCore/PLC/Allen-Bradley/Starter/README.md#troubleshooting).
