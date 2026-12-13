# Test and verify

Prove the program in layers, cheapest first, before it goes near a machine.
Each layer proves something the others cannot, so a green result in one is
never reported as another: a clean source check is not a compile, a compile is
not a passing test, and a simulated test is not a commissioned machine
([Test and verify a station](../Station/TEST_AND_VERIFY.md)).

## Inputs

- The compiled program, running on the simulated target ([step 4](STEP_4_PROGRAM.md)).
- A test suite for every new module type.

## Actions

1. Run the source checks and the compile on the exact revision you test.
2. Run each new type's suite: it earns the rows that apply to it (first-out
   reason and source path, interlock withholds output, invalid recipe faults);
   the rows the framework proves once are not repeated.
3. Run the station's own integration tests: boot, HOME, AUTO cycles, a graceful
   Stop, a timeout with its first-out, recovery with one reset, abort.
4. Run tests only on a target that exists for testing, never on the machine's
   controller, and identify the target before every download.
5. Check the result against what you meant to run: the runner, the number of
   suites and tests, and zero failures.
6. Connect the HMI to the running station and check discovery, a command's
   acknowledgement and its effect as separate checks.
7. Record the source revision, tool and runtime versions, target, runner,
   counts and scope. Evidence is append-only.

## Per brand

### TwinCAT 3

TcUnit suites, run on an isolated usermode runtime with boot autostart off; the
starter's `StarterTests` is the station pattern. The repository scripts install
the libraries, run the object check and run the isolated test gate
([XAE workflow §5–§6](../TWINCAT_XAE_WORKFLOW.md#5-maintained-hidden-xae-object-check-gate)),
and a self-hosted CI runner on a licensed engineering host can run the same gate.

### Siemens TIA Portal

The starter's native S1–S9 harness: a test data block and function called at
the end of `Main` on an identified PLCSIM Advanced instance, done within about
two minutes with zero failures. Remove the test call and blocks before the
program goes anywhere near a machine
([TIA Portal workflow §7](../TIA_PORTAL_WORKFLOW.md#7-test-a-changed-program)).

### Allen-Bradley

Studio **Verify** with 0 errors and 0 warnings, the L5X lint against the
released runtime library, then acceptance on an identified FactoryTalk Logix
Echo controller: discovery, the operations, and the fault and recovery. Each
runtime release's model tests are recorded in
[Versions and compatibility](../../COMPATIBILITY.md#compatibility). Echo proves
no physical fit, retention, I/O or timing
([Deploy to a real controller §5](../AB_FIRST_DEPLOYMENT.md#5-prove-the-project-before-it-reaches-the-machine)).

## Deliverable

A recorded, passing result for every layer up to live HMI acceptance on the
simulated target, with the revision and versions it applies to.

Next: [add the HMI](STEP_6_HMI.md).
