# Set up the engineering workstation

This step assumes your brand's [quick start](../QUICK_START.md) install is
done: the engineering tool, its simulated target and the generic HMI. A real
project adds the Fraktal libraries in the engineering tool, the repository's
checks, and the route to a physical controller.

## Inputs

- The plan from step 1: the chosen brand, the platform versions and the
  controller identity ([Plan the project](PLAN.md)).
- A working quick start on the same workstation.

## Actions

1. Pin the versions. Use the engineering tool, runtime and library versions
   listed in [Versions and compatibility](../../COMPATIBILITY.md#requirements);
   a combination that is not listed there has not been verified.
2. Bring the Fraktal libraries into the engineering tool (per brand, below).
3. Install Python 3.12 or newer and enable the repository's pre-commit hook
   once per clone: `git config core.hooksPath .githooks`. It runs the cheap
   source checks on every commit
   ([Engineering rules: verification commands](../../../ENGINEERING_RULES.md#verification-commands)).
4. Decide where the source checks and compiles run as CI. The PLC compile and
   runtime gates need a licensed engineering host; for TwinCAT, the
   [XAE workflow §5–§6](../TWINCAT_XAE_WORKFLOW.md#5-maintained-hidden-xae-object-check-gate)
   describes the object check and the isolated runtime test gate.
5. Prepare the route to the physical controller: its address, the credentials
   and certificates it needs, and who owns them. Keep credentials out of the
   repository and out of screenshots.

## Per brand

### TwinCAT 3

Install `Fraktal_Core`, then `Fraktal_Modules`, as libraries in XAE, each from
its own solution, and reload your application's library references afterwards
([XAE workflow §4](../TWINCAT_XAE_WORKFLOW.md#4-full-compile-and-local-library-installation)).
Never load a library's source project beside an application that uses the
installed library. Show step comments in SFC charts: **Tools → Options → TwinCAT → PLC Environment → SFC editor**, **View** tab, **Property Visibility**: under **Step → Common → Comment**, tick **Value**
([XAE workflow §2.1](../TWINCAT_XAE_WORKFLOW.md#21-editor-setting-step-comments-in-sfc-charts)). For a physical controller, add an ADS route to its AMS Net
ID; OPC UA through TF6100 needs its one-time initialization first
([First project §7](../FIRST_PROJECT_GUIDE.md#7-commission-the-selected-transport)).

### Siemens TIA Portal

The Fraktal/TIA runtime library is imported as sources, in two batches, into
one TIA project per station
([TIA Portal workflow §2–§3](../TIA_PORTAL_WORKFLOW.md#2-sources-and-the-station-project)).
Keep that project for the station's life and back it up with the workstation:
it holds the CPU's communication certificate. The HMI reaches the CPU over its
web server, pinned by the certificate's SHA-256 fingerprint
([§8](../TIA_PORTAL_WORKFLOW.md#8-prepare-the-cpus-web-server)).

### Allen-Bradley

Use the released runtime library L5X named in Versions and compatibility, and
Studio 5000 at the controller's firmware major revision. Record the
controller's slot and serial number: the `cip://` endpoint pins both. Record
the write posture and the controller baseline before anything else
([Deploy to a real controller §1](../AB_FIRST_DEPLOYMENT.md#1-answer-two-questions-first)).

## Deliverable

A workstation that builds the starter with the pinned versions, commits
through the pre-commit hook, and can reach the target controller, with every
version recorded.

Next: [design the machine model](STEP_3_MODEL.md).
