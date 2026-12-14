# Read one sequence in ST, SFC and ladder

A Fraktal sequence can be written as Structured Text, as a Sequential Function Chart or as ladder. All three extend the same base (`FB_SequenceBase`), record each step with `M_Step` and publish the same step numbers, so the HMI chart and the stall diagnostics are identical whichever you pick. Only one thing differs: who evaluates the transition.

| Language | Who moves the step on | You write |
|---|---|---|
| Structured Text | `M_Advance`, called at the end of every `CASE` branch | One `CASE _step OF` block |
| SFC | The runtime, from each transition | One action per step and one condition per transition |
| Ladder | The rung, by moving the next number into `_step` | One rung per step |

Choose by who will maintain the machine. Text suits long chains with many branches. A chart suits a chain people read on the shop floor. Ladder suits a site whose technicians troubleshoot in ladder. Pick one per chain; you do not need all three.

The example is the starter's AUTO chain, which ships in all three languages: `FB_CellAuto` (text), `FB_SFC_CellAuto` (chart) and `FB_LD_CellAuto` (ladder). A repository check proves they have the same steps and transitions. `FB_CellUnit` runs one of them, chosen by its constant `AUTO_SEQUENCE_LANGUAGE`; the shipped choice is Structured Text. Open the starter as in [the starter walkthrough](../../B/TwinCAT/STARTER.md) before you begin.

Rules that prevent the usual mistakes:

- Name a chart step `N<StepNo>` and its action `A<StepNo>_<What>`. The step number is then the same in the chart, the text twin and the HMI.
- Give every chart step a comment that says what it does. The chart shows it beside the step once **Tools > Options > TwinCAT > PLC Environment > SFC editor > View > Step > Common > Comment** has Value ticked, as set in [the starter walkthrough](../../B/TwinCAT/STARTER.md).
- A chart step body is an action holding the text branch without `M_Advance`. A transition is `_retVal = E_StepResult.ADVANCE`; a jump branch compares with `JUMP1`.
- A ladder rung is gated by `EQ(_step, N)` and ends by moving the next step number into `_step`. Rung order is execution order.
- Draw charts and rungs in the editor or produce them with the repository tools, then read the graph back with `sfc_dump.py` or `ld_dump.py`. A clean compile does not prove a box exists.

**Problem?** [TwinCAT troubleshooting by layer](../../../FIRST_PROJECT_GUIDE.md#9-troubleshoot-by-layer).

## Read one chain in three languages

<a id="tc3-lang-001"></a>

### 1. Open the chart

**Do:** Double-click FB_SFC_CellAuto beneath 01_Cell/Sequences/Mode.

**Expect:** The declaration is on top and the chart below it: steps N000, N100 and N999 with their comments Initialize, Push and Cycle Complete, joined by transitions, and a jump from N999 back to N100.

<a id="tc3-lang-002"></a>

### 2. Select a step

**Do:** Click step N100 in the chart.

**Expect:** The step is selected. Its number, 100, is the same number the text twin uses as its CASE label.

<a id="tc3-lang-003"></a>

### 3. Read a transition

**Do:** Click the transition below N100.

**Expect:** The condition is _retVal = E_StepResult.ADVANCE. The runtime evaluates it; the step action only sets _retVal.

<a id="tc3-lang-004"></a>

### 4. Show the step actions

**Do:** Click the arrow beside FB_SFC_CellAuto in Solution Explorer.

**Expect:** One action per step appears, named A<StepNo>_<What>: A000_Initialize, A100_Push and A999_CycleComplete.

<a id="tc3-lang-005"></a>

### 5. Open a step action

**Do:** Double-click A100_Push.

**Expect:** The action is Structured Text: it records the step with M_Step, issues PUSH and sets _retVal. It does not call M_Advance.

<a id="tc3-lang-006"></a>

### 6. Compare with the text twin

**Do:** Expand FB_CellAuto and double-click M_Run.

**Expect:** The same step numbers appear as CASE labels. Here every branch ends with M_Advance, which moves the step on.

<a id="tc3-lang-007"></a>

### 7. Open the ladder chain

**Do:** Double-click FB_LD_CellAuto.

**Expect:** One rung per step: EQ compares _step with the step number, M_Step records the step, MOVE writes the next number into _step.

<a id="tc3-lang-008"></a>

### 8. Scroll through the rungs

**Do:** Scroll down in the ladder editor.

**Expect:** Later rungs call the same sequence methods through EN and ENO boxes.
