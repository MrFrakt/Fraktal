"""Render the reusable module catalog from the TwinCAT library declarations.

FraktalCore/PLC/TwinCAT/Framework/MODULE_CATALOG.md is generated from:

  * every function block in Fraktal_Modules, and the device CMs in
    Fraktal_Core/DeviceCMs: its own leading comment, its base, its command
    enumeration, its ParCfg and HAL structures, and the reason codes it raises
    (resolved through PL_ModuleReasons / PL_TcpDevReasons);
  * the library versions in the two .plcproj files;
  * brand availability from Specification/compatibility.json ("modules"),
    never from the Siemens or Allen-Bradley trees, so it runs unchanged on the
    public export, which does not carry them.

    python tools/module_catalog.py            # rewrite the Markdown
    python tools/module_catalog.py --check    # exit 1 when stale or incomplete
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FW = ROOT / "FraktalCore" / "PLC" / "TwinCAT" / "Framework"
TARGET = FW / "MODULE_CATALOG.md"
COMPAT = ROOT / "Specification" / "compatibility.json"
REASONS = [FW / "Fraktal_Modules" / "Params" / "PL_ModuleReasons.TcGVL",
           FW / "Fraktal_Core" / "Params" / "PL_TcpDevReasons.TcGVL"]
# Where a feature is, in words a reader needs no legend for; ◐ marks a stated limit.
MARK = {"starter": "Starter", "starter-limited": "Starter ◐", "library": "Library",
        "library-limited": "Library ◐", "no": "—"}
GROUPS = ["Control Modules", "Equipment Modules", "Device connectors and helpers", "Simulation models"]
CM_BASES = {"FB_ControlModuleBase", "FB_AsciiDeviceCM", "FB_TcpVisionCM", "FB_TcpCodeReaderCM"}


def _cdata(text: str) -> str:
    found = re.search(r"<Declaration><!\[CDATA\[(.*?)\]\]>", text, re.S)
    return found.group(1) if found else ""


def _prose(text: str) -> str:
    """Declaration comments as printed: ASCII section refs (S7.2.1) become §, " - " an em dash."""
    text = re.sub(r"(?<![\w§-])S(\d+(?:\.\d+)+[a-z]?)\b", r"§\1", text)
    text = re.sub(r"(?:(?<=[(/])|(?<=Core ))S(\d+[a-z]?)\b", r"§\1", text)
    # A " - " opening an item of an inline list (after ":" or ";") is a bullet, not a dash.
    return text.replace(": - ", ": ").replace("; - ", "; ").replace(" - ", " — ")


def _cell(text: str) -> str:
    return _prose(text or "—").replace("|", r"\|").replace("\n", " ").strip()


def _comment_block(declaration: str, before: str) -> str:
    """The // lines directly above the line that starts with `before`."""
    lines = declaration.splitlines()
    end = next((i for i, l in enumerate(lines) if l.lstrip().startswith(before)), len(lines))
    block = []
    for line in reversed(lines[:end]):
        if not line.strip().startswith("//"):
            if block or line.strip():
                break
            continue
        block.insert(0, line.strip()[2:].strip())
    return " ".join(block)


def _dut(name: str) -> str:
    for lib in ("Fraktal_Modules", "Fraktal_Core"):
        hits = list((FW / lib).rglob(f"{name}.TcDUT"))
        if hits:
            return _cdata(hits[0].read_text(encoding="utf-8", errors="replace"))
    return ""


def enum_members(name: str) -> list[tuple[str, str]]:
    body = re.search(r"\((.*)\)", _dut(name), re.S)
    if not body:
        return []
    out = []
    for line in body.group(1).splitlines():
        comment = line.split("//", 1)[1].strip() if "//" in line else ""
        for member in re.findall(r"([A-Z][A-Z0-9_]*)\s*:=", line.split("//", 1)[0]):
            if member != "NONE":
                out.append((member, comment))
    return out


def struct_members(name: str) -> list[tuple[str, str, str]]:
    body = re.search(r"STRUCT(.*?)END_STRUCT", _dut(name), re.S)
    if not body:
        return []
    out = []
    for line in body.group(1).splitlines():
        code, _, comment = line.partition("//")
        found = re.match(r"\s*([A-Za-z_][\w, ]*?)\s*:\s*([^:;=]+?)\s*(?::=\s*([^;]+?))?\s*;", code)
        if not found:
            continue
        for member in (m.strip() for m in found.group(1).split(",")):
            out.append((member, found.group(2).strip(), comment.strip()))
    return out


def reason_codes() -> dict[str, tuple[str, int]]:
    codes = {}
    for gvl in REASONS:
        if gvl.is_file():
            for symbol, code in re.findall(r"^\s*([A-Z][A-Z0-9_]*)\s*:\s*DINT\s*:=\s*(\d+)", gvl.read_text(encoding="utf-8", errors="replace"), re.M):
                codes[symbol] = (gvl.stem, int(code))
    return codes


def modules() -> list[dict]:
    files = sorted((FW / "Fraktal_Modules").glob("FB_*.TcPOU")) + sorted((FW / "Fraktal_Core" / "DeviceCMs").glob("FB_*.TcPOU"))
    codes = reason_codes()
    out = []
    for path in files:
        text = path.read_text(encoding="utf-8", errors="replace")
        declaration = _cdata(text)
        head = re.search(r"FUNCTION_BLOCK\s+(?:(?:ABSTRACT|FINAL|INTERNAL|PUBLIC)\s+)*(\w+)(?:\s+EXTENDS\s+(\w+))?(?:\s+IMPLEMENTS\s+([\w, ]+))?", declaration)
        name, base, implements = head.group(1), head.group(2) or "", (head.group(3) or "").strip()
        command = re.search(r"^\s*Command\s*:\s*(E_\w+)", declaration, re.M)
        parcfg = re.search(r"^\s*ParCfg\s*:\s*(ST_\w+)", declaration, re.M)
        hal = re.search(r"(ST_\w+Hal)\b", declaration)
        raised = sorted({(codes[s][1], s) for s in re.findall(r"PL_(?:Module|TcpDev)Reasons\.(\w+)", text) if s in codes})
        if name.endswith("Sim"):
            group = "Simulation models"
        elif base == "FB_EquipmentModuleBase":
            group = "Equipment Modules"
        elif base in CM_BASES:
            group = "Control Modules"
        else:
            group = "Device connectors and helpers"
        out.append({
            "name": name, "base": base, "implements": implements, "group": group,
            "library": path.relative_to(FW).parts[0],
            "source": path.relative_to(FW).as_posix(),
            "summary": _comment_block(declaration, "FUNCTION_BLOCK"),
            "command": command.group(1) if command else "",
            "commands": enum_members(command.group(1)) if command else [],
            "parcfg": parcfg.group(1) if parcfg else "",
            "parcfg_members": struct_members(parcfg.group(1)) if parcfg else [],
            "hal": hal.group(1) if hal else "",
            "hal_members": struct_members(hal.group(1)) if hal else [],
            "reasons": raised,
        })
    return out


def _version(project: str) -> str:
    found = re.search(r"<ProjectVersion>([^<]+)</ProjectVersion>", (FW / project / f"{project}.plcproj").read_text(encoding="utf-8", errors="replace"))
    return found.group(1) if found else "?"


def render(items: list[dict], availability: dict) -> str:
    types = availability["types"]
    out = ["# Reusable module catalog", "",
           "<!-- Generated from the TwinCAT library declarations by tools/module_catalog.py; brand availability comes "
           "from Specification/compatibility.json. Edit those sources, never this file. -->", "",
           f"The TwinCAT libraries Fraktal_Core {_version('Fraktal_Core')} and Fraktal_Modules {_version('Fraktal_Modules')} ship "
           "these types. A station composes its machine from them: each type already carries the command handshake, its "
           "diagnostics and its published data, so a project adds only its sequences and wiring. Every type is available "
           "on TwinCAT 3; the other brands' columns say where the same type is in their public version.", "",
           *(f"- **{MARK[k]}**: {v}." for k, v in availability["legend"].items()), "",
           availability["note"], "",
           "| Type | Kind | Extends | Commands | Reason codes | Siemens TIA | Allen-Bradley |",
           "|---|---|---|---|---|:-:|:-:|"]
    for group in GROUPS:
        for m in (i for i in items if i["group"] == group):
            codes = ", ".join(str(c) for c, _ in m["reasons"]) or "—"
            cmds = ", ".join(c for c, _ in m["commands"]) or "—"
            out.append(f"| [`{m['name']}`](#{m['name'].lower()}) | {group[:-1] if group.endswith('s') else group} | "
                       f"{('`' + m['base'] + '`') if m['base'] else '—'} | {cmds} | {codes} | "
                       f"{MARK[types[m['name']]['tia']]} | {MARK[types[m['name']]['ab']]} |")
    for group in GROUPS:
        out += ["", f"## {group}"]
        for m in (i for i in items if i["group"] == group):
            out += ["", f"### {m['name']}", ""]
            facts = [f"Library: {m['library']} (`{m['source']}`)"]
            if m["base"]:
                facts.append(f"extends `{m['base']}`")
            if m["implements"]:
                facts.append("implements " + ", ".join(f"`{i.strip()}`" for i in m["implements"].split(",")))
            out.append("; ".join(facts) + ".")
            if m["summary"]:
                out += ["", _prose(m["summary"])]
            note = types[m["name"]].get("note")
            if note:
                out += ["", f"Other brands: {note}"]
            if m["commands"]:
                out += ["", f"**Commands** (`{m['command']}`):", ""]
                out += [f"- `{c}`" + (f": {_prose(d)}" if d else "") for c, d in m["commands"]]
            if m["parcfg_members"]:
                out += ["", f"**Configuration** (`{m['parcfg']}`, the first member is its schema version):", "",
                        "| Member | Type | Note |", "|---|---|---|"]
                out += [f"| `{n}` | `{t}` | {_cell(c)} |" for n, t, c in m["parcfg_members"]]
            if m["hal_members"]:
                out += ["", f"**Hardware signals** (`{m['hal']}`):", "", "| Signal | Type | Note |", "|---|---|---|"]
                out += [f"| `{n}` | `{t}` | {_cell(c)} |" for n, t, c in m["hal_members"]]
            if m["reasons"]:
                out += ["", "**Reason codes** it raises, rationalized in the "
                        "[reason and alarm code catalog](../../../../Specification/REASON_CATALOG.md): "
                        + ", ".join(f"{c} `{s}`" for c, s in m["reasons"]) + "."]
    return "\n".join(out) + "\n"


def problems(items: list[dict], availability: dict) -> list[str]:
    names = {m["name"] for m in items}
    declared = set(availability["types"])
    errors = [f"{n}: no brand availability in compatibility.json modules.types" for n in sorted(names - declared)]
    errors += [f"{n}: listed in compatibility.json modules.types but not a library function block" for n in sorted(declared - names)]
    for name, row in availability["types"].items():
        for brand in ("tia", "ab"):
            if row.get(brand) not in MARK:
                errors.append(f"{name}: bad {brand} status {row.get(brand)!r}")
    return errors


def main(argv: list[str]) -> int:
    availability = json.loads(COMPAT.read_text(encoding="utf-8"))["modules"]
    items = modules()
    errors = problems(items, availability)
    text = render(items, availability) if not errors else ""
    if "--check" not in argv:
        if errors:
            for error in errors:
                print("ERROR " + error)
            return 1
        TARGET.write_bytes(text.encode("utf-8"))
        print(f"wrote {TARGET.relative_to(ROOT).as_posix()} ({len(items)} types)")
        return 0
    if not errors and (not TARGET.exists() or TARGET.read_bytes() != text.encode("utf-8")):
        errors.append(f"{TARGET.relative_to(ROOT).as_posix()} is stale: run python tools/module_catalog.py")
    for error in errors:
        print("ERROR " + error)
    print(f"module_catalog: {len(errors)} error(s), {len(items)} types")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
