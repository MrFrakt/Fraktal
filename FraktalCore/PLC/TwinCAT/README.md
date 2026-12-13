# Fraktal for TwinCAT 3

The reference implementation contains the Core and Modules libraries, a small two-root example, and the framework's aggregate TcUnit tests. Read [Part II](../../../Specification/Fraktal_TC3_Part_II.md) for the binding contract and [the engineering rules](../../../ENGINEERING_RULES.md) for contribution practice.

## Versions and scope

The current Core and Modules versions, the starter's library pins and what each combination was verified with are in [Versions and compatibility](../../../Specification/COMPATIBILITY.md); the library manifests (`.plcproj`) are authoritative, and the starter's pins are checked against that page. The reusable types are listed in the [module catalog](Framework/MODULE_CATALOG.md). The qualified modern development profile uses TwinCAT 3.1.4026; the source also has a 4024 compatibility profile. A source-lint pass on 4024 does not establish a native 4024 runtime result.

The [official starter source](Starter/README.md) contains one Cell Unit, one Pusher EM and one library Cylinder CM, plus a separate native test solution. Illustrated teaching checkpoints and the second-person cold-start release gate follow native acceptance.

## Build and install

1. Use the compiler/platform selected for your target and open `Framework/FraktalCore.slnx` in XAE. Run the object check and PLC build; save/install the exact Core library version.
2. Close Core, open `Framework/FraktalModules.slnx`, and build/install Modules against the installed Core dependency.
3. Close the library solution and open the required application or test solution. Reload its placeholders and confirm the resolved versions in the Library Repository.
4. Build the selected consumer and inspect its complete diagnostic output. An object check is distinct from a full system build and target activation.
5. Run `Tests/FraktalTests.slnx` on an identified isolated runtime when qualifying a library change. Validate the actual runner, expected source-derived suite/test counts and zero failures.

Library source projects and consumers of their installed versions belong in separate solutions. Keep boot autostart, target selection, PLC download and runtime execution explicit. The detailed procedure is in [TWINCAT_XAE_WORKFLOW.md](../../../Specification/Guides/TWINCAT_XAE_WORKFLOW.md).

## Compose an application

Use the appropriate Unit, EM and CM base classes. Wire children once through the framework registration path; keep raw mapped I/O in one application hardware driver. Implement device logic in `_M_Dispatch`, call shared completion/fault helpers and retain the inherited command lifecycle.

The four data-contract sections distinguish configuration, command parameters, command results and current derived state. Put configuration schema versions first, publish derived state every scan, and use the standard diagnostics rather than copying them into an application output record.

For a new module type, the copy template in `scaffold/FB_TemplateCM` includes a skeleton and tests. It is intentionally outside the compiled library and its initial tests require implementation. Read [its guide](scaffold/FB_TemplateCM/SKELETON.md) before adapting it.

## Write a sequence

ST uses `FB_SequenceBase`, `M_Step`, named waits and `M_Advance`. SFC actions perform the step behavior and let the chart evaluate transitions. Ladder uses native rungs over the inherited step state and typed locals for method return values. All three must preserve command release, fault/held behavior and restart semantics from the standard. The language-neutral guide is [Write sequences](../../../Specification/Guides/Station/SEQUENCES.md); this section adds what is specific to XAE. The [starter](Starter/README.md) carries its AUTO chain in all three languages (`FB_CellAuto`, `FB_SFC_CellAuto`, `FB_LD_CellAuto`) for comparison.

Create or change SFC/LD graphs in the XAE editor, never by editing the serialized `.TcPOU` body.

An SFC chain is a function block that extends `FB_SequenceBase` with an SFC body:

1. Write each step's behavior as an **action** of the POU (not a method): the ST branch minus its `M_Advance` call. Bind it as the step's **main action**, which runs every scan the step is active; an entry action runs once and the chain would stall at its first step.
2. Name a step `N<StepNo>` and its action `A<StepNo>_<What>`, so the step number reads the same in the chart, the step record and the HMI.
3. Write every transition as `_retVal = E_StepResult.ADVANCE`, and a jump branch as `_retVal = E_StepResult.JUMP1`.
4. Select the chart POU and, in the **Properties** window under **SFC**, set **Use default SFC settings** to False and **SFC Flags > SFCReset** to **Use**, then save. `FB_SequenceBase` declares that flag and restarts the chart; do not redeclare it, override `M_ChainRun` or add a reset call. The framework also clears `_retVal` every scan. Set the flags in XAE: a settings block copied from a chart saved by an older TwinCAT version is ignored, and the build then warns that `SFCReset` is disabled.
5. Reference `Tc2_System` in the PLC project. Without it even a correct chart fails with `Unknown type: 'SFCStepType'`.
6. For a native parallel branch, each leg's steps pass `Branch := n` to `M_Step` and its transitions read `_conRetVal[n]`; number the legs from 1. In the archive, a branch whose legs open with a step is parallel, one whose legs open with a transition is alternative.

A Ladder chain is an integer state machine on the same base: one rung per step gated on `EQ(_step, <StepNo>)`, with a `MOVE` of the next step number into `_step`. It has no `M_Advance` and no `_retVal`. Call framework and project methods as method boxes with `EN` enabled; no ladder-specific facade is needed:

- A method box with rung power has `ENO` before its return value; connect both outputs deliberately. Wiring the result to the wrong slot compiles and strands the intended variable.
- Assign each return value to an explicitly typed local and combine the locals in a separate contact network. Do not nest a value-returning box or feed its result into another box's power pin; every named wait must run on every active scan.
- Rung order is execution order: a forward transition makes the next rung true in the same scan. Dropping and reasserting a child's Execute in the same scan does not give its handshake a reset scan, so drop `Execute` on the rung that leaves the step and never command one child from two rungs that can run in one scan.

Inspect the saved graph:

```text
python FraktalCore/PLC/TwinCAT/tools/ld_dump.py <file.TcPOU>
python FraktalCore/PLC/TwinCAT/tools/sfc_dump.py <file.TcPOU>
```

Read back step operands, transitions, method boxes and pin assignments, then compile and test the relevant scenario. For a failed child handled by the sequence, use the standard explicit reporting/adoption mechanism and the documented await policy.

## Connect and verify

Follow [the first-project guide](../../../Specification/Guides/FIRST_PROJECT_GUIDE.md), then [the gateway deployment guide](../../../Specification/Guides/WEB_HMI_GATEWAY_DEPLOYMENT.md) if using a browser. Verify target identity, symbol publication, authentication, discovered root paths and command acknowledgments independently.

The generic HMI discovers the deployed module forest. Each root's publication marker belongs on its deployed instance. Ordinary library aliases and implementation references must not appear as extra browse roots.

See [ENGINEERING_RULES.md](../../../ENGINEERING_RULES.md) for source checks and [IMPLEMENTATION_NOTES.md](IMPLEMENTATION_NOTES.md) for dated implementation decisions. Historical notes can mention tools and benches outside this distribution; they are not public build prerequisites.
