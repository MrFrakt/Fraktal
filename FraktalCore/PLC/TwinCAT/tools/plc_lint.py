#!/usr/bin/env python3
"""Fraktal PLC lint — the machine-verifiable rules of Core §1.5 / §5.5 / §6.8.

Core §1.5 makes a CI/lint gate a **shall**: "A CI/lint gate (§5.5, §6.8) shall
check the machine-verifiable requirements — naming, step records, condition
records, and contract usage — on every commit."

This checks the rules that are decidable from source text alone. It is not a
compiler: it cannot resolve library symbols, so it deliberately does not attempt
type checking (that is the XAE/CI compile step, tracked separately).

Rules
  N1  POU/DUT/GVL file basename matches its declared object name.
  N2  Declared objects carry a Fraktal/PLCopen prefix:
        FB_ function block · E_ enum · ST_ struct · I_ interface
        PL_ parameter list · GVL_ global var list · F_ function
  N3  Declaration sections stand in the §5.1 order: input, in-out, output, then
        private. `VAR CONSTANT` may stand first or after `VAR`.
  C1  Defaulted METHOD VAR_INPUT (`x : T := v;`) must be guarded by a
        `{IF defined (FRAKTAL_TC3_4024)}` conditional pragma. Defaulted method
        inputs need TwinCAT >= 3.1.4026; the library targets modern TwinCAT and
        supports 4024 as a legacy profile, so the feature is allowed but the
        legacy form must exist alongside it (see Params/PL_FraktalCompat.TcGVL).
        With `--profile 4024`, ANY defaulted input is reported — guarded or not —
        because that build must contain no 4026-only construct at all.
  C2  No IEC/TwinCAT reserved word as a variable or enumeration identifier.
        These desync the parser and produce a cascade of misleading errors.
  C3  Balanced <Method> open/close tags (guards hand-edited .TcPOU XML).
  C4  Unique GUIDs within a file (a duplicated Id silently shadows an object).
  D1  Shipping concrete modules declare the four physical contract members;
        every `ST_*ParCfg` record starts with `SchemaVersion : UINT`.
  D2  A module's diagnostic is published once, as `Status.Diagnostic` (Core
        §6.9(a)): no `ST_*OutImm` declares a `Diagnostic` member and no code
        writes `OutImm.Diagnostic`. A copy streams the same fact twice and is
        glue every type must remember (§1.1 O1/O4/O9).
  E1  PLC enum ordinals/names match the generic HMI Dart transport enums.
  H1  Concrete module bodies contain only inherited `Cyclic();`; lifecycle-hook
        overrides call `SUPER^` first (except staged `OnModeExit`).
  M1  A concrete module registers every child module it declares; a module with
        children calls `SUPER^` in PrepareRecipe/CommitRecipe/AbortRecipe, or
        the children never see the model change; a module dispatching a
        `Command` enum refuses a value it does not know
        (`E_Reason.UNSUPPORTED_COMMAND`) and hands that `Command` to the base
        for manual commands (`_M_UseCommand`); a module that tags its commands tags
        every one it publishes. Each of these compiles and runs when forgotten.
  C5  Every authored ST `CASE` has an `ELSE` safe reaction.
  C6  `CASE` labels are integral/enum labels, never string literals.
  C8  No SIM-only `Sim*` test hook ships unguarded in a library type. A force
        hook whose only guard is a comment is a bypass in every release build.
  C9  No standard string function (CONCAT, LEN, FIND, MID, LEFT, RIGHT, INSERT,
        DELETE, REPLACE) takes, or assigns into, a string declared wider than
        STRING(255). Measured on 3.1.4026.24: CONCAT cuts at 255 whatever the
        target and LEN reports at most 255, so a wide line built or measured
        with them is silently truncated (IMPLEMENTATION_NOTES §143). Resolves
        names declared in the POU and its methods. A member (`x.Line`) counts
        when any DUT in the tree declares it that wide.
  C7  A guard never dereferences or indexes the symbol it is testing against 0
        in the same condition — TwinCAT does not short-circuit AND/OR, so the
        protected operand is evaluated anyway.
  C10 No `hide` or `TcNoSymbol` attribute inside a PERSISTENT block: TwinCAT
        compiles it with only a warning and the value is not retained.
  C11 No method or function returns, or keeps on its stack, one of the large
        contract records: that overflowed the PLC task stack (§5.7).
  C12 A library type that divides by a REAL checks for finite numbers with the
        `ABS(x) <= ..._FINITE` form; NaN passes `<>` and range comparisons.
  D3  `_M_State` is never called inside IF/CASE/loop: a flag that stops being
        published goes stale and is forced FALSE (§3.12). Test trees are exempt.
  D4  `OPC.UA.DA := '1'` stands only directly before a deployed instance in a
      PROGRAM or a variable in a GVL, never on a type; a stored pointer,
      reference or interface in a POU carries `OPC.UA.DA := '0'` directly
      before it; and a GVL's fieldbus topology is published (Part II §3.10).
  L1  A library declares no type that no object IN that library uses. A struct
      only one application instantiates is that application's contract, not a
      reusable one, and shipping it forces every consumer to carry it.
  T1  A TcUnit test that runs over several scans leaves its last step once it
      called TEST_FINISHED(): TcUnit calls the method again every scan, and a
      parked step cannot assert twice. No two such tests fill the same buffer
      of the suite, because they run at the same time (§5.7).
  P3  Every `Fraktal_*` library pin equals the version that library declares,
        and Fraktal_Modules references Fraktal_Core.
  S1  Every multi-step sequence extends `FB_SequenceBase` and carries the shared
        step/result/advance skeleton.
  S3  A sequence drops a child's `Execute` only under that child's Done, Error
        or Aborted; a running child is let go with `M_ReleaseCommand()`.
  S4  No step a sub-chain publishes from `BaseStepNo` has the number of one of
        the caller's own steps.
  S2  An SFC chart uses `SFCReset` as the base owns it (Use, not Declare, no
        defaults); every step runs an existing action as MainAction and none
        uses EntryAction, which runs once and stalls the chart.
  A1  An EquipmentModule declaration never contains a Unit instance.
  R1  Type reason constants are >=10000 and collision-free repository-wide.
  P1  Project compile inputs resolve, authored sources are listed, XAE system
        projects do not load the same source object through two PLC projects,
        and deployed roots carry an instance-level `OPC.UA.DA := '1'`.
  P2  A project that compiles another project's authored sources borrows every
        object of that tree it references. P1 only proves a manifest lists its
        OWN root completely, so a type moving into a lender's tree keeps P1
        green while breaking the borrower's compile.

Usage
  python FraktalCore/PLC/TwinCAT/tools/plc_lint.py [root ...]   # default: the
                                             # TwinCAT tree this tool lives in
  python FraktalCore/PLC/TwinCAT/tools/plc_lint.py --quiet      # only failures
  python FraktalCore/PLC/TwinCAT/tools/plc_lint.py --profile 4024
                                             # legacy build: no 4026-only feature
Exit status: 0 clean, 1 violations found, 2 bad invocation.
"""
from __future__ import annotations

import argparse
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

# This tool ships inside the binding it lints, so both roots are anchored to the
# file rather than to the working directory: `plc_lint.py` with no arguments
# lints its own tree from anywhere, and rule E1 still finds the HMI enums it
# compares against. cwd-relative defaults silently scanned nothing (exit 2) or,
# worse for E1, skipped the comparison and reported clean.
TWINCAT_ROOT = Path(__file__).resolve().parents[1]
REPO_ROOT = Path(__file__).resolve().parents[4]
DEFAULT_ROOTS = [TWINCAT_ROOT]

# Generated/vendored trees that are not authored source.
SKIP_PARTS = {
    "_Boot", "_ScopeConfig", "_Libraries", "Dependancies", "Release",
    "third_party", ".git",
}

# The object kinds a .plcproj lists as <Compile Include>.
COMPILABLE_SUFFIXES = {".TcPOU", ".TcDUT", ".TcGVL", ".TcIO", ".TcTTO"}

# A Fraktal-prefixed object reference (§4.3). Used to find which borrowed types
# a compiled source actually depends on.
OBJECT_REFERENCE = re.compile(r"\b(?:FB|ST|E|I|PL|GVL|F)_[A-Za-z_]\w*")

OBJECT_TAG = re.compile(r"<(POU|DUT|GVL|Itf)\s+Name=\"([^\"]+)\"", re.I)
METHOD_BLOCK = re.compile(r"<Method\s+Name=\"([^\"]+)\"[^>]*>(.*?)</Method>", re.S | re.I)
VAR_INPUT_BLOCK = re.compile(r"VAR_INPUT(.*?)END_VAR", re.S | re.I)
GUID_ATTR = re.compile(r"\bId=\"(\{[0-9a-fA-F-]+\})\"")
DECL_WITH_DEFAULT = re.compile(r"^\s*([A-Za-z_]\w*)\s*:\s*[^;:=]*:=")
# Conditional pragmas. The legacy switch is one define (PL_FraktalCompat).
LEGACY_DEFINE = "FRAKTAL_TC3_4024"
COMPAT_IF = re.compile(
    r"^\{\s*IF\s+defined\s*\(\s*" + LEGACY_DEFINE + r"\s*\)\s*\}", re.I)
PRAGMA_ELSE = re.compile(r"^\{\s*ELSE\s*\}", re.I)
PRAGMA_END = re.compile(r"^\{\s*END_IF\s*\}", re.I)
# Identifier declarations inside any VAR block (name : TYPE).
DECL_ANY = re.compile(r"^\s*([A-Za-z_]\w*)\s*:\s*[A-Za-z_]")
# A FUNCTION_BLOCK may carry any combination of access/extension qualifiers, not
# just ABSTRACT. Tolerating only ABSTRACT made `FUNCTION_BLOCK INTERNAL FB_X
# EXTENDS FB_Y` parse as name="INTERNAL" with no base, so the object was
# registered under the wrong name and every inheritance-keyed rule (D1/H1/A1/S1)
# silently skipped it — a rule that does not apply is indistinguishable from a
# rule that passes.
FB_QUALIFIER = r"(?:ABSTRACT|FINAL|INTERNAL|PUBLIC|PRIVATE|PROTECTED)"
POU_DECL = re.compile(
    r"FUNCTION_BLOCK\s+((?:" + FB_QUALIFIER + r"\s+)*)([A-Za-z_]\w*)"
    r"(?:\s+EXTENDS\s+([A-Za-z_]\w*))?", re.I)
OUTER_IMPL = re.compile(
    r"</Declaration>\s*<Implementation>\s*<ST><!\[CDATA\[(.*?)\]\]></ST>"
    r"\s*</Implementation>", re.S | re.I)
METHOD_IMPL = re.compile(r"<Implementation>.*?<!\[CDATA\[(.*?)\]\]>.*?</Implementation>",
                         re.S | re.I)
CASE_BLOCK = re.compile(r"\bCASE\b.*?\bEND_CASE\b", re.S | re.I)
WIDE_STRING_DECL = re.compile(
    r"\b((?:[A-Za-z_]\w*\s*,\s*)*[A-Za-z_]\w*)\s*:\s*"
    r"(?:ARRAY\s*\[[^\]]*\]\s*OF\s*)?W?STRING\s*[(\[]\s*(\d+)\s*[)\]]", re.I)
WIDE_RETURN = re.compile(
    r"\bMETHOD\s+(?:(?:" + FB_QUALIFIER + r")\s+)*([A-Za-z_]\w*)\s*:\s*"
    r"W?STRING\s*[(\[]\s*(\d+)\s*[)\]]", re.I)
STRING_FUNCTION_CALL = re.compile(
    r"\b(W?(?:CONCAT|LEN|FIND|MID|LEFT|RIGHT|INSERT|DELETE|REPLACE))\s*\(", re.I)
ST_STRING_LITERAL = re.compile(r"'(?:\$.|[^'$])*'|\"(?:\$.|[^\"$])*\"")
# A comment, or a string literal that must survive comment stripping: `'http://x'`
# is a literal, not a `//` comment.
ST_COMMENT_OR_LITERAL = re.compile(
    r"'(?:\$.|[^'$\n])*'|\"(?:\$.|[^\"$\n])*\"|\(\*.*?\*\)|//[^\n]*", re.S)
ACTION_BLOCK = re.compile(r"<Action\s+Name=\"([^\"]+)\"[^>]*>(.*?)</Action>", re.S | re.I)
PROPERTY_BLOCK = re.compile(r"<Property\s+Name=\"([^\"]+)\"[^>]*>(.*?)</Property>",
                            re.S | re.I)
ACCESSOR_BLOCK = re.compile(r"<(Get|Set)\b[^>]*>(.*?)</\1>", re.S | re.I)
CASE_KEYWORD = re.compile(r"\b(CASE|END_CASE)\b", re.I)
NESTING_KEYWORD = re.compile(r"\b(IF|END_IF|CASE|END_CASE|ELSE)\b", re.I)
STANDARD_STRING_MAX = 255
ENUM_BLOCK = re.compile(
    r"\bTYPE\s+[A-Za-z_]\w*\s*:\s*\((.*?)\)\s*[A-Za-z_]\w*\s*;",
    re.S | re.I)
TYPE_STRUCT = re.compile(r"\bTYPE\s+([A-Za-z_]\w*)\s*:\s*STRUCT(.*?)END_STRUCT",
                         re.S | re.I)
CONST_DINT = re.compile(
    r"^\s*([A-Z][A-Z0-9_]*)\s*:\s*DINT\s*:=\s*(\d+)", re.M)

DECLARATION = re.compile(r"<Declaration><!\[CDATA\[(.*?)\]\]>", re.S)
SECTION_ORDER = ("VAR_INPUT", "VAR_IN_OUT", "VAR_OUTPUT", "VAR", "VAR_TEMP",
                 "VAR_INST", "VAR_STAT")
VAR_SECTION = re.compile(
    r"^[ \t]*(VAR(?:_INPUT|_IN_OUT|_OUTPUT|_TEMP|_INST|_STAT)?)\b([^\n]*)", re.M)

MODULE_BASES = {"FB_ControlModuleBase", "FB_EquipmentModuleBase", "FB_UnitBase"}
LIFECYCLE_HOOKS = {
    "OnInit", "OnCyclic", "OnCommandStart", "OnModeChanged", "OnAbort",
    "OnAbortInError", "OnManRelease", "OnChainAbort", "OnChainError",
    "OnChainStart", "OnChainDone", "OnChainReset", "OnOperatorReset",
}

# PLC enum -> (Dart file, Dart enum). Names normalize across snake/camel case;
# MED is the one intentional vocabulary alias for Dart's `medium`.
ENUM_BINDINGS = {
    "E_ExecState": ("types.dart", "ExecState"),
    "E_ModuleType": ("types.dart", "ModuleType"),
    "E_Severity": ("types.dart", "Severity"),
    "E_Category": ("types.dart", "AlarmCategory"),
    "E_ResetClass": ("types.dart", "ResetClass"),
    "E_AlarmState": ("types.dart", "AlarmState"),
    "E_HostEventKind": ("types.dart", "HostEventKind"),
    "E_AccessLevel": ("../../packages/fraktal_cluster/lib/src/access_level.dart", "AccessLevel"),
    "E_GatedAction": ("types.dart", "GatedAction"),
    "E_Mode": ("types.dart", "UnitMode"),
    "E_RunStyle": ("types.dart", "RunStyle"),
    "E_ModeSwitchShield": ("types.dart", "ModeSwitchShield"),
    "E_ModeSwitchStyle": ("types.dart", "ModeSwitchStyle"),
    "E_ConfigKind": ("types.dart", "CfgKind"),
    "E_ConfigValueType": ("types.dart", "CfgType"),
    "E_EngUnit": ("types.dart", "EngUnit"),
    "E_SafetyDeviceKind": ("types.dart", "SafetyDeviceKind"),
    "E_SafetyState": ("types.dart", "SafetyState"),
    "E_PowerState": ("types.dart", "PowerState"),
    "E_PowerGroupKind": ("types.dart", "PowerGroupKind"),
    "E_FieldbusLossReaction": ("types.dart", "FieldbusLossReaction"),
    "E_Verdict": ("types.dart", "Verdict"),
    "E_PackMLState": ("types.dart", "PackMLState"),
    "E_TimeClass": ("types.dart", "TimeClass"),
    "E_MachineState": ("types.dart", "MachineState"),
    "E_ReleaseKind": ("types.dart", "ReleaseKind"),
    "E_HmiRequestKind": ("../data/opcua_repository.dart", "_HmiRequestKind"),
    "E_NodeState": ("fieldbus.dart", "NodeState"),
    "E_ChannelDir": ("fieldbus.dart", "ChannelDir"),
    "E_ChannelKind": ("fieldbus.dart", "ChannelKind"),
}

PREFIX_BY_TAG = {
    "pou": ("FB_", "F_", "PRG_", "MAIN"),
    "dut": ("E_", "ST_", "T_", "U_"),
    "gvl": ("GVL_", "PL_"),
    "itf": ("I_",),
}

# Reserved in IEC 61131-3 / TwinCAT. Using one as an identifier desyncs the
# parser; the reported errors then point at unrelated lines.
RESERVED = {
    "action", "and", "array", "at", "by", "case", "class", "constant", "do", "dt",
    "else", "elsif", "end_case", "end_for", "end_if", "end_repeat",
    "end_struct", "end_type", "end_var", "end_while", "exit", "false", "for",
    "function", "if", "log", "max", "min", "mod", "not", "of", "or", "r",
    "repeat", "return", "s", "st", "step", "struct", "then", "time", "to",
    "true", "type", "until", "var", "while", "xor",
    # Date/time type keywords and their short forms: a local named `tod` desynced
    # the parser (FB_LineData, 2026-09-27) into 47 errors, none naming the word.
    "tod", "time_of_day", "date", "date_and_time",
    # A method input named `From` was rejected by 3.1.4026.24 with a C0009
    # cascade on the declaration and every call (FB_FilePersistMedium, 2026-10-06).
    "from",
    # IEC generic data types. An enumeration member named ANY was rejected by
    # 3.1.4026 with C0368/C0006/C0026 on the declaration and C0004 at every use
    # (E_CurveEdge, 2026-11-02).
    "any", "any_derived", "any_elementary", "any_magnitude", "any_num",
    "any_real", "any_int", "any_bit", "any_string", "any_date",
}


# IEC 61131-3 standard functions and operators. Reserved for VARIABLE
# identifiers only: a qualified enum member does not collide with them
# (E_CylinderPosition.MID compiles), but `Sub : REFERENCE TO ...` parses as
# the subtraction operator and cascades ~40 syntax errors onto innocent
# lines. The keyword list above had been inconsistent - MOD/MAX/MIN were
# present while ADD/SUB/DIV were not.
RESERVED_FUNCTIONS = {
    "abs", "acos", "add", "adr", "asin", "atan", "bitadr", "concat", "cos",
    "delete", "div", "eq", "exp", "expt", "find", "ge", "gt", "indexof",
    "insert", "le", "left", "len", "limit", "ln", "lt", "mid", "move", "mul",
    "mux", "ne", "replace", "right", "rol", "ror", "sel", "shl", "shr",
    "sin", "sizeof", "sqrt", "sub", "tan", "trunc",
}


class Finding:
    __slots__ = ("path", "line", "rule", "message")

    def __init__(self, path: Path, line: int, rule: str, message: str) -> None:
        self.path, self.line, self.rule, self.message = path, line, rule, message

    def __str__(self) -> str:
        return f"{self.path}:{self.line}: [{self.rule}] {self.message}"


def _line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def _strip_comment(line: str) -> str:
    return line.split("//", 1)[0]


def _in_library(path: Path) -> bool:
    """True for the reusable Framework libraries - what a station consumes.

    Applications and test projects may hold whatever simulation scaffolding
    they like; the rule is about what ships inside a released library.
    """
    return "Framework" in path.parts


def lint_file(path: Path, legacy_4024: bool = False) -> list[Finding]:
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError as error:  # unreadable file is a real failure, not a skip
        return [Finding(path, 0, "IO", f"cannot read: {error}")]

    findings: list[Finding] = []
    stem = path.stem

    # N1/N2 — declared object name matches the filename and carries a prefix.
    for match in OBJECT_TAG.finditer(text):
        tag, name = match.group(1).lower(), match.group(2)
        line = _line_of(text, match.start())
        if name != stem:
            findings.append(Finding(
                path, line, "N1",
                f"<{tag} Name=\"{name}\"> does not match filename '{stem}'"))
        allowed = PREFIX_BY_TAG.get(tag, ())
        if allowed and not name.startswith(allowed):
            findings.append(Finding(
                path, line, "N2",
                f"'{name}' lacks a §4.3 prefix (expected one of "
                f"{', '.join(allowed)})"))

    # N3 — §5.1 section order, one declaration (POU, method, property) at a time.
    for block in DECLARATION.finditer(text):
        order = [SECTION_ORDER.index(section.group(1))
                 for section in VAR_SECTION.finditer(_without_comments(block.group(1)))
                 if "CONSTANT" not in section.group(2)]
        if order != sorted(order):
            findings.append(Finding(
                path, _line_of(text, block.start()), "N3",
                "declaration sections are out of the §5.1 order"))

    # C1 — defaulted METHOD inputs are 4026+; they must be pragma-guarded so the
    # legacy 4024 profile still has a compilable declaration.
    for method in METHOD_BLOCK.finditer(text):
        method_name, body = method.group(1), method.group(2)
        var_input = VAR_INPUT_BLOCK.search(body)
        if not var_input:
            continue
        base = _line_of(text, method.start(2) + var_input.start(1))
        block = var_input.group(1)
        # Track which conditional-pragma branch each line sits in. A default is
        # acceptable only in a branch that is compiled OUT when the legacy define
        # is set, i.e. the {ELSE} of `{IF defined (FRAKTAL_TC3_4024)}`.
        legacy_guarded = False
        in_legacy_if = False
        for offset, raw in enumerate(block.splitlines()):
            stripped = raw.strip()
            if COMPAT_IF.match(stripped):
                in_legacy_if, legacy_guarded = True, False
                continue
            if in_legacy_if and PRAGMA_ELSE.match(stripped):
                legacy_guarded = True
                continue
            if PRAGMA_END.match(stripped):
                in_legacy_if, legacy_guarded = False, False
                continue
            hit = DECL_WITH_DEFAULT.match(_strip_comment(raw))
            if not hit:
                continue
            if legacy_guarded:
                # Inside the {ELSE} of the legacy guard: the 4024 compiler never
                # sees this line, so it is correct for BOTH profiles.
                continue
            if legacy_4024:
                findings.append(Finding(
                    path, base + offset, "C1",
                    f"METHOD {method_name}: input '{hit.group(1)}' has an "
                    "unguarded default; the --profile 4024 build would compile a "
                    "4026-only construct (wrap it in "
                    "'{IF defined (FRAKTAL_TC3_4024)}' / '{ELSE}')"))
            else:
                findings.append(Finding(
                    path, base + offset, "C1",
                    f"METHOD {method_name}: input '{hit.group(1)}' has a default "
                    "but is not inside the {ELSE} of "
                    "'{IF defined (FRAKTAL_TC3_4024)}'; defaulted method inputs "
                    "require TwinCAT >= 3.1.4026, so the legacy branch must "
                    "declare it without a default "
                    "(see Params/PL_FraktalCompat.TcGVL)"))

    # C2 — reserved words as identifiers.
    for offset, raw in enumerate(text.splitlines(), start=1):
        code = _strip_comment(raw)
        hit = DECL_ANY.match(code)
        if hit and hit.group(1).lower() in (RESERVED | RESERVED_FUNCTIONS):
            findings.append(Finding(
                path, offset, "C2",
                f"'{hit.group(1)}' is a reserved word; as an identifier it "
                "desyncs the parser and cascades misleading errors"))
    code = _without_comments(text)
    for enum_block in ENUM_BLOCK.finditer(code):
        for member in re.finditer(r"\b([A-Za-z_]\w*)\s*:=", enum_block.group(1)):
            if member.group(1).lower() not in RESERVED:
                continue
            findings.append(Finding(
                path, _line_of(code, enum_block.start(1) + member.start()), "C2",
                f"'{member.group(1)}' is a reserved word; as an enumeration "
                "member it desyncs the parser and cascades misleading errors"))

    # C3 — balanced Method tags.
    opens = len(re.findall(r"<Method\s+Name=", text, re.I))
    closes = len(re.findall(r"</Method>", text, re.I))
    if opens != closes:
        findings.append(Finding(
            path, 1, "C3",
            f"unbalanced <Method> tags: {opens} open vs {closes} close"))

    # C4 — duplicate GUIDs within the file.
    seen: dict[str, int] = {}
    for match in GUID_ATTR.finditer(text):
        guid = match.group(1).lower()
        line = _line_of(text, match.start())
        if guid in seen:
            findings.append(Finding(
                path, line, "C4",
                f"duplicate Id {match.group(1)} (first seen line {seen[guid]})"))
        else:
            seen[guid] = line

    # C8 - a SIM-only test hook may not ship inside a reusable library.
    #
    # Core 5.7: "Interlock/force test hooks shall exist only under the SIM build
    # configuration and be compiled out of release builds ... the bypass cannot
    # ship." Two cylinder CMs carried a SimForceInterlock method whose ONLY
    # guard was a comment saying a future reader should add one, so every
    # release build shipped a method that forced an interlock result - and the
    # slot it drove was the one an operator reads as "area safe".
    #
    # A whole simulation DRIVER type (FB_CylinderSim, FB_SimByteChannel) is a
    # legitimate library object and is not what this rule is about; the rule is
    # about a Sim-prefixed METHOD hanging off a shipping module type.
    if _in_library(path):
        for match in re.finditer(r'<Method\s+Name="(Sim[A-Z][A-Za-z0-9_]*)"', text):
            name = match.group(1)
            line = _line_of(text, match.start())
            block = text[match.start():]
            end = block.find("</Method>")
            guarded = "{IF defined" in (block[:end] if end > 0 else block)
            if not guarded:
                findings.append(Finding(
                    path, line, "C8",
                    f"SIM-only hook '{name}' ships unguarded in a library type; "
                    f"drive the real condition instead, or guard it with "
                    f"{{IF defined (SIM_HOOKS)}} (§5.7)"))

    findings.extend(_wide_string_calls(path, text))
    findings.extend(_hidden_persistent(path, text))
    findings.extend(_conditional_state(path, text))
    findings.extend(_outimm_diagnostic(path, text))
    findings.extend(_publication_markers(path, text))
    findings.extend(_chart_settings(path, text))
    findings.extend(_large_on_stack(path, text))
    findings.extend(_unguarded_division(path, text))
    findings.extend(_test_hygiene(path, text))
    findings.extend(_dropped_child(path, text))
    return findings


# Bounded but large: by value, each of these is copied onto the task stack.
LARGE_RECORDS = ("ST_ReleaseReport", "ST_ConfigPage", "ST_CurveRecord",
                 "ST_FieldbusTopology", "ST_RobotRoute")


def _large_on_stack(path: Path, text: str) -> list[Finding]:
    """C11: large records travel by reference."""
    findings: list[Finding] = []
    large = "|".join(LARGE_RECORDS)
    units = [(m.group(1), m.group(2), m.start(2)) for m in METHOD_BLOCK.finditer(text)]
    if re.search(r"^\s*FUNCTION\s", _without_comments(_first_declaration(text)), re.M | re.I):
        units.append((path.stem, text, 0))
    for name, block, start in units:
        head = re.search(r"<Declaration><!\[CDATA\[(.*?)\]\]>", block, re.S)
        if not head:
            continue
        code = _without_comments(head.group(1))
        by_value = [code.partition("VAR")[0]]
        by_value += [body for kind, body in re.findall(
            r"\bVAR(_INPUT|_OUTPUT|_TEMP|_IN_OUT|_INST|_STAT)?\b(.*?)END_VAR", code, re.S)
            if kind not in ("_IN_OUT", "_INST", "_STAT")]
        for part in by_value:
            hit = re.search(rf":\s*(?:ARRAY\s*\[[^\]]*\]\s*OF\s*)?({large})\b", part)
            if hit:
                findings.append(Finding(
                    path, _line_of(text, start + head.start(1)), "C11",
                    f"{name} holds {hit.group(1)} by value on the task stack; pass it as "
                    f"VAR_IN_OUT or REFERENCE TO"))
    return findings


def _unguarded_division(path: Path, text: str) -> list[Finding]:
    """C12: a REAL divisor in a library type is known to be a number."""
    if path.suffix != ".TcPOU" or "Fraktal_Modules" not in path.parts:
        return []
    if re.search(r"\bABS\s*\([^;]*?\)\s*<=\s*[\w.]*FINITE\b", _without_comments(text), re.I):
        return []
    for body in re.finditer(r"<ST><!\[CDATA\[(.*?)\]\]></ST>", text, re.S):
        code = ST_STRING_LITERAL.sub(lambda m: " " * len(m.group(0)),
                                     _without_comments(body.group(1)))
        for division in re.finditer(r"/\s*(\(*\s*[A-Za-z_][\w.]*)", code):
            divisor = division.group(1)
            if re.search(r"TIME_TO_|TO_(?:U?[SDL]?INT|[DL]?WORD)\b", divisor, re.I):
                continue
            return [Finding(path, _line_of(text, body.start(1)), "C12",
                            f"divides by {divisor.strip('( ')} but the type never checks "
                            f"for a finite number (ABS(x) <= ..._FINITE)")]
    return []


def _arms(code: str) -> list[str]:
    """Each way through a branch: its own statements plus one arm of every IF."""
    found = re.search(r"\bIF\b", code, re.I)
    if not found:
        return [re.split(r"\bELSE\b", code, maxsplit=1, flags=re.I)[0]]
    if other := re.search(r"\bELSE\b", code[:found.start()], re.I):
        return [code[:other.start()]]          # the CASE's own ELSE is another step
    depth, cuts = 0, []
    for token in re.finditer(r"\b(IF|END_IF|ELSIF|ELSE)\b", code[found.start():], re.I):
        word = token.group(1).upper()
        depth += {"IF": 1, "END_IF": -1}.get(word, 0)
        if depth == 1 and word != "END_IF" or depth == 0:
            cuts.append((word, found.start() + token.start(), found.start() + token.end()))
        if depth == 0:
            break
    if depth:
        return [code]
    before, after = code[:found.start()], code[cuts[-1][2]:]
    inner = [arm for (_, _, start), (_, end, _) in zip(cuts, cuts[1:]) for arm in _arms(code[start:end])]
    if not any(word == "ELSE" for word, _, _ in cuts):
        inner.append("")
    tails = _arms(after)
    if len(inner) * len(tails) > 256:
        return [code]
    return [before + arm + tail for arm in inner for tail in tails]


def _test_hygiene(path: Path, text: str) -> list[Finding]:
    """T1: a finished test parks, and tests that overlap share no buffer."""
    if not path.stem.endswith("_Tests") or path.suffix != ".TcPOU":
        return []
    findings: list[Finding] = []
    bodies = {}
    for method in METHOD_BLOCK.finditer(text):
        body = re.search(r"<ST><!\[CDATA\[(.*?)\]\]></ST>", method.group(2), re.S)
        if body:
            bodies[method.group(1)] = (_without_comments(body.group(1)), method.start(2) + body.start(1))
    filled: dict[str, list[str]] = {}
    for name, (code, start) in bodies.items():
        if not re.search(r"\bTEST\s*\(", code):
            continue
        serial = re.findall(r"\bIF\s+(_\w+)\s*<>\s*\d+\s*THEN\s*RETURN", code)
        overlaps = False
        for case in re.finditer(r"\bCASE\s+(_\w+)\s+OF(.*?)\bEND_CASE", code, re.S):
            state = "|".join([case.group(1), *serial])
            # A helper that moves the state parks the test too.
            helpers = "|".join(["(?!)"] + [n for n, (b, _) in bodies.items()
                                           if n != name and re.search(rf"\b(?:{state})\s*:=", b)])
            parts = re.split(r"(?m)^\s*(\d+(?:\s*(?:,|\.\.)\s*\d+)*)\s*:(?!=)", case.group(2))
            overlaps |= len(parts) > 4 and not serial
            for label, branch in zip(parts[1::2], parts[2::2]):
                parks = rf"\b(?:{state})\s*:=(?!\s*{label}\s*;)|\b(?:{helpers})\s*\("
                # one IF arm at a time: parking in the other arm parks nothing here
                if any("TEST_FINISHED" in arm.upper() and not re.search(parks, arm, re.I)
                       for arm in _arms(branch)):
                    findings.append(Finding(
                        path, _line_of(text, start), "T1",
                        f"{name} stays in step {label} after TEST_FINISHED(); set "
                        f"{case.group(1)} to a step that does nothing"))
        if overlaps:
            for buffer in set(re.findall(
                    r"(?:destAddr\s*:=|M_StartRead\s*\([^;]*?pData\s*:=)\s*ADR\(\s*(_\w+)|"
                    r"(?<![\w.])(_\w+)\s*\[[^\]]*\]\s*:=", code)):
                buffer = buffer[0] or buffer[1]
                if re.search(rf"(?m)^\s*{buffer}\s*:\s*ARRAY[^;]*OF\s+(?:BYTE|USINT)\b",
                             _first_declaration(text)):
                    filled.setdefault(buffer, []).append(name)
    findings += [Finding(path, 1, "T1", f"{' and '.join(names)} both fill {buffer} while they run")
                 for buffer, names in filled.items() if len(names) > 1]
    return findings


def _alternatives(condition: str) -> list[str]:
    """The operands of a condition's outermost OR; an OR inside parentheses
    belongs to its own operand."""
    parts, depth, start = [], 0, 0
    for token in re.finditer(r"[()]|\bOR(?:_ELSE)?\b", condition, re.I):
        if token.group(0) in "()":
            depth += 1 if token.group(0) == "(" else -1
        elif depth == 0:
            parts.append(condition[start:token.start()])
            start = token.end()
    return parts + [condition[start:]]


def _dropped_child(path: Path, text: str) -> list[Finding]:
    """S3: Execute falls on a finished child, never on a running one."""
    if not re.search(r"\bEXTENDS\s+FB_SequenceBase\b", _first_declaration(text)):
        return []
    if any(part.endswith("Tests") for part in path.parts):
        return []                    # a probe chain drops children on purpose
    findings: list[Finding] = []
    for body in re.finditer(r"<ST><!\[CDATA\[(.*?)\]\]></ST>", text, re.S):
        code = ST_STRING_LITERAL.sub("''", _without_comments(body.group(1)))
        conditions: list[str] = []
        for token in re.finditer(
                r"\bEND_IF\b|\bELSIF\b(.*?)\bTHEN\b|\bIF\b(.*?)\bTHEN\b|\bELSE\b"
                r"|(?<![.\w])([A-Za-z_][\w.]*)\.Execute\s*:=\s*FALSE", code, re.S | re.I):
            word = token.group(0).upper()
            if word == "END_IF":
                if conditions:
                    conditions.pop()
            elif word.startswith("ELSIF"):
                conditions[-1:] = [token.group(1)]
            elif word == "ELSE":
                conditions[-1:] = [""]         # what the IF tested does not hold here
            elif word.startswith("IF"):
                conditions.append(token.group(2))
            else:
                child = token.group(3)
                ended = rf"(?<![\w.])(?<!NOT )\(*\s*{re.escape(child)}\.(?:Done|Error|Aborted)\b"
                # every alternative of an OR has to say it, one part of an AND is enough
                if not any(all(re.search(ended, " ".join(part.split()), re.I)
                               for part in _alternatives(c)) for c in conditions):
                    findings.append(Finding(
                        path, _line_of(text, body.start(1)), "S3",
                        f"{child}.Execute is dropped without {child} being Done, Error or "
                        f"Aborted; use {child}.M_ReleaseCommand() (§6.1)"))
    return findings


def _sub_chain_windows(sources: list[tuple[Path, str]]) -> list[Finding]:
    """S4: a sub-chain and its caller never publish the same step number."""
    offsets_of: dict[str, set[int]] = {}
    for path, text in sources:
        offsets = {int(n) for n in re.findall(
            r"\bStepNo\s*:=\s*_baseStepNo\s*\+\s*(\d+)", _without_comments(text))}
        if offsets:
            offsets_of[path.stem] = offsets
    findings: list[Finding] = []
    for path, text in sources:
        code = _without_comments(text)
        steps = {int(n) for n in re.findall(r"\bStepNo\s*:=\s*(\d+)", code)}
        others: dict[int, str] = {}
        for call in re.finditer(r"\bM_Run(?:Sub|Par)\s*\(([^;]*)\)", code, re.I):
            named = dict(re.findall(r"\b(Chain|BaseStepNo)\s*:=\s*(\w+)", call.group(1)))
            if not named.get("BaseStepNo", "").isdigit() or "Chain" not in named:
                continue
            chain, base = named["Chain"], int(named["BaseStepNo"])
            typed = re.search(rf"\b{chain}\s*:\s*(?:REFERENCE\s+TO\s+)?(\w+)", code)
            published = {base + offset for offset in
                         offsets_of.get(typed.group(1) if typed else "", ())}
            clash = sorted(n for n in published if others.get(n, chain) != chain)
            if clash:
                findings.append(Finding(
                    path, _line_of(code, call.start()), "S4",
                    f"{chain} run from {base} publishes step {clash[0]}, which "
                    f"{others[clash[0]]} publishes too"))
            others.update(dict.fromkeys(published, chain))
            taken = sorted(steps & published)
            if taken:
                findings.append(Finding(
                    path, _line_of(code, call.start()), "S4",
                    f"{chain} run from {base} publishes step {taken[0]}, which is also "
                    f"one of this chain's own steps"))
    return findings


def _wide_members(sources: list[tuple[Path, str]]) -> list[Finding]:
    """C9 for `x.Member`: the width comes from the DUT that declares the member."""
    wide: set[str] = set()
    for path, text in sources:
        if path.suffix == ".TcDUT":
            wide |= _wide_names(text)
    findings: list[Finding] = []
    for path, text in sources if wide else ():
        for body in re.finditer(r"<ST><!\[CDATA\[(.*?)\]\]></ST>", text, re.S):
            code = ST_STRING_LITERAL.sub("''", _without_comments(body.group(1)))
            for call in STRING_FUNCTION_CALL.finditer(code):
                statement = code[:call.start()].rsplit(";", 1)[-1]
                target = re.search(r"\.([A-Za-z_]\w*)\s*:=\s*$", statement)
                names = re.findall(r"\.([A-Za-z_]\w*)", _call_arguments(code, call.end() - 1))
                names += [target.group(1)] if target else []
                hit = next((name for name in names if name.lower() in wide), None)
                if hit:
                    findings.append(Finding(
                        path, _line_of(text, body.start(1)), "C9",
                        f"{call.group(1).upper()} on member '{hit}', declared wider than "
                        f"STRING({STANDARD_STRING_MAX}) in a DUT; scan and copy bytes "
                        f"instead (IMPLEMENTATION_NOTES §143)"))
    return findings


MAIN_ACTION_GUID = "{700a583f-b4d4-43e4-8c14-629c7cd3bec8}"


def _chart_settings(path: Path, text: str) -> list[Finding]:
    """S2: the chart settings that compile clean and then stall."""
    if "<SFC>" not in text:
        return []
    from sfc_dump import chart_graph

    problems: list[str] = []
    try:
        steps, _ = chart_graph(text)
    except (ValueError, ET.ParseError) as problem:
        return [Finding(path, 1, "S2", f"chart cannot be read: {problem}")]
    actions = set(re.findall(r'<Action Name="([^"]+)"', text))
    for number, named in sorted(steps.items()):
        if "EntryAction" in named:
            problems.append(f"step N{number} uses EntryAction; use MainAction")
        action = named.get("MainAction")
        if action not in actions:
            problems.append(f"step N{number} runs {action!r}, which this POU does not declare")
    descriptor = re.search(r'<v n="Identifier">"MainAction"</v>', text)
    if not descriptor or MAIN_ACTION_GUID not in text:
        problems.append(f"MainAction is not {MAIN_ACTION_GUID}")
    flag = re.search(r"<v>Reset</v>\s*<o>\s*<v n=\"Use\">(\w+)</v>\s*"
                     r"<v n=\"Declare\">(\w+)</v>", text)
    if not flag or flag.groups() != ("true", "false"):
        problems.append("SFCReset must have Use=true and Declare=false")
    if not re.search(r'<v n="UseDefaults">false</v>', text):
        problems.append("the SFC settings must have UseDefaults=false")
    return [Finding(path, 1, "S2", problem) for problem in problems]


def _hidden_persistent(path: Path, text: str) -> list[Finding]:
    """C10: a symbol-less persistent variable is silently not retained."""
    findings: list[Finding] = []
    code = _without_comments(text)
    for block in re.finditer(r"\bVAR\w*[^\r\n]*\bPERSISTENT\b(.*?)\bEND_VAR\b", code, re.S):
        for hit in re.finditer(r"\{\s*attribute\s+'(hide|TcNoSymbol)'", block.group(1), re.I):
            findings.append(Finding(
                path, _line_of(code, block.start(1) + hit.start()), "C10",
                f"'{hit.group(1)}' inside a PERSISTENT block compiles with only a "
                "warning and the value is not retained"))
    return findings


def _publication_markers(path: Path, text: str) -> list[Finding]:
    """D4: what TF6100 publishes is decided at the instance, not at the type."""
    if path.suffix not in {".TcPOU", ".TcGVL"}:
        return []
    declaration = _first_declaration(text)
    offset = text[:text.find(declaration)].count("\n") if declaration else 0
    lines = [_strip_comment(line).strip() for line in _without_comments(declaration).split("\n")]
    marker = re.compile(r"\{\s*attribute\s+'OPC\.UA\.DA'\s*:=\s*'([01])'\s*\}", re.I)
    is_gvl = path.suffix == ".TcGVL"
    is_program = any(re.match(r"PROGRAM\s", line, re.I) for line in lines)
    is_function = any(re.match(r"FUNCTION\s", line, re.I) for line in lines)
    is_test = "Tests" in path.parts  # never deployed, so nothing there is published
    stored = re.compile(r"\b(REFERENCE|POINTER)\s+TO\b|:\s*(ARRAY\s*\[[^\]]+\]\s*OF\s+)?I_[A-Za-z]", re.I)

    def before(index: int) -> set[str]:
        found = set(marker.findall(lines[index]))  # an attribute may share the line
        while index > 0 and (not lines[index - 1] or lines[index - 1].startswith("{")):
            index -= 1
            found.update(marker.findall(lines[index]))
        return found

    findings: list[Finding] = []
    for index, line in enumerate(lines):
        number = offset + index + 1
        if "1" in marker.findall(line):
            rest = (re.sub(r"^\s*(\{[^}]*\}\s*)+", "", x) for x in lines[index:])
            following = next((x for x in rest if x), "")
            if not (is_gvl or is_program) or not re.match(r"[A-Za-z_]\w*\s*:\s*[A-Za-z_]", following):
                findings.append(Finding(path, number, "D4",
                    "OPC.UA.DA := '1' belongs directly before a deployed instance in a "
                    "PROGRAM or a variable in a GVL"))
        if not is_gvl and not is_function and not is_test and stored.search(line) and "0" not in before(index):
            findings.append(Finding(path, number, "D4",
                f"stored reference needs OPC.UA.DA := '0' directly before it: {line}"))
        if is_gvl and re.match(r"\w+\s*:\s*ST_FieldbusTopology\s*;", line, re.I) and "1" not in before(index):
            findings.append(Finding(path, number, "D4",
                "the fieldbus topology is published with OPC.UA.DA := '1'"))
    return findings


def _conditional_state(path: Path, text: str) -> list[Finding]:
    """D3: derived state is published on every scan."""
    findings: list[Finding] = []
    if any(part.endswith("Tests") for part in path.parts):
        return findings              # a suite breaks the rule to prove its effect
    code = _without_comments(text)
    # Blank string literals (same length) so a keyword inside one does not nest.
    code = re.sub(r"'(?:\$.|[^'$\n])*'", lambda m: "'" + " " * (len(m.group(0)) - 2) + "'", code)
    for body in re.finditer(r"<ST><!\[CDATA\[(.*?)\]\]></ST>", code, re.S):
        depth, leaves = 0, False
        for token in re.finditer(
                r"\b(IF|CASE|FOR|WHILE|REPEAT|END_IF|END_CASE|END_FOR|END_WHILE|END_REPEAT|RETURN)\b"
                r"|\b_M_State\s*\(", body.group(1), re.I):
            word = (token.group(1) or "").upper()
            if word == "RETURN":
                leaves = True
            elif not word:
                if depth > 0 or leaves:
                    findings.append(Finding(
                        path, _line_of(code, body.start(1) + token.start()), "D3",
                        "_M_State called conditionally; compute the condition and "
                        "publish it on every scan (§3.12)"))
            elif word.startswith("END_"):
                depth -= 1
            else:
                depth += 1
    return findings


def _outimm_diagnostic(path: Path, text: str) -> list[Finding]:
    """D2: the module diagnostic lives in Status only."""
    findings: list[Finding] = []
    if path.suffix == ".TcDUT" and re.search(r"<DUT Name=\"ST_\w*OutImm\"", text):
        member = re.search(r"^\s*Diagnostic\s*:\s*ST_Diagnostic\b", _without_comments(text), re.M)
        if member:
            findings.append(Finding(
                path, _line_of(text, text.find("Diagnostic", member.start())), "D2",
                "an OutImm declares a Diagnostic member; the module diagnostic is "
                "Status.Diagnostic, published once by the base (Core §6.9(a))"))
    elif path.suffix == ".TcPOU":
        code = _without_comments(text)
        write = re.search(r"(?<![.\w])OutImm\.Diagnostic\s*:=", code)
        if write:
            findings.append(Finding(
                path, _line_of(text, text.find("OutImm.Diagnostic")), "D2",
                "OutImm.Diagnostic is written; read Status.Diagnostic instead - "
                "the base publishes it once (Core §6.9(a))"))
    return findings


def _wide_names(declaration: str) -> set[str]:
    code = _without_comments(declaration)
    names = {name.strip().lower() for m in WIDE_STRING_DECL.finditer(code)
             if int(m.group(2)) > STANDARD_STRING_MAX
             for name in m.group(1).split(",")}
    names |= {m.group(1).lower() for m in WIDE_RETURN.finditer(code)
              if int(m.group(2)) > STANDARD_STRING_MAX}
    return names


def _call_arguments(code: str, open_paren: int) -> str:
    depth = 0
    for index in range(open_paren, len(code)):
        if code[index] == "(":
            depth += 1
        elif code[index] == ")":
            depth -= 1
            if depth == 0:
                return code[open_paren + 1:index]
    return code[open_paren + 1:]


def _wide_string_calls(path: Path, text: str) -> list[Finding]:
    """C9: a standard string function touching a string wider than 255."""
    findings: list[Finding] = []
    members = _wide_names(_first_declaration(text))
    units: list[tuple[str, set[str], str, int]] = []
    outer = OUTER_IMPL.search(text)
    if outer:
        units.append(("body", members, outer.group(1), outer.start(1)))
    # Methods, actions and property accessors each carry their own body; an
    # accessor also sees the property's declared type through its own name.
    scopes = [(m.group(1), m.group(2), m.start(2)) for m in METHOD_BLOCK.finditer(text)]
    scopes += [(m.group(1), m.group(2), m.start(2)) for m in ACTION_BLOCK.finditer(text)]
    for prop in PROPERTY_BLOCK.finditer(text):
        for accessor in ACCESSOR_BLOCK.finditer(prop.group(2)):
            scopes.append((f"{prop.group(1)}.{accessor.group(1)}", accessor.group(2),
                           prop.start(2) + accessor.start(2)))
        head = re.search(r"<Declaration><!\[CDATA\[(.*?)\]\]>", prop.group(2), re.S)
        if head:
            typed = re.search(r"\bPROPERTY\s+(?:\w+\s+)*?([A-Za-z_]\w*)\s*:\s*"
                              r"W?STRING\s*[(\[]\s*(\d+)", head.group(1), re.I)
            if typed and int(typed.group(2)) > STANDARD_STRING_MAX:
                members = members | {typed.group(1).lower()}
    for unit, block, start in scopes:
        declaration = re.search(r"<Declaration><!\[CDATA\[(.*?)\]\]>", block, re.S)
        implementation = METHOD_IMPL.search(block)
        if not implementation:
            continue
        local = _wide_names(declaration.group(1)) if declaration else set()
        units.append((unit, members | local, implementation.group(1),
                      start + implementation.start(1)))
    for unit, wide, code, offset in units:
        if not wide:
            continue
        clean = ST_STRING_LITERAL.sub("''", _without_comments(code))
        for call in STRING_FUNCTION_CALL.finditer(clean):
            arguments = _call_arguments(clean, call.end() - 1)
            touched = [name for name in re.findall(r"(?<![.\w])([A-Za-z_]\w*)", arguments)
                       if name.lower() in wide]
            statement = clean[:call.start()].rsplit(";", 1)[-1]
            target = re.search(r"(?<![.\w])([A-Za-z_]\w*)\s*:=\s*$", statement)
            if target and target.group(1).lower() in wide:
                touched.append(target.group(1))
            if touched:
                findings.append(Finding(
                    path, _line_of(text, offset), "C9",
                    f"{unit}: {call.group(1).upper()} on '{touched[0]}', declared "
                    f"wider than STRING({STANDARD_STRING_MAX}); the standard string "
                    f"functions truncate there - scan and copy bytes instead "
                    f"(IMPLEMENTATION_NOTES §143)"))
    return findings


def _skipped(path: Path) -> bool:
    return any(part in SKIP_PARTS or part.startswith("_CompileInfo")
               for part in path.parts)


def _without_comments(text: str) -> str:
    """Drop comments, keeping string literals and every line break.

    Literals are matched first, so `'http://x'` stays a literal instead of
    opening a `//` comment that swallows the rest of the line. A block comment
    leaves its newlines behind so line numbers taken from the result still
    point at the source line.
    """
    def keep(match: re.Match[str]) -> str:
        token = match.group(0)
        if token.startswith(("'", '"')):
            return token
        return "\n" * token.count("\n")
    return ST_COMMENT_OR_LITERAL.sub(keep, text)


class _Span:
    """A CASE block found by nesting, shaped like the `re.Match` it replaces."""

    def __init__(self, code: str, start: int, end: int) -> None:
        self._code, self._start, self._end = code, start, end

    def start(self) -> int:
        return self._start

    def end(self) -> int:
        return self._end

    def group(self, index: int = 0) -> str:
        return self._code[self._start:self._end]


def _case_blocks(code: str) -> list[_Span]:
    """Every CASE..END_CASE, each closed by its OWN END_CASE.

    A lazy regex closes an outer CASE at the first inner END_CASE, which both
    cuts the outer block short and hides the inner one. Literals are blanked
    first so a quoted `CASE` cannot open a block.
    """
    masked = ST_STRING_LITERAL.sub(lambda m: " " * len(m.group(0)), code)
    blocks: list[_Span] = []
    stack: list[int] = []
    for keyword in CASE_KEYWORD.finditer(masked):
        if keyword.group(1).upper() == "CASE":
            stack.append(keyword.start())
        elif stack:
            blocks.append(_Span(code, stack.pop(), keyword.end()))
    return sorted(blocks, key=lambda span: span.start())


def _case_has_own_else(block: str) -> bool:
    """True when the CASE itself has an ELSE, not an IF or CASE nested in it."""
    masked = ST_STRING_LITERAL.sub(lambda m: " " * len(m.group(0)), block)
    opening = CASE_KEYWORD.search(masked)
    depth = 0
    for keyword in NESTING_KEYWORD.finditer(masked, opening.end() if opening else 0):
        word = keyword.group(1).upper()
        if word in ("IF", "CASE"):
            depth += 1
        elif word in ("END_IF", "END_CASE"):
            depth -= 1
        elif depth == 0:
            return True
    return False


def _first_declaration(text: str) -> str:
    hit = re.search(r"<Declaration><!\[CDATA\[(.*?)\]\]></Declaration>",
                    text, re.S | re.I)
    return hit.group(1) if hit else ""


def _has_default_then_guard(code: str, block: re.Match[str]) -> bool:
    """A CASE that is fail-safe by construction rather than by an ELSE branch.

    The pattern the standard actually requires (§5.6) is a *defined safe
    reaction*, not empty `ELSE` boilerplate. The idiomatic form is:

        target := -1;                 // safe default BEFORE the CASE
        CASE _retVal OF ... END_CASE  // branches only ever raise it
        IF target >= 0 THEN ...       // guard AFTER: unmatched input does nothing

    An unmatched selector then falls through to the default and the guard
    rejects it — strictly safer than an `ELSE` that must be written correctly.
    Recognised only when BOTH halves are present: a variable assigned a literal
    immediately before the CASE, and that same variable tested in an `IF`
    immediately after. A CASE with neither is still reported.
    """
    before = code[:block.start()]
    after = code[block.end():]
    # Last assignment before the CASE, e.g. `target := -1;`
    default = None
    for match in re.finditer(r"(\w+)\s*:=\s*[^;]+;", before):
        default = match
    if default is None:
        return False
    variable = default.group(1)
    # The default must be adjacent to the CASE, not anywhere earlier in the POU.
    if _without_comments(before[default.end():]).strip():
        return False
    # ...and every branch must write that same variable, so the default is the
    # value an unmatched selector actually keeps.
    branches = re.findall(rf"\b{re.escape(variable)}\s*:=", block.group(0))
    if not branches:
        return False
    # A guard on that variable must follow the CASE.
    guard = re.match(r"\s*IF\b[^;]*?\b" + re.escape(variable) + r"\b",
                     after, re.I | re.S)
    return guard is not None


# Every authored project a user builds from or reads as an example. The starter
# was outside this set, so the rules never saw the code a new project is copied
# from. The core demo (Fraktal_Demo) stays out until its unit carries the D1
# four-structure contract (IMPLEMENTATION_NOTES §187).
# The templates are copied into projects, so they are held to the same rules.
SHIPPING_PARTS = {"Framework", "Fraktal_Press_Demo", "Fraktal_Starter", "Templates"}


def _shipping(path: Path) -> bool:
    parts = set(path.parts)
    if "Fraktal_Tests" in parts:
        return False
    return bool(parts & SHIPPING_PARTS)


def _normalize_enum_name(name: str) -> str:
    return re.sub(r"[^a-z0-9]", "", name.lower())


def _parse_plc_enum(text: str, enum_name: str) -> list[tuple[str, int]] | None:
    hit = re.search(
        rf"\bTYPE\s+{re.escape(enum_name)}\s*:\s*\((.*?)\)\s*DINT\s*;",
        _without_comments(text), re.S | re.I)
    if not hit:
        return None
    rows: list[tuple[str, int]] = []
    for item in hit.group(1).split(","):
        parsed = re.match(r"\s*([A-Za-z_]\w*)\s*:=\s*(-?\d+)\s*$", item)
        if not parsed:
            return None
        rows.append((parsed.group(1), int(parsed.group(2))))
    return rows


def _parse_dart_enum(text: str, enum_name: str) -> list[str] | None:
    hit = re.search(rf"\benum\s+{re.escape(enum_name)}\s*\{{(.*?)\}}",
                    _without_comments(text), re.S)
    if not hit:
        return None
    names: list[str] = []
    for item in hit.group(1).split(","):
        parsed = re.match(r"\s*([A-Za-z_]\w*)", item)
        if parsed:
            names.append(parsed.group(1))
    return names


def _resolve_compile(project: Path, include: str, boundary: Path) -> Path | None:
    relative = Path(include.replace("\\", "/"))
    for base in (project.parent, *project.parents):
        try:
            base.relative_to(boundary)
        except ValueError:
            continue
        candidate = base / relative
        if candidate.is_file():
            return candidate.resolve()
    return None


def _authored_root(project: Path) -> Path:
    """The source directory a `.plcproj` is the authoritative owner of.

    A TwinCAT aggregate may keep its manifest at the nearest common ancestor
    because PLC Control rejects raw '..' Include segments. Its authored
    ownership root is then the same-named source directory, which need not sit
    directly beside the manifest - Fraktal_Tests.plcproj lives at TwinCAT/ but
    owns TwinCAT/Tests/Fraktal_Tests/. Locate it rather than assume a depth, so
    a folder re-layout does not silently turn every sibling source into a
    violation.
    """
    candidates = sorted(
        (path for path in project.parent.rglob(project.stem)
         if path.is_dir() and not _skipped(path)),
        key=lambda path: len(path.relative_to(project.parent).parts))
    if candidates:
        return candidates[0]
    if (project.parent / project.stem).is_dir():
        return project.parent / project.stem
    return project.parent


def _authored_sources(owned_root: Path) -> set[Path]:
    return {
        path.resolve() for path in owned_root.rglob("*")
        if path.is_file() and path.suffix in COMPILABLE_SUFFIXES
        and not _skipped(path)
    }


def _library_pins(roots: list[Path]) -> list[Finding]:
    """P3: every Fraktal library reference pins the version the library declares.

    A consumer resolves an INSTALLED library, so a stale or missing pin builds
    against something other than this source.
    """
    projects = sorted({project for root in roots for project in root.rglob("*.plcproj")
                       if not _skipped(project)})
    versions: dict[str, str] = {}
    for project in projects:
        if project.stem.startswith("Fraktal_"):
            declared = re.search(r"<ProjectVersion>([^<]+)</ProjectVersion>",
                                 project.read_text(encoding="utf-8-sig"))
            if declared:
                versions[project.stem] = declared.group(1).strip()
    findings: list[Finding] = []
    for project in projects:
        text = project.read_text(encoding="utf-8-sig")
        for pin in re.finditer(
                r"<DefaultResolution>\s*(Fraktal_\w+),\s*([^ <]+)\s*\(", text):
            library, version = pin.group(1), pin.group(2)
            if library in versions and versions[library] != version:
                findings.append(Finding(
                    project, _line_of(text, pin.start()), "P3",
                    f"pins {library} {version}; the library declares {versions[library]}"))
        if project.stem == "Fraktal_Modules" and "Fraktal_Core" in versions and not re.search(
                r'PlaceholderReference\s+Include="Fraktal_Core"', text):
            findings.append(Finding(
                project, 1, "P3", "Fraktal_Modules has no Fraktal_Core library reference"))
    return findings


def _forgotten_calls(path: Path, name: str, declaration: str, text: str,
                     is_module) -> list[Finding]:
    """M1: the calls a hand-written module needs that no compiler asks for."""
    code = _without_comments(text)
    # IEC names ignore case, so methods are looked up in lower case
    methods = {m.group(1).lower(): (_without_comments(body.group(1)), _line_of(text, m.start()))
               for m in METHOD_BLOCK.finditer(text)
               if (body := METHOD_IMPL.search(m.group(2)))}
    out: list[Finding] = []
    children = [child for child, kind in re.findall(
        r"(?<!\w)(\w+)\s*:\s*(FB_\w+)", _without_comments(declaration)) if is_module(kind)]
    for child in children:
        if not re.search(r"\b_M_Register\s*\(\s*(?:Child\s*:=\s*)?%s\b" % re.escape(child), code):
            out.append(Finding(path, 1, "M1",
                               f"{name} never registers its child {child}: it gets no cyclic call, "
                               "abort, reset or diagnosis"))
    for hook in ("PrepareRecipe", "CommitRecipe", "AbortRecipe"):
        if children and hook.lower() in methods \
                and f"super^.{hook}".lower() not in methods[hook.lower()][0].lower():
            out.append(Finding(path, methods[hook.lower()][1], "M1",
                               f"{name}.{hook} must call SUPER^.{hook}, or its children keep the old model"))
    # the dispatch and every method of this module it reaches
    reached, todo = set(), ["_m_dispatch"]
    while todo:
        if (method := todo.pop()) in methods and method not in reached:
            reached.add(method)
            todo += re.findall(r"(?:(?<![\w.^])|(?<=\bthis\^\.))(\w+)\s*\(", methods[method][0].lower())
    # a module without its wiring is refused under the same reason: that is not this check
    refusal = re.compile(r"E_Reason\.UNSUPPORTED_COMMAND\b"
                         r"(?!\s*,\s*(?:\w+\s*:=\s*)?'std\.error\.deviceConnectionNotConfigured')", re.I)
    if reached and re.search(r"\bCommand\s*:\s*E_\w+", declaration) \
            and not any(refusal.search(methods[m][0]) for m in reached):
        out.append(Finding(path, methods["_m_dispatch"][1], "M1",
                           f"{name} never refuses an unknown Command with E_Reason.UNSUPPORTED_COMMAND"))
    if "_M_PublishCommand" in code and re.search(r"\bCommand\s*:\s*E_\w+", declaration) \
            and not re.search(r"\b(?:_M_UseCommand|_manualReq)\b", code):
        out.append(Finding(path, 1, "M1",
                           f"{name} publishes commands but never calls _M_UseCommand; a manual command "
                           "would run whatever Command last held"))
    # (identifier, label) of each call; a tag whose label is a variable covers them all
    calls = lambda call, first: re.findall(
        r"\b%s\s*\(\s*%s\s*:=\s*([^;,]+?)\s*,\s*Label\s*:=\s*('[^']*'|\w+)" % (call, first), code)
    tags = calls("_M_TagCommand", "Id")
    known = {part for tag in tags for part in tag}
    if tags and all(label.startswith("'") for _, label in tags):
        for value, label in calls("_M_PublishCommand", "Value"):
            if label.startswith("'") and value not in known and label not in known:
                out.append(Finding(path, 1, "M1",
                                   f"{name} publishes {label} but never tags it with _M_TagCommand; "
                                   "its timing is booked on another command"))
    return out


def lint_repository(roots: list[Path]) -> list[Finding]:
    """Cross-file conformance checks. Kept separate for deterministic fixtures."""
    source_paths = sorted({path for path in iter_sources(roots)})
    texts: dict[Path, str] = {}
    findings: list[Finding] = []
    for path in source_paths:
        try:
            texts[path] = path.read_text(encoding="utf-8", errors="replace")
        except OSError as error:
            findings.append(Finding(path, 0, "IO", f"cannot read: {error}"))

    inheritance: dict[str, str] = {}
    declarations: dict[str, tuple[Path, str, bool]] = {}
    for path, text in texts.items():
        declaration = _first_declaration(text)
        match = POU_DECL.search(declaration)
        if not match:
            continue
        qualifiers = (match.group(1) or "").upper().split()
        abstract, name, base = "ABSTRACT" in qualifiers, match.group(2), match.group(3)
        declarations[name] = (path, declaration, abstract)
        if base:
            inheritance[name] = base

    def derives(name: str, target: str) -> bool:
        seen: set[str] = set()
        while name and name not in seen:
            if name == target:
                return True
            seen.add(name)
            name = inheritance.get(name, "")
        return False

    # D1 + H1: physical contract and inheritance-owned lifecycle/body.
    for name, (path, declaration, abstract) in declarations.items():
        base = inheritance.get(name, "")
        text = texts[path]
        if (_shipping(path) and not abstract
                and any(derives(name, module_base) for module_base in MODULE_BASES)):
            # The four-structure contract may be declared on this type OR on any
            # ancestor: §2.2 writes behaviour once at the owning level and
            # inherits it, so a device variant that only overrides _M_Dispatch
            # (e.g. FB_Iv3VisionCM EXTENDS FB_TcpVisionCM) legitimately declares
            # none of the four itself. Walking the chain is what makes this rule
            # agree with the framework instead of forbidding inheritance.
            # Collect this type's declaration plus every ANCESTOR declaration we
            # can see. The tier bases (FB_ControlModuleBase etc.) deliberately do
            # not declare the four — a concrete type must obtain them somewhere
            # in its own chain — so an unresolvable ancestor is simply skipped
            # rather than treated as proof either way.
            inherited_decls = [declaration]
            ancestor = base
            seen_bases: set[str] = set()
            while (ancestor and ancestor not in seen_bases
                   and ancestor not in MODULE_BASES):
                seen_bases.add(ancestor)
                ancestor_entry = declarations.get(ancestor)
                if ancestor_entry is None:
                    break
                inherited_decls.append(ancestor_entry[1])
                ancestor = inheritance.get(ancestor, "")
            missing = [field for field in ("ParCfg", "ParCmd", "OutCmd", "OutImm")
                       if not any(re.search(rf"\b{field}\b", decl)
                                  for decl in inherited_decls)]
            if missing:
                findings.append(Finding(
                    path, 1, "D1",
                    f"shipping module {name} lacks physical contract member(s): "
                    f"{', '.join(missing)}"))
            outer = OUTER_IMPL.search(text)
            body = _without_comments(outer.group(1) if outer else "")
            normalized = re.sub(r"\s+", "", body)
            if normalized != "Cyclic();":
                findings.append(Finding(
                    path, 1, "H1",
                    f"concrete module {name} body must be exactly inherited Cyclic();"))

        if (_shipping(path) and not abstract and name not in MODULE_BASES
                and any(derives(name, module_base) for module_base in MODULE_BASES)):
            is_module = lambda kind: (kind not in MODULE_BASES and any(
                derives(kind, module_base) for module_base in MODULE_BASES))
            findings.extend(_forgotten_calls(path, name, declaration, text, is_module))

        if base:
            for method in METHOD_BLOCK.finditer(text):
                method_name = method.group(1)
                if method_name not in LIFECYCLE_HOOKS:
                    continue
                # The tier base owns a few hooks (notably OnModeChanged) that do
                # not exist on its parent.  Those are definitions, not overrides;
                # SUPER is mandatory only when an ancestor actually declares the
                # same hook.  This also makes the rule correct for future
                # intermediate abstract bases.
                ancestor = base
                inherited_hook = False
                seen: set[str] = set()
                while ancestor and ancestor not in seen:
                    seen.add(ancestor)
                    ancestor_decl = declarations.get(ancestor)
                    if ancestor_decl and re.search(
                            rf'<Method\s+Name="{re.escape(method_name)}"',
                            texts[ancestor_decl[0]], re.I):
                        inherited_hook = True
                        break
                    ancestor = inheritance.get(ancestor, "")
                if not inherited_hook:
                    continue
                implementation = METHOD_IMPL.search(method.group(2))
                code = _without_comments(implementation.group(1) if implementation else "")
                statements = [part.strip() for part in code.split(";") if part.strip()]
                if not statements or f"SUPER^.{method_name}" not in statements[0]:
                    findings.append(Finding(
                        path, _line_of(text, method.start()), "H1",
                        f"{name}.{method_name} must call SUPER^.{method_name} first"))

    for path, text in texts.items():
        for type_name, body in TYPE_STRUCT.findall(text):
            if not type_name.lower().endswith("parcfg"):
                continue
            code = _without_comments(body).strip()
            first = re.match(r"([A-Za-z_]\w*)\s*:\s*([A-Za-z_]\w*)", code)
            if not first or first.group(1) != "SchemaVersion" or first.group(2).upper() != "UINT":
                findings.append(Finding(
                    path, 1, "D1",
                    f"{type_name} must start with SchemaVersion : UINT"))

    # C5: CASE must own an explicit safe default. IF guard-return patterns are
    # intentionally not policed; the standard requires semantics, not empty ELSE.
    for path, text in texts.items():
        if not _shipping(path):
            continue
        code = _without_comments(text)
        for block in _case_blocks(code):
            if _case_has_own_else(block.group(0)):
                continue
            if _has_default_then_guard(code, block):
                continue
            findings.append(Finding(
                path, _line_of(code, block.start()), "C5",
                "CASE has no ELSE fail-safe reaction"))

    # C6: IEC/TwinCAT CASE selectors and labels are ordinal. A quoted label is
    # a reliable source-level indication that a STRING was incorrectly used as
    # the selector; use IF/ELSIF for string comparisons.
    for path, text in texts.items():
        if not _shipping(path):
            continue
        code = _without_comments(text)
        for block in _case_blocks(code):
            if not re.search(r"(?m)^\s*'[^'\r\n]*'\s*:", block.group(0)):
                continue
            findings.append(Finding(
                path, _line_of(code, block.start()), "C6",
                "CASE has a string-literal label; use IF/ELSIF for STRING values"))

    # C7: a guard must not rely on short-circuit evaluation. IEC 61131-3 does
    # not mandate it and TwinCAT's compile option for it is off by default, so
    # in `IF (p = 0) OR (p^.x <> y)` or `IF (i > 0) AND (arr[i] = z)` the second
    # operand is evaluated anyway: a null dereference, or index 0 of a 1-based
    # ARRAY. Both are ordinary not-found paths, so this faults in the field
    # rather than in test. Split the sentinel test into its own statement.
    for path, text in texts.items():
        if not _shipping(path):
            continue
        code = _without_comments(text)
        one_based = {
            match.group(1)
            for match in re.finditer(
                r"(\w+)\s*:\s*ARRAY\s*\[\s*1\s*\.\.", code, re.I)
        }
        for statement in re.finditer(r"\bIF\b(.+?)\bTHEN\b", code, re.S):
            condition = " ".join(statement.group(1).split())
            if len(condition) > 400:
                continue

            def ordered(guard: re.Match, use: re.Match) -> bool:
                """The use sits behind the guard and an AND_THEN / OR_ELSE."""
                return guard.end() <= use.start() and bool(re.search(
                    r"\b(?:AND_THEN|OR_ELSE)\b", condition[guard.end():use.start()]))

            pair, bounds = None, {}
            for ref in re.finditer(r"__ISVALIDREF\s*\(\s*([\w.]+)\s*\)", condition):
                for use in re.finditer(r"(?<![\w.])" + re.escape(ref.group(1)) + r"\s*\.", condition):
                    if not ordered(ref, use):
                        pair = f"uses {ref.group(1)} in the condition that calls __ISVALIDREF on it"
            compare = r"(?:<=|<(?!>)|>=|>)"
            for guard in (*re.finditer(rf"(?<![\w.])(\w+)\s*{compare}\s*[A-Za-z_0-9]", condition),
                          *re.finditer(rf"[\w)\]]\s*{compare}\s*([A-Za-z_]\w*)(?![\w.(\[])", condition)):
                symbol = guard.group(1)
                # a FOR variable is inside its loop's own limits already
                if not symbol.isdigit() and not re.search(
                        r"\bFOR\s+" + symbol + r"\s*:=", code[:statement.start()], re.I):
                    bounds.setdefault(symbol, []).append(guard)
            for symbol, guards in bounds.items():
                for indexed in re.finditer(
                        r"\b(\w+)\s*\[\s*" + re.escape(symbol) + r"\s*(?:[-+]\s*\w+\s*)?\]", condition):
                    if not any(ordered(guard, indexed) for guard in guards):
                        pair = f"indexes {indexed.group(1)}[{symbol}] in the condition that bounds {symbol}"
            if pair:
                findings.append(Finding(
                    path, _line_of(code, statement.start()), "C7",
                    f"guard {pair}; TwinCAT does not short-circuit — use "
                    "AND_THEN/OR_ELSE or split the statement"))
                continue
            for guard in re.finditer(r"\b(\w+)\s*(?:=|<>|>|<=)\s*0\b", condition):
                symbol = guard.group(1)
                unsafe = re.search(
                    r"\b" + re.escape(symbol) + r"\s*(?:\^|\.\w+\s*\()", condition)
                indexed = [
                    array for array in re.findall(
                        r"\b(\w+)\s*\[\s*" + re.escape(symbol) + r"\s*\]", condition)
                    if array in one_based
                ]
                if not unsafe and not indexed:
                    continue
                detail = (f"dereferences {symbol}" if unsafe
                          else f"indexes 1-based {indexed[0]}[{symbol}]")
                findings.append(Finding(
                    path, _line_of(code, statement.start()), "C7",
                    f"guard {detail} in the same condition that tests it against 0; "
                    "TwinCAT does not short-circuit — split into separate statements"))
                break

    # S1: the shipped ST sequence skeleton is deliberately small and testable.
    for name, (path, declaration, is_abstract) in declarations.items():
        # Follow the chain: FB_SequenceBaseLd sits between the ladder chains and
        # FB_SequenceBase, and a direct-equality test skipped every POU behind it.
        # An ABSTRACT base is scaffolding, not a chain, so it carries no steps.
        if is_abstract or not derives(name, "FB_SequenceBase") or name == "FB_SequenceBase":
            continue
        if not _shipping(path):
            continue
        # A token named only in a comment is not a step record or a transition.
        text = _without_comments(texts[path])
        # A chart-language body (SFC/LD/FBD) is not the ST skeleton: its runtime
        # owns the transition, so `CASE _step OF` and M_Advance are the wrong
        # things to demand. It still has to honour the §6.10 contract — carry the
        # shared result and record its steps — and it must clear the result once
        # per scan, which only M_BeginScan or a M_ClearTransition exit action does.
        # TwinCAT writes a Ladder body as <LADDER>, not <LD>. Missing that one
        # spelling made S1 demand the ST skeleton of every ladder chain — the
        # rule applied, but to the wrong contract.
        if re.search(r"<SFC\b|<NWL\b|<LADDER\b|<LD\b|<FBD\b|<CFC\b", text, re.I):
            # The per-scan clear (§6.8) is the OWNER's obligation - it calls
            # M_BeginScan() before executing the chart - or a step exit action
            # wired in the chart editor. Neither is visible in this file, so the
            # linter checks only what a chart object can prove about itself:
            # it carries the shared result and records its steps.
            #
            # In a network list a call is a BoxType string ("M_Step"), never the
            # ST call syntax, so match the names rather than "M_Step(".
            #
            # Every chart must record its steps. HOW it progresses is where the
            # languages genuinely differ, and demanding one mechanism was wrong:
            #   - SFC: the runtime evaluates the transition, which reads _retVal.
            #   - LADDER: the integer state machine writes `_step` from a rung
            #     (a MOVE box into _step). That is the idiomatic ladder form and
            #     needs neither _retVal nor M_Advance; routing a rung through
            #     both just to satisfy a linter would be the tail wagging the
            #     dog. Going through M_Advance stays equally valid.
            # So: record steps, AND have SOME way to move - not a nominated one.
            # The ladder facade carries its own names (M_StepLd, ...): a method that
            # adds `Run : BOOL` for power flow is NOT an override, and declaring it
            # as one is C0094 "interface of overridden method doesn't match
            # declaration". So the step record may appear under either name.
            missing = ([] if re.search(r"\bM_Step(?:Ld)?\b", text) else ["M_Step"])
            if not any(re.search(r"\b" + token + r"(?:Ld)?\b", text)
                       for token in ("M_Advance", "_retVal", "_step")):
                missing.append("a step transition (M_Advance, _retVal or _step)")
            if missing:
                findings.append(Finding(
                    path, 1, "S1",
                    f"chart sequence {name} lacks chart-contract token(s): "
                    f"{', '.join(missing)}"))
            continue
        required = ("_step", "_retVal", "CASE _step OF", "M_Step(", "M_Advance(")
        missing = [token for token in required if token not in text]
        if missing:
            findings.append(Finding(
                path, 1, "S1",
                f"sequence {name} lacks skeleton token(s): {', '.join(missing)}"))
        case = re.search(r"\bCASE\s+_step\s+OF(.*?)\bEND_CASE\b", text, re.S | re.I)
        if case:
            body = case.group(1)
            # Split into per-step branches so a TERMINAL step can be excused.
            # A terminal step must NOT advance — it ends the chain via
            # M_Complete() (finite chains) or Done := TRUE (sub-sequences).
            # Requiring M_Advance there would demand the opposite of §6.8.
            starts = [m.start() for m in re.finditer(r"(?m)^\s*-?\d+\s*:", body)]
            advancing_required = 0
            advances_found = 0
            for index, start in enumerate(starts):
                end = starts[index + 1] if index + 1 < len(starts) else len(body)
                branch = body[start:end]
                terminal = ("M_Complete(" in branch
                            or re.search(r"\bDone\s*:=\s*TRUE", branch, re.I))
                if terminal:
                    continue
                advancing_required += 1
                if re.search(r"\bM_Advance\s*\(", branch):
                    advances_found += 1
            if advances_found < advancing_required:
                findings.append(Finding(
                    path, _line_of(text, case.start()), "S1",
                    f"sequence {name} has {advancing_required} non-terminal step "
                    f"branches but only {advances_found} M_Advance calls"))

    # L1 — a library may not declare a type that nothing in that library uses.
    #
    # `ST_PneumaticPress*` sat in Fraktal_Modules while only the press PROJECT
    # referenced them: every consumer of the module library carried four structs
    # for a machine they do not have. A reusable type is one a library OBJECT
    # owns; a type only an application instantiates belongs to that application
    # (§1.1 O4 - the library is the reusable tier; O9 - minimum surface).
    #
    # "Used from outside" is NOT the test - that is what a reusable type is for.
    # The test is whether anything inside the library declares a member of it,
    # including through REFERENCE TO / VAR_IN_OUT, which is how a HAL struct is
    # owned by the CM that takes it.
    library_roots = {}
    for path in source_paths:
        parts = path.parts
        if "Framework" not in parts:
            continue
        index = parts.index("Framework")
        if index + 1 < len(parts):
            library_roots.setdefault(parts[index + 1], []).append(path)
    # A library type may legitimately be owned by ANOTHER library that depends on
    # it — ST_IoPointIdentity lives in Fraktal_Core and is owned by Fraktal_Modules.
    # So ownership is searched across the whole Framework tree; only a type that
    # nothing in ANY library declares, yet a project instantiates, is misfiled.
    framework = {q: texts[q] for q in source_paths if "Framework" in q.parts}
    framework_text = "\n".join(framework.values())
    for library, members in library_roots.items():
        bodies = {q: texts[q] for q in members}
        joined = framework_text
        for path in members:
            if path.suffix.lower() != ".tcdut":
                continue
            name = path.stem
            # a declaration of a member of this type, anywhere else in the library
            # Ownership can be declared four ways, and missing any of them turns a
            # correctly-placed type into a false positive: a plain member, a
            # REFERENCE TO / VAR_IN_OUT (how a CM owns its HAL struct), an ARRAY
            # OF (how ST_BusNode owns ST_IoChannel), and EXTENDS.
            others = joined.replace(texts[path], "")
            owner = re.search(
                r"(?::\s*(?:REFERENCE\s+TO\s+)?|\bOF\s+|\bEXTENDS\s+)"
                + re.escape(name) + r"\b", others)
            if owner:
                continue
            used_outside = any(
                re.search(r"\b" + re.escape(name) + r"\b", texts[q])
                for q in source_paths if q not in bodies)
            if used_outside:
                findings.append(Finding(
                    path, 1, "L1",
                    f"library {library} declares {name}, which no object in that "
                    "library uses - it is an application type and belongs in the "
                    "project that instantiates it"))

    # A1: direct or derived Unit types cannot be members of an EM declaration.
    unit_types = {name for name in declarations if derives(name, "FB_UnitBase")}
    for name, (path, declaration, _) in declarations.items():
        if not derives(name, "FB_EquipmentModuleBase"):
            continue
        for member_type in re.findall(r":\s*(FB_[A-Za-z_]\w*)", declaration):
            if member_type in unit_types:
                findings.append(Finding(
                    path, 1, "A1",
                    f"EquipmentModule {name} contains Unit type {member_type}"))

    # R1: the type-owned reason registry is one collision domain.
    reasons: dict[int, tuple[Path, str]] = {}
    for path, text in texts.items():
        if not path.stem.startswith("PL_") or "Reasons" not in path.stem:
            continue
        for match in CONST_DINT.finditer(_without_comments(text)):
            reason_name, value = match.group(1), int(match.group(2))
            if value < 10000:
                findings.append(Finding(
                    path, _line_of(text, match.start()), "R1",
                    f"type reason {reason_name}={value} is below 10000"))
            prior = reasons.get(value)
            if prior:
                findings.append(Finding(
                    path, _line_of(text, match.start()), "R1",
                    f"reason {value} collides with {prior[1]} in {prior[0]}"))
            else:
                reasons[value] = (path, reason_name)

    # E1: compare every transport enum the HMI mirrors.
    dart_root = REPO_ROOT / "FraktalCore/HMI/lib/domain"
    by_stem = {path.stem: path for path in source_paths}
    for plc_name, (dart_file, dart_name) in ENUM_BINDINGS.items():
        plc_path = by_stem.get(plc_name)
        dart_path = dart_root / dart_file
        if plc_path is None or not dart_path.is_file():
            continue  # partial fixture/root; full repository supplies both sides
        plc_rows = _parse_plc_enum(texts[plc_path], plc_name)
        dart_rows = _parse_dart_enum(
            dart_path.read_text(encoding="utf-8", errors="replace"), dart_name)
        if plc_rows is None or dart_rows is None:
            findings.append(Finding(
                plc_path, 1, "E1", f"cannot parse {plc_name}/{dart_name} enum"))
            continue
        plc_ordinals = [value for _, value in plc_rows]
        if plc_ordinals != list(range(len(plc_rows))):
            findings.append(Finding(
                plc_path, 1, "E1", f"{plc_name} ordinals are not contiguous from 0"))
        plc_names = [_normalize_enum_name(name) for name, _ in plc_rows]
        plc_names = ["medium" if plc_name == "E_Severity" and name == "med" else name
                     for name in plc_names]
        plc_names = ["time" if plc_name == "E_ConfigValueType" and name == "duration"
                     else name for name in plc_names]
        dart_names = [_normalize_enum_name(name) for name in dart_rows]
        if plc_names != dart_names:
            findings.append(Finding(
                plc_path, 1, "E1",
                f"{plc_name} != Dart {dart_name}: {plc_names} vs {dart_names}"))

    # P1: project includes are resolvable/complete, then deployment markers are
    # checked for the two shipping application fixtures (never the test runtime).
    manifests: list[tuple[Path, set[Path], set[Path]]] = []
    for root in roots:
        if not root.exists():
            continue
        boundary = root.resolve()
        projects = sorted(root.rglob("*.plcproj"))
        for project in projects:
            if _skipped(project):
                continue
            project_text = project.read_text(encoding="utf-8", errors="replace")
            includes = re.findall(r'<Compile\s+Include="([^"]+)"', project_text, re.I)
            resolved: set[Path] = set()
            for include in includes:
                if ".." in Path(include.replace("\\", "/")).parts:
                    findings.append(Finding(
                        project, 1, "P1",
                        f"Compile Include contains TwinCAT-invalid '..' segment: {include}"))
                source = _resolve_compile(project.resolve(), include, boundary)
                if source is None:
                    findings.append(Finding(
                        project, 1, "P1", f"Compile Include does not resolve: {include}"))
                else:
                    resolved.add(source)
            # Sibling application sources may still be explicit linked inputs,
            # but are checked for completeness by their own manifests.
            owned_root = _authored_root(project)
            owned = _authored_sources(owned_root)
            if project.stem == "Fraktal_Tests":      # its second folder: the copy templates
                owned |= _authored_sources(project.parent / "Templates")
            manifests.append((project, owned, resolved))
            missing = sorted(owned - resolved)
            for source in missing:
                findings.append(Finding(
                    project, 1, "P1",
                    f"authored source is absent from project compile list: {source}"))

            if project.stem not in {"Fraktal_Demo", "Fraktal_Press_Demo", "Fraktal_Starter"}:
                continue
            for source in resolved:
                if source.suffix != ".TcPOU":
                    continue
                source_text = source.read_text(encoding="utf-8", errors="replace")
                if not re.search(r"\bPROGRAM\s+MAIN\b", source_text, re.I):
                    continue
                declaration = _first_declaration(source_text)
                for match in re.finditer(r"(?m)^\s*([A-Za-z_]\w*)\s*:\s*(FB_[A-Za-z_]\w*)\s*;",
                                         declaration):
                    variable, type_name = match.group(1), match.group(2)
                    if not derives(type_name, "FB_UnitBase"):
                        continue
                    prefix = declaration[max(0, match.start() - 160):match.start()]
                    if not re.search(r"\{attribute\s+'OPC\.UA\.DA'\s*:=\s*'1'\}\s*$",
                                     prefix, re.I):
                        findings.append(Finding(
                            source, _line_of(declaration, match.start()), "P1",
                            f"deployed root {variable} : {type_name} lacks immediate "
                            "OPC.UA.DA := '1' marker"))

        # TwinCAT identifies every PLC object and child method by the GUID in
        # its source XML. Loading one physical source through two PLC projects
        # in the same XAE system project makes PLC Control rewrite those GUIDs
        # repeatedly. Aggregate tests that link application fixtures therefore
        # belong in a separate XAE solution/runtime from the deployed fixture.
        for system_project in sorted(root.rglob("*.tsproj")):
            if _skipped(system_project):
                continue
            system_text = system_project.read_text(
                encoding="utf-8", errors="replace")
            references = re.findall(
                r'PrjFilePath="([^"]+\.plcproj)"', system_text, re.I)
            loaded: list[tuple[Path, set[Path]]] = []
            for reference in references:
                manifest = (system_project.parent /
                            Path(reference.replace("\\", "/"))).resolve()
                if not manifest.is_file():
                    findings.append(Finding(
                        system_project, 1, "P1",
                        f"XAE PLC project reference does not resolve: {reference}"))
                    continue
                manifest_text = manifest.read_text(
                    encoding="utf-8", errors="replace")
                manifest_sources: set[Path] = set()
                for include in re.findall(
                        r'<Compile\s+Include="([^"]+)"', manifest_text, re.I):
                    source = _resolve_compile(manifest, include, boundary)
                    if source is not None:
                        manifest_sources.add(source)
                loaded.append((manifest, manifest_sources))
            for index, (left, left_sources) in enumerate(loaded):
                for right, right_sources in loaded[index + 1:]:
                    overlap = sorted(left_sources & right_sources)
                    if overlap:
                        findings.append(Finding(
                            system_project, 1, "P1",
                            f"XAE loads {len(overlap)} source object(s) through both "
                            f"{left.name} and {right.name}; first duplicate: "
                            f"{overlap[0]}"))

    # P2: a project that compiles ANOTHER project's authored sources must borrow
    # every object of that tree it references. P1 only proves each manifest lists
    # its OWN authored root completely, so a type that moves INTO a lender's tree
    # is added to the lender's manifest, keeps P1 green, and silently breaks the
    # borrower at compile time - which is exactly how relocating the
    # ST_PneumaticPress* DUTs out of Fraktal_Modules broke PressTests while the
    # Press bench stayed green. Only trees this project already borrows from are
    # considered: a type consumed through an installed LIBRARY reference is not a
    # borrowed source and must never be reported here.
    for project, _, resolved in manifests:
        lent: dict[str, Path] = {}
        for lender, lender_owned, _ in manifests:
            if lender == project or not (resolved & lender_owned):
                continue
            for path in sorted(lender_owned):
                lent.setdefault(path.stem, path)
        if not lent:
            continue
        # One finding per missing object, naming the first source that needs it.
        absent: dict[Path, tuple[Path, str]] = {}
        for source in sorted(resolved):
            text = _without_comments(
                source.read_text(encoding="utf-8", errors="replace"))
            for name in sorted(set(OBJECT_REFERENCE.findall(text))):
                target = lent.get(name)
                if target is not None and target not in resolved:
                    absent.setdefault(target, (source, name))
        for target, (source, name) in sorted(absent.items()):
            findings.append(Finding(
                project, 1, "P2",
                f"{source.name} references borrowed object {name}, but "
                f"{target} is absent from this compile list"))

    findings.extend(_library_pins(roots))
    sources = [(path, texts[path]) for path in source_paths]
    findings.extend(_wide_members(sources))
    findings.extend(_sub_chain_windows(sources))
    return findings


def iter_sources(roots: list[Path]):
    patterns = ("*.TcPOU", "*.TcDUT", "*.TcGVL", "*.TcIO")
    for root in roots:
        if not root.exists():
            print(f"plc_lint: no such path: {root}", file=sys.stderr)
            continue
        for pattern in patterns:
            for path in sorted(root.rglob(pattern)):
                if not _skipped(path):
                    yield path


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        description="Lint Fraktal TwinCAT sources (Core §1.5/§5.5/§6.8).")
    parser.add_argument("roots", nargs="*", type=Path, default=None,
                        help="paths to scan (default: the TwinCAT tree "
                             "this tool ships in)")
    parser.add_argument("--quiet", action="store_true",
                        help="print only violations")
    parser.add_argument("--profile", choices=["modern", "4024"],
                        default="modern",
                        help="build profile to verify (default: modern). '4024' rejects any 4026-only construct, guarded or not.")
    args = parser.parse_args(argv)

    roots = args.roots or DEFAULT_ROOTS
    legacy = args.profile == "4024"
    findings: list[Finding] = []
    scanned = 0
    for path in iter_sources(list(roots)):
        scanned += 1
        findings.extend(lint_file(path, legacy_4024=legacy))

    findings.extend(lint_repository(list(roots)))

    if not scanned:
        print("plc_lint: no PLC sources found — check the path.", file=sys.stderr)
        return 2

    for finding in findings:
        print(finding)

    if findings:
        rules = ", ".join(sorted({f.rule for f in findings}))
        print(f"\nplc_lint: {len(findings)} violation(s) in {scanned} file(s) "
              f"[{rules}]")
        return 1
    if not args.quiet:
        print(f"plc_lint: {scanned} file(s) clean "
              f"(profile: {args.profile}).")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
