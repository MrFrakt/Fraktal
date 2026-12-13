# Fraktal engineering rules

Read the [Core specification](Specification/Fraktal_Core_Part_I.md), the [TwinCAT binding](Specification/Fraktal_TC3_Part_II.md), and the [HMI contract](Specification/HMI_CONTRACT.md) before changing their behavior. This guide explains contributor practice; the specification is authoritative.

## Architecture and ownership

Compose equipment as Units, Equipment Modules and Control Modules. An EM cannot contain a Unit; a CM is a leaf. One application may host several independent root Units. Preserve each module's identity and its `ParCfg`, `ParCmd`, `OutCmd` and `OutImm` contract.

The shared module base owns the command lifecycle. Concrete TwinCAT modules extend the appropriate tier base and implement device behavior in `_M_Dispatch`. Their body calls inherited `Cyclic()`. Cyclic extensions belong in `OnCyclic`; command wiring belongs in `OnCommandStart`. Call the base hook first and propagate its return, except for the staged cancellation in `OnModeExit` described by the binding.

When more than one application needs the same correctness-critical wiring or reset, implement it at its owning framework level. Keep machine-specific I/O tags, mappings, recipes and composition in the application. Derived state belongs in `OutImm` and is recomputed every scan; a completed command's retained result belongs in `OutCmd`.

Follow the surrounding IEC naming and declaration conventions. Enum ordinals, published field meanings and record versions are contracts. Configuration records put `SchemaVersion` first. Review released type changes and version their libraries according to Part II §2.2.

## Sequences, diagnostics and recovery

ST chains extend `FB_SequenceBase`, record steps with `M_Step`, and declare their exits with `M_Advance`. SFC/LD chains use the same base and their native transition mechanisms. Create graphical bodies through the vendor editor and inspect the serialized graph with `ld_dump.py` or `sfc_dump.py`; a clean compile alone does not establish that every intended node exists.

Use the shared wait/rollup/diagnostic mechanisms. Expected recoverable loss of an operating permit is held behavior, with outputs withdrawn and automatic resumption when allowed. A defect is a fault. One operator reset must release the command latches needed for a subsequent restart, while a still-active condition continues to prevent the affected action.

Keep named conditions, first-out reasons and localization keys traceable to their owning modules. Publish state every scan, and preserve PLC-owned step history; a slower HMI cannot reconstruct short-lived steps reliably.

## I/O, publication and operator controls

Only the project hardware driver accesses raw mapped I/O. CMs consume semantic HAL data. Use the shared topology publisher for bounds, duplicate, health and diagnostic joins. Preserve approved electrical tags verbatim.

Publish deployed root instances, rather than reusable FB definitions, for TF6100 TMC-filtered discovery. Exclude implementation-only pointer/interface/reference storage without hiding child modules. Verify the module tree, namespace authorization, request commit and PLC acknowledgment as separate checks.

The PLC enforces each command's releases regardless of what the HMI displays. Simulation and unmapped output-authority gates remain explicit. Physical commissioning requires the responsible engineer to verify the electrical and safety design before output authority is enabled. Ordinary HMI hold-to-run is not a safety control.

## File editing and evidence

The repository uses `* -text`. Preserve existing bytes, BOMs and line endings, including mixed endings inside one file. For scripted edits, read/write bytes, assert the expected anchor count, and inspect the resulting diff. A method declaration and implementation occupy separate CDATA sections.

Do not hand-edit serialized SFC/LD object graphs. Use the native editor, read the graph back and compile after a meaningful change. Standard IEC string functions operate on at most 255 characters in the qualified TwinCAT runtime; use the framework's bounded byte-based helpers for wider strings.

Evidence records are append-only and hash-bound. Add a superseding record for a correction; never rewrite a past result to match the current source. Record source revision, compiler/runtime versions, target identity, actual test runner/counts, raw-result hashes and acceptance scope. Object checks, full builds, simulated runtime tests and physical commissioning are separate results.

## Verification commands

From the repository root, with Python 3.12 or newer:

```text
python FraktalCore/PLC/TwinCAT/tools/plc_lint.py
python FraktalCore/PLC/TwinCAT/tools/plc_lint.py --profile 4024
python -m unittest discover -s FraktalCore/PLC/TwinCAT/tools -t FraktalCore/PLC/TwinCAT/tools
python tools/check_consistency.py --strict
python -m unittest tools.test_check_consistency
```

For a public release checkout, select its explicit check profile before running the consistency checks. PowerShell uses `$env:FRAKTAL_CHECK_PROFILE = 'public'`; POSIX shells use `export FRAKTAL_CHECK_PROFILE=public`. The checker prints each unavailable cross-binding check by name. The default full profile requires the development inputs; a missing input is a failure rather than proof that the corresponding feature passed.

Install the hook once with `git config core.hooksPath .githooks`. The hook runs inexpensive source/consistency checks; it does not replace native compilation or runtime tests.

For PLC changes, install changed libraries in dependency order (Core, then Modules), reload consumer references, compile the affected solutions and run the appropriate isolated tests. Follow [the XAE workflow](Specification/Guides/TWINCAT_XAE_WORKFLOW.md). Never report source review as compiler acceptance.

For HMI/gateway changes, use the SDK pinned in `.github/workflows/ci.yml` and enforce the committed lockfile. Run analysis and relevant tests from the package directory. The loopback HTTPS tests require OpenSSL; see [their fixture guide](FraktalCore/HMI/test/fixtures/tls/README.md). Avoid re-resolving the application lockfile with a different Flutter SDK.

The generic HMI binds published data through `PlcRepository`; a new station should not require station-specific screen code. Keep transport implementations behind the existing repository/adapter interfaces and preserve the documented read tiers and bounded write surface.
