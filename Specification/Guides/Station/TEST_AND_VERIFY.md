# Test and verify a station

A station is verified in layers, cheapest first. Each layer proves something
the others cannot, so a green result in one is never reported as another: a
clean source lint is not a compile, a compile is not a passing test, and a
simulated test is not a commissioned machine.

| Layer | Proves | Needs |
|---|---|---|
| Source checks | naming, structure, the sequence and contract rules, agreement between artifacts | Python |
| Compile | the code is valid for the target compiler and libraries | the engineering tool |
| Unit and integration tests | each module type, and the station's own behaviour, against simulation | an isolated test runtime |
| Live HMI acceptance | discovery, commands and the HMI path against the running station | the station on an isolated runtime |
| Commissioning | the real machine: I/O, wiring, safety | the machine and its engineer |

## Source checks

Run these from the repository root before every commit. They need nothing but
Python and take seconds.

```text
python FraktalCore/PLC/TwinCAT/tools/plc_lint.py
python FraktalCore/PLC/TwinCAT/tools/plc_lint.py --profile 4024
python tools/check_consistency.py --strict
```

- **`plc_lint.py`** checks each TwinCAT object on its own: naming and prefixes,
  reserved identifiers, enum and contract rules, the 4024 compatibility
  profile, that every sequence records its steps and has an exit from every
  step, and that a module makes the calls its base class cannot make for it
  (rule M1). The Siemens lint checks the same (T-CALLS, T-BOOT), and so does the
  Allen-Bradley lint (G-CALLS); each starter's page has its command. A step that
  a module may leave out on purpose, such as passing a child's fault up, is not
  a lint finding: a simulator test shows it.
- **`check_consistency.py`** checks agreement between artifacts: every
  localization key resolves in a shipped catalogue, every test suite is run by
  a runner, a chain carried in several languages has the same steps in each,
  and the generated reference pages are current. In a public checkout, set
  `FRAKTAL_CHECK_PROFILE=public` first; the checker then names each check it
  skips because its input is not part of the free edition.

The repository's pre-commit hook runs the cheap half of this automatically once
you enable it with `git config core.hooksPath .githooks`.

## Compile

Build in dependency order: the Core library, then Modules, then your
application and its tests, each in its own solution. An application resolves
the **installed** library, not the library's source, so a library change is
invisible to it until you install the library again. "Check all objects"
compiles every object; it is not a full build or an activation. Record what
the compiler reports, and never describe code as working without having
compiled it.

## Unit and integration tests

Every reusable module **type** carries a test suite that drives it through its
HAL against simulation, so it runs on any build machine without hardware. What
a suite must cover is a fixed checklist:

| Row | Case | Who proves it |
|---|---|---|
| T1 | handshake: `Execute` → `Busy` → `Done`, idle after `Execute` drops | the framework, once |
| T2 | first-out on a forced fault: the expected reason code **and** source path | each type, with its own reasons |
| T3 | a dropped interlock withholds the output with the right reason | each type |
| T4 | abort: `Aborted`, safe state, no automatic resume | the framework, once |
| T5 | an invalid recipe faults with `RECIPE_INVALID` and never runs | each type |
| T6 | a composite adopts its child's first-out verbatim | each EM and Unit type |
| T7 | link loss mid-command faults, reconnects boundedly, does not resume | each connector type |
| T8 | an unsupported mode is rejected, and a child Unit is stopped | each Unit type |
| T9 | a stalled step names the awaited module or the first false condition | each Unit type |
| T10 | each Unit action is accepted exactly when its release report is released | each Unit with mode-entry conditions |

Rows the framework owns are proven once in the framework's own suite; do not
test them again per type. A type is "done" only when every row that applies to
it is green.

Test through the surface a station uses. A test hook that sets an interlock
directly only proves the hook works, and a simulation-only back door must never
exist in a library build.

A **station** also gets integration tests of its own behaviour. The TwinCAT
starter's `StarterTests` covers structure, boot, manual commands, HOME and ten
AUTO cycles, a graceful Stop, a travel timeout with its first-out and chart
mark, recovery with one reset, abort, unsupported commands, a hold longer than
the move timeout, manual command conflicts, configuration edits, and alarm
shelving.

### Run tests on an isolated runtime

- Run test applications only on a runtime that exists for testing, never on
  the machine's controller, and never leave one as a boot project. Keep boot
  autostart off.
- Before activating, prove which target you are on; a solution without a
  target can silently download to the local runtime.
- Check the result against what you expected to run: the runner's name, the
  number of suites and tests, and zero failures. A green summary from the wrong
  runner is not your result.
- Stop the runtime when you are done.

## Live HMI acceptance

With the unmodified station running on an isolated runtime, an opt-in HMI test
connects through the production transport and checks discovery, modes, cycles,
a configuration edit and the flow chart. The starter's is described in
[Verify a changed copy](../../../FraktalCore/PLC/TwinCAT/Starter/README.md#verify-a-changed-copy).
Verify discovery, a command's acknowledgement and its effect as separate
checks: a successful ping or a connected page proves none of them.

## Commissioning

Moving to real I/O is a separate act with its own checks: the hardware
mapping, the output authority, the safety design and the commissioning gates,
all verified by the responsible engineer. Follow the
[first-project guide](../FIRST_PROJECT_GUIDE.md).

## Record what you proved

For every result, record the source revision, the tool and runtime versions,
the target, the test runner with its counts, and the scope: object check, full
build, simulated runtime or physical machine. Evidence is append-only: a
correction is a new record, never an edit of an old one.

## Per brand

- **TwinCAT 3.** TcUnit, with the suites in `Tests/` and the starter's
  `StarterTests`. `Invoke-TwinCatLibraryInstall.ps1`, `Invoke-TwinCatBuild.ps1`
  and `Invoke-TwinCatTcUnitGate.ps1` in `FraktalCore/PLC/TwinCAT/tools` script
  the install, the object check and the isolated test run.
  [XAE workflow §4–§6](../TWINCAT_XAE_WORKFLOW.md#4-full-compile-and-local-library-installation),
  [Part II §5.7](../../Fraktal_TC3_Part_II.md#tc3-57-unit-test-framework--ci-runner).
- **Siemens TIA Portal.**
  Part IV §5.3,
  §5.7.
- **Allen-Bradley Studio 5000.**
  [Part III §5.3](../../Fraktal_AB_Part_III.md#ab-53-structural-gates),
  [§5.7](../../Fraktal_AB_Part_III.md#ab-57-unit-test-framework--ci-runner).

## Reference

- Core [§5.7 Automated testing](../../Fraktal_Core_Part_I.md#57-automated-testing-unit--integration)
- [Annex H, a module test suite](../../Annexes/Annex_H_Testing_TcUnit.md)
- [Engineering rules: verification commands](../../../ENGINEERING_RULES.md#verification-commands)
