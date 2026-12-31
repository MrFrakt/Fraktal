#!/usr/bin/env python3
"""Cross-artifact consistency checks — the rules `plc_lint.py` cannot see.

`plc_lint.py` checks what is decidable from ONE source tree. These checks are
about agreement BETWEEN artifacts, which is where the defects that survive a
clean compile live:

  localization  every operator-facing key the PLC emits resolves in a shipped
                catalogue. A key with no entry renders on the HMI as the raw
                key - visible only to whoever is standing at the machine.

  inventory     the TcUnit runners instantiate every suite, and the counts a
                document claims match what the source actually contains. A
                suite that exists but is not in the runner's VAR block silently
                does not run, and the log's own totals still agree with
                themselves, so the gate passes while testing less.

  readsurface   every node the generic HMI reads is published by the AB
                projection or declared absent with a reason. The HMI renders a
                missing node as a default, so a projection can stop publishing
                something and every screen keeps working, slightly wrong.

  generated     the published reference pages (COMPATIBILITY.md, the module
                catalog) equal what their generators render from today's
                sources, and every library function block has its brand
                availability declared. A stale page publishes an old fact.

  contract      every section of HMI_CONTRACT.md is linked from at least one
                HMI guide, and every link in the HMI and station guides
                reaches a real file and heading. A section no guide links is
                behaviour the manual never mentions; a renamed heading breaks
                its links silently.

  parity        a chain carried in more than one language says the same thing
                in each. Carrying N renditions is duplication §1.1 O9 forbids
                unless something enforces that they ARE the same chain; a
                ladder rendition once shipped two rungs whose gates read
                `EQ(215, 0)` - constantly FALSE, and compiled perfectly.

Severity: `error` fails the run, `warning` reports. Localization is a warning
today because the catalogue has a real backlog (see `--emit`); making it fail on
day one would just train everyone to skip the gate.

Profiles
  full    (default) the private development home. Every input below is
          REQUIRED: a missing Allen-Bradley station or projection surface is an
          error, never a quiet skip.
  public  the free-edition export, which deliberately carries no Allen-Bradley
          binding, no internal press bench and no runtime CI job. The checks
          that need those inputs are skipped BY NAME and announced on every run
          (PUBLIC_SKIPS); everything else runs exactly as in `full`.

Usage
  python tools/check_consistency.py                 # all checks
  python tools/check_consistency.py localization    # one check
  python tools/check_consistency.py --strict        # warnings fail too
  python tools/check_consistency.py --profile public  # the free-edition export
  python tools/check_consistency.py --emit          # Dart stubs for missing keys
Exit status: 0 clean, 1 findings, 2 bad invocation.
"""
from __future__ import annotations

import csv
import argparse
import contextlib
import importlib
import json
import os
import re
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path

# The ladder/chart readers ship inside the binding they parse
# (FraktalCore/PLC/TwinCAT/tools). This gate stays at the repository root
# because it spans PLC, HMI and Specification, so it reaches across for them.
sys.path.insert(0, str(Path(__file__).resolve().parent.parent
                       / "FraktalCore/PLC/TwinCAT/tools"))

PLC_ROOT = Path("FraktalCore/PLC/TwinCAT")
HMI_L10N = Path("FraktalCore/HMI/lib/localization")
WORKFLOW_DOC = Path("Specification/Guides/TWINCAT_XAE_WORKFLOW.md")
CI_WORKFLOW = Path(".github/workflows/ci.yml")

PROFILES = ("full", "public")
# What the public profile does not check, and why. Printed on every public run:
# a skip nobody can see is the silent pass this gate exists to prevent.
PUBLIC_SKIPS = {
    "localization": "Allen-Bradley station keys: the AB binding is not part of the "
                    "free edition; the private home checks them",
    "inventory": "TcUnit counts pinned in ci.yml: the public CI runs no runtime "
                 "gate; the guide's expected-count table is still checked",
    "doclinks": "bench records cited under Specification/AllenBradley and "
                "Specification/Siemens; the private home checks that they exist",
    "readsurface": "the Allen-Bradley projection surface is not part of the free "
                   "edition; the private home checks the HMI read surface against it",
}

# A localization key literal in IEC source: 'project.step.foo' / 'std.error.bar'.
# A literal ending in '.' is a key PREFIX a CONCAT completes at run time (e.g.
# 'std.config.modePolicy.' + mode ordinal); no key ends in a dot, so it is not
# one, and the completed keys are catalogued under their full names.
KEY_LITERAL = re.compile(r"'((?:project|std)\.[A-Za-z0-9_.]*[A-Za-z0-9_])'")
# A catalogue entry in Dart: 'key': '…' or "key": "…".
CATALOGUE_ENTRY = re.compile(r"""["']([A-Za-z0-9_.]+)["']\s*:""")
CDATA = re.compile(r"<!\[CDATA\[(.*?)\]\]>", re.S)


@dataclass
class Finding:
    check: str
    severity: str          # "error" | "warning"
    where: str
    message: str

    def __str__(self) -> str:
        mark = "ERROR" if self.severity == "error" else "warn "
        return f"{mark} [{self.check}] {self.where}: {self.message}"


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8-sig", errors="replace")


def _sources(root: Path) -> list[Path]:
    """Authored PLC objects. Build output and installed libraries are not ours."""
    return [p for p in root.rglob("*.Tc*")
            if "_Libraries" not in p.parts and "_CompileInfo" not in str(p)
            and p.suffix in (".TcPOU", ".TcDUT", ".TcGVL", ".TcIO")]


def _is_test_source(path: Path) -> bool:
    """Test fixtures may use throwaway keys; shipping code may not."""
    return "_Tests" in path.name or path.name.startswith("FB_Probe") \
        or "scaffold" in str(path) or "Tests" in path.parts


# ---------------------------------------------------------------------------


@contextlib.contextmanager
def _ab_tools_on_path():
    """The AB tools importable, for as long as one is in use: they import one
    another lazily, so a path removed after the first import breaks the next."""
    sys.path.insert(0, str(AB_TOOLS))
    try:
        yield
    finally:
        sys.path.remove(str(AB_TOOLS))


def _ab_localization_keys() -> set[str]:
    """Operator-facing keys the Allen-Bradley station publishes.

    `_sources` walks `.Tc*` objects, so it sees the TwinCAT binding and nothing
    else - which is why this gate reported a clean run while 95 of the AB
    press's 96 keys resolved to nothing and the HMI rendered
    `project.module.press` at the operator. The keys come from the declaration
    rather than a list kept here, so a step renamed on the AB side is caught.

    Two sources, because they reach the HMI by different routes: the manifest
    the controller publishes, and the fieldbus identity the gateway projects
    from the declaration without a controller round trip.

    The station is the SELECTED one (FRAKTAL_AB_DECLARATION, the press when
    unset), so a new project's keys are checked before it ships rather than
    after an operator reads one.
    """
    if not (AB_TOOLS / "fraktal_ab_station.py").is_file():
        return set()
    # Held on the path throughout: the AB tools import one another lazily.
    with _ab_tools_on_path():
        try:
            import fraktal_ab_declaration as ab_decl
            import fraktal_ab_manifest as ab_manifest
            import fraktal_ab_station as ab_station
        except Exception:
            return set()
        # Outside the guard: a selector naming no importable declaration is
        # an error to report, not an empty key set to pass.
        app = ab_station.application()
        keys: set[str] = set()
        for rows in ab_manifest.content(app).values():
            for row in rows:
                for value in row.values():
                    # std.* too: a registered reason carries TC3's std.reason
                    # keys, and an operator reads those exactly as they read ours.
                    if isinstance(value, str) and value.startswith(("project.", "std.")):
                        keys.add(value)
        # Named by the projection from the declaration rather than carried in the
        # manifest, so not in the rows above: the alarm log's Description, and the
        # §6.9(b) condition labels of every step.
        for name in app.reasons:
            keys.add(ab_manifest.reason_key(app, name))
        for chain in app.chains:
            for step in chain.steps:
                keys |= {label for _, label in ab_decl.step_conditions(step)}
        for module in app.io_modules:
            keys.add(module.description_key)
            for channel in module.channels:
                keys.add(channel.description_key)
        # Published from the declaration, not the manifest rows: the type each
        # faceplate is authored against, each model's name, each §3.12 flag,
        # and each decision's prompt and options. The press resolved these
        # because TC3 had catalogued them already; a new station would have
        # shipped them raw with this gate green.
        keys |= {key for key in [app.type_key] + [m.type_key for m in app.modules]
                 if key}
        keys |= {model.description_key for model in app.models}
        keys |= {flag.key for flag in app.state_flags}
        for decision in app.decisions:
            keys.add(decision.prompt_key)
            keys.update(decision.option_keys)
        return keys


def _ab_starter_keys() -> set[str]:
    """Operator-facing keys the AB starter publishes: its native registered
    key table (Starter/Starter.L5X is emitted from this declaration). The
    station gate above reads the selected generated station, so without this
    the starter shipped ten raw keys with the gate green."""
    if not (AB_TOOLS / "fraktal_ab_starter.py").is_file():
        return set()
    with _ab_tools_on_path():
        import fraktal_ab_manifest as ab_manifest
        import fraktal_ab_starter as ab_starter
        app = ab_starter.application()
        keys = {row["PortableKey"] for root in app.roots
                for row in ab_manifest.native_localization(app, root.module_id)
                if row["PortableKey"].startswith(("project.", "std."))}
        # The chart's step names travel in its step definitions, not the key table.
        return keys | {f"project.step.{step.name}" for root in app.roots
                       for chain in root.chains for step in chain.steps}


def _ab_station_source() -> str:
    """The declaration file the AB keys come from, named in each finding."""
    with _ab_tools_on_path():
        import fraktal_ab_station as ab_station
    return f"{ab_station.module_name()}.py"


def _project_csv_keys(root: Path) -> set[str]:
    """English project keys in the import files beside a PLC project."""
    keys: set[str] = set()
    for path in sorted(root.rglob("texts/*.csv")):
        with path.open(encoding="utf-8-sig", newline="") as handle:
            for row in csv.DictReader(handle):
                if (row.get("scope"), row.get("locale")) == ("project", "en") and row.get("value"):
                    keys.add(row["key"])
    return keys


def check_localization(root: Path, profile: str = "full"
                       ) -> tuple[list[Finding], dict[str, set[str]]]:
    """Every key shipping PLC source emits resolves in a shipped catalogue."""
    findings: list[Finding] = []
    referenced: dict[str, set[str]] = {}
    for path in _sources(root):
        if _is_test_source(path):
            continue
        for match in KEY_LITERAL.finditer(_read(path)):
            referenced.setdefault(match.group(1), set()).add(path.name)
    for folder in SIEMENS_SOURCES:
        for path in sorted((SIEMENS_ROOT / folder).rglob("*.scl")):
            for match in KEY_LITERAL.finditer(_read(path)):
                referenced.setdefault(match.group(1), set()).add(path.name)
    if profile == "full":
        if not (AB_TOOLS / "fraktal_ab_station.py").is_file():
            findings.append(Finding(
                "localization", "error", str(AB_TOOLS),
                "the Allen-Bradley station declaration is missing, so its keys "
                "were not checked; the full profile requires it (the free-edition "
                "export runs --profile public)"))
        else:
            source = _ab_station_source()
            for key in _ab_localization_keys():
                referenced.setdefault(key, set()).add(source)
            for key in _ab_starter_keys():
                referenced.setdefault(key, set()).add("fraktal_ab_starter.py")

    catalogues = sorted(HMI_L10N.glob("*.dart")) if HMI_L10N.is_dir() else []
    if not catalogues:
        findings.append(Finding("localization", "error", str(HMI_L10N),
                                "no catalogue sources found"))
        return findings, {}
    # A project ships its own texts as the CSV the HMI imports.
    known: set[str] = _project_csv_keys(root)
    for catalogue in catalogues:
        text = _read(catalogue)
        known |= set(CATALOGUE_ENTRY.findall(text))
        for scope, body in re.findall(
                r"^const (standard|project)\w+ = <String, String>\{(.*?)^\};", text, re.M | re.S):
            allowed = ("std.", "fraktal.") if scope == "standard" else ("project.",)
            for key in re.findall(r"^  '([^']+)':", body, re.M):
                if not key.startswith(allowed):
                    findings.append(Finding(
                        "localization", "error", str(catalogue),
                        f"key '{key}' is outside the {scope} catalogue's scope; "
                        "CSV import refuses it"))

    missing = {key: files for key, files in referenced.items() if key not in known}
    for key in sorted(missing):
        findings.append(Finding(
            "localization", "warning", sorted(missing[key])[0],
            f"key '{key}' has no catalogue entry; the HMI renders it verbatim"))
    return findings, missing


def check_inventory(root: Path, profile: str = "full") -> list[Finding]:
    """Runners instantiate every suite, and documented counts match source."""
    findings: list[Finding] = []
    suites: dict[str, int] = {}          # suite type -> TEST() count
    runners: dict[str, tuple[Path, list[str]]] = {}

    for path in _sources(root):
        text = _read(path)
        if "EXTENDS TcUnit.FB_TestSuite" in text and "scaffold" not in str(path):
            # The scaffold's suite is a copy-template: deliberately in no
            # manifest and born RED (§6.1), so "no runner instantiates it" is
            # the correct state, not a finding.
            suites[path.stem] = len(re.findall(r"\bTEST\('", text))
        declaration = re.search(r"PROGRAM\s+(PRG_\w*(?:Runner|TestRunner))(.*?)END_VAR",
                                text, re.S)
        if declaration:
            members = re.findall(r"^\s*\w+\s*:\s*(FB_\w+)\s*;",
                                 declaration.group(2), re.M)
            runners[declaration.group(1)] = (path, members)

    if not runners:
        findings.append(Finding("inventory", "error", str(root),
                                "no TcUnit runner found"))
        return findings

    registered: set[str] = set()
    for runner, (path, members) in sorted(runners.items()):
        for member in members:
            if member not in suites:
                findings.append(Finding(
                    "inventory", "error", path.name,
                    f"{runner} instantiates {member}, which is not a test suite"))
            registered.add(member)

    # A suite nobody instantiates does not run, and nothing says so.
    for suite in sorted(set(suites) - registered):
        findings.append(Finding(
            "inventory", "error", f"{suite}.TcPOU",
            f"{suite} is a test suite but no runner instantiates it; "
            f"its {suites[suite]} test(s) never execute"))

    # The counts a document promises must be the counts source can deliver.
    for runner, (_, members) in sorted(runners.items()):
        live = [m for m in members if m in suites]
        totals = (len(live), sum(suites[m] for m in live))
        findings += _check_documented_counts(runner, totals)
        if profile == "full":
            findings += _check_ci_counts(runner, totals)
    return findings


def _check_documented_counts(runner: str, totals: tuple[int, int]) -> list[Finding]:
    """`TWINCAT_XAE_WORKFLOW.md` §6.3 grades a run against these numbers."""
    if not WORKFLOW_DOC.is_file():
        return []
    suites, tests = totals
    text = _read(WORKFLOW_DOC)
    # The document deliberately keeps the ARCHIVED baseline beside the current
    # expectation, so grade only the table whose header says which is which.
    current = text.split("Expected from current source")
    if len(current) > 1:
        text = current[1]
    # Rows read "| … | `PRG_X` | 94 tests / 29 suites / 0 failed |".
    rows = re.findall(r"`" + re.escape(runner) + r"`[^|]*\|\s*(\d+) tests? / (\d+) suites?",
                      text)
    if not rows:
        return [Finding("inventory", "warning", WORKFLOW_DOC.name,
                        f"{runner} has {tests} tests / {suites} suites in source "
                        f"but no expected-count row")]
    findings = []
    for stated_tests, stated_suites in rows:
        if (int(stated_tests), int(stated_suites)) != (tests, suites):
            findings.append(Finding(
                "inventory", "error", WORKFLOW_DOC.name,
                f"{runner}: document expects {stated_tests} tests / "
                f"{stated_suites} suites, source has {tests} / {suites}"))
    return findings


def _check_ci_counts(runner: str, totals: tuple[int, int]) -> list[Finding]:
    """`ci.yml` grades the TcUnit gate against these numbers too.

    The counts live in three places - this workflow, the guide's S6.3 table, and
    every evidence record - and only the guide was checked. That is not
    hypothetical: the robot planner suite landed with the guide updated to
    126/34 while `ci.yml` stayed at 116/33, so the gate would have failed on
    counts rather than on tests, and nothing would have said why until someone
    read the job log. A pin no gate reads is a pin that drifts.
    """
    if not CI_WORKFLOW.is_file():
        return []
    suites, tests = totals
    text = _read(CI_WORKFLOW)
    # Rows read "--expected-tests 126 --expected-suites 34 --expected-runner PRG_X".
    rows = re.findall(
        r"--expected-tests\s+(\d+)\s+--expected-suites\s+(\d+)\s+"
        r"--expected-runner\s+" + re.escape(runner) + r"",
        text)
    if not rows:
        return [Finding("inventory", "warning", CI_WORKFLOW.name,
                        f"{runner} has {tests} tests / {suites} suites in source "
                        f"but no --expected-tests row")]
    findings = []
    for stated_tests, stated_suites in rows:
        if (int(stated_tests), int(stated_suites)) != (tests, suites):
            findings.append(Finding(
                "inventory", "error", CI_WORKFLOW.name,
                f"{runner}: workflow expects {stated_tests} tests / "
                f"{stated_suites} suites, source has {tests} / {suites}"))
    return findings


def check_parity(root: Path, profile: str = "full") -> list[Finding]:
    """A chain in several languages is the same chain in each.

    Compares the ST twin against every `FB_<LANG>_<Name>` rendition beside it:
    which steps exist, and where each one can go. Both are read from the
    artifact - the ST `CASE` labels and `M_Advance` targets, the ladder's
    `EQ(_step, N)` gates and `MOVE … -> _step` targets - so a rendition that
    quietly stopped agreeing is a finding rather than a surprise.
    """
    findings: list[Finding] = []
    try:
        from ld_dump import gate_step                # noqa: F401  (import check)
        import xml.etree.ElementTree as ET
        from ld_dump import split_networks           # the public reader, not the generator
    except Exception as error:                        # pragma: no cover
        return [Finding("parity", "error", "tools", f"cannot load LD reader: {error}")]

    for path in _sources(root):
        if path.suffix == ".TcPOU" and path.stem.startswith("FB_SFC_"):
            findings += _check_chart(path)
            continue
        prefix = re.match(r"FB_(LD)_(\w+)$", path.stem)
        if not prefix or path.suffix != ".TcPOU":
            continue
        twin = path.with_name(f"FB_{prefix.group(2)}.TcPOU")
        if not twin.is_file():
            findings.append(Finding("parity", "warning", path.name,
                                    f"no ST twin {twin.name} to compare against"))
            continue
        st = _st_chain(_read(twin))
        ld = _ld_chain(_read(path), split_networks, ET)
        for step in sorted(set(st) - set(ld)):
            findings.append(Finding("parity", "error", path.name,
                                    f"step {step} exists in {twin.name} but not here"))
        for step in sorted(set(ld) - set(st)):
            findings.append(Finding("parity", "error", path.name,
                                    f"step {step} exists here but not in {twin.name}"))
        for step in sorted(set(st) & set(ld)):
            if st[step] != ld[step]:
                findings.append(Finding(
                    "parity", "error", path.name,
                    f"step {step} goes to {sorted(ld[step])} here but "
                    f"{sorted(st[step])} in {twin.name}"))
        findings += _check_step_effects(path, twin, split_networks, ET)
        findings += _call_findings(path, twin.name, _st_step_calls(_read(twin)),
                                   _ld_step_calls(_read(path), split_networks, ET))
    return findings


# Steps a chart adds to show a native parallel divergence. They exist in no twin,
# so they are named here; any other extra step is a finding.
CHART_EXAMPLE_STEPS = {"FB_SFC_PressDemoAuto": {250, 300, 310}}

METHOD_CALL = re.compile(r"\b((?:[A-Za-z_]\w*\.)*M_\w+)\s*\(")


def _st_branches(text: str) -> dict[int, str]:
    """`CASE _step OF` label -> that branch's code, without line comments."""
    body = re.search(r"CASE _step OF(.*?)\nELSE", text, re.S)
    if not body:
        return {}
    parts = re.split(r"\n    (\d+):", body.group(1))[1:]
    return {int(number): re.sub(r"//[^\n]*", "", branch)
            for number, branch in zip(parts[0::2], parts[1::2])}


def _calls(code: str) -> set[str]:
    # M_Advance is the ST form of a transition; the other languages draw it.
    return set(METHOD_CALL.findall(code)) - {"M_Advance"}


def _st_step_calls(text: str) -> dict[int, set[str]]:
    return {step: _calls(code) for step, code in _st_branches(text).items()}


def _ld_step_calls(text: str, split_networks, ET) -> dict[int, set[str]]:
    """`EQ(_step, N)` gate -> the methods its rung calls."""
    from ld_dump import gate_step

    calls: dict[int, set[str]] = {}
    for raw in split_networks(text)[1]:
        network = ET.fromstring(raw)
        step = gate_step(network)
        if step is not None:
            names = {(kind.text or "").strip('"')
                     for kind in network.iter("v") if kind.get("n") == "BoxType"}
            calls[step] = {name for name in names
                           if name.rpartition(".")[2].startswith("M_")}
    return calls


def _call_findings(path: Path, twin: str, st: dict[int, set[str]],
                   other: dict[int, set[str]]) -> list[Finding]:
    """Every step calls the same methods in both renditions."""
    findings = []
    for step in sorted(set(st) & set(other)):
        for name in sorted(st[step] - other[step]):
            findings.append(Finding("parity", "error", path.name,
                                    f"step {step} calls {name} in {twin} but not here"))
        for name in sorted(other[step] - st[step]):
            findings.append(Finding("parity", "error", path.name,
                                    f"step {step} calls {name} here but not in {twin}"))
    return findings


def _check_chart(path: Path) -> list[Finding]:
    """An SFC chart has its ST twin's steps, transitions and calls, and every
    transition waits for a result its source step can produce."""
    from sfc_dump import chart_graph

    def error(text: str) -> None:
        findings.append(Finding("parity", "error", path.name, text))

    findings: list[Finding] = []
    text = _read(path)
    try:
        steps, edges = chart_graph(text)
    except ValueError as problem:
        error(str(problem))
        return findings
    actions = {name: re.sub(r"//[^\n]*", "", code) for name, code in re.findall(
        r'<Action Name="([^"]+)".*?<ST><!\[CDATA\[(.*?)\]\]></ST>', text, re.S)}
    code = {step: actions.get(named.get("MainAction", ""), "")
            for step, named in steps.items()}

    for source, target, condition in sorted(edges):
        # Inside a fork each leg has its own result; a step answers for the one
        # it writes, and a join also names the other legs' results.
        written = set(re.findall(r"\b(_retVal|_conRetVal\[\d+\])\s*:=", code[source]))
        for name, wanted in re.findall(
                r"\b(_retVal|_conRetVal\[\d+\])\s*=\s*E_StepResult\.(\w+)", condition):
            if name not in written and " AND " in condition and written:
                continue
            produced = re.findall(re.escape(name) + r"\s*:=\s*([^;]+);", code[source])
            if not any(value.strip() == f"E_StepResult.{wanted}"
                       or (wanted == "ADVANCE" and re.match(r"[\w.]+\s*\(", value.strip()))
                       for value in produced):
                error(f"transition {source} to {target} waits for {name} = {wanted}, "
                      f"which step {source} never produces")

    twin = path.with_name(path.name.replace("FB_SFC_", "FB_", 1))
    if not twin.is_file():
        findings.append(Finding("parity", "warning", path.name,
                                f"no ST twin {twin.name} to compare against"))
        return findings
    source_text = _read(twin)
    st = _st_chain(source_text)
    extra = CHART_EXAMPLE_STEPS.get(path.stem, set())
    for step in sorted(set(st) - set(steps)):
        error(f"step {step} exists in {twin.name} but not here")
    for step in sorted(set(steps) - set(st) - extra):
        error(f"step {step} exists here but not in {twin.name}")

    def reach(step: int, seen: frozenset[int] = frozenset()) -> set[int]:
        """Twin steps reachable from here through example steps only."""
        found: set[int] = set()
        for origin, target, _ in edges:
            if origin == step and target in extra and target not in seen:
                found |= reach(target, seen | {target})
            elif origin == step and target not in extra:
                found.add(target)
        return found

    for step in sorted(set(st) & set(steps)):
        direct = {t for origin, t, _ in edges if origin == step and t not in extra}
        if not (direct <= st[step] <= reach(step)):
            error(f"step {step} goes to {sorted(direct)} here but "
                  f"{sorted(st[step])} in {twin.name}")
    findings += _call_findings(path, twin.name, _st_step_calls(source_text),
                               {step: _calls(body) for step, body in code.items()})
    return findings


def _check_step_effects(path: Path, twin: Path, split_networks, ET
                        ) -> list[Finding]:
    """Every step writes the same SHARED state in both renditions.

    Same steps and same transitions is not the same chain: `FB_LD_PressDemoAuto`
    step 190 matched its ST twin on both and still dropped
    `_startLatched := FALSE`, so the two-hand abort returned to the wait step
    with the start still latched and the cycle ran again, forever. Nothing
    caught it - which is why this compares what each step DOES, not just where
    it goes.

    Only state that escapes the chain is compared: the roots the ST twin
    declares `REFERENCE TO` (child modules, published outputs, the Unit's
    latch). A rendition's own locals are excluded on purpose - `_partProcessed`
    in ST is `_processed` in ladder, and naming scratch differently is not a
    divergence.

    A PLAIN ladder coil is exempt everywhere: it writes its rail's value every
    scan, so it already drives the symbol FALSE in every other step and the ST
    twin's explicit clears have no ladder counterpart to find. Set/Reset coils
    latch, so those ARE compared step by step.
    """
    from ld_dump import _value

    st_text, ld_text = _read(twin), _read(path)
    roots = _reference_roots(st_text)
    if not roots:
        return []
    st_writes = _st_step_writes(st_text, roots)
    ld_writes, continuous = _ld_step_writes(ld_text, split_networks, ET, _value)

    findings: list[Finding] = []
    for step in sorted(set(st_writes) & set(ld_writes)):
        for name in sorted(st_writes[step] - ld_writes[step]):
            if name.split(".")[0] in continuous:
                continue
            findings.append(Finding(
                "parity", "error", path.name,
                f"step {step} assigns {name} in {twin.name} but no coil here "
                f"writes it - the ladder rung silently drops that effect"))
    return findings


def _reference_roots(text: str) -> set[str]:
    """Names the ST chain declares `REFERENCE TO`: the state that outlives it."""
    declaration = re.search(r"FUNCTION_BLOCK.*?END_VAR\]\]", text, re.S)
    if not declaration:
        return set()
    roots: set[str] = set()
    for line in declaration.group(0).splitlines():
        line = re.sub(r"//.*", "", line)
        if "REFERENCE TO" not in line:
            continue
        names = line.partition(":")[0]
        roots.update(name.strip() for name in names.split(",") if name.strip())
    return roots


def _st_step_writes(text: str, roots: set[str]) -> dict[int, set[str]]:
    """`CASE _step OF` label -> the shared symbols that branch assigns."""
    body = re.search(r"CASE _step OF(.*?)\nELSE", text, re.S)
    if not body:
        return {}
    parts = re.split(r"\n    (\d+):", body.group(1))[1:]
    writes: dict[int, set[str]] = {}
    for number, branch in zip(parts[0::2], parts[1::2]):
        branch = re.sub(r"//[^\n]*", "", branch)
        # A statement lvalue, never a named argument: `Foo(Bar := x)` binds a
        # parameter and assigns nothing.
        lvalues = set(re.findall(
            r"(?:^|;|\bTHEN\b|\bELSE\b|\bDO\b)\s*([A-Za-z_][\w.]*)\s*:=",
            branch, re.M))
        writes[int(number)] = {n for n in lvalues if n.split(".")[0] in roots}
    return writes


def _ld_step_writes(text: str, split_networks, ET, _value
                    ) -> tuple[dict[int, set[str]], set[str]]:
    """(`EQ(_step, N)` gate -> symbols its rung writes, continuously-driven roots)."""
    from ld_dump import gate_step

    per_step: dict[int, set[str]] = {}
    continuous: set[str] = set()
    _, networks, _, _ = split_networks(text)
    for raw in networks:
        network = ET.fromstring(raw)
        written: set[str] = set()
        for node in network.iter("o"):
            for slot in node.findall(
                    "./o[@n='OutputItems']/l2[@n='OutputItems']/o"):
                name = (_value(slot, "Operand") or "").strip('"')
                if not name:
                    continue
                written.add(name)
                flags = slot.find("./o[@n='Flags']")
                if (node.get("t") == "BoxTreeAssign" and flags is not None
                        and (_value(flags, "Flags") or "0") == "0"):
                    continuous.add(name.split(".")[0])
            # A box output bound to a variable (`M_TryIssue` -> `_doStep`).
            for slot in node.findall("./l2[@n='OutputItems']/o"):
                operand = slot.find("./o[@n='Operand']")
                if operand is None:
                    continue
                name = (_value(operand, "Operand") or "").strip('"')
                if name:
                    written.add(name)
        step = gate_step(network)
        if step is not None:
            per_step[step] = written
    return per_step, continuous


def _st_chain(text: str) -> dict[int, set[int]]:
    """`CASE _step OF` label -> the set of steps `M_Advance` can reach."""
    body = re.search(r"CASE _step OF(.*?)\nELSE", text, re.S)
    if not body:
        return {}
    parts = re.split(r"\n    (\d+):", body.group(1))[1:]
    chain: dict[int, set[int]] = {}
    for number, branch in zip(parts[0::2], parts[1::2]):
        advance = re.search(r"M_Advance\((.*?)\);", branch, re.S)
        chain[int(number)] = ({int(n) for n in re.findall(r":=\s*(\d+)", advance.group(1))}
                              if advance else set())
    return chain


def _ld_chain(text: str, split_networks, ET) -> dict[int, set[int]]:
    """`EQ(_step, N)` gate -> the set of steps its `MOVE … -> _step` can write."""
    chain: dict[int, set[int]] = {}
    _, networks, _, _ = split_networks(text)
    for raw in networks:
        root = ET.fromstring(raw)
        gate, targets = None, set()
        for box in root.iter("o"):
            # A box is a node carrying a BoxType; testing t="BoxTreeBox" misses
            # every one a `<l2 … cet="BoxTreeBox">` typed collectively.
            kind = box.find("./v[@n='BoxType']")
            if kind is None:
                continue
            operands = [(o.find("./o[@n='Operand']/v[@n='Operand']").text or "").strip('"')
                        for o in box.findall("./l2[@n='InputItems']/o")
                        if o.get("t") == "BoxTreeOperand"]
            if kind.text == '"EQ"' and len(operands) == 2 and operands[0] == "_step":
                gate = int(operands[1])
            elif kind.text == '"MOVE"':
                written = [o.find("./v[@n='Operand']") for o in
                           box.findall("./o[@n='OutputItems']/l2[@n='OutputItems']/o")]
                if any(w is not None and w.text == '"_step"' for w in written):
                    targets.add(int(operands[-1]))
        if gate is not None:
            chain[gate] = targets
    return chain


# ---------------------------------------------------------------------------


def emit_stubs(missing: dict[str, set[str]]) -> str:
    """Dart map entries for the missing keys, so filling the catalogue is paste."""
    lines = ["  // Generated by tools/check_consistency.py --emit.",
             "  // Replace every TODO with operator-facing English before shipping."]
    for key in sorted(missing):
        origin = sorted(missing[key])[0]
        lines.append(f"  '{key}': 'TODO',  // {origin}")
    return "\n".join(lines)


# --------------------------------------------------------------- read surface

HMI_MAPPER = Path("FraktalCore/HMI/lib/data/opcua_snapshot_mapper.dart")
# The panel registry's reader is shared with the web gateway. Its caller names
# the rows' path, so the scan is told that one binding.
HMI_PANEL_READER = Path("FraktalCore/HMI/packages/fraktal_cluster/lib/src/panel_registry_reader.dart")
AB_TOOLS = Path("FraktalCore/PLC/Allen-Bradley/tools")
SIEMENS_ROOT = Path("FraktalCore/PLC/Siemens")
SIEMENS_SOURCES = ("Library/RuntimeCandidate", "Starter", "Examples/PressDemo")

# Two reasons, not fifty opinions. Anything outside the Phase 4 projection is
# absent for the same reason, and saying so once keeps this table a statement
# of fact rather than a place to invent a roadmap.
_DEFERRED = ("a recorded deferral in Specification/AllenBradley/AB_BINDING_LOG.md")
_NOT_PROJECTED = ("outside the Phase 4 projection, which publishes the "
                  "manifest, module status and the command mailbox")

# What the AB binding does not publish, one entry per absent CAPABILITY rather
# than per field. Enumerating the 200-odd suffixes would be a list nobody
# reads; naming the record is a claim someone can check. An entry matches a
# read suffix that equals it, or continues with '/' or '['.
AB_ABSENT = {
    "ControlPower": _DEFERRED,
    # the pre-§8.11.4 name; the client reads TimeClass first, which AB publishes
    "CurrentStep/Class": _NOT_PROJECTED,
    "Profiler/LastCycle/Steps[*]/Class": _NOT_PROJECTED,
    "Profiler/StepStats[*]/Class": _NOT_PROJECTED,
    "Held": ("the kernel holds (Core.Held) and the diagnostic says so, but the flag "
             "itself is not projected; adding it changes the released contract"),
    "HostEvents": "the reference declaration does not enable the optional host ring",
    "Nameplate": "the reference declaration has no commissioned asset nameplate",
    "OutImm/Curve": ("no AB module type publishes a curve record: FB_CurveMonitor is "
                     "a recorded gap in AB_MISSING_FEATURES_HANDOVER"),
    "Panels": ("the HMI panel registry is optional (Core 3.10.3) and the "
               "AB binding does not carry it yet"),
    "Part": "the reference declaration does not inject the optional local carrier",
    "RunningPublished": ("the projection derives Status/State from the "
                         "context's Running rather than republishing it"),
    "Safety": _DEFERRED,
    "SignalTower": "the bench press has no signal tower",
    "Status/ControlDomainId": _DEFERRED,
    "Status/DescriptionKey": ("the manifest carries the display name key, "
                              "which is what the projection publishes"),
    "Status/TileEnable": _NOT_PROJECTED,
    "StopPendingPublished": _NOT_PROJECTED,
    "SystemHealth/FanAvailable": "a Logix controller reports no fan state",
    "SystemHealth/StorageAvailable": "a Logix controller reports no storage state",
    "Topology/Nodes[*]/Channels[*]/UnitCode": (
        "AB channels carry unit text only; the Core 0.26 code is a recorded gap "
        "in AB_MISSING_FEATURES_HANDOVER"),
}

# Published for `opcua_repository.dart`, which writes the request and polls the
# response. The snapshot mapper never reads it, and that is correct.
#
# `Status/ConfigRev` is here for a second reason worth stating: the repository
# does not read it by NAME at all. `_configRevSignature()` scans the whole
# value map for keys ending in `/ConfigRev` and hashes them, so no static scan
# of that file can see the read either. The gate cannot judge this one, so it
# is declared rather than guessed at.
AB_PUBLISHED_FOR_REPOSITORY = ("HmiRequest/", "HmiResponse/",
                               "Status/ConfigRev")

# Published for a consumer the standard itself names, outside any HMI. Each
# carries the clause that names it; an entry the projection no longer
# publishes is reported stale, so this cannot quietly become a hiding place.
AB_PUBLISHED_FOR_HOSTS = {
    **dict.fromkeys(('Line/Role', 'Line/LineId', 'Line/OwnerId', 'Line/Revision',
                    'Line/Stale', 'Line/LastUpdatedAt', 'Line/AppliedRevision'),
                    'Core §3.8e: owner identity, revision and update quality for line consumers'),
    'ShiftClosedSequence': 'Core §8.5.2: controller-owned closure sequence for a northbound sink',
    'Access/LoginPrehashRounds': 'Core §7.7 / AB §7.7.1: the gateway writer reads '
                                'the controller derivation profile before LOGIN',
    'ConfigSetDocumentLine': 'Core §3.8b: the Phase 6 set fixture verifies the requested export line',
    "Features/CaptureEnabled": "Core §3.8c/§3.10.1: hosts discover registered "
                               "captures; the Phase 6 fixture reads this flag",
    "Oee/RunMs": "Core §8.5.1: the buckets are published so a deployment "
                 "that schedules production differently re-derives A",
    "Oee/DownMs": "Core §8.5.1: as Oee/RunMs",
    "Oee/IdleMs": "Core §8.5.1: tracked and published, excluded from A",
}


def _mapper_surface(text: str) -> tuple[set[str], set[str], list[str]]:
    """Every node path `opcua_snapshot_mapper.dart` reads, resolved.

    The mapper names most of what it reads through a prefix variable rebound in
    each loop, so a position-blind scan attributes every read to the last
    binding in the file. Resolution here is positional, and anything that does
    not resolve is RETURNED as unresolved rather than dropped - a reader that
    quietly reports less than it read is the defect this gate exists to catch,
    and the reader that found the last one had shipped it twice.
    """
    bind_indexed = re.compile(r"final\s+(\w+)\s*=\s*"
                              r"_(?:indexedPrefix|arrayElement)\("
                              r"\s*values\s*,\s*'([^']*)'")
    bind_literal = re.compile(r"final\s+(\w+)\s*=\s*'([^']*)'\s*;")
    array_read = re.compile(r"_arrayElement\(\s*values\s*,\s*'([^']*)'")
    direct = re.compile(r"values\[\s*'([^']*)'\s*\]")
    scan = re.compile(r"\.endsWith\('/([^']*)'\)")
    alarm_call = re.compile(r"_alarmEvent\(\s*values\s*,\s*(\w+)")

    # Optional current readings are keyed by the field's published manifest
    # Item, rather than by a fixed member name. Recognize only the actual
    # capability loop and readable scalar pattern, then record its authority
    # leaves. Missing current values use the manifest's ValueText. An arbitrary
    # dynamic path elsewhere must still be reported unresolved.
    capability_read = re.compile(
        r"for\s*\(final field in configByModulePath\[path\]\s*\?\?\s*"
        r"const <CfgField>\[\]\)\s*(?://[^\n]*\n\s*)*"
        r"if\s*\(values\[\s*'\$base/\$\{field.name\}'\s*\]"
        r"\s*case final Object measured\s*when field.readable")
    capability_reads = {text.index("values[", hit.start(), hit.end())
                        for hit in capability_read.finditer(text)}

    # `_alarmEvent` reads through a parameter, so its reads belong to whatever
    # each call site passed. Lift its body out and expand it per call site.
    alarm_suffixes: list[str] = []
    body = re.search(r"AlarmEvent\?\s+_alarmEvent\(.*?\n\}", text, re.S)
    if body:
        token = "$prefix/"
        alarm_suffixes = [hit.group(1)[len(token):]
                          for hit in direct.finditer(body.group(0))
                          if hit.group(1).startswith(token)]
        # Having expanded those reads at the call sites, blank the body so the
        # positional scan does not ALSO attribute them to whatever `prefix`
        # happened to be bound last. `_alarmEvent` is defined near the end of
        # the file, after the fieldbus loop, so that stray attribution landed
        # on bus nodes and invented thirteen alarm fields for them. Blanked in
        # place, so every other offset still means what it meant.
        text = (text[:body.start()] + " " * (body.end() - body.start())
                + text[body.end():])

    events: list[tuple[int, str, str, str]] = []
    for hit in bind_indexed.finditer(text):
        events.append((hit.start(), "bind", hit.group(1),
                       hit.group(2).rstrip("/") + "[*]"))
    for hit in bind_literal.finditer(text):
        events.append((hit.start(), "bind", hit.group(1), hit.group(2)))
    for hit in direct.finditer(text):
        if hit.start() in capability_reads:
            for leaf in ('Scope', 'Item', 'ValueText'):
                events.append((hit.start(), "read", "",
                               "$base/HmiResponse/ConfigPage/Entries[*]/" + leaf))
            continue
        events.append((hit.start(), "read", "", hit.group(1)))
    for hit in array_read.finditer(text):
        events.append((hit.start(), "read", "", hit.group(1) + "[*]"))
    for hit in scan.finditer(text):
        events.append((hit.start(), "read", "", "$base/" + hit.group(1)))
    for hit in alarm_call.finditer(text):
        for suffix in alarm_suffixes:
            events.append((hit.start(), "read", "",
                           "$" + hit.group(1) + "/" + suffix))
    events.sort(key=lambda event: event[0])

    def resolve(key: str, env: dict[str, str], depth: int = 0) -> str:
        if depth > 8:
            return key
        head = re.match(r"\$(\w+)(.*)$", key)
        if not head:
            return key
        name, rest = head.group(1), head.group(2)
        if name == "base":
            return rest.lstrip("/")
        if name not in env:
            return key
        joiner = "" if not rest or rest.startswith("/") else "/"
        return resolve(env[name].rstrip("/") + joiner + rest, env, depth + 1)

    env: dict[str, str] = {}
    modules: set[str] = set()
    topology: set[str] = set()
    unresolved: list[str] = []
    for _, kind, name, value in events:
        if kind == "bind":
            env[name] = value
            continue
        resolved = re.sub(r"\[\$?\w+\]", "[*]", resolve(value, env))
        if resolved.startswith("$topology/"):
            topology.add(resolved[len("$topology/"):])
        elif resolved.startswith("Topology/"):
            # The discovery scan `endsWith('/Topology/NodeCount')` looks for
            # the fieldbus root wherever it hangs, so it belongs to that
            # surface and not to whatever module base it resolved against.
            topology.add(resolved[len("Topology/"):])
        elif "$" in resolved:
            unresolved.append(resolved)
        elif resolved:
            modules.add(resolved)
    return modules, topology, sorted(set(unresolved))


AB_SURFACE_FILE = Path("Specification/AllenBradley/AB_PUBLISHED_READ_SURFACE.json")


def _ab_surface() -> dict[str, set[str]]:
    """The frozen reference publication surface checked against the HMI mapper."""
    if not AB_SURFACE_FILE.is_file():
        raise FileNotFoundError(f"{AB_SURFACE_FILE} is missing")
    import json
    data = json.loads(AB_SURFACE_FILE.read_text(encoding="utf-8"))
    return {
        "published": set(data.get("published", [])),
        "topology": set(data.get("topology", [])),
    }


def _ab_projection() -> dict:
    """The reference station's published read surface as seen by connected clients.

    Derived from the canonical publication surface in AB_PUBLISHED_READ_SURFACE.json.
    """
    surface = _ab_surface()
    values = {
        "Press/AirPressureMonitor/Status/Name": "AirPressureMonitor",
        "Press/Status/Name": "Press",
    }
    for p in surface["published"]:
        values[f"Press/{p}"] = 0
    for t in surface["topology"]:
        values[f"PressFieldbus/Topology/{t}"] = 0
    return {"values": values}


def _ab_published() -> set[str]:
    """Suffixes published under a module, module-relative."""
    return _ab_surface()["published"]


def _ab_topology() -> set[str]:
    """Suffixes published under its own fieldbus root."""
    return _ab_surface()["topology"]


def _absent_reason(suffix: str) -> str | None:
    for prefix, reason in AB_ABSENT.items():
        if suffix == prefix or suffix.startswith(prefix + "/") \
                or suffix.startswith(prefix + "["):
            return reason
    return None


def check_read_surface(root: Path, profile: str = "full") -> list[Finding]:
    """Every node the HMI reads is published by AB, or declared absent here.

    The HMI is generic: it reads what a conforming station publishes, and a
    node that is simply missing renders as a default. That is the right runtime
    behaviour and a terrible development one - a projection can stop publishing
    something and every screen keeps working, slightly wrong.
    `SupportedModesPublished` went missing exactly that way, and the symptom
    was a mode bar offering one mode, three layers from the cause.

    The public profile skips it by name (PUBLIC_SKIPS): the AB projection it
    compares against is not part of the free edition.
    """
    if profile == "public":
        return []
    findings: list[Finding] = []
    where = str(HMI_MAPPER)
    gate = Path(__file__).name
    if not HMI_MAPPER.is_file():
        return [Finding("readsurface", "error", where,
                        "the HMI snapshot mapper is missing - this gate reads "
                        "it from the repository root, not from --root")]
    modules, topology, unresolved = _mapper_surface(_read(HMI_MAPPER))
    panels, _, errors = _mapper_surface(
        _read(HMI_PANEL_READER).replace("rowPrefix(i)", "'$panels/Rows[i]'"))
    modules |= panels
    unresolved += errors
    # The set dialog's data is consumed by the repository after a mailbox ack,
    # outside the snapshot mapper. Parse those actual reads with the same path
    # resolver, so a dropped catalog leaf cannot hide behind a blanket excuse.
    repository = _read(HMI_MAPPER.with_name('opcua_repository.dart'))
    for method in ('listConfigSets', 'configSetRejection', 'login', '_exportDocument'):
        body = re.search(r'Future<[^\n]+>\s+' + method + r'\(.*?\n  \}', repository, re.S)
        if body:
            consumed, _, errors = _mapper_surface(body.group(0))
            modules.update(consumed)
            unresolved.extend(errors)
    for key in unresolved:
        findings.append(Finding(
            "readsurface", "error", where,
            f"cannot resolve which node this reads: {key!r}. Teach "
            "_mapper_surface the binding rather than letting the gate check "
            "less than the mapper reads"))

    try:
        published = _ab_published()
    except Exception as exc:
        return findings + [Finding(
            "readsurface", "error", str(AB_TOOLS),
            f"cannot build the AB projection offline ({type(exc).__name__}: "
            f"{exc}), so nothing was compared. Fix the import rather than "
            "letting the gate pass by checking nothing")]

    # The fieldbus hangs off its own root, so it is compared against its own
    # published set rather than against the module suffixes.
    fieldbus = _ab_topology()
    for suffix in sorted(topology - fieldbus):
        if _absent_reason("Topology/" + suffix):
            continue
        findings.append(Finding(
            "readsurface", "error", where,
            f"the HMI reads 'Topology/{suffix}' and the AB projection neither "
            "publishes it nor declares it absent"))
    for suffix in sorted(fieldbus - topology):
        findings.append(Finding(
            "readsurface", "warning", "AB_PUBLISHED_READ_SURFACE.json",
            f"the AB projection publishes 'Topology/{suffix}' and the HMI "
            "never reads it - surface nobody pays for"))

    for suffix in sorted(modules):
        if suffix in published or _absent_reason(suffix):
            continue
        findings.append(Finding(
            "readsurface", "error", where,
            f"the HMI reads '<module>/{suffix}' and the AB projection neither "
            "publishes it nor declares it absent - publish it, or add it to "
            "AB_ABSENT with the reason"))

    # An entry is judged against the surface it names: a 'Topology/...' entry
    # against the fieldbus reads and publications, everything else against the
    # module ones. Judging both against the module surface alone reported every
    # fieldbus absence as unread, which only stayed hidden while there was none.
    reads = modules | {"Topology/" + s for s in topology}
    publications = published | {"Topology/" + s for s in fieldbus}
    for prefix, reason in sorted(AB_ABSENT.items()):
        covered = {s for s in reads
                   if s == prefix or s.startswith(prefix + "/")
                   or s.startswith(prefix + "[")}
        if not covered:
            findings.append(Finding(
                "readsurface", "error", gate,
                f"AB_ABSENT declares '{prefix}' absent ({reason}) but the HMI "
                "no longer reads it - delete the entry"))
        conflict = sorted(covered & publications)
        if conflict:
            findings.append(Finding(
                "readsurface", "error", gate,
                f"AB_ABSENT declares '{prefix}' absent but the projection "
                f"publishes {conflict[0]!r} - the reason is stale"))

    for suffix, reason in sorted(AB_PUBLISHED_FOR_HOSTS.items()):
        if suffix not in published:
            findings.append(Finding(
                "readsurface", "error", "check_consistency.py",
                f"AB_PUBLISHED_FOR_HOSTS declares '{suffix}' published ({reason}) "
                "but the projection does not publish it - the entry is stale"))
    for suffix in sorted(published - modules):
        if (suffix.startswith(AB_PUBLISHED_FOR_REPOSITORY)
                or suffix in AB_PUBLISHED_FOR_HOSTS):
            continue
        findings.append(Finding(
            "readsurface", "warning", "AB_PUBLISHED_READ_SURFACE.json",
            f"the AB projection publishes '<module>/{suffix}' and no HMI "
            "client reads it - either something is meant to and does not, or "
            "it is surface nobody pays for"))
    return findings


def check_generated(root: Path, profile: str = "full") -> list[Finding]:
    """Generated reference pages equal what their generators render now.

    COMPATIBILITY.md (tools/compatibility.py) and the module catalog
    (tools/module_catalog.py) are published as wiki pages; an edited source
    whose page was not regenerated publishes a stale fact. Both generators
    read only trees the free edition carries, so this runs in both profiles.
    The reason catalog is a Dart output, checked by
    `dart run tool/generate_reason_catalog.dart --check` in CI.
    """
    # The sibling generators, imported the way this module was: as
    # tools.<name> under the test runner, as plain scripts from the CLI.
    if __package__:
        compatibility = importlib.import_module(f"{__package__}.compatibility")
        module_catalog = importlib.import_module(f"{__package__}.module_catalog")
    else:
        tools = str(Path(__file__).resolve().parent)
        if tools not in sys.path:
            sys.path.insert(0, tools)
        compatibility = importlib.import_module("compatibility")
        module_catalog = importlib.import_module("module_catalog")
    findings: list[Finding] = []
    data = __import__("json").loads(compatibility.SOURCE.read_text(encoding="utf-8"))
    page = compatibility.TARGET
    if not page.is_file() or page.read_bytes() != compatibility.render(data).encode("utf-8"):
        findings.append(Finding("generated", "error", "Specification/COMPATIBILITY.md",
                                "stale: run python tools/compatibility.py"))
    findings += _library_versions(data)
    items = module_catalog.modules()
    problems = module_catalog.problems(items, data["modules"])
    findings += [Finding("generated", "error", "Specification/compatibility.json", p) for p in problems]
    catalog = module_catalog.TARGET
    if not problems and (not catalog.is_file()
                         or catalog.read_bytes() != module_catalog.render(items, data["modules"]).encode("utf-8")):
        findings.append(Finding("generated", "error", catalog.relative_to(module_catalog.ROOT).as_posix(),
                                "stale: run python tools/module_catalog.py"))
    return findings


TC3_FRAMEWORK = Path("FraktalCore/PLC/TwinCAT/Framework")


def _library_versions(data: dict, framework: Path = TC3_FRAMEWORK) -> list[Finding]:
    """The library versions the TwinCAT starter requires are the ones in source."""
    findings: list[Finding] = []
    required = data["components"]["starter-tc3"]["requires"]
    for name in ("Fraktal_Core", "Fraktal_Modules"):
        project = framework / name / f"{name}.plcproj"
        match = re.search(r"<ProjectVersion>([^<]+)</ProjectVersion>", _read(project))
        source = match.group(1) if match else "none"
        if source != required.get(name):
            findings.append(Finding(
                "generated", "error", "Specification/compatibility.json",
                f"starter-tc3 requires {name} {required.get(name)}, "
                f"{project.name} is {source}"))
    return findings


HMI_CONTRACT = Path("Specification/HMI_CONTRACT.md")
HMI_GUIDES = Path("Specification/Guides/HMI")
# Guides whose links are checked too (the station guides link the bindings and
# Core the same way); only the HMI guides count towards contract coverage.
LINKED_GUIDES = (Path("Specification/Guides/Station"),)
# Contract sections no task guide explains, because they are about the
# contract itself rather than something an operator or administrator does.
# The HMI developer README links them instead.
CONTRACT_META_SECTIONS = {
    "array-bounds-across-bindings-d2-canonical-unification",
    "known-deferred-tracked",
}
MD_LINK = re.compile(r"\]\(([^)\s]+)\)")
FENCE = re.compile(r"^\s*(```|~~~)")


def _heading_slug(text: str) -> str:
    """The anchor GitHub (and the wiki's slugger) derives from a heading."""
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)     # a link keeps its text
    return re.sub(r"[^\w\- ]", "", text.strip().lower()).replace(" ", "-")


def _anchors(path: Path, level: str = "#") -> list[str]:
    """Every heading anchor of a Markdown file, in order, duplicates numbered.

    `level` restricts the result to one heading depth ("##") but numbers
    duplicates across all of them, as the slugger does."""
    seen: dict[str, int] = {}
    found: list[str] = []
    fenced = False
    for line in _read(path).splitlines():
        if FENCE.match(line):
            fenced = not fenced
            continue
        heading = re.match(r"^(#{1,6})\s+(.*?)\s*#*\s*$", line)
        if fenced or not heading:
            continue
        slug = _heading_slug(heading.group(2))
        count = seen.get(slug, 0)
        seen[slug] = count + 1
        if count:
            slug = f"{slug}-{count}"
        if level == "#" or heading.group(1) == level:
            found.append(slug)
    return found


def check_contract_coverage(root: Path, profile: str = "full") -> list[Finding]:
    """Every HMI contract section is explained by at least one HMI guide.

    The guides under Specification/Guides/HMI explain tasks and link the
    contract section that states the rule, instead of restating it. A section
    no guide links is behaviour the manual never mentions. The same pass
    checks that every relative link in a guide reaches a file, and its anchor
    a heading of that file: a renamed heading breaks its links silently.
    Both trees are in the free edition, so this runs in both profiles.
    """
    findings: list[Finding] = []
    if not HMI_CONTRACT.is_file() or not HMI_GUIDES.is_dir():
        return [Finding("contract", "error", HMI_GUIDES.as_posix(),
                        "the HMI contract or the HMI guides are missing")]
    anchors: dict[Path, set[str]] = {}
    linked: set[str] = set()
    contract = HMI_CONTRACT.resolve()
    guides = sorted(HMI_GUIDES.glob("*.md"))
    for folder in LINKED_GUIDES:
        guides += sorted(folder.glob("*.md"))
    for guide in guides:
        fenced = False
        for number, line in enumerate(_read(guide).splitlines(), 1):
            if FENCE.match(line):
                fenced = not fenced
            if fenced:
                continue
            for target in MD_LINK.findall(line):
                if re.match(r"^[a-z][a-z0-9+.-]*:", target):     # http:, mailto:
                    continue
                file, _, anchor = target.partition("#")
                path = (guide.parent / file).resolve() if file else guide.resolve()
                where = f"{guide.as_posix()}:{number}"
                if not path.is_file():
                    findings.append(Finding("contract", "error", where,
                                            f"links {target}, which is not a file"))
                    continue
                if not anchor:
                    continue
                if path.suffix == ".md" and path not in anchors:
                    anchors[path] = set(_anchors(path))
                if path.suffix == ".md" and anchor not in anchors[path]:
                    findings.append(Finding("contract", "error", where,
                                            f"links {target}, which has no such heading"))
                if path == contract and guide.parent == HMI_GUIDES:
                    linked.add(anchor)
    for section in _anchors(HMI_CONTRACT, "##"):
        if section not in linked and section not in CONTRACT_META_SECTIONS:
            findings.append(Finding(
                "contract", "error", f"{HMI_CONTRACT.as_posix()}#{section}",
                "no guide in Specification/Guides/HMI links this section; explain "
                "the task it serves in the guide that owns it"))
    return findings


# Records are kept as they were written; plans and reports describe a moment.
NOT_LIVE = re.compile(r"(^|/)(Evidence|Reports|planning|node_modules|SourceSnapshot)/"
                      r"|_HANDOVER|/tool/screenshots/")
SPEC_REFERENCE = re.compile(     # quoted, or a plain YAML scalar or list item
    r'(?:"|(?<=[:-] ))((?:Specification|FraktalCore|tools)/[^"#*\s]+\.'
    r'(?:md|json|png|yaml|py|dart|slnx?|TcPOU))(?=["#\s]|$)')
# Records the free edition never carries. Its tutorials still name them.
PRIVATE_RECORDS = ("Specification/AllenBradley/", "Specification/Siemens/")


def _live_files(top: Path) -> list[Path]:
    """Files Git tracks (or, in an export with no repository, all files)."""
    listed = subprocess.run(["git", "ls-files", "-z"], cwd=top, capture_output=True)
    names = (listed.stdout.decode("utf-8").split("\0") if listed.returncode == 0
             else [p.relative_to(top).as_posix() for p in top.rglob("*") if p.is_file()])
    return [Path(n) for n in names if n and not NOT_LIVE.search(n) and (top / n).is_file()]


def check_doclinks(root: Path, profile: str = "full", top: Path = Path(".")) -> list[Finding]:
    """Relative links in live documents, and the files that tutorials and
    compatibility.json cite, all exist."""
    findings: list[Finding] = []

    def bad(where: str, message: str) -> None:
        findings.append(Finding("doclinks", "error", where, message))

    for path in _live_files(top):
        name = path.as_posix()
        if path.suffix == ".md":
            # These become the exported edition's own files, so they link from there.
            base = Path(name.removeprefix("export/public-root/")).parent
            fenced = False
            for number, line in enumerate(_read(top / path).splitlines(), 1):
                if FENCE.match(line):
                    fenced = not fenced
                if fenced:
                    continue
                for target in MD_LINK.findall(re.sub(r"`[^`]*`", "", line)):
                    file = target.strip("<>").partition("#")[0].replace("%20", " ")
                    if not file or re.match(r"^[a-z][a-z0-9+.-]*:", file):
                        continue
                    if not any((top / b / file).exists() for b in (base, path.parent)):
                        bad(f"{name}:{number}", f"links {target}, which does not exist")
        elif name.endswith(".steps.yaml") or path.name == "compatibility.json":
            for target in sorted(set(SPEC_REFERENCE.findall(_read(top / path)))):
                if profile == "public" and target.startswith(PRIVATE_RECORDS):
                    continue
                if not (top / target).exists():
                    bad(name, f"cites {target}, which does not exist")
    return findings


# Phrases that deny a release. Records and quoted history may keep them.
STALE_STATUS = re.compile(r"not (?:yet )?released(?! types)|no released runtime|deferred from Alpha 1"
                          r"|draft; Phase 0|does not claim that the .{0,60}starter", re.I)
STATUS_BRANDS = {"starter-tc3": r"TwinCAT|TC3", "starter-tia": r"Siemens|TIA",
                 "starter-ab": r"Allen-Bradley|\bAB\b"}
STATUS_PAGES = re.compile(r"(^|/)(README|AGENTS|QUICK_START|HAND_AUTHORING|AUTHORING_RULES|[A-Z_]*GUIDE"
                          r"|[A-Z_]*DEPLOYMENT|Fraktal_\w+_Part_\w+)\.md$|/Tutorials/.*\.md$")


def check_status(root: Path, profile: str = "full", top: Path = Path(".")) -> list[Finding]:
    """No live entry page calls a released brand unreleased. compatibility.json decides."""
    components = json.loads(_read(top / "Specification/compatibility.json"))["components"]
    released = [words for key, words in STATUS_BRANDS.items() if components[key]["version"]]
    findings = []
    for path in _live_files(top):
        if not STATUS_PAGES.search(path.as_posix()):
            continue
        # A sentence may wrap; a paragraph (or one table row) is the unit.
        for block in re.split(r"\n\s*\n|\n(?=\|)", _read(top / path)):
            stale = STALE_STATUS.search(re.sub(r"\s+", " ", block))
            if stale and any(re.search(words, block) for words in released):
                findings.append(Finding("status", "error", path.as_posix(),
                                        f"says {stale[0]!r} of a brand that compatibility.json lists as released"))
    return findings


CHECKS = {"localization": None, "status": check_status, "doclinks": check_doclinks, "inventory": check_inventory,
          "parity": check_parity, "readsurface": check_read_surface,
          "generated": check_generated, "contract": check_contract_coverage}


def build_parser() -> argparse.ArgumentParser:
    """Separate from main() so the CLI itself is testable.

    The one bug this gate has ever shipped was in argument parsing, not in a
    check, and no test could reach it while the parser was a local.
    """
    parser = argparse.ArgumentParser(description=__doc__,
                                     formatter_class=argparse.RawDescriptionHelpFormatter)
    # No `choices=` here on purpose. With nargs="*", argparse in Python <= 3.12
    # validates the DEFAULT against choices, so an empty default makes the
    # no-argument form - the documented "run everything" invocation - die with
    # "invalid choice: '[]'" and exit 2. Python 3.13+ stopped doing that, which
    # is why this survived: every caller either passed all three check names
    # explicitly or ran a newer interpreter. Validate by hand instead, and keep
    # the same message argparse would have produced.
    parser.add_argument("checks", nargs="*", default=[],
                        metavar="{" + ",".join(sorted(CHECKS)) + "}",
                        help="checks to run (default: all)")
    parser.add_argument("--root", default=str(PLC_ROOT), type=Path)
    parser.add_argument("--strict", action="store_true",
                        help="treat warnings as failures")
    parser.add_argument("--emit", action="store_true",
                        help="print Dart stubs for missing localization keys")
    parser.add_argument("--quiet", action="store_true", help="only findings")
    # The export's CI and hook declare their profile once, in the environment,
    # rather than on every invocation; the run still prints which one it used.
    parser.add_argument("--profile", choices=PROFILES,
                        default=os.environ.get("FRAKTAL_CHECK_PROFILE", "full"),
                        help="full (default): the private home, every input "
                             "required; public: the free-edition export, which "
                             "skips the PUBLIC_SKIPS checks by name and says so. "
                             "Defaults to $FRAKTAL_CHECK_PROFILE when set")
    return parser


def main(argv: list[str]) -> int:
    parser = build_parser()
    args = parser.parse_args(argv[1:])

    if args.profile not in PROFILES:      # argparse does not validate a default
        parser.error(f"FRAKTAL_CHECK_PROFILE={args.profile!r}: "
                     f"choose from {', '.join(PROFILES)}")
    unknown = [c for c in args.checks if c not in CHECKS]
    if unknown:
        parser.error(f"argument checks: invalid choice: {unknown[0]!r} "
                     f"(choose from {', '.join(sorted(CHECKS))})")
    selected = args.checks or sorted(CHECKS)
    findings: list[Finding] = []
    missing: dict[str, set[str]] = {}

    if "localization" in selected:
        local_findings, missing = check_localization(args.root, args.profile)
        findings += local_findings
    for name in selected:
        if name != "localization":
            findings += CHECKS[name](args.root, args.profile)

    if args.emit:
        print(emit_stubs(missing))
        return 0

    if args.profile == "public" and not args.quiet:
        for name in selected:
            if name in PUBLIC_SKIPS:
                print(f"skip  [{name}] public profile: {PUBLIC_SKIPS[name]}")
    for finding in findings:
        print(finding)

    errors = [f for f in findings if f.severity == "error"]
    warnings = [f for f in findings if f.severity == "warning"]
    if not args.quiet:
        profile = "" if args.profile == "full" else f" (profile: {args.profile})"
        print(f"\ncheck_consistency: {len(errors)} error(s), {len(warnings)} warning(s) "
              f"across {', '.join(selected)}{profile}")
        if warnings and not args.strict:
            print("  warnings do not fail this run; use --strict to require them, "
                  "and --emit to generate the missing catalogue entries")
    return 1 if errors or (warnings and args.strict) else 0


if __name__ == "__main__":
    os.chdir(Path(__file__).resolve().parents[1])      # every path here is repo-relative
    raise SystemExit(main(sys.argv))
