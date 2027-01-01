"""Fraktal/TIA structural gate (Part IV §5.3) over SCL external sources, without
TIA. One rule id per invariant; a violation prints `path:line: RULE message` and
the exit code is the number of violations (capped at 1 for shells that want 0/1
use --exit-one).

    python tia_lint.py [paths...]        (default: Spikes, Starter, the runtime candidate, the copy templates, the tests, the examples and the generated fixtures)

This tool checks native source using Python's standard library.
"""

from __future__ import annotations

import pathlib
import re
import sys
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from functools import lru_cache

SOURCE_SUFFIXES = {".scl", ".udt", ".db"}
ASCII_SUFFIXES = SOURCE_SUFFIXES | {".plan"}

# Header keywords of an SCL source block: an unquoted member with one of these
# names is silently dropped by STEP 7 (measured for Name, Part IV §5.3).
HEADER_KEYWORDS = {"name", "title", "author", "family", "version"}
# Names STEP 7 refuses as identifiers (types and literals prefixes; measured: dt).
RESERVED = {"dt", "tod", "date", "time", "ltime", "s5time", "ldt", "ltod", "dtl", "int", "dint", "sint",
            "lint", "uint", "udint", "usint", "ulint", "real", "lreal", "standard", "bool", "byte", "word", "dword",
            "lword", "char", "wchar", "string", "wstring", "array", "struct", "void", "and", "or", "xor",
            "not", "mod", "div", "true", "false", "if", "then", "else", "elsif", "case", "of", "for", "to",
            "by", "do", "while", "repeat", "until", "exit", "return", "continue", "goto", "begin", "region"}
# The quiescent guard of the generated frame (Part IV §3.14), normalized.
QUIET_GUARD = ("NOT (#Core.Initialized AND #Core.Exec = #EXEC_READY AND NOT #Execute AND NOT #Abort "
               "AND NOT #Core.ExecPrev AND NOT #Core.AbortPrev AND #Core.HoldReason = 0 AND NOT #Core.EvInit)")
QUIET_RELEASE_GUARD = QUIET_GUARD[:-1] + ' AND NOT #Core.ReleasePending)'
# A module with a registry row reads its Execute through FRK_ModuleTake.
QUIET_MODULE_GUARD = QUIET_RELEASE_GUARD.replace('#Execute', '#ModuleExecute')
# Members the lifecycle FCs own: authored regions never write them (T-CORE).
LIFECYCLE = {"exec", "execprev", "abortprev", "initialized", "evinit", "evcommandstart", "evabort",
             "evabortinerror", "dispatch", "held", "holdreq", "holdreason", "faultreq", "completereq",
             "regindex", "named", "moduletype", "parentindex", "startms", "lastcmdms",
             "armed", "command", "commandlabel", "timingopen", "lastnowms", "deltams",
             "activems", "diagtouched", "timing", "releasepending", "evmodeexit",
             "evmodechanged", "faultslot", "faulthandled", "timeoutms"}
# Published contract members of a module FB (Core §3.12, Part IV §3.3) - every
# other non-FB static must carry ExternalAccessible := 'False' (T-EXT).
CONTRACT = {"status", "hmirequest", "hmiresponse", "parcfg", "parcmd", "outcmd", "outimm",
            "currentstep", "mode", "access", "part", "history", "historyhead", "goodcount",
            "nokcount", "reworkcount", "nokreason", "modeactivepublished", "runningpublished",
            "stoppendingpublished", "supportedmodespublished", "catalog", "catalogcount", "configrev",
            "alarmlog", "stateflags", "stateflagcount", "decision", "decisionanswer", "stationcfg", "configpersist", "model",
            "modelcapacity", "availablemodelcount", "availablemodels", "profiler", "starved", "blocked"}.union({"configsets", "configsetcount", "configsetdocument", "configsetdocumentline", "configsetdocumentlines"})


# The only write surfaces an external client has (T-EXT): the HMI mailbox and
# the alarm sink's delivery receipt. TIA treats a missing ExternalWritable as
# 'True', so every other type and data-block member says 'False' itself.
# Blocks whose members must each say that no client may write them.
EXPLICIT_KINDS = ("TYPE", "DATA_BLOCK", "FUNCTION_BLOCK")
HOST_WRITTEN_TYPES = {"st_hmirequest", "frk_deliveryreceipt"}
HOST_WRITTEN_MEMBERS = {("frk_eventdeliveryreceipt", "request")}


@dataclass
class Finding:
    path: pathlib.Path
    line: int
    rule: str
    message: str

    def __str__(self) -> str:
        return "%s:%d: %s %s" % (self.path, self.line, self.rule, self.message)


@dataclass
class Decl:
    name: str
    quoted: bool
    type_text: str
    attrs: str
    section: str
    line: int


@dataclass
class Block:
    kind: str                      # FUNCTION_BLOCK, FUNCTION, ORGANIZATION_BLOCK, DATA_BLOCK, TYPE
    name: str
    line: int                      # 1-based line of the header
    decls: list[Decl] = field(default_factory=list)
    nested: list[Decl] = field(default_factory=list)      # members of inline STRUCTs, dotted
    constants: list[Decl] = field(default_factory=list)
    body: str = ""                 # code with comments/strings blanked, positions preserved
    body_line: int = 0             # 1-based line where body text starts
    raw_body: str = ""


@lru_cache(maxsize=2048)
def strip_comments(text: str, *, keep_literals: bool = False) -> str:
    """Blanks comments and string literals, keeping offsets and newlines, so
    regexes see code only and line numbers survive."""
    out = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        two = text[i:i + 2]
        if two == "//":
            j = text.find("\n", i)
            j = n if j < 0 else j
            out.append(" " * (j - i)); i = j
        elif two == "(*":
            j = text.find("*)", i + 2)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", text[i:j])); i = j
        elif c == "'":
            j = i + 1
            while j < n and text[j] != "'":
                j += 2 if text[j] == "$" else 1
            j = min(j + 1, n)
            literal = text[i:j]
            out.append(literal if keep_literals else re.sub(r"[^\n']", " ", literal))
            i = j
        elif c == '"':
            j = i + 1
            while j < n and text[j] != '"':
                j += 2 if text[j] == "$" else 1
            j = min(j + 1, n)
            out.append(text[i:j]); i = j
        else:
            out.append(c); i += 1
    return "".join(out)


HEADER_RE = re.compile(r'^(FUNCTION_BLOCK|FUNCTION|ORGANIZATION_BLOCK|DATA_BLOCK|TYPE)\s+"([^"]+)"', re.M)
END_RE = {"FUNCTION_BLOCK": "END_FUNCTION_BLOCK", "FUNCTION": "END_FUNCTION",
          "ORGANIZATION_BLOCK": "END_ORGANIZATION_BLOCK", "DATA_BLOCK": "END_DATA_BLOCK", "TYPE": "END_TYPE"}
DECL_RE = re.compile(r'^\s*("?)([A-Za-z_][A-Za-z0-9_]*)\1\s*(\{[^}]*\})?\s*:\s*([^;]+);', re.M)


def parse_blocks(text: str) -> list[Block]:
    code = strip_comments(text)
    blocks = []
    declarations = strip_comments(text, keep_literals=True)
    for m in HEADER_RE.finditer(code):
        kind, name = m.group(1), m.group(2)
        end = re.compile(r"^\s*%s\b" % END_RE[kind], re.M).search(code, m.end())
        stop = end.start() if end else len(code)
        segment = code[m.start():stop]
        block = Block(kind, name, code.count("\n", 0, m.start()) + 1)
        begin = re.search(r"^\s*BEGIN\b", segment, re.M)
        head = segment[:begin.start()] if begin else segment
        if begin:
            block.body = segment[begin.end():]
            block.raw_body = text[m.start() + begin.end():stop]
            block.body_line = block.line + segment.count("\n", 0, begin.end())
        sections, outer = [], []
        raw_head = declarations[m.start():m.start() + len(head)]
        for line_no, line in enumerate(raw_head.splitlines(), start=block.line):
            s = line.strip()
            sec = re.match(r"(VAR_INPUT|VAR_OUTPUT|VAR_IN_OUT|VAR_TEMP|VAR\s+CONSTANT|VAR\s+DB_SPECIFIC|VAR)\b", s, re.I)
            if sec:
                sections.append(re.sub(r"\s+", " ", sec[1]).upper())
                continue
            if re.match(r"END_(VAR|STRUCT)\b", s, re.I):
                if sections:
                    sections.pop()
                    del outer[max(len(sections) - 1, 0):]
                continue
            inline_struct = re.match(r'^("?)(\w+)\1\s*(\{[^}]*\})?\s*:\s*STRUCT\b', s, re.I)
            if not sections and re.match(r"STRUCT\b", s, re.I):
                sections.append("STRUCT")
                continue
            if len(sections) == 1:
                section = sections[0]
                d = inline_struct or DECL_RE.match(line)
                if d:
                    decl = Decl(d[2], d[1] == '"', 'STRUCT' if inline_struct else d[4].strip(),
                                d[3] or "", section, line_no)
                    (block.constants if section == "VAR CONSTANT" else block.decls).append(decl)
            elif sections:
                d = inline_struct or DECL_RE.match(line)
                if d:
                    block.nested.append(Decl(".".join((*outer, d[2])), d[1] == '"',
                                             'STRUCT' if inline_struct else d[4].strip(), d[3] or "", sections[0], line_no))
            if inline_struct or re.match(r"STRUCT\b", s, re.I):
                sections.append("STRUCT")
                if inline_struct:
                    outer.append(inline_struct[2])
        blocks.append(block)
    return blocks


def line_of(block: Block, offset: int) -> int:
    return block.body_line + block.body.count("\n", 0, offset)


# ---------------------------------------------------------------- the rules

def check_ascii(path: pathlib.Path, data: bytes) -> list[Finding]:
    out = []
    for no, line in enumerate(data.split(b"\n"), start=1):
        if any(b > 0x7F for b in line):
            out.append(Finding(path, no, "T-ASCII", "non-ASCII byte: TIA reads a BOM-less source as ANSI"))
            break
    return out


def check_typefile(path: pathlib.Path, text: str) -> list[Finding]:
    out = []
    count = len(re.findall(r'^\s*TYPE\s+"', text, re.M))
    if count != 1:
        out.append(Finding(path, 1, "T-TYPEFILE", "%d TYPE blocks; one TYPE per .udt" % count))
    first = next((i for i, ln in enumerate(text.splitlines(), 1) if ln.strip()), None)
    if first is not None and not text.splitlines()[first - 1].lstrip().startswith("TYPE"):
        out.append(Finding(path, first, "T-TYPEFILE", "text before the TYPE keyword"))
    return out


def check_case_else(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-CASE: every CASE has an ELSE at its own nesting level."""
    out = []
    tokens = list(re.finditer(r"\b(CASE|END_CASE|ELSE|IF|END_IF)\b", block.body))
    stack = []  # entries: [kind, offset, has_else]
    for t in tokens:
        word = t.group(1)
        if word in ("CASE", "IF"):
            stack.append([word, t.start(), False])
        elif word == "ELSE" and stack:
            stack[-1][2] = True
        elif word in ("END_CASE", "END_IF") and stack:
            kind, off, has_else = stack.pop()
            if kind == "CASE" and not has_else:
                out.append(Finding(path, line_of(block, off), "T-CASE", "CASE without ELSE (Core §5.6)"))
    return out


def check_formal(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-FORMAL: SEL takes formal parameters only. STEP 7 V20 refuses
    SEL(g, a, b) at compile time (measured 2026-11-10, FB_ConfigurableCylinderCM)."""
    out = []
    for m in re.finditer(r"\bSEL\s*\(\s*(?![A-Za-z_]\w*\s*:=)", block.body):
        out.append(Finding(path, line_of(block, m.start()), "T-FORMAL", "SEL needs formal parameters (G := , IN0 := , IN1 := )"))
    return out


def check_keyword_and_collide(path: pathlib.Path, block: Block) -> list[Finding]:
    out = []
    seen = {}
    for d in block.decls + block.constants:
        low = d.name.lower()
        if low in HEADER_KEYWORDS and not d.quoted:
            out.append(Finding(path, d.line, "T-KEYWORD", 'member "%s" must be declared quoted ("%s")' % (d.name, d.name)))
        # STEP 7 V20: "Please remove the length specification" (measured 2026-12-26).
        if d.section == "VAR_IN_OUT" and re.match(r"W?STRING\s*\[", d.type_text, re.I):
            out.append(Finding(path, d.line, "T-LENGTH", "in-out string %s takes no length" % d.name))
        if low in RESERVED:
            out.append(Finding(path, d.line, "T-COLLIDE", "reserved word used as a name: %s" % d.name))
        if low in seen and seen[low] != d.name:
            out.append(Finding(path, d.line, "T-COLLIDE", "%s differs only in case from %s" % (d.name, seen[low])))
        seen.setdefault(low, d.name)
    return out


def check_ext(path: pathlib.Path, block: Block, fb_names: set[str]) -> list[Finding]:
    published = CONTRACT | {
        'line', 'nameplate', 'hostevents', 'systemhealth', 'signaltower', 'panels', 'runstyle', 'supportedrunstylespublished',
        'sequenceviewenabled', 'sequencestepcount', 'sequenceannotationcount', 'pending', 'currentstep',
        'currentstepelapsed', 'currentsteptimedout', 'sequencesteps', 'activesteps', 'sequenceannotations',
        'machinestate', 'oee', 'oeetrend', 'oeetrendhead', 'currentshift', 'shiftstartedat',
        'shiftproductiontarget', 'shifthistory', 'shifthistorycount', 'shifthistorytruncated',
    }
    fb_names = {name.casefold() for name in fb_names}
    out = []
    # The spikes are recorded experiments, never deployed; their sources stay as measured.
    explicit = block.kind in EXPLICIT_KINDS and "Spikes" not in path.parts
    for d in block.nested:
        if explicit and d.section != "VAR_TEMP" and not re.search(r"ExternalWritable\s*:=\s*'False'", d.attrs, re.I):
            out.append(Finding(path, d.line, "T-EXT",
                               "%s.%s must say ExternalWritable := 'False' (omitted means writable)" % (block.name, d.name)))
    for d in block.decls:
        host_written = (d.name.lower() == "hmirequest" and d.type_text.strip('"').lower() in ("st_hmirequest", "struct")
                        or block.kind == "TYPE" and block.name.lower() in HOST_WRITTEN_TYPES
                        or block.kind == "DATA_BLOCK"
                        and (block.name.lower(), d.name.lower()) in HOST_WRITTEN_MEMBERS)
        if explicit and d.section not in ("VAR_TEMP", "VAR_IN_OUT") and not host_written and not re.search(r"ExternalWritable\s*:=\s*'False'", d.attrs, re.I):
            out.append(Finding(path, d.line, "T-EXT",
                               "%s.%s must say ExternalWritable := 'False' (omitted means writable)" % (block.name, d.name)))
            continue
        writable = re.search(r"ExternalWritable\s*:=\s*'True'", d.attrs, re.I)
        if writable and not host_written:
            out.append(Finding(path, d.line, "T-EXT", "only a host-written member may be ExternalWritable (got %s)" % d.name))
        if block.kind != "FUNCTION_BLOCK" or not is_module_fb(block) or d.section != "VAR":
            continue
        is_fb = d.type_text.strip('"').casefold() in fb_names
        hidden = re.search(r"ExternalAccessible\s*:=\s*'False'", d.attrs, re.I)
        if not is_fb and d.name.lower() not in published and not hidden:
            out.append(Finding(path, d.line, "T-EXT", "private static %s must be ExternalAccessible := 'False'" % d.name))
    return out


# A Unit may run its lifecycle through the shared entry calls instead (unit_frame.scl.in).
UNIT_FRAME = ("FRK_UnitFrameBegin", "FRK_UnitFrameOperate", "FRK_UnitFrameResolve", "FRK_UnitFrameRelease",
              "FRK_UnitFrameConfig", "FRK_UnitFrameDispatch", "FRK_UnitFrameEnd", "FRK_UnitFrameFinish")
# The short frame of a hand-written block (frame_entry.scl.in): the same calls, folded.
UNIT_SHORT = ("FRK_UnitFrameOpen", "FRK_UnitFrameAfterChildren", "FRK_UnitFrameEnd", "FRK_UnitFrameFinish")
MODULE_SHORT = ("FRK_ModuleOpen", "FRK_ModuleAfterChildren", "FRK_ModuleClose")


def is_module_fb(block: Block) -> bool:
    # by any lifecycle call, so that forgetting one does not hide the module
    return any('"%s' % name in block.body for name in ("FRK_Begin\"", "FRK_UnitFrame", *MODULE_ROWS, *MODULE_SHORT))


def is_short_unit(block: Block) -> bool:
    return any('"%s"' % name in block.body for name in UNIT_SHORT[:2])


def is_short_module(block: Block) -> bool:
    return any('"%s"' % name in block.body for name in MODULE_SHORT)


def norm(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def check_frame(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-FRAME: FRK_Begin once, FRK_End once after it; on a module that declares
    MODULE_CM / MODULE_EM both sit inside the one quiescent guard (§3.14)."""
    out = []
    if is_entry_unit(block) or is_short_module(block):
        # T-FRAME for an entry-call block: each call once, in order, unconditionally.
        last = -1
        if is_entry_unit(block):
            frame, other = (UNIT_SHORT, UNIT_FRAME) if is_short_unit(block) else (UNIT_FRAME, ())
        else:                       # check_calls judges the call after the children
            frame, other = (MODULE_SHORT[0], MODULE_SHORT[2]), MODULE_CALLS[1:]
        folded = [n for n in other if n not in frame and re.search(r'"%s"\s*\(' % n, block.body)]
        if folded:
            out.append(Finding(path, block.body_line, "T-FRAME", "%s is already inside the short frame" % ", ".join(folded)))
        for name in frame:
            calls = [m.start() for m in re.finditer(r'"%s"\s*\(' % name, block.body)]
            if len(calls) != 1:
                out.append(Finding(path, block.body_line, "T-FRAME", "%s x%d: exactly once" % (name, len(calls))))
                return out
            if calls[0] < last:
                out.append(Finding(path, line_of(block, calls[0]), "T-FRAME", "%s out of order" % name))
            elif nesting_depth(block.body, calls[0]) != 0:
                out.append(Finding(path, line_of(block, calls[0]), "T-FRAME", "%s called conditionally" % name))
            last = calls[0]
        return out
    begins = [m.start() for m in re.finditer(r'"FRK_Begin"\s*\(', block.body)]
    ends = [m.start() for m in re.finditer(r'"FRK_End"\s*\(', block.body)]
    if len(begins) != 1 or len(ends) != 1:
        out.append(Finding(path, block.body_line, "T-FRAME", "FRK_Begin x%d, FRK_End x%d: exactly one each" % (len(begins), len(ends))))
        return out
    if ends[0] < begins[0]:
        out.append(Finding(path, line_of(block, ends[0]), "T-FRAME", "FRK_End before FRK_Begin"))
    guarded = any(c.name in ("MODULE_CM", "MODULE_EM") for c in block.constants)
    depth_begin = nesting_depth(block.body, begins[0])
    depth_end = nesting_depth(block.body, ends[0])
    if guarded:
        start = active_blocks(block.body, begins[0])
        finish = active_blocks(block.body, ends[0])
        guard = re.match(r"IF\s+(NOT\s*\(.*?\))\s+THEN\b", block.body[start[-1]:begins[0]], re.S | re.I) if start else None
        if not guard or start != finish or norm(guard[1]) not in (norm(QUIET_GUARD), norm(QUIET_RELEASE_GUARD), norm(QUIET_MODULE_GUARD)):
            out.append(Finding(path, line_of(block, begins[0]), "T-FRAME", "the lifecycle is not inside the exact quiescent guard (Part IV §3.14)"))
        elif depth_begin != 1 or depth_end != 1:
            out.append(Finding(path, line_of(block, begins[0]), "T-FRAME", "FRK_Begin/FRK_End must sit directly inside the quiescent guard"))
    elif any(c.name == "MODULE_UNIT" for c in block.constants) and (depth_begin or depth_end):
        unit_guard = QUIET_GUARD.replace("#Execute", "#RunReq").replace("#Abort", "#AbortReq")
        assignment = re.findall(r"#LifecycleActive\s*:=\s*([^;]+);", block.body, re.S)
        fences = list(re.finditer(r"\bIF\s+#LifecycleActive\s+THEN\b", block.body))
        valid = (len(assignment) == 1 and norm(assignment[0]) == norm(unit_guard)
                 and len(fences) == 2 and depth_begin == depth_end == 1
                 and fences[0].end() < begins[0] < fences[1].start() < ends[0])
        if not valid:
            out.append(Finding(path, line_of(block, begins[0]), "T-FRAME", "Unit lifecycle needs the exact RunReq/AbortReq quiescent assignment and paired LifecycleActive fences"))
        mailbox = list(re.finditer(r"\bIF\s+#HmiRequest.Sequence\s*<>\s*#MbLastSeq\s+THEN\b", block.body))
        predicate = re.search(r"#LifecycleActive\s*:=", block.body)
        if (len(mailbox) != 1 or predicate is None
                or nesting_depth(block.body, mailbox[0].start()) != 0
                or nesting_depth(block.body, predicate.start()) != 0
                or mailbox[0].start() >= predicate.start()):
            out.append(Finding(path, line_of(block, begins[0]), "T-FRAME", "Unit mailbox must run outside and before its lifecycle predicate"))
        clears = list(re.finditer(r"#Seq.RetVal\s*:=\s*0\s*;", block.body))
        if not any(nesting_depth(block.body, clear.start()) == 0 for clear in clears):
            out.append(Finding(path, line_of(block, begins[0]), "T-FRAME", "Unit per-scan sequence result clear must remain unconditional"))
        for mirror in ("Mode", "CurrentStep"):
            for write in re.finditer(r"#" + mirror + r"\s*:=", block.body):
                if nesting_depth(block.body, write.start()) != 0:
                    out.append(Finding(path, line_of(block, write.start()), "T-FRAME", "Unit published mirror must remain unconditional: " + mirror))
    elif depth_begin != 0 or depth_end != 0:
        out.append(Finding(path, line_of(block, begins[0]), "T-FRAME", "FRK_Begin/FRK_End must be unconditional"))
    return out


FIELD_CALL_RE = re.compile(r'"FRK_Cfg(?:Time|DInt|Real|LReal|Bool)"\s*\(')


def check_fields(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-FRAME for configuration field calls (config_fields.scl.in): every field call
    unconditional, then one unconditional FRK_CfgApply. A module makes them before
    FRK_Begin; an entry-call Unit between FRK_UnitFrameResolve, which stages the
    request, and FRK_UnitFrameConfig, which answers it. In the short frame the pairs are
    FRK_ModuleOpen, and FRK_UnitFrameOpen with FRK_UnitFrameAfterChildren."""
    out = []
    fields = [m.start() for m in FIELD_CALL_RE.finditer(block.body)]
    applies = [m.start() for m in re.finditer(r'"FRK_CfgApply"\s*\(', block.body)]
    if not fields and not applies:
        return out
    for offset in fields:
        if nesting_depth(block.body, offset) != 0:
            out.append(Finding(path, line_of(block, offset), "T-FRAME", "configuration field call made conditionally"))
    if len(applies) != 1 or not fields or applies[0] < fields[-1] or nesting_depth(block.body, applies[0]) != 0:
        out.append(Finding(path, line_of(block, (applies or fields)[0]), "T-FRAME", "field calls need one unconditional FRK_CfgApply after the last of them"))
        return out
    if is_entry_unit(block):
        stage, reply = UNIT_SHORT[:2] if is_short_unit(block) else ("FRK_UnitFrameResolve", "FRK_UnitFrameConfig")
        resolve = block.body.find('"%s"' % stage)
        answer = block.body.find('"%s"' % reply)
        if not (resolve < fields[0] and applies[0] < answer):
            out.append(Finding(path, line_of(block, fields[0]), "T-FRAME", "a Unit's field calls sit between %s and %s" % (stage, reply)))
    else:
        opening = MODULE_SHORT[0] if is_short_module(block) else "FRK_Begin"
        begin = block.body.find('"%s"' % opening)
        if begin < 0 or applies[0] > begin:
            out.append(Finding(path, line_of(block, fields[0]), "T-FRAME", "a module's field calls and FRK_CfgApply precede %s" % opening))
    return out


REASON_CALL_RE = re.compile(r'"FRK_ReasonRegister"\s*\(([^;]*)\)\s*;')


def check_reasons(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-REASON: a record that FRK_ReasonRegister would refuse at run time, as far as
    the call's literals show it, and one code registered twice in a block."""
    out, seen = [], set()
    for call in REASON_CALL_RE.finditer(block.body):
        given = {k: v.strip() for k, v in re.findall(r"(\w+)\s*:=\s*('[^']*'|[^,()]+)", call[1])}
        line = line_of(block, call.start())
        for name in ("Startup", "ReasonCode", "OperatorAction", "Consequence", "Priority", "Category", "Shelvable"):
            if given.get(name, "''") == "''":
                out.append(Finding(path, line, "T-REASON", "a registered reason needs " + name))
        for name in ("Priority", "Category"):
            if re.fullmatch(r"[+-]?\d+", given.get(name, "")) and not 0 <= int(given[name]) <= 2:
                out.append(Finding(path, line, "T-REASON", name + " is 0, 1 or 2"))
        if given.get("Category") == "1" and given.get("Shelvable", "").upper() == "TRUE":
            out.append(Finding(path, line, "T-REASON", "a safety reason is never shelvable"))
        code = given.get("ReasonCode")
        if re.fullmatch(r"[+-]?\d+", code or "") and int(code) < 10000:
            out.append(Finding(path, line, "T-REASON", "a project reason is 10000 or more; the bands below belong to the standard"))
        elif code in seen:
            out.append(Finding(path, line, "T-REASON", "reason %s is registered twice" % code))
        seen.add(code)
    return out


def check_reason_register(found: list[tuple[pathlib.Path, Block]]) -> list[Finding]:
    """T-REASON over one station: the register holds 32 records, and a code that two
    modules register keeps only the record of the last one."""
    out, owners = [], {}
    for path, block in found:
        for call in REASON_CALL_RE.finditer(block.body):
            code = re.search(r"\bReasonCode\s*:=\s*\+?(\d+)\s*[,)]", call[0])
            if not code:
                continue
            number, line = int(code[1]), line_of(block, call.start())
            if number not in owners:
                owners[number] = block.name
                if len(owners) > 32:
                    out.append(Finding(path, line, "T-REASON", "the register holds 32 project reasons; this is number %d" % len(owners)))
            elif owners[number] != block.name:
                out.append(Finding(path, line, "T-REASON", "reason %d is registered by %s already" % (number, owners[number])))
    return out


OPEN_RE = re.compile(r"\b(IF|CASE|FOR|WHILE|REPEAT)\b", re.I)
CLOSE_RE = re.compile(r"\b(END_IF|END_CASE|END_FOR|END_WHILE|END_REPEAT)\b", re.I)


BLOCK_RE = re.compile(r"\b((?:END_)?(?:IF|CASE|FOR|WHILE|REPEAT))\b", re.I)


def active_blocks(body: str, offset: int) -> list[int]:
    openings = []
    for token in BLOCK_RE.finditer(body, 0, offset):
        if token[1].upper().startswith("END_"):
            if openings:
                openings.pop()
        else:
            openings.append(token.start())
    return openings


def nesting_depth(body: str, offset: int) -> int:
    prefix = body[:offset]
    opens = len(OPEN_RE.findall(prefix))
    closes = len(CLOSE_RE.findall(prefix))
    return opens - closes


def check_cyclic(path: pathlib.Path, block: Block, module_names: set[str]) -> list[Finding]:
    """T-CYCLIC: every child MODULE (an FB that runs the lifecycle) is called
    exactly once, unconditionally. A sequence instance is not a child module:
    its lifecycle-only adapter runs it per mode (Part IV §3.5)."""
    module_names = {name.casefold() for name in module_names}
    out = []
    for d in block.decls:
        if d.section != "VAR" or d.type_text.strip('"').casefold() not in module_names:
            continue
        calls = [m.start() for m in re.finditer(r"#%s\s*\(" % re.escape(d.name), block.body)]
        if len(calls) != 1:
            out.append(Finding(path, d.line, "T-CYCLIC", "child %s called %d times; exactly once" % (d.name, len(calls))))
        elif nesting_depth(block.body, calls[0]) != 0:
            out.append(Finding(path, line_of(block, calls[0]), "T-CYCLIC", "child %s called conditionally" % d.name))
    return out


# A module that hands its commands, releases and diagnosis to the registry rows
# (14_ModuleRows.scl) makes these calls once each, in this order. A module that
# misses one compiles and runs; the command, abort or cause it carries is lost.
# The short frame folds them, so only MODULE_SHORT can be missed.
MODULE_ROWS = ("FRK_ModulePublish", "FRK_ModuleTake", "FRK_ModuleEnd")
MODULE_CALLS = ("FRK_SetIdentity", "FRK_ModulePublish", "FRK_ModuleTake", "FRK_Begin", "FRK_RouteAbort",
                "FRK_End", "FRK_ModuleEnd", "FRK_DiagSync")


def calls_of(body: str, name: str) -> list[int]:
    return [m.start() for m in re.finditer(r'"%s"\s*\(' % re.escape(name), body)]


def call_text(body: str, start: int) -> str:
    """One call from its name to the bracket that closes it."""
    depth = 0
    for at in range(body.index("(", start), len(body)):
        depth += {"(": 1, ")": -1}.get(body[at], 0)
        if not depth:
            return body[start:at + 1]
    return body[start:]


def is_entry_unit(block: Block) -> bool:
    return '"FRK_UnitFrame' in block.body


def check_calls(path: pathlib.Path, block: Block, module_names: set[str]) -> list[Finding]:
    """T-CALLS: the lifecycle calls a hand-written module or Unit must not forget
    (Part IV §3.14). Each one missing is silent on the controller."""
    body, out = block.body, []
    rows = any(calls_of(body, name) for name in MODULE_ROWS)
    unit = is_entry_unit(block)
    short = is_short_module(block)
    if not rows and not unit and not short:
        return out                  # a generated expanded frame; its generator owns the calls

    def missing(message: str) -> None:
        out.append(Finding(path, block.body_line, "T-CALLS", message))

    if rows or short:
        last = -1
        for name in ("FRK_SetIdentity", MODULE_SHORT[0], MODULE_SHORT[2]) if short else MODULE_CALLS:
            found = calls_of(body, name)
            if len(found) != 1:
                missing("%s x%d: a module calls it exactly once" % (name, len(found)))
                continue
            if found[0] < last:
                out.append(Finding(path, line_of(block, found[0]), "T-CALLS", "%s out of order" % name))
            last = max(last, found[0])
    states = calls_of(body, "FRK_State")
    sweeps = [at for name in ("FRK_StateSweep", MODULE_SHORT[0], UNIT_SHORT[0]) for at in calls_of(body, name)]
    if states and (len(sweeps) != 1 or sweeps[0] > states[0] or nesting_depth(body, sweeps[0])):
        missing("FRK_State needs one unconditional FRK_StateSweep before it, or a flag nobody publishes stays true")
    children = [d for d in block.decls if d.section == "VAR"
                and d.type_text.strip('"').casefold() in module_names]
    if rows and children and len(calls_of(body, "FRK_DiagComposite")) != 1:
        missing("a module with children calls FRK_DiagComposite exactly once, or their cause is not passed up")
    after = calls_of(body, MODULE_SHORT[1] if short else UNIT_SHORT[1]) if short or is_short_unit(block) else []
    if short and children and (len(after) != 1 or nesting_depth(body, after[0])):
        missing("a module with children calls FRK_ModuleAfterChildren exactly once, every scan, or their cause is not passed up")
    for child in children:
        name = re.escape(child.name)
        call = re.search(r"#%s\s*\(" % name, body)
        if not call:
            continue                # T-CYCLIC reports it
        if after and call.start() > after[0]:
            missing("child %s is called after the call that reads the children" % child.name)
        releases = [at for at in calls_of(body, "FRK_ChildRelease")
                    if re.search(r"Core\s*:=\s*#%s\.Core\b" % name, call_text(body, at))]
        if len(releases) != 1 or releases[0] > call.start():
            missing("child %s needs one FRK_ChildRelease before its call, or a reset leaves its command standing" % child.name)
        passed = re.search(r"\bAbort\s*:=[^,]*#Abort\b", call_text(body, call.start()))
        # a composite may also set it in its own abort branch, for the next scan
        assigned = (re.search(r"#%s\.Abort\s*:=[^;]*#Abort\b" % name, body[:call.start()])
                    or re.search(r"\bIF\b[^;]*#Abort\b(?:(?!\bEND_IF\b).)*#%s\.Abort\s*:=\s*TRUE" % name, body, re.S))
        if not passed and not assigned:
            missing("child %s never receives this module's Abort" % child.name)
    for chain in re.finditer(r"#(\w+)\s*\(", body):
        if not re.search(r"\bOwnerIndex\s*:=", call_text(body, chain.start())):
            continue
        if not re.search(r'"FRK_SeqOwnerStatus"\s*\(\s*Seq\s*:=\s*#%s\.Seq\b' % re.escape(chain[1]), body):
            missing("chain %s needs FRK_SeqOwnerStatus, or its fault never reaches the Unit" % chain[1])
    return out


BOOT_CALLS = ("FRK_ClockTick", "FRK_AccessStoreBoot", "FRK_ConfigModelRegister", "FRK_ConfigBoot")


def check_boot(path: pathlib.Path, block: Block, unit_instances: set[str]) -> list[Finding]:
    """T-BOOT: the OB that runs a hand-written Unit starts the library's services
    first, and declares every build constant to the engineering-gate register."""
    runs = [m.start() for m in re.finditer(r'"([^"]+)"\s*\(', block.body) if m[1].casefold() in unit_instances]
    if block.kind != "ORGANIZATION_BLOCK" or not runs:
        return []
    out = []
    for name in BOOT_CALLS:
        found = calls_of(block.body, name)
        many = name == "FRK_ConfigModelRegister"        # one call per model code and root
        if not found or len(found) > 1 and not many:
            out.append(Finding(path, block.body_line, "T-BOOT", "%s x%d: %s" % (
                name, len(found), "at least once" if many else "exactly once")))
        elif any(at > runs[0] or nesting_depth(block.body, at) for at in found):
            out.append(Finding(path, line_of(block, found[0]), "T-BOOT", "%s runs every scan, before the Unit" % name))
    registers, boot = (calls_of(block.body, n) for n in ("FRK_ConfigModelRegister", "FRK_ConfigBoot"))
    if registers and boot and registers[-1] > boot[0]:
        out.append(Finding(path, line_of(block, registers[-1]), "T-BOOT", "FRK_ConfigModelRegister comes before FRK_ConfigBoot"))
    gates = [call_text(block.body, at) for at in calls_of(block.body, "FRK_EngineeringGate")]
    for constant in block.constants:
        if constant.type_text.split(":=")[0].strip().casefold() == "bool" and not any(
                re.search(r"\bActive\s*:=\s*#%s\b" % re.escape(constant.name), gate) for gate in gates):
            out.append(Finding(path, constant.line, "T-BOOT",
                               "build constant %s is not declared with FRK_EngineeringGate" % constant.name))
    return out


def check_core(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-CORE: an AUTHORED region never writes a lifecycle member of #Core."""
    out = []
    raw = block.raw_body
    markers = [(m.start(), "authored" in m.group(1).lower() and "generated:" not in m.group(1).lower())
               for m in re.finditer(r"//\s*----\s*([^\n]*)", raw)]
    for m in re.finditer(r"(=>\s*)?#Core\.(\w+)(?:\.\w+|\[[^\]]*\])*\s*(:=)?", block.body, re.I):
        if not (m[1] or m[3]):
            continue
        member = m[2].casefold()
        region = [authored for pos, authored in markers if pos < m.start()]
        if region and region[-1] and member in LIFECYCLE:
            out.append(Finding(path, line_of(block, m.start()), "T-CORE", "authored code writes lifecycle member #Core.%s" % m[2]))
    return out


def check_ownio(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-OWNIO: a block never reads its own output nor writes its own input."""
    out = []
    if block.kind not in ("FUNCTION_BLOCK", "FUNCTION"):
        return out
    outputs = {d.name.casefold() for d in block.decls if d.section == "VAR_OUTPUT"}
    inputs = {d.name.casefold() for d in block.decls if d.section == "VAR_INPUT"}
    for m in re.finditer(r"(=>\s*)?#(\w+)((?:\.\w+|\[[^\]]*\])*)\s*(:=)?", block.body):
        name, written_by_out, assigned = m.group(2), m.group(1), m.group(4)
        if name.casefold() in outputs and not written_by_out and not assigned:
            out.append(Finding(path, line_of(block, m.start()), "T-OWNIO", "reads its own output #%s" % name))
        if name.casefold() in inputs and (assigned or written_by_out):
            out.append(Finding(path, line_of(block, m.start()), "T-OWNIO", "writes its own input #%s" % name))
    return out


def check_seq(path: pathlib.Path, block: Block) -> list[Finding]:
    """Check the exits of every authored ST step, including the native scan-step form."""
    findings = []
    for case in re.finditer(r"\bCASE\s+#Seq\.(Step|ScanStep)\s+OF\b", block.body, re.I):
        tail = block.body[case.end():]
        end = next((token for token in re.finditer(r"\bEND_CASE\b", tail, re.I)
                    if nesting_depth(tail, token.start()) == 0), None)
        region = tail[:end.start()] if end else tail
        markers = [token for token in re.finditer(r"^[ \t]*(?:(\d+)\s*:(?!=)|(ELSE)\b)", region, re.M | re.I)
                   if nesting_depth(region, token.start()) == 0]
        native = case.group(1).lower() == "scanstep"
        exits = r'"FRK_Seq(?:Route|Complete)"' if native else r'"FRK_Seq_Advance"'
        terminal = re.compile(exits + r'\s*\([^;]*\)\s*;(?:\s*END_IF\s*;|\s*END_REGION\s*;?)*\s*$', re.S | re.I)
        for index, label in enumerate(markers):
            if label.group(2):
                break
            stop = markers[index + 1].start() if index + 1 < len(markers) else len(region)
            branch = region[label.end():stop]
            direct_step_write = re.search(r"#Seq\.(?:Scan)?Step\s*:=", branch, re.I)
            if direct_step_write or not terminal.search(branch):
                expected = "FRK_SeqRoute or FRK_SeqComplete" if native else "FRK_Seq_Advance"
                findings.append(Finding(path, line_of(block, case.end() + label.start()), "T-SEQ",
                                        "step %s must end through %s" % (label.group(1), expected)))
    return findings


def module_tier(block: Block) -> int | None:
    for constant in block.constants:
        if constant.name.upper() in {"MODULE_UNIT", "MODULE_EM", "MODULE_CM"}:
            return {"MODULE_UNIT": 1, "MODULE_EM": 2, "MODULE_CM": 3}[constant.name.upper()]
    identity = re.search(r'"FRK_SetIdentity"\s*\([^;]*\bModuleType\s*:=\s*([123])\b', block.body, re.I)
    return int(identity[1]) if identity else None


def check_tier(path: pathlib.Path, block: Block, tiers: dict[str, int]) -> list[Finding]:
    parent = module_tier(block)
    findings = []
    for decl in block.decls:
        child = tiers.get(decl.type_text.strip('"').casefold())
        if decl.section == "VAR" and child and (parent == 3 or parent == 2 and child == 1):
            findings.append(Finding(path, decl.line, "T-TIER",
                                    "%s cannot contain %s" % (block.name, decl.name)))
    return findings


IO_REFERENCE = re.compile(r'%[IQM](?:[BWD])?\d+(?:\.\d+)?|\bIO_\w+\b', re.I)


def tag_table_references(path: pathlib.Path) -> set[str]:
    tags = set()
    tables = path.rglob("*.xml") if path.is_dir() else (path,) if path.suffix == ".xml" else ()
    for table in tables:
        data = table.read_bytes()
        if b"<SW.Tags.PlcTagTable" not in data:
            continue
        for element in ET.fromstring(data).iter("SW.Tags.PlcTag"):
            name = element.findtext("AttributeList/Name")
            address = element.findtext("AttributeList/LogicalAddress") or ""
            if name and IO_REFERENCE.fullmatch(address):
                tags.add(name.casefold())
    return tags


def check_io(path: pathlib.Path, block: Block, tags: set[str]) -> list[Finding]:
    # Native projects name their one process-image boundary IoDriver or F_*Io.
    if re.search(r'IoDriver|^F_\w*Io$', block.name, re.I):
        return []
    matches = list(IO_REFERENCE.finditer(block.body))
    matches.extend(match for match in re.finditer(r'"([^"]+)"', block.body)
                   if match[1].casefold() in tags and not IO_REFERENCE.search(match[0]))
    return [Finding(path, line_of(block, match.start()), "T-IO",
                    "process tag %s belongs to the project I/O driver" % match[0])
            for match in matches]


def check_library(path: pathlib.Path, block: Block, project_only: bool,
                  library_names: set[str]) -> list[Finding]:
    in_starter = any(parent.name.casefold() == "starter" for parent in path.parents)
    name = block.name.casefold()
    if (project_only or in_starter) and (name.startswith("frk_") or name in library_names):
        return [Finding(path, block.line, "T-LIB",
                        "project source must use the library's %s" % block.name)]
    return []


# ------------------------------------------------------------------- driver

# The released runtime library a project consumes. A project folder linted on its own
# declares instances of library FBs (FB_CylinderCM, FB_DigitalInputCM) whose types it
# does not contain; T-EXT must still know them as FBs, not as private data.
LIBRARY_SOURCES = pathlib.Path(__file__).resolve().parents[1] / "Library" / "RuntimeCandidate" / "src"


def library_blocks(root: pathlib.Path = LIBRARY_SOURCES) -> list[Block]:
    if not root.is_dir():
        return []
    return [b for f in sorted(p for p in root.iterdir() if p.suffix in SOURCE_SUFFIXES)
            for b in parse_blocks(f.read_bytes().decode("ascii", errors="replace"))]


def library_fb_names(root: pathlib.Path = LIBRARY_SOURCES) -> set[str]:
    return {b.name for b in library_blocks(root) if b.kind == "FUNCTION_BLOCK"}


def check_return(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-RETURN: a module or Unit FB runs to its end. A RETURN spliced into one
    skipped its alarms and its HmiResponse acknowledgement."""
    return [Finding(path, line_of(block, m.start()), "T-RETURN",
                    "RETURN in a module FB skips the rest of its scan; move the work into an FC")
            for m in re.finditer(r"\bRETURN\s*;", block.body, re.I)]


def check_time(path: pathlib.Path, block: Block, time_members: frozenset[str] = frozenset()) -> list[Finding]:
    """T-NARROW: LDT_TO_DT refuses dates outside 1990..2089 and drops ENO.
    T-TIME: TIME + TIME turns negative after 24.8 days."""
    out = [Finding(path, line_of(block, m.start()), "T-NARROW",
                   "LDT_TO_DT fails outside 1990..2089; keep LDT")
           for m in re.finditer(r"\bLDT_TO_DT\s*\(", block.body, re.I)]
    times = {d.name.casefold() for d in block.decls if d.type_text.casefold() == "time"}
    path_re = r"(?:#|\")\w+\"?(?:\.\w+|\[[^\]]*\])*"

    def is_time(name: str) -> bool:
        plain = re.sub(r"\[[^\]]*\]", "", name).strip('#"')
        return (plain.rsplit(".", 1)[1] in time_members if "." in plain else plain in times)
    for m in re.finditer(r"(%s)\s*:=(?!>)\s*([^;]*);" % path_re, block.body):
        operands = re.findall(r"(?:^|\+)\s*(%s)\s*(?=\+|$)" % path_re, m[2].strip())
        if (is_time(m[1].casefold()) and "+" in m[2]
                and any(is_time(name.casefold()) for name in operands)):
            out.append(Finding(path, line_of(block, m.start()), "T-TIME",
                               "TIME sum into %s wraps negative; add in LInt and saturate" % m[1]))
    return out


# An index the caller has already validated, with where that happens.
BOUNDED_BY_CALLER = {
    "#RootIndex": "the config-set FCs take the root slot FRK_ConfigRoot resolved",
    "#Core.RegIndex": "the registry assigns it and a refused registration never runs",
    "#AlarmLog.HistorySlot": "set from the validated recovery slot",
}
# The same, for one block only: anywhere else the index is still checked.
BOUNDED_IN = {
    ("FRK_AlarmResetClose", "#Slot"): "both callers loop over 1..16",
    ("FRK_UnitModeResolve", "#Unit.Mode"): "the Unit frame resets a mode outside 0..6 first, and a request is range-checked",
    ("FRK_IntegerSubtract", "#LeftValue.Used"): "every producer of a FRK_ConfigInteger keeps Used within its limbs",
    ("FRK_ProfileClose", "#Book.OpenClass"): "FRK_ProfileStep refuses a class outside 0..4 before it stores one",
}


def check_bounds(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-BOUNDS: an index that comes from outside the block is compared, limited
    or computed with MOD in it. An index outside the array stops an S7 CPU."""
    if "Spikes" in path.parts:
        return []                   # the S11 spike indexes out of range on purpose
    outside = {d.name.casefold() for d in block.decls if d.section in ("VAR_INPUT", "VAR_IN_OUT")}
    out = []
    for m in re.finditer(r"\[\s*(#[\w.]+)\s*(?:[-+]\s*\d+)?\s*\]", block.body):
        index = m[1]
        if index in BOUNDED_BY_CALLER or (block.name, index) in BOUNDED_IN:
            continue
        if "." not in index and index[1:].casefold() not in outside:
            continue
        name = re.escape(index) + r"(?![\w.])"
        # before the access, and an upper limit: "<> 0" or "> 0" keeps nothing inside
        if not re.search(r"%s\s*(?:<=|<(?!>)|>=?\s*(?!0\b)[\w#\"(]|=\s*\d)|(?:<=|>=|(?<!<)>|<(?!>))\s*%s|\bCASE\s+%s"
                         r"|\bIN\s*:=\s*%s|\bFOR\s+%s|%s\s*:=\s*(?:\d|[^;]*\bMOD\b)" % ((name,) * 6),
                         block.body[:m.start()], re.I):
            out.append(Finding(path, line_of(block, m.start()), "T-BOUNDS",
                               "index %s is never range-checked in this block" % index))
    return out


def check_permit(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-PERMIT: a permit diagnostic that names a reason also carries its code."""
    out = []
    for m in re.finditer(r"(#[\w.]*PermitDiagnostic)\.Description\s*:=", block.body):
        start = max([t.end() for t in re.finditer(r"\b(?:THEN|ELSE|DO|OF)\b", block.body[:m.start()])], default=0)
        end = re.compile(r"\b(?:ELSIF|ELSE|END_IF|END_CASE|END_FOR)\b").search(block.body, m.end())
        branch = block.body[start:end.start() if end else None]
        if not re.search(re.escape(m[1]) + r"\.ReasonCode\s*:=(?!\s*0\s*;)", branch):
            out.append(Finding(path, line_of(block, m.start()), "T-PERMIT",
                               "%s has a text but no ReasonCode" % m[1]))
    return out


SENSOR_TYPES = {"fb_twohandstartcm", "fb_airpressuremonitorcm", "fb_digitalinputcm", "fb_analoginputcm"}
ACTUATOR_TYPES = {"fb_cylindercm", "fb_configurablecylindercm", "fb_axiscm", "fb_robotcm", "fb_analogoutputcm",
                  "fb_powergroupcm"}


def check_order(path: pathlib.Path, block: Block) -> list[Finding]:
    """T-ORDER: sensors run before the actuators whose permits read them, or a
    permit is one scan old."""
    calls = {}
    for d in block.decls:
        kind = d.type_text.strip('"').casefold()
        if kind in SENSOR_TYPES | ACTUATOR_TYPES:
            found = re.search(r"#%s\s*\(" % re.escape(d.name), block.body)
            if found:
                calls[d.name] = (kind in SENSOR_TYPES, found.start())
    actuators = [at for sensor, at in calls.values() if not sensor]
    return [Finding(path, line_of(block, at), "T-ORDER",
                    "sensor %s is called after an actuator" % name)
            for name, (sensor, at) in calls.items()
            if sensor and actuators and at > min(actuators)]


def lint(paths: list[pathlib.Path], *, project_only: bool = False) -> list[Finding]:
    files = []
    for p in paths:
        files.extend(sorted(f for f in p.rglob("*") if f.suffix in ASCII_SUFFIXES) if p.is_dir() else [p])
    findings: list[Finding] = []
    tags = set().union(*(tag_table_references(p) for p in paths))
    parsed = []
    sources = []
    for f in files:
        if f.suffix == '.xml':
            continue
        data = f.read_bytes()
        findings += check_ascii(f, data)
        if f.suffix not in SOURCE_SUFFIXES:
            continue
        text = data.decode("ascii", errors="replace")
        if f.suffix == ".udt":
            findings += check_typefile(f, text)
        parsed.append((f, parse_blocks(text)))
        sources.append(text)
    for p in paths:
        findings += check_reason_register([(f, b) for f, blocks in parsed if f == p or p in f.parents
                                           for b in blocks if b.kind == "FUNCTION_BLOCK"])
    # The released library is known even when only a project folder is linted
    # (--project-only): its module FBs, tiers and block names drive T-CYCLIC,
    # T-TIER and T-LIB exactly as when the library is linted alongside.
    library = library_blocks()
    known = library + [b for _, blocks in parsed for b in blocks]
    fb_names = {b.name.casefold() for b in known if b.kind == "FUNCTION_BLOCK"}
    module_names = {b.name.casefold() for b in known
                    if b.kind == "FUNCTION_BLOCK" and is_module_fb(b)}
    tiers = {b.name.casefold(): tier for b in known
             if b.kind == "FUNCTION_BLOCK" and (tier := module_tier(b)) is not None}
    # A member name that is Time in every type that has it; a name used for both is not judged.
    named: dict[str, set[bool]] = {}
    for b in known:
        for d in (*b.decls, *b.nested) if b.kind in ("TYPE", "DATA_BLOCK") else ():
            named.setdefault(d.name.rsplit(".", 1)[-1].casefold(), set()).add(
                bool(re.fullmatch(r"(?:array\s*\[.*\]\s*of\s+)?time(?:\s*:=.*)?", d.type_text, re.I | re.S)))
    time_members = frozenset(name for name, kinds in named.items() if kinds == {True})
    library_names = {block.name.casefold() for block in library} | {
        block.name.casefold() for path, blocks in parsed
        if any(parent.name == "RuntimeCandidate" for parent in path.parents)
        for block in blocks}
    # An instance DB names its function block on a line of its own.
    units = {b.name.casefold() for b in known if b.kind == "FUNCTION_BLOCK" and is_entry_unit(b)}
    unit_instances = {m[1].casefold() for text in sources
                      for m in re.finditer(r'^DATA_BLOCK\s+"([^"]+)"(?:(?!^BEGIN).)*?^\s*"([^"]+)"\s*$', text, re.M | re.S)
                      if m[2].casefold() in units}
    for f, blocks in parsed:
        for b in blocks:
            findings += check_keyword_and_collide(f, b)
            findings += check_library(f, b, project_only, library_names)
            findings += check_tier(f, b, tiers)
            findings += check_ext(f, b, fb_names)
            if b.kind in ("FUNCTION_BLOCK", "FUNCTION", "ORGANIZATION_BLOCK"):
                findings += check_case_else(f, b)
                findings += check_formal(f, b)
                findings += check_ownio(f, b)
                findings += check_seq(f, b)
                findings += check_io(f, b, tags)
                findings += check_time(f, b, time_members)
                findings += check_bounds(f, b)
                findings += check_permit(f, b)
                findings += check_order(f, b)
                findings += check_boot(f, b, unit_instances)
            if b.kind == "FUNCTION_BLOCK":
                findings += check_calls(f, b, module_names)
            if b.kind == "FUNCTION_BLOCK" and is_module_fb(b):
                findings += check_frame(f, b)
                findings += check_fields(f, b)
                findings += check_reasons(f, b)
                findings += check_cyclic(f, b, module_names)
                findings += check_core(f, b)
                findings += check_return(f, b)
    return findings


def main(argv: list[str]) -> int:
    root = pathlib.Path(__file__).resolve().parents[1]
    paths = [pathlib.Path(a) for a in argv if not a.startswith("--")]
    if not paths:
        defaults = ("Spikes", "Starter", "Library/RuntimeCandidate/src", "Tests/Templates",
                    "Tests/Limits", "Tests/TextChannel", "Tests/Generator/generated",
                    "Examples/PressDemo/generated", "Examples/ScrewdriverDemo")
        paths = [root / name for name in defaults if (root / name).is_dir()]
    if not paths:
        print("usage: tia_lint.py [--project-only] <source file or directory> [...]")
        return 2
    findings = lint(paths, project_only="--project-only" in argv)
    for f in findings:
        print(f)
    print("tia_lint: %d finding(s)" % len(findings))
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
