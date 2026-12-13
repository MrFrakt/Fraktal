"""Native Allen-Bradley L5X lint, publication rules: what the readers will discover, offline.

The canonical readers discover a station from a live capture: every structure
with a ``Status`` is a module, its ``Status.Name`` must be its dotted browse
path and its ``ModuleType`` a Core tier. This lint applies the same rule, and
Part III §5.3 G-TIER, to a Studio-exported L5X, before anything is downloaded.
It reads only the export: no declaration, no generator (Part III §2.5).

* G-NAMES: every module's ``Status.Name`` equals its path from the root tag.
* G-TIER: a root is a Unit; a module's tier is 1, 2 or 3; an EquipmentModule
  holds no Unit; a ControlModule holds no module; a module array is not
  discoverable and is refused.
* G-TYPE: a Unit or EquipmentModule publishes into the type its
  ``Status.TypeKey`` names (``FRK_T_<Segment>Unit``/``Em``): the controller
  derives that name to annotate the type, so a type renamed without its key
  makes the reader refuse the whole manifest.
* Identity is read from the tag's initial data: Decorated where the file
  carries it, otherwise its L5K data decoded against the file's own types
  (Studio exports a large tag, such as a whole root, in L5K only). A
  published module tag whose identity cannot be read is refused (fail
  closed), never assumed.

Seed of the public lint (handover increment 3); registration agreement,
naming and lifecycle rules join it with registration.
"""
from __future__ import annotations

import xml.etree.ElementTree as ET
from pathlib import Path

import fraktal_ab_native_l5x as l5x

UNIT, EM, CM = l5x.UNIT, l5x.EM, l5x.CM
_ESCAPES = {"$$": "$", "$'": "'", "$L": "\n", "$N": "\n", "$P": "\f", "$R": "\r", "$T": "\t"}


def _string(member) -> str:
    """A Decorated StringFamily value: LEN, then DATA as a quoted ASCII literal."""
    length = int(member.find("DataValueMember[@Name='LEN']").get("Value"))
    literal = (member.find("DataValueMember[@Name='DATA']").text or "").strip()
    if not (literal.startswith("'") and literal.endswith("'")):
        raise ValueError("string DATA is not a quoted literal")
    body, out, i = literal[1:-1], bytearray(), 0
    while i < len(body):
        if body[i] == "$":
            pair = body[i:i + 2]
            if pair.upper() in _ESCAPES or pair in _ESCAPES:
                out += _ESCAPES.get(pair, _ESCAPES.get(pair.upper(), "")).encode("latin-1")
                i += 2
                continue
            out.append(int(body[i + 1:i + 3], 16))
            i += 3
            continue
        out += body[i].encode("latin-1")
        i += 1
    return bytes(out[:length]).decode("utf-8")


def module_types(root) -> dict[str, dict[str, tuple[str, str]]]:
    """Every UDT with a Status member whose type names and tiers a module."""
    types = {d.get("Name"): {m.get("Name"): (m.get("DataType"), m.get("Dimension", "0"))
                             for m in d.iter("Member") if m.get("Hidden") != "true"}
             for d in root.iter("DataType")}
    status = {name for name, members in types.items() if {"Name", "ModuleType"} <= set(members)}
    return {name: members for name, members in types.items()
            if members.get("Status", ("", ""))[0] in status}


class _Decorated:
    """A tag's Decorated initial data, read by dotted path below the tag."""

    def __init__(self, structure):
        self.structure = structure

    def node(self, relative: tuple[str, ...]):
        node = self.structure
        for member in relative:
            node = node.find(f"StructureMember[@Name='{member}']") if node is not None else None
        return node

    def identity(self, relative):
        status = self.node(relative).find("StructureMember[@Name='Status']")
        return (_string(status.find("StructureMember[@Name='Name']")),
                int(status.find("DataValueMember[@Name='ModuleType']").get("Value")),
                _string(status.find("StructureMember[@Name='TypeKey']")))

    def present(self, relative) -> bool:
        return self.node(relative) is not None


class _L5K:
    """A tag's L5K initial data, decoded against the file's types."""

    def __init__(self, root, tag):
        self.name = tag.get("Name")
        self.values = l5x.decode_l5k(root, tag, self.name, l5x.ascii_payload)

    def identity(self, relative):
        base = "/".join((self.name, *relative, "Status"))
        text = lambda member: self.values[f"{base}/{member}/DATA"][:int(self.values[f"{base}/{member}/LEN"])]
        return text("Name").decode("utf-8"), int(self.values[base + "/ModuleType"]), text("TypeKey").decode("utf-8")

    def present(self, relative) -> bool:
        prefix = "/".join((self.name, *relative)) + "/"
        return any(key.startswith(prefix) for key in self.values)


def check(path: Path) -> tuple[list[tuple[str, int]], list[str]]:
    """(discovered (path, tier) rows, findings) for one exported L5X."""
    root = ET.parse(path).getroot()
    modules = module_types(root)
    rows, findings = [], []

    def walk(data, kind, where, parent_tier):
        relative = tuple(where.split(".")[1:])
        try:
            name, tier, type_key = data.identity(relative)
        except (AttributeError, KeyError, TypeError, ValueError) as error:
            findings.append(f"G-NAMES: {where} has no readable Status identity ({error})")
            return
        rows.append((where, tier))
        if name != where:
            findings.append(f"G-NAMES: {where} names itself {name!r}; a reader will refuse it")
        if tier not in (UNIT, EM, CM):
            findings.append(f"G-TIER: {where} is tier {tier}, not a Core module type")
        if parent_tier is None and tier != UNIT:
            findings.append(f"G-TIER: root {where} must be a Unit")
        if parent_tier == EM and tier == UNIT:
            findings.append(f"G-TIER: Unit {where} cannot be inside an EquipmentModule")
        if parent_tier == CM:
            findings.append(f"G-TIER: ControlModule {where.rsplit('.', 1)[0]} must be a leaf")
        if tier in (UNIT, EM):
            try:
                named = l5x.project_type_name(type_key, tier)
            except ValueError:
                named = None
            if named != kind:
                findings.append(f"G-TYPE: {where} publishes into {kind}, but its TypeKey {type_key!r} "
                                f"names {named or 'no type'}; the reader will refuse the manifest")
        for member, (data_type, dimension) in modules[kind].items():
            if member == "Status" or data_type not in modules:
                continue
            if dimension not in ("0", "", None):
                findings.append(f"G-TIER: {where}.{member} is an array of modules; it is not discoverable")
                continue
            if not data.present((*relative, member)):
                findings.append(f"G-NAMES: {where}.{member} has no initial data to read")
                continue
            walk(data, data_type, f"{where}.{member}", tier)

    tags = root.find("Controller/Tags")
    for tag in ([] if tags is None else tags.findall("Tag")):
        kind = tag.get("DataType")
        if kind not in modules:
            continue
        # M-02: a root is one controller tag the gateway reads, Read Only
        # (AB 11.2.1); an array of roots or a writable one is neither
        if tag.get("Dimensions") not in (None, "", "0"):
            findings.append(f"G-TIER: root {tag.get('Name')} is an array of modules; it is not discoverable")
            continue
        if tag.get("ExternalAccess") != "Read Only":
            findings.append(f"G-ACCESS: root {tag.get('Name')} is {tag.get('ExternalAccess')!r}; "
                            "a root publishes Read Only")
        decorated = tag.find("Data[@Format='Decorated']/Structure")
        if decorated is not None:
            data = _Decorated(decorated)
        elif tag.find("Data[@Format='L5K']") is not None:
            try:
                data = _L5K(root, tag)
            except ValueError as error:
                findings.append(f"G-NAMES: {tag.get('Name')}'s L5K data cannot be read ({error}); "
                                "its identity cannot be checked")
                continue
        else:
            findings.append(f"G-NAMES: {tag.get('Name')} publishes a module without initial data; "
                            "its identity cannot be checked")
            continue
        walk(data, kind, tag.get("Name"), None)
    return rows, findings


# --- phase 5: registration, the root's symbols and the released library ------

def _st_text(root) -> str:
    """The ST of every routine a task runs, joined (a call may span lines),
    without comments: a disabled or unscheduled program, or a commented-out
    call, registers nothing on the controller."""
    import re
    # M-02: an inhibited task runs none of its programs
    scheduled = {s.get("Name") for task in root.iter("Task") if task.get("InhibitTask") != "true"
                 for s in task.iter("ScheduledProgram")}
    programs = root.find("Controller/Programs")
    lines = [line.text or "" for program in ([] if programs is None else programs.findall("Program"))
             if program.get("Disabled") != "true" and program.get("Name") in scheduled
             for line in program.iter("Line")]
    # both IEC comment forms, and Logix's //
    text = re.sub(r"\(\*.*?\*\)|/\*.*?\*/", " ", chr(10).join(lines), flags=re.S)
    return re.sub(r"//.*", "", text)


def registration(path: Path) -> list[str]:
    """G-REGISTRY: every discovered module registered exactly once, with its
    own Status; nothing registered that the tree does not publish."""
    import re
    root = ET.parse(path).getroot()
    rows, _ = check(path)
    text = _st_text(root)

    def calls(kind):
        return re.findall(rf"FRK_NativeRegister{kind}V1\(\s*\w+\s*,\s*\w+\s*,\s*\w+\s*,\s*([\w.]+)\.Status\b", text)
    roots, modules = calls("Root"), calls("Module")
    findings = []
    for where, _tier in rows:
        # A root registers as the root and as its first module row.
        expected_roots = 0 if "." in where else 1
        if roots.count(where) != expected_roots:
            findings.append(f"G-REGISTRY: {where} is registered as a root {roots.count(where)} times; "
                            f"it needs {expected_roots}")
        if modules.count(where) != 1:
            findings.append(f"G-REGISTRY: {where} is registered {modules.count(where)} times; "
                            "registration needs exactly one")
    for where in sorted(set(roots + modules) - {w for w, _ in rows}):
        findings.append(f"G-REGISTRY: {where} is registered but publishes no module")
    return findings


def symbols(path: Path) -> list[str]:
    """Each root's scan and header revisions and its mailbox records, under the
    names the manifest's oracle gives them (fraktal_ab_native_l5x)."""
    root = ET.parse(path).getroot()
    rows, _ = check(path)
    # The gateway reads controller-scoped tags over CIP; a program-scoped tag,
    # or one without external access, is not one it can read.
    scope = root.find("Controller/Tags")
    tags = {t.get("Name") for t in ([] if scope is None else scope.findall("Tag"))
            if t.get("ExternalAccess") != "None"}
    findings = []
    for where, tier in rows:
        if "." in where:
            continue
        modules = [w for w, _ in rows if w == where or w.startswith(where + ".")]
        try:
            wanted = [l5x.scan_symbol(where), *(l5x.revision_symbol(where, i) for i in range(len(modules))),
                      *l5x.mailbox_symbols(where).values()]
        except ValueError as error:
            # M-02: a root name too long for its symbols, or more modules than the
            # record holds, is reported, never raised out of the lint
            findings.append(f"G-NAMES: root {where} cannot be published: {error}")
            continue
        findings += [f"G-REGISTRY: root {where} has no {name}" for name in wanted if name not in tags]
    return findings


def _definitions(path: Path) -> dict:
    """What each type and AOI of a file means, not how the file spells it -
    Studio adds dependency lists, default data and default radixes when it
    exports - by the native read-back gate's own model: its inventory
    (members; parameters, local tags, routine shapes), each AOI routine's ST
    without presentation whitespace or comments, each AOI's Revision Note
    (the release's version) and its local tags' default values, in whatever
    form the file writes them. A parameter's own default is not compared:
    Studio writes one for every parameter where the generator writes none."""
    root = ET.parse(path).getroot()
    shape, bodies = l5x.inventory(path), l5x.executable(root)
    values = {k: v for k, v in l5x.initials(root).items() if k.startswith("AOI/")}
    out = {("DataType", name): entry for name, entry in shape["DataTypes"].items()}
    for definition in root.iter("AddOnInstructionDefinition"):
        name, note = definition.get("Name"), definition.find("RevisionNote")
        out[("AddOnInstructionDefinition", name)] = dict(
            shape["AddOnInstructions"][name],
            bodies={routine: body for (kind, owner, routine), body in bodies.items()
                    if kind == "AOI" and owner == name},
            note=(note.text or "").strip() if note is not None else "",
            defaults={k: v for k, v in values.items() if k.split("/")[1] == name})
    return out


_ZERO = ("0", b"", "REAL:00000000", "LREAL:0000000000000000")


def library(path: Path, release_path: Path) -> list[str]:
    """L-LIB: an AOI or type the release defines is the release's definition.
    A local default the release leaves implicit - zero, and a nested AOI
    instance's EnableIn of 1 - is one Studio writes out."""
    released = _definitions(release_path)
    ours = _definitions(path)
    findings = []
    for (element, name), meaning in sorted(released.items()):
        if (element, name) not in ours:
            continue
        theirs = ours[(element, name)]
        if "defaults" in theirs:
            theirs = dict(theirs, defaults={k: v for k, v in theirs["defaults"].items()
                                            if k in meaning["defaults"] or not (
                                                v in _ZERO or (k.endswith("/EnableIn") and v == "1"))})
        if theirs != meaning:
            findings.append(f"L-LIB: {element} {name} differs from the released definition")
    return findings


if __name__ == "__main__":
    import sys
    rows, findings = check(Path(sys.argv[1]))
    findings += registration(Path(sys.argv[1])) + symbols(Path(sys.argv[1]))
    if len(sys.argv) > 2:
        findings += library(Path(sys.argv[1]), Path(sys.argv[2]))
    if not rows:
        findings.append("G-TIER: no module is published; a gateway would discover nothing")
    for where, tier in rows:
        print(f"{tier} {where}")
    for finding in findings:
        print(finding)
    sys.exit(1 if findings else 0)
