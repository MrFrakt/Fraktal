# Write sequences (ST, SFC, LD)

A sequence, also called a step chain, is how a Unit runs a mode and how an
Equipment Module runs a multi-step command. Write it in Structured Text,
Sequential Function Chart or Ladder, whichever your team reads best. The
language is free because the contract is fixed: every chain records its steps
the same way, commands children through the same handshake and advances on the
same result, so the operator gets the same flow chart, the same current step
and the same stall message whichever language you chose.

## What a chain is

Every chain has one owner and is one of three things:

- a **mode sequence**, owned by a Unit and selected by its active mode. It runs
  continuously from Start until Stop: its last step loops back to the first;
- a **command sequence**, the steps of one EM command, which finishes with
  Done, Error or Aborted;
- a **private sub-sequence**, a finite chain one or more of the owner's chains
  reuse. It has no module identity and no command of its own, and it publishes
  its progress through the calling chain's steps.

Promote a sub-sequence to an EM when something else needs to command it on its
own, run it concurrently, or diagnose it by name. Collapse one that only
forwards to another.

In TwinCAT, a chain is its own function block that extends `FB_SequenceBase`.
The starter's AUTO chain is `FB_CellAuto`; the Cell Unit attaches it in setup
and runs it from `_M_Dispatch`:

```iecst
Ok := _autoSequence.Setup(Host := THIS^, Pusher := Pusher) AND Ok;   // Setup
...
CASE ModeActive OF                                                   // _M_Dispatch
    E_Mode.AUTO: _autoSequence.M_Run();
    E_Mode.HOME: _homeSequence.M_Run();
ELSE
    _M_Fault(E_Reason.UNSUPPORTED_COMMAND, 'project.starter.unsupportedMode');
END_CASE
```

## Anatomy of a step

Whatever the language, a step does four things.

1. **Records itself.** `M_Step` publishes the step number, its name (a
   localization key), the child it waits on and a label for the wait, its time
   class and how long it is expected to take. This one record feeds the stall
   message, the HMI flow chart and the cycle-time profile. Number steps with
   gaps (`0`, `100`, `110`, …, `999`) so you can insert later.
2. **Issues a command.** `M_TryIssue` is a one-shot that fires once per visit
   to the step (and honours single-step and hold-to-run). Under it, set the
   child's `Command` and `Execute`.
3. **Waits.** The usual exit is the child's `Done`. For a plain condition, name
   it with `M_Await(Idx, Label, Ok)` so a stall can say which condition is
   false. Use `M_Delay` for a declared process delay.
4. **Produces a result.** The step sets the shared result `_retVal`: `ADVANCE`,
   or `JUMP1`…`JUMP3` for a branch. Something then moves the chain on; what
   that something is depends on the language.

Here is step 100 of the starter's AUTO chain in ST:

```iecst
100:
    M_Step(StepNo := 100, StepName := 'project.starter.push', Awaits := _pusher,
        AwaitingLabel := 'Pusher.PUSH', TimeClass := E_TimeClass.WORK,
        ExpectedTime := T#0S);
    IF M_TryIssue(Steppable := TRUE) THEN
        _pusher.Abort := FALSE;
        _pusher.Command := E_PusherCommand.PUSH;
        _pusher.Execute := TRUE;
    END_IF
    IF _pusher.Done THEN
        _pusher.Execute := FALSE;
        _retVal := E_StepResult.ADVANCE;
    END_IF
    M_Advance(OnAdvance := 999);
```

`ExpectedTime := T#0S` means "the awaited command's own timeout". Set it only
for a step that legitimately takes longer. The excerpt uses the TwinCAT 4026
form; the starter also builds with the 4024 profile, which has no default
method arguments, so its source writes out `Branch := 0` and the unused jumps.

## The same step in three languages

The TwinCAT starter carries its AUTO chain in all three languages,
`FB_CellAuto`, `FB_SFC_CellAuto` and `FB_LD_CellAuto`, so you can compare
them step for step. The only real difference between the languages is **who
evaluates the transition**:

| | ST | SFC | LD |
|---|---|---|---|
| The chain is | a `CASE _step OF` | a chart | one rung per step, gated on `_step` |
| A step's body is | a `CASE` branch | the step's action | its rung |
| The transition is evaluated by | `M_Advance` | the chart runtime | the rung |
| A jump is | `OnJump1 := <step>` | a branch whose transition reads `JUMP1` | a second `MOVE` under another contact |
| `M_Step` | first line of the branch | first line of the action | first box on the rung |

### ST

Every `CASE` branch ends with `M_Advance(OnAdvance := <next>)`, plus
`OnJump1 := <step>` only for a jump the step really has. That one call
declares all of the step's exits in one place: it moves to the mapped step on
`ADVANCE` or `JUMPn`, stays on `NONE`, and re-arms the step's one-shots for
the next step. Writing `_step := 120` by hand works, but it hides the chain's
graph inside conditionals, and the lint gate that proves every step has an exit
can no longer see it.

### SFC

Draw the chart; put each step's behaviour in its action.

- Name a step `N<StepNo>` and its action `A<StepNo>_<What>`, so step 100 is
  `N100` with action `A100_Push`. The step number is then the same token in the
  chart, the flow chart on the HMI and the stall message.
- The action is the ST branch **minus** `M_Advance`: it records the step,
  issues the command and sets `_retVal`. It must run every scan the step is
  active (its main action), not only on entry.
- Every transition is `_retVal = E_StepResult.ADVANCE`. A jump branch's
  transition is `_retVal = E_StepResult.JUMP1`.
- Give each step a short comment saying what it does. In TwinCAT, make the
  chart show it: **Tools → Options → TwinCAT → PLC Environment → SFC editor**, **View** tab, **Property Visibility**: under **Step → Common → Comment**, tick **Value**
  ([XAE workflow §2.1](../TWINCAT_XAE_WORKFLOW.md#21-editor-setting-step-comments-in-sfc-charts)).

```iecst
// Action A100_Push of step N100
M_Step(StepNo := 100, StepName := 'project.starter.push', Awaits := _pusher,
    AwaitingLabel := 'Pusher.PUSH', TimeClass := E_TimeClass.WORK,
    ExpectedTime := T#0S);
IF M_TryIssue(Steppable := TRUE) THEN
    _pusher.Abort := FALSE;
    _pusher.Command := E_PusherCommand.PUSH;
    _pusher.Execute := TRUE;
END_IF
IF _pusher.Done THEN
    _pusher.Execute := FALSE;
    _retVal := E_StepResult.ADVANCE;
END_IF

// Transition N100 -> N999
_retVal = E_StepResult.ADVANCE
```

You never clear `_retVal` yourself: the Unit clears the result of every
attached chain at the top of each scan, so a stale `ADVANCE` cannot fire the
next step's transition. Restarting the chart is the framework's job too.

### LD

A ladder chain is an integer state machine over the same inherited `_step`:
one rung per step, gated on `_step = <StepNo>`, and the rung writes the next
step number itself. There is no `M_Advance` and no `_retVal`. Framework
methods are ordinary method boxes with their enable input: `M_Step`,
`M_TryIssue`, `M_Await` and every method of your own module types can sit on a
rung.

```text
[_step = 100]──┬──[M_Step  StepNo := 100, StepName := 'project.starter.push',
               │           Awaits := _pusher, AwaitingLabel := 'Pusher.PUSH', ...]
               ├──[M_TryIssue Steppable := TRUE]──┬──( _pusher.Command := PUSH )
               │                                  ├──( _pusher.Abort := FALSE )
               │                                  └──( _pusher.Execute := TRUE )
               └──[_pusher.Done]──────────────────┬──( _pusher.Execute := FALSE )
                                                  └──[MOVE 999 -> _step]
```

A jump is a second `MOVE` under a different contact on the same rung. Three
rules keep a ladder chain correct:

- **Assign every return value to a typed local, then combine the locals.**
  Never feed one method box's result straight into another box's enable: each
  named wait must run every scan to publish its own diagnostic, and a nested
  return may not compile.
- **Rung order is execution order.** A transition that moves `_step` forward
  makes the next rung true in the same scan. That is harmless until two rungs
  command the same child, because the child then never sees the scan with
  `Execute` low that its handshake needs to reset.
- **Drop the child's `Execute` on the rung that leaves the step.**

## Decisions, jumps and retries

A transition may target any declared step. Use that for a decision (pass or
rework), a forward skip or a backward retry. Before jumping, drop the child's
`Execute` so no command is left running. Bound every retry with a counter and
fault with `RETRY_EXHAUSTED` when it runs out, so a retry never hides a real
fault.

When a decision needs a person, not a sensor, raise a typed decision request:
the HMI renders the prompt and options, the operator's answer (or the safe
default on timeout) becomes the step's result, and the choice is logged. A
decision never overrides safety or a release.

## When something goes wrong

- **A stall is pending, not a fault.** When a step runs past its expected time,
  the Unit publishes "Step 100 *Push* stalled → awaiting Pusher.PUSH →
  *the Pusher's own first-out*", at low severity, and keeps waiting. You write
  no code for it.
- **A child that faults is adopted at once.** If the awaited child reports
  `Error`, the Unit adopts its diagnostic and stops the chain on that step,
  without waiting for the stall timer.
- **To handle a child's failure yourself, stop awaiting it.** An awaited fault
  is adopted before your step runs, so a step that wants to branch on it
  passes `Awaits := 0` and names its wait with `M_Await`.
- **A command behind an `IF` has no automatic rollup.** Raise it explicitly:
  `M_RaiseFromChild(Source := <child>)` adopts the child's first-out;
  `M_RaiseCustom(...)` states a rule only the application knows. Both stop the
  chain on the step and mark that step's row on the flow chart. When the error
  clears, the step re-issues and re-tests its command rather than resuming
  halfway through a handshake.

  ```iecst
  IF M_RaiseFromChild(Source := _gauge) THEN
      _gauge.Execute := FALSE;
      RETURN;
  END_IF
  ```

- **A handled condition is a message, not a fault.** `M_RaiseWarning(...)` and
  `M_ReportFromChild(Source := <child>)` record what happened and leave the
  chain running, so the step's own recovery branch still runs. They are raised
  at most once per step visit, so call them unconditionally, and they never
  block the next Start.

Whether a fresh Start or an operator reset **restarts** a chain from the top or
**resumes** it where an error stopped it is your choice. The framework restarts
every chain on the first scan, on a mode change and on abort. The starter
restarts on Start and on operator reset as well, one line each:

```iecst
METHOD PROTECTED OnCommandStart : DINT
OnCommandStart := SUPER^.OnCommandStart();
_M_RestartSequences();
```

## Parallel work

Two work positions that run at the same time have two forms.

**Prefer the sub-chain fork.** Make each work position its own chain and run
both from one step. It works in every language, nests without limit, and
each leg keeps its own step, result and one-shots:

```iecst
500:
    M_Step(StepNo := 500, StepName := 'project.step.bothPositions', Awaits := 0,
        AwaitingLabel := '', TimeClass := E_TimeClass.WORK, ExpectedTime := T#0S);
    M_RunPar(Chain := _positionA, BaseStepNo := 600, Branch := 1);
    M_RunPar(Chain := _positionB, BaseStepNo := 700, Branch := 2);
    _retVal := M_ParJoin();
    M_Advance(OnAdvance := 999);
```

`M_ParJoin` advances on the scan every leg reports done. `BaseStepNo` offsets
each leg's step numbers so the flow chart still reads as one chain.

**A native parallel branch** drawn in SFC or LD also works. Each leg's step
passes `Branch := n` to `M_Step`, and that leg's transitions read
`_conRetVal[n]` instead of `_retVal`. Number every leg from 1; none of them is
"the main line", and the join reads every leg's result.

Either way, the current step, the stall walk and the cycle profile follow the
main line only; each leg is timed and guarded on its own flow-chart row. A leg
that must fault raises through `M_RaiseFromChild`/`M_RaiseCustom`, which stops
the whole chain.

To reuse a short chain as one step of another, call it as a composite step
with `M_RunSub`, again with a `BaseStepNo` window.

## Choosing a language

- **SFC** shows a multi-step machine sequence as a picture, and the picture
  documents the chain.
- **ST** suits data-heavy or very conditional chains, and it is plain text in
  version control and review.
- **LD** suits short, interlock-like or maintenance-facing chains that
  electricians will read.

A station may carry one chain in more than one language, for example ST for
review and LD for maintenance. Then a parity gate must prove that the
renditions have the same steps and transitions, or the second rendition is
just a copy that will drift.

## What the operator sees

The flow chart, the current-step card, the stall message and the cycle profile
on the HMI all come from the step records, with no screen work. See
[Sequences, trends and performance](../HMI/SEQUENCES_AND_TRENDS.md).

## Per brand

### TwinCAT 3

Chains extend `FB_SequenceBase`; the starter carries AUTO in
ST, SFC and ladder and selects one with `AUTO_SEQUENCE_LANGUAGE`. Draw
SFC and LD bodies in the XAE editor, never by editing the `.TcPOU` XML, and
read the saved graph back with `ld_dump.py` and `sfc_dump.py` before trusting
a clean compile. A project with a chart must reference `Tc2_System`. The
editor procedure (step actions, the chart's reset flag, method boxes with
`EN`/`ENO`) is in the "Write a sequence" section of the
[TwinCAT README](../../../FraktalCore/PLC/TwinCAT/README.md).
[Part II §3.5](../../Fraktal_TC3_Part_II.md#tc3-35-sequence-binding--the-fb_sequencebase-st-skeleton).

### Siemens TIA Portal

SCL is the reference form on both CPU families: a
`CASE #Seq.Step OF` calling the `FRK_Seq_*` services and ending each branch
with `FRK_Seq_Advance`. S7-GRAPH (S7-1500 only) renders the same chain as a
chart whose steps carry actions and whose transitions carry the exit; a
GRAPH chart raises a child's `Execute` one scan after entering a step so the
child always sees `Execute` drop. The TIA starter carries its AUTO chain in
all three languages, selected by the build constant `AUTO_RENDITION` in
`FB_CellUnit`; its ladder rendition reads the step once per scan
(`FRK_SeqAt`) so rung order cannot re-enter a later step.
Part IV §3.5.

### Allen-Bradley Studio 5000

A chain carried only in ST runs inside its
owner's AOI. A Ladder or SFC rendition is a program routine that the owner's
scan calls after the module AOIs. A native SFC uses Non-Stored actions,
transitions that read the step result, and the controller setting "Execute
current active steps only".
[Part III §3.5](../../Fraktal_AB_Part_III.md#ab-35-sequence-binding).

## Reference

- Core [§6.2 Unit mode sequence](../../Fraktal_Core_Part_I.md#62-unit-mode-sequence-modehandler--continuous-step-chain),
  [§6.5 Step-chain conventions](../../Fraktal_Core_Part_I.md#65-step-chain-conventions),
  [§6.7 Ownership and roles](../../Fraktal_Core_Part_I.md#67-sequence-ownership-roles-and-organisation)
- Core [§6.8 Implementation languages](../../Fraktal_Core_Part_I.md#68-sequence-implementation-languages)
- Core [§6.9 Step diagnostics, raising and reporting](../../Fraktal_Core_Part_I.md#69-step-diagnostic-contract-resolving-the-lean-vs-diagnosable-dilemma)
- Core [§6.10 Branching and jumps](../../Fraktal_Core_Part_I.md#610-branching-decisions-jumps--actions),
  [§6.11 Operator decisions](../../Fraktal_Core_Part_I.md#611-operator-dialogs--decisions),
  [§6.12 Parallel branches](../../Fraktal_Core_Part_I.md#612-concurrent-branches-parallel-divergence)
- Core [§3.4.2 Run style and single-step](../../Fraktal_Core_Part_I.md#342-run-style--single-step)
- Worked example: [Annex C, a station Unit](../../Annexes/Annex_C_Station_Unit.md)
