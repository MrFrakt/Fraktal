# TIA Portal and s7web workflow

> **Partly verified on TIA Portal V20 with S7-PLCSIM Advanced V7.0, 21 November to 7 December 2026.** Walked by hand while building the starter (0.2.0 and 0.2.1) for the [illustrated chapter](Tutorials/B/Siemens/STARTER.md), and again on 7 December on the qualified capture machine: sections 3 to 5 (generation in two batches, at 0.2.1 the SimaticML import through the *Version control interface*, both compiles, simulation support, the PLCSIM download with its one-device check and certificate trust, a first download that loads the hardware too), the watch table reads of section 6 and the web server settings of section 8. Section 7's native tests and section 9's `s7web://` connection were run on an isolated TCP/IP PLCSIM bench through the qualification tools and the HMI's live test, not by hand. Not yet walked: a command written from a watch table, the PLCSIM Control Panel's *Online Access* switch, the troubleshooting table, and any physical CPU. Where it and the starter README differ, the starter README is the verified reference.

This is the Fraktal/TIA counterpart of the [TwinCAT XAE workflow](TWINCAT_XAE_WORKFLOW.md): how a station's sources become blocks in TIA Portal, how they are compiled, simulated and tested, and how the generic HMI reaches the CPU over its web server (`s7web://`). The [starter](../../FraktalCore/PLC/Siemens/Starter/README.md) walks through it once for a three-module station; [Deploy to a real CPU](TIA_FIRST_DEPLOYMENT.md) covers the hardware-specific steps.

## 1. What this workflow covers

Fraktal/TIA is qualified in TIA Portal V20 on an isolated simulated CPU 1516-3 PN/DP V3.0 in S7-PLCSIM Advanced. The exact versions and what was run together are in [Versions and compatibility](../COMPATIBILITY.md). This workflow is the hand-authored route: you write and import SCL sources yourself, and the shared behavior comes from the Fraktal/TIA runtime library, which you import as sources too.

Keep compiler results, simulated execution, a physical test CPU and machine commissioning as separate checks with separate records.

## 2. Sources and the station project

**The sources are the reviewed artifact.** A station is a set of SCL external source files: `.udt` types, `.scl` functions, function blocks and organization blocks, and `.db` data blocks. The program inside a TIA project is a build output: to change it, edit the sources and generate the blocks again (Part IV §2.5).

**The station project is engineering state.** Create it once per station and keep it, because it holds the CPU's communication certificate. Never commit it to the repository; back it up with the engineering workstation instead.

Rules for source files:

- **ASCII only.** TIA Portal reads a source without a byte-order mark as ANSI, so UTF-8 text in a comment is stored double-encoded.
- **One `TYPE` per `.udt` file, with no comment before the keyword.** A file with several types and leading comments fails generation without detail.
- **A numeric file-name prefix gives the generation order.** The runtime library is numbered `00_` to `22_`; the starter continues from `23_`. Types come first, then functions and function blocks, then data blocks, then `Main`.

## 3. Generate the blocks

Under the CPU, open *External source files → Add new external file*, select the files, then select them in the project tree and choose right-click → **Generate blocks from source**.

1. Import the runtime library from `Library/RuntimeCandidate/src` in two batches: `00_` to `08_` (types and data blocks), then `10_` to `22_` (functions and function blocks).
2. The second batch reports errors on its first pass, because its blocks call blocks later in the same batch. Generate the same selection again: it ends with 0 errors. Do the same whenever a batch reports a missing type or block.
3. Import the project sources in file-name order. A `Main` source replaces the empty OB1 of a new project; confirm the overwrite.
4. A block kept as SimaticML (`.xml`), such as the starter's GRAPH and LAD renditions of AUTO, is not an external source: *External source files* does not take it. Import it through TIA Openness, or from the editor through the *Version control interface*: add a workspace on the folder that holds the file and drag the file onto *Program blocks*. Import it after the sources it calls and before the sources that call it.

A generation error names no line through every path, so locate it by the file it names. That is one more reason for one type per file.

## 4. Compile

CPU → right-click → *Compile → Software (rebuild all)*, then *Hardware (rebuild all)*. *Only changes* can hide an error in a block that did not change. The software compile shows 0 errors and 0 warnings; any warning fails the build gate (Part IV §5.4).

Every Fraktal block uses optimized block access, and the IEC check is on for framework blocks, so an implicit type conversion is a compile error rather than a silent truncation (Part IV §2.4, §4.1).

## 5. Simulate with S7-PLCSIM Advanced

1. Right-click the project → *Properties → Protection*, and tick **Support simulation during block compilation**. PLCSIM Advanced refuses a download without it.
2. In the PLCSIM Advanced Control Panel, choose the instance's *Online Access*:
   - **PLCSIM** (Softbus) reaches the instance from TIA Portal only. Use it to download.
   - **PLCSIM Virtual Eth. Adapter** (TCP/IP) gives the instance an address on the host's network. The HMI needs it, because the HMI reads the CPU's web server over TCP/IP. Keep that network isolated. Afterwards check *Online Access* and set it back to **PLCSIM**; the mode does not revert by itself.
3. Download with *PG/PC interface* **PLCSIM** and *Connection to interface/subnet* **Direct at slot '1 X1'**. *Start search* must list exactly the one instance at the CPU's address.
4. A new instance presents a new certificate, so its first download asks whether to trust it. Accept it only after the one-device check, and record that you did.

The first download to a new instance loads the hardware configuration (with the web server settings) as well as the software; later ones load only what changed, and the software alone when the hardware is unchanged. Use *Hardware and software (only changes)*. If the CPU is running, choose *Stop all* in the load preview (a stopped CPU shows no such row); in the load results choose *Start module*.

## 6. Look and write online

- **Watch tables** read any published member while TIA Portal is online. Set the display format of a `WString` to *String*.
- **To issue a command from a watch table**, write the root's `HmiRequest` members together with *Modify now*: the arguments, then a new `Sequence` number. The PLC acts only on a changed `Sequence`. Untick the modify values afterwards so they cannot write again.
- **Web server settings are read-only while TIA Portal is online.** Go offline to change them, compile the hardware and download.

## 7. Test a changed program

The starter's native tests are a test data block and a test function: import `tests/33_GDB_StarterTest.db` and `tests/34_F_StarterTests.scl` and call `"F_StarterTests"(Startup := #Initial_Call);` at the end of `Main`. On an identified PLCSIM instance, `"GDB_StarterTest".Done` becomes TRUE within about two minutes, with `Failures = 0`. Remove the call and the test blocks before a program goes anywhere near a machine.

Run the standalone source checks from the Siemens binding directory before you commit:

```text
python tools/tia_lint.py Library/RuntimeCandidate/src Starter
python tools/tia_lint.py --project-only Starter/src
```

The second form checks only your project sources, for example that process tags are touched only by the I/O block. [Test and verify a station](Station/TEST_AND_VERIFY.md) lists what each layer of testing proves.

## 8. Prepare the CPU's web server

The HMI and the gateway read a TIA station through the CPU's own Web API, over HTTPS. It needs no runtime licence, unlike the CPU's OPC UA server (Part IV §11.1a).

1. CPU → *Properties → Web server*: tick **Activate web server on this module** and check, under *Overview of interfaces*, that it is enabled on the interface the HMI reaches.
2. *Web server → User management*: add one user per HMI or gateway. Under *Tag access*, tick **Read tags**, and **Write tags** only if that client may command. Set the password in the *Password* cell.
3. *Web server → Security*: keep the certificate TIA Portal creates. Record its SHA-256 fingerprint: it is the pin every client checks.
4. Compile the hardware and download.

Only one member of a station accepts a Web API write: each root's `HmiRequest` mailbox. Every other published member is declared `ExternalWritable := 'False'` in the sources, so the CPU refuses the write itself, whatever the client sends.

## 9. Connect over s7web

The endpoint is

```text
s7web://<host>[:port]?pin=<SHA-256 fingerprint>[&roots=A,B][&batch=N]
```

- **Pin.** Mandatory. The HMI refuses an endpoint without one, and a CPU presenting a different certificate fails the connection with the fingerprint it received named, so you can compare it with TIA Portal before you deliberately re-pin. There is no "accept any" mode. The fingerprint is public; it may sit in the plain settings file.
- **Login.** The CPU web user, entered in the connection wizard. It stays in memory unless the operator ticks *Remember on this device*, which keeps it in the platform's protected store for the current user. Never put a login in the endpoint.
- **Roots** narrows discovery to the named root data blocks. Without it, the HMI discovers every data block whose top level has a `Status` structure.
- **Batch** is the number of values per request: 64 by default, 20 for an S7-1200. The CPU serves one request at a time across all its clients.

The native Windows HMI connects directly. A browser cannot pin a certificate or hold the CPU login, so a browser HMI reaches a TIA station through a gateway instance that holds both; follow the [Web HMI and gateway deployment guide](WEB_HMI_GATEWAY_DEPLOYMENT.md). The details of the session, reconnect and write behavior are in the [transport specification](../OPCUA_TRANSPORT.md#siemens-s7-web-api-transport-fraktaltia).

## 10. Troubleshoot

| What you see | Meaning |
|---|---|
| The second generation batch reports errors | Its blocks call blocks later in the batch. Generate the same selection again. |
| A generation error names no detail | Locate it by its file; check for non-ASCII text or more than one type in a `.udt`. |
| PLCSIM Advanced refuses the download | *Support simulation during block compilation* is off, or the PG/PC interface is not **PLCSIM**. |
| The hardware compile fails with "No certificate type is assigned to the Web server security" | On an S7-1200, set the web server's certificate type once in the editor (loaded with the software); it is kept in the station project. |
| The HMI cannot reach a PLCSIM instance | The instance runs on Softbus. Run it on its virtual Ethernet adapter, on an isolated network. |
| The connection fails naming another fingerprint | The CPU presents a different certificate than the pin. Compare it with TIA Portal before re-pinning. |
| `Permission denied` | No session, or the web user lacks the right. Check *User management*. |
| A write is refused as read-only | By design: only `HmiRequest` accepts writes. |
| The HMI discovers no root | The root's data block has no top-level `Status`, or the `roots` filter does not name it. |
| A command gets no acknowledgment | Check that every argument was accepted, then the `Sequence` commit, then `HmiResponse` and the PLC's diagnostic. |
