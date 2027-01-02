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
* G-COP: a COP/CPS never reads past the end of its source, at Logix sizes.
* G-BOUNDS: a loop to a string's writable LEN is limited first.
* G-SFC-ACCESS: chart steps, actions and transitions have no external access.
* G-SFS: an AOI that works through rows across scans restarts on S:FS.
* G-TYPE: a Unit or EquipmentModule publishes into the type its
  ``Status.TypeKey`` names (``FRK_T_<Segment>Unit``/``Em``): the controller
  derives that name to annotate the type, so a type renamed without its key
  makes the reader refuse the whole manifest.
* G-CM-KEY: the released registrar can annotate every ControlModule. Since
  runtime 0.2.10 the type key is the project's own, and the size of the leaf
  type's ``Catalog`` must be one the registrar knows; before, the type key had
  to be one of four. It refuses any other, and with it the whole manifest.
* G-CALLS: the lines a hand-written module needs that Studio Verify does not
  ask for: the six outputs of ``FRK_ModuleEndV1`` copied to the commander, a
  child's abort, hold, adoption and release, the refusal of an unknown command,
  a manual command's abort, and every registrar's ``Restart``.
* G-PERIOD: the task that runs the registration has a period in whole
  milliseconds. The timers count in them, so 2.5 ms would count as 2.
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


def registrar_sizes(root) -> set[int]:
    """The CM command list sizes in the seed table of this file's
    FRK_NativeRegisterModuleV1 (0: no commands); empty before runtime 0.2.10."""
    return {int(row.find("DataValueMember[@Name='CatalogSize']").get("Value"))
            for aoi in root.iter("AddOnInstructionDefinition") if aoi.get("Name") == "FRK_NativeRegisterModuleV1"
            for row in aoi.iter("Structure") if row.find("DataValueMember[@Name='CatalogSize']") is not None
            and row.find("DataValueMember[@Name='Tier']").get("Value") == str(CM)}


def registrar_keys(root) -> set[str]:
    """The leaf type keys in the seed table of a registrar before runtime 0.2.10."""
    import re
    return {key for aoi in root.iter("AddOnInstructionDefinition")
            if aoi.get("Name") == "FRK_NativeRegisterModuleV1"
            for member in aoi.iter("DataValueMember") if member.get("Name") == "DATA"
            for key in re.findall(r"^\s*'([\w.]*\bmoduleType\.\w+)'\s*$", member.text or "")}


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
    leaf_keys, leaf_sizes = registrar_keys(root), registrar_sizes(root)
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
        elif tier == CM and leaf_keys and type_key not in leaf_keys:
            findings.append(f"G-CM-KEY: {where} has TypeKey {type_key!r}; the registrar knows only "
                            f"{', '.join(sorted(leaf_keys))} and refuses the whole manifest")
        elif tier == CM and leaf_sizes:
            size = int(modules[kind].get("Catalog", ("", "0"))[1] or 0)
            if size not in leaf_sizes:
                findings.append(f"G-CM-KEY: {where} publishes into {kind}, whose Catalog has {size} rows; the registrar "
                                f"knows only {', '.join(map(str, sorted(leaf_sizes)))} and refuses the whole manifest")
            if not 1 <= len(type_key.encode("utf-8")) <= 160:
                findings.append(f"G-CM-KEY: {where} has no TypeKey of 1 to 160 characters; "
                                "the registrar refuses the whole manifest")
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


def catalogued(root) -> set[str]:
    """The path of every published module whose type has a Catalog."""
    modules, found = module_types(root), set()

    def walk(kind, where):
        if "Catalog" in modules[kind]:
            found.add(where)
        for member, (data_type, _) in modules[kind].items():
            if data_type in modules:
                walk(data_type, f"{where}.{member}")
    tags = root.find("Controller/Tags")
    for tag in ([] if tags is None else tags.findall("Tag")):
        if tag.get("DataType") in modules:
            walk(tag.get("DataType"), tag.get("Name"))
    return found


def period(path: Path) -> list[str]:
    """G-PERIOD: whole milliseconds, for the task that runs the registration."""
    tasks = ET.parse(path).getroot().iter("Task")
    return [f"G-PERIOD: task {task.get('Name')} has a period of {task.get('Rate')} ms; the timers count whole milliseconds"
            for task in tasks if any(s.get("Name") == "FRK_NativeRegistration" for s in task.iter("ScheduledProgram"))
            and task.get("Type") == "PERIODIC" and (float(task.get("Rate") or 0) < 1 or float(task.get("Rate")) % 1)]


def registration(path: Path) -> list[str]:
    """G-REGISTRY: every discovered module registered exactly once, with its
    own Status; nothing registered that the tree does not publish, and no
    more than the released manifest holds."""
    import re
    root = ET.parse(path).getroot()
    rows, _ = check(path)
    text = _st_text(root)

    def calls(kind):
        return re.findall(rf"FRK_NativeRegister{kind}V1\(\s*\w+\s*,\s*\w+\s*,\s*\w+\s*,\s*([\w.]+)\.Status\b", text)
    roots, modules = calls("Root"), calls("Module")
    views = len(re.findall(r"\bFRK_NativeRegisterViewV1\(", text))
    findings = [f"G-REGISTRY: the station has {excess}" for excess in l5x.capacity(len(roots), len(modules), views)]
    for where, _tier in rows:
        # A root registers as the root and as its first module row.
        expected_roots = 0 if "." in where else 1
        if roots.count(where) != expected_roots:
            findings.append(f"G-REGISTRY: {where} is registered as a root {roots.count(where)} times; "
                            f"it needs {expected_roots}")
        if modules.count(where) != 1:
            findings.append(f"G-REGISTRY: {where} is registered {modules.count(where)} times; "
                            "registration needs exactly one")
    # what a CM registers as its command list is its own: the registrar takes the
    # annotations of its leaf type from that array's size
    catalogs = dict(re.findall(r"FRK_NativeRegisterModuleV1\(\s*\w+\s*,\s*\w+\s*,\s*\w+\s*,\s*([\w.]+)\.Status\s*,"
                               r"\s*([\w.]+)\s*,", text))
    published = catalogued(root)
    for where, tier in rows:
        if tier == CM and where in catalogs and (catalogs[where] == f"{where}.Catalog") != (where in published):
            findings.append(f"G-REGISTRY: {where} is registered with the command list {catalogs[where]}; it needs "
                            + (f"{where}.Catalog" if where in published else "an empty one"))
    for where in sorted(set(roots + modules) - {w for w, _ in rows}):
        findings.append(f"G-REGISTRY: {where} is registered but publishes no module")
    return findings + text_keys(root, text)


def text_keys(root, text: str) -> list[str]:
    """The text keys a root registers with: numbered 1, 2, 3 and so on, and none empty."""
    import re
    findings = []
    for keys, where, count in re.findall(r"FRK_NativeRegisterRootV1\(\s*\w+\s*,\s*\w+\s*,\s*(\w+)\s*,\s*([\w.]+)\.Status\s*,"
                                         r"\s*\w+\s*,\s*\w+\s*,\s*(\d+)\s*\)", text):
        if int(count) < 1:
            findings.append(f"G-REGISTRY: {where} registers no text keys; the registrar refuses the whole manifest")
            continue
        tag = root.find(f"Controller/Tags/Tag[@Name='{keys}']")
        try:
            array = tag.find("Data[@Format='Decorated']/Array")
            if array is not None:
                rows = [(int(row.find(".//DataValueMember[@Name='NumericKey']").get("Value")),
                         int(row.find(".//DataValueMember[@Name='LEN']").get("Value"))) for row in array.findall("Element")]
            else:
                values = l5x.decode_l5k(root, tag, keys, l5x.ascii_payload)
                rows = [(int(values[f"{keys}/[{n}]/NumericKey"]), int(values[f"{keys}/[{n}]/PortableKey/LEN"])) for n in range(int(count))]
        except (AttributeError, KeyError, TypeError, ValueError) as error:
            findings.append(f"G-REGISTRY: the text keys {keys} of {where} cannot be read ({error})")
            continue
        wrong = [n + 1 for n in range(int(count)) if n >= len(rows) or rows[n][0] != n + 1 or not 1 <= rows[n][1] <= 160]
        if wrong:
            findings.append(f"G-REGISTRY: {where} registers {count} text keys, but row {wrong[0]} of {keys} has no number or "
                            "no text; the registrar refuses the whole manifest")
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


_ATOMIC = {"BOOL": 4, "SINT": 1, "USINT": 1, "INT": 2, "UINT": 2, "DINT": 4, "UDINT": 4,
           "REAL": 4, "LINT": 8, "ULINT": 8, "LREAL": 8, "TIMER": 12, "COUNTER": 12,
           "DT": 8, "LDT": 8, "TIME": 8, "LTIME": 8, "TIME32": 4,
           "CONTROL": 12, "STRING": 88}


class _Layout:
    """Byte sizes of the types an L5X declares, laid out as Logix does."""

    def __init__(self, root):
        self.members = {}
        for kind in root.iter("DataType"):
            self.members[kind.get("Name").casefold()] = [
                (m.get("Name").casefold(), m.get("DataType"), int(m.get("Dimension") or 0))
                for m in kind.iter("Member") if m.get("DataType") != "BIT"]
        self.known = {}

    def layout(self, kind: str) -> tuple[int, int] | None:
        """(size, alignment), or None for a type the file does not lay out."""
        key = (kind or "").casefold()
        if key.upper() in _ATOMIC:
            size = _ATOMIC[key.upper()]
            return size, min(size, 8) if size in (1, 2, 4, 8) else 4
        if key not in self.members:
            return None
        if key not in self.known:
            at, widest, bits = 0, 4, 0
            for _, member, count in self.members[key]:
                if member.upper() == "BOOL" and not count:   # eight to a byte
                    at, bits = at + (bits % 8 == 0), bits + 1
                    continue
                bits = 0
                inner = self.layout(member)
                if inner is None:
                    self.known[key] = None
                    return None
                size, align = inner
                if count or member.casefold() in self.members:
                    align = max(align, 4)
                if member.upper() == "BOOL":            # an array of 32-bit words
                    size, count = 4, max(1, (count + 31) // 32)
                at = -(-at // align) * align + size * max(count, 1)
                widest = max(widest, align)
            self.known[key] = (-(-at // widest) * widest, widest)
        return self.known[key]

    def operand(self, text: str, scope: dict) -> tuple[int, int] | None:
        """(element size, elements from here to the end of its array)."""
        import re
        parts = re.findall(r"([A-Za-z_]\w*)((?:\[[^\]]*\])?)", text)
        if not parts or ":" in text:
            return None
        kind, dims, index = None, 0, ""
        for position, (name, index) in enumerate(parts):
            if position == 0:
                kind, dims = scope.get(name.casefold(), (None, 0))
            else:
                kind, dims = next(((k, d) for n, k, d in self.members.get((kind or "").casefold(), [])
                                   if n == name.casefold()), (None, 0))
            if kind is None:
                return None
        size = self.layout(kind)
        if size is None:
            return None
        if not dims or not index:
            return size[0], max(dims, 1)
        # A computed index proves only its own element.
        start = index.strip("[] ")
        return size[0], dims - int(start) if start.isdigit() else 1


def _code(element) -> str:
    """The ST lines and rungs under an element, without comments."""
    import re
    text = "\n".join(x.text or "" for x in element.iter() if x.tag in ("Line", "Text"))
    return re.sub(r"//.*", "", re.sub(r"\(\*.*?\*\)|/\*.*?\*/", " ", text, flags=re.S))


def _first_dimension(text) -> int:
    dims = [int(d) for d in (text or "").replace(",", " ").split() if d.isdigit()]
    size = 1
    for d in dims:
        size *= d
    return size if dims and size else 0


def copies(root) -> tuple[list[str], int, int]:
    """G-COP: a copy never runs past the end of its source or its target. A string copied at
    its neighbour's larger size brought 40 bytes of the next tag with it.
    Returns (findings, copies measured, copies whose sizes are not constant)."""
    import re
    layout = _Layout(root)
    tags = lambda parent: {} if parent is None else {
        t.get("Name").casefold(): (t.get("DataType"), _first_dimension(t.get("Dimensions")))
        for t in parent if t.get("Name")}
    controller = tags(root.find("Controller/Tags"))
    scopes = [(f"program {p.get('Name')}", p, {**controller, **tags(p.find("Tags"))})
              for p in root.iter("Program")]
    scopes += [(f"AOI {a.get('Name')}", a, {**tags(a.find("Parameters")), **tags(a.find("LocalTags"))})
               for a in root.iter("AddOnInstructionDefinition")]
    findings, measured, unknown = [], 0, 0
    for where, element, scope in scopes:
        for name, source, target, count in re.findall(
                r"\b(COP|CPS)\s*\(\s*([^,()]+?)\s*,\s*([^,()]+?)\s*,\s*([^,()]+?)\s*\)", _code(element)):
            have, want = layout.operand(source, scope), layout.operand(target, scope)
            if have is None or want is None:
                findings.append(f"G-COP: {where}: {name}({source}, {target}, {count}) cannot be measured; "
                                "the file does not lay out both operands")
                continue
            if not count.isdigit():
                unknown += 1
                continue
            measured += 1
            readable, copied = have[0] * have[1], want[0] * int(count)
            if copied > want[0] * want[1]:
                findings.append(f"G-COP: {where}: {name}({source}, {target}, {count}) writes {copied} bytes "
                                f"into {want[0] * want[1]}")
            if copied > readable:
                findings.append(f"G-COP: {where}: {name}({source}, {target}, {count}) reads {copied} bytes "
                                f"from {readable}")
    return findings, measured, unknown


def bounds(root) -> list[str]:
    """G-BOUNDS: a loop to a string's LEN is limited first. LEN is an ordinary
    writable member; a value past the array faults the controller."""
    import re
    findings = []
    private = {id(routine): {t.get("Name").casefold() for t in aoi.iter("LocalTag")
                             if t.get("ExternalAccess") == "None"}
               for aoi in root.iter("AddOnInstructionDefinition") for routine in aoi.iter("Routine")}
    unreachable = {t.get("Name").casefold() for t in root.iter("Tag") if t.get("ExternalAccess") == "None"}
    for routine in root.iter("Routine"):
        text = _code(routine)
        for loop in re.finditer(r"\bFOR\s+([\w.]+)\s*:=[^;]*?\bTO\s+([\w.\[\]]+)[^;]*?\bDO\b(.*?)END_FOR",
                                text, re.S | re.I):
            if not re.search(r"DATA\s*\[[^\]]*\b%s\b" % re.escape(loop[1]), loop[3], re.I):
                continue
            before, names = text[:loop.start()], [loop[2]]
            if not loop[2].upper().endswith(".LEN"):        # a plain copy of a length is that length
                copied = re.findall(r"(?<![\w.])%s\s*:=\s*([\w.\[\]]+\.LEN)\s*;" % re.escape(loop[2]), before, re.I)
                if not copied:
                    continue
                names.append(copied[-1])
            if re.split(r"[.\[]", names[-1])[0].casefold() in private.get(id(routine), unreachable):
                continue                    # the controller's own copy; no client can write it
            # an upper limit: "LEN > 0" keeps nothing inside the array
            limit = r"(?<![\w.])%s\s*(?:<(?!>)|>=?\s*(?!0\b)[\w.]|:=(?!\s*[\w.\[\]]+\.LEN\s*;))"
            if not any(re.search(limit % re.escape(name), before, re.I) for name in names):
                findings.append(f"G-BOUNDS: {routine.get('Name')} loops to {names[-1]} without a limit")
    return findings


def sfc_access(root) -> list[str]:
    """G-SFC-ACCESS: a chart's steps, actions and transitions belong to the
    controller; a client that can write one moves the chart."""
    transitions = {(t.get("Operand") or "").casefold() for t in root.iter("Transition")}
    return [f"G-SFC-ACCESS: {tag.get('Name')} is {tag.get('ExternalAccess')!r}; a chart tag must be None"
            for tag in root.iter("Tag")
            if (tag.get("DataType") in ("SFC_STEP", "SFC_ACTION", "SFC_STOP")
                or (tag.get("Name") or "").casefold() in transitions)
            and tag.get("ExternalAccess") != "None"]


def restarts(root) -> list[str]:
    """G-SFS: an AOI that works through rows across scans starts over on the
    first scan, or after Program-to-Run it resumes half way."""
    import re
    findings = []
    for aoi in root.iter("AddOnInstructionDefinition"):
        text = _code(aoi)
        outside = re.sub(r"\bFOR\b.*?\bEND_FOR\b", " ", text, flags=re.S | re.I)
        cursors = {name for name in re.findall(r"\b([\w.]+)\s*:=\s*\1\s*\+\s*\w+", outside)
                   if name.casefold().rsplit(".", 1)[-1] in ("cursor", "row", "phase", "step", "stage", "offset")}
        # a CASE that writes its own selector is the same machine in another spelling
        cursors |= {name for name in re.findall(r"\bCASE\s+([\w.]+)\s+OF\b", outside, re.I)
                    if re.search(r"(?<![\w.])%s\s*:=" % re.escape(name), outside.split("CASE", 1)[1], re.I)}
        if cursors and not re.search(r"S:FS|\bRestart\b", text, re.I):
            findings.append(f"G-SFS: AOI {aoi.get('Name')} advances {', '.join(sorted(cursors))} across scans "
                            "with no S:FS or Restart")
    return findings


def _if_block(text: str, start: int) -> str:
    """One IF from its keyword to the END_IF that closes it."""
    import re
    depth = 0
    for word in re.finditer(r"\b(?:END_IF|IF)\b", text[start:]):
        depth += 1 if word[0] == "IF" else -1
        if not depth:
            return text[start:start + word.end()]
    return text[start:]


_HANDSHAKE = ("Busy", "Done", "Error", "ErrorID", "Aborted", "Held")


def forgotten_calls(root) -> list[str]:
    """G-CALLS: every line here verifies in Studio when it is missing, and the
    command, abort, hold or registration it carries is lost."""
    import re
    findings, everything = [], []
    for program in root.iter("Program"):
        for routine in program.iter("Routine"):
            text = _code(routine)
            everything.append(text)
            where = f"{program.get('Name')}/{routine.get('Name')}"
            for begin in re.finditer(r"\bFRK_ModuleBeginV1\s*\(\s*\w+\s*,\s*(\w+)\s*,", text):
                core = begin[1]
                ends = re.findall(r"\bFRK_ModuleEndV1\s*\(\s*(\w+)\s*,\s*%s\s*," % core, text)
                if len(ends) != 1:
                    findings.append(f"G-CALLS: {where}: {core} needs one FRK_ModuleEndV1, not {len(ends)}")
                    continue
                at = re.search(r"\bFRK_ModuleEndV1\s*\(\s*%s\b" % ends[0], text).start()
                during, after = text[:at], text[at:]
                lost = [out for out in _HANDSHAKE if not re.search(r"\b%s\s*:=\s*%s\.%s\s*;" % (out, ends[0], out), after)]
                if lost:
                    findings.append(f"G-CALLS: {where}: {', '.join(lost)} of {ends[0]} never reach the command record")
                if not re.search(r"\b%s\.FaultReason\s*:=\s*2008\s*;" % core, during):
                    findings.append(f"G-CALLS: {where}: an unknown command is never refused with reason 2008")
                children = sorted(set(re.findall(r"\b(\w+)\.Execute\s*:=\s*1\s*;", during)))
                adopted = len(re.findall(r"\bFRK_AdoptChildV1\s*\(\s*\w+\s*,\s*%s\b" % core, during))
                if adopted < len(children):
                    findings.append(f"G-CALLS: {where}: {len(children)} commanded children, {adopted} FRK_AdoptChildV1; "
                                    "a child's fault is lost")
                aborts = " ".join(_if_block(text, m.start()) for m in re.finditer(
                    r"\bIF\b[^;]*?\b%s\.EvAbort\b[^;]*?\bTHEN\b" % core, text))
                for child in children:
                    needs = (
                        (aborts, r"\b%s\.Abort\s*:=\s*1\s*;" % child, "never receives this module's abort"),
                        (during, r"\b(?:ELS)?IF\b[^;]*\b%s\.(?:OutImm_)?Held\b[^;]*\bTHEN\s+%s\.HoldReason\s*:="
                         % (child, core), "can hold without this module holding"),
                        (after, r"\b%s\.Execute\s*:=\s*0\s*;" % child, "is not released after a reset"))
                    findings += [f"G-CALLS: {where}: child {child} {problem}"
                                 for part, pattern, problem in needs if not re.search(pattern, part)]
    text = "\n".join(everything)
    for record in sorted(set(re.findall(r"\b(\w+)\.ManualCmd\s*:=\s*\w+\.IntValue\s*;", text))):
        if not re.search(r"\bIF\b[^;]*\b%s\.ManualCmd\s*<>\s*0[^;]*\bTHEN\s+%s\.Abort\s*:=\s*1\s*;"
                         % (record, record), text):
            findings.append(f"G-CALLS: a manual command of {record} runs on after an abort")
    # only a registrar that works across scans has a Restart
    restartable = {aoi.get("Name") for aoi in root.iter("AddOnInstructionDefinition")
                   if any(p.get("Name") == "Restart" for p in aoi.iter("Parameter"))}
    for kind, registrar in sorted(set(re.findall(r"\b(FRK_NativeRegister\w+)\s*\(\s*(\w+)", text))):
        if kind in restartable and not re.search(r"\b%s\.Restart\s*:=\s*1\s*;" % registrar, text):
            findings.append(f"G-CALLS: registrar {registrar} is never restarted")
    return findings


def source_rules(path: Path) -> list[str]:
    import xml.etree.ElementTree as ElementTree
    root = ElementTree.parse(path).getroot()
    return copies(root)[0] + bounds(root) + sfc_access(root) + restarts(root) + forgotten_calls(root)


if __name__ == "__main__":
    import sys
    rows, findings = check(Path(sys.argv[1]))
    findings += registration(Path(sys.argv[1])) + symbols(Path(sys.argv[1])) + period(Path(sys.argv[1]))
    for name in sys.argv[1:3]:
        findings += source_rules(Path(name))
    if len(sys.argv) > 2:
        findings += library(Path(sys.argv[1]), Path(sys.argv[2]))
    if not rows:
        findings.append("G-TIER: no module is published; a gateway would discover nothing")
    for where, tier in rows:
        print(f"{tier} {where}")
    for finding in findings:
        print(finding)
    sys.exit(1 if findings else 0)
