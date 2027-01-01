"""Stdlib-only Logix L5X / L5K inspection and native Allen-Bradley naming rules.

Shared by the public L5X lint (`fraktal_ab_native_lint.py`) and the private
generator/readback modules so neither duplicates L5K decoding, inventory,
normalized ST comparison or native Allen-Bradley symbol naming (Core §1.1 O9), while keeping
the public lint free of any private generator imports.
"""
from __future__ import annotations

from copy import deepcopy
import math
from pathlib import Path
import re
import struct
import xml.etree.ElementTree as ET

UNIT, EM, CM = 1, 2, 3
# The released manifest's tables. A configured Unit's view takes a row beside the modules.
MAX_ROOTS, MAX_MODULES = 4, 32
IDENTIFIER = re.compile(r"^[A-Za-z_][A-Za-z0-9_]{0,39}$")


def capacity(roots: int, modules: int, views: int) -> list[str]:
    """What a station of this size exceeds. The library then refuses the whole manifest, and the HMI finds nothing."""
    found = [f"{roots} top-level Units; the library registers up to {MAX_ROOTS}"] if roots > MAX_ROOTS else []
    if modules + views > MAX_MODULES:
        found.append(f"{modules} modules and {views} configuration views; the library registers up to {MAX_MODULES} together")
    return found


# --- native Allen-Bradley naming rules -----------------------------------------------------

def project_type_name(type_key: str, tier: int) -> str:
    """The UDT a project Unit or EM publishes into, named from its type key's last segment."""
    segment = type_key.rsplit(".", 1)[-1]
    if not segment or not IDENTIFIER.fullmatch(segment):
        raise ValueError(f"{type_key!r} gives no UDT name")
    name = f"FRK_T_{segment[0].upper()}{segment[1:]}{'Unit' if tier == UNIT else 'Em'}"
    if len(name) > 40:
        raise ValueError(f"{name} is longer than a Logix type name may be")
    return name


def _symbol(name: str, what: str) -> str:
    if not IDENTIFIER.fullmatch(name):
        raise ValueError(f"{what} tag {name!r} is not a Logix tag name of 1..40 characters")
    return name


def scan_symbol(root: str) -> str:
    return _symbol(f"FRK_{root}_CanonicalGeneration", f"root {root} scan-revision")


def revision_symbol(root: str, index: int) -> str:
    stem = f"FRK_{root}_HeaderRevision"
    reserved = len(stem) + len(str(MAX_MODULES - 1))
    if reserved > 40 or not 0 <= index < MAX_MODULES:
        raise ValueError(
            f"root {root!r} leaves no room for header revision numbers up to {MAX_MODULES - 1} in 40 characters"
        )
    return _symbol(f"{stem}{index}", f"root {root} header-revision")


def view_revision_symbol(root: str) -> str:
    return _symbol(f"FRK_{root}_ConfigViewRevision", f"root {root} read-view revision")


def mailbox_symbols(root: str) -> dict[str, str]:
    what = f"root {root} mailbox"
    return {
        "PayloadSymbol": _symbol(f"FRK_{root}_CoreCommandPayload", what),
        "CommitSymbol": _symbol(f"FRK_{root}_CoreCommandCommit", what),
        "ResponseSymbol": _symbol(f"FRK_{root}_CoreCommandReply", what),
        "StatusSymbol": _symbol(f"FRK_{root}_MailboxObservationInput", what),
        "KeysSymbol": _symbol(f"FRK_{root}_MfLocalization", what),
    }


# --- L5K initial-value decoding ---------------------------------------------

def native_value(kind: str | None, text: str) -> str:
    """Canonical exact native value, including signed zero and IEEE width."""
    if kind in ("REAL", "LREAL"):
        if not re.fullmatch(r"-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?", text):
            raise ValueError("unsupported native floating atom")
        number = float(text)
        if not math.isfinite(number):
            raise ValueError("nonfinite native floating initializer")
        try:
            raw = struct.pack("<f" if kind == "REAL" else "<d", number)
        except (OverflowError, struct.error) as error:
            raise ValueError("native floating initializer overflows") from error
        return kind + ":" + raw.hex()
    if text.startswith("2#"):
        if kind != "BOOL" or text not in ("2#0", "2#1"):
            raise ValueError("binary initializer is not a scalar BOOL")
        return text[2:]
    return text


def parse_l5k(text: str):
    position = 0

    def value():
        nonlocal position
        while position < len(text) and text[position].isspace():
            position += 1
        if position >= len(text):
            raise ValueError("truncated L5K initializer")
        char = text[position]
        if char == "[":
            position += 1
            result = []
            while True:
                while position < len(text) and text[position].isspace():
                    position += 1
                if position < len(text) and text[position] == "]":
                    if result:
                        raise ValueError("trailing L5K array delimiter")
                    position += 1
                    return result
                result.append(value())
                while position < len(text) and text[position].isspace():
                    position += 1
                if position >= len(text):
                    raise ValueError("unterminated L5K array")
                if text[position] == "]":
                    position += 1
                    return result
                if text[position] != ",":
                    raise ValueError("invalid L5K array delimiter")
                position += 1
        if char == "'":
            start = position
            position += 1
            while position < len(text):
                if text[position] == "$":
                    position += 2
                    continue
                if text[position] == "'":
                    position += 1
                    return text[start:position]
                position += 1
            raise ValueError("unterminated L5K ASCII initializer")
        match = re.match(r"2#[01](?![01])|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?", text[position:])
        if not match:
            raise ValueError("unsupported L5K atom")
        position += len(match[0])
        return match[0]

    result = value()
    if text[position:].strip():
        raise ValueError("trailing L5K initializer data")
    return result


def decode_l5k(root: ET.Element, tag: ET.Element, path: str, payload_reader) -> dict:
    types = {t.get("Name"): t for t in root.findall("Controller/DataTypes/DataType")}
    data = tag.find("Data[@Format='L5K']")
    if data is None:
        raise ValueError("authored initial values missing in native read-back: " + path)
    result = {}

    def count(text):
        if text in (None, "", "0"):
            return 0
        if not re.fullmatch(r"[1-9][0-9]*(?:[, ][1-9][0-9]*){0,2}", text):
            raise ValueError("unsupported L5K dimensions")
        return math.prod(map(int, re.split("[, ]", text)))

    def walk(kind, value, current, extent=0):
        if extent:
            if not isinstance(value, list) or len(value) != extent:
                raise ValueError("L5K array extent differs: " + current)
            for index, item in enumerate(value):
                walk(kind, item, current + f"/[{index}]")
            return
        declaration = types.get(kind)
        if declaration is not None:
            members = [m for m in declaration.findall("Members/Member") if m.get("Hidden") != "true"]
            if not isinstance(value, list) or len(value) != len(members):
                raise ValueError("L5K structure shape differs: " + current)
            if declaration.get("Family") == "StringFamily":
                if [m.get("Name") for m in members] != ["LEN", "DATA"]:
                    raise ValueError("unsupported L5K StringFamily shape")
                length = int(value[0])
                width = count(members[1].get("Dimension"))
                payload = payload_reader(value[1])
                if not 0 <= length <= width or len(payload) != width or any(payload[length:]):
                    raise ValueError("invalid L5K string extent/padding: " + current)
                result[current + "/LEN"] = str(length)
                result[current + "/DATA"] = payload[:length]
                return
            for member, item in zip(members, value, strict=True):
                walk(member.get("DataType"), item, current + "/" + member.get("Name"),
                     count(member.get("Dimension")))
            return
        if kind not in ("BOOL", "SINT", "INT", "DINT", "LINT", "LDT", "REAL", "LREAL") or isinstance(value, list):
            raise ValueError("unsupported L5K native atom: " + str(kind))
        if kind not in ("REAL", "LREAL") and not re.fullmatch(r"-?\d+|2#[01]", value):
            raise ValueError("noninteger L5K value for integer native type")
        result[current] = native_value(kind, value)

    walk(tag.get("DataType"), parse_l5k("".join(data.itertext()).strip()), path, count(tag.get("Dimensions")))
    return result


# --- L5X construct inventory ------------------------------------------------

class InventoryError(ValueError):
    """The document cannot be censused, so no comparison is claimed."""


def _description_count(element: ET.Element) -> int:
    return sum(1 for _ in element.iter("Description"))


def _members(data_type: ET.Element) -> list[dict[str, str | None]]:
    return [
        {
            "name": member.get("Name"),
            "dataType": member.get("DataType"),
            "dimension": member.get("Dimension"),
            "radix": member.get("Radix"),
            # Read/Write is a member's default, which Studio writes out on
            # export; the S4 matrix and S7 manifest fixtures leave it implicit
            # on their string types' LEN and DATA.
            "externalAccess": member.get("ExternalAccess") or "Read/Write",
        }
        for member in data_type.findall("Members/Member")
        if (member.get("Hidden") or "false").lower() != "true"
    ]


def _tags(container: ET.Element | None, child: str = "Tag") -> dict[str, dict[str, str | None]]:
    """The tags of a controller, a program or (``LocalTag``) an Add-On."""
    if container is None:
        return {}
    return {
        tag.get("Name"): {
            "dataType": tag.get("DataType"),
            "dimensions": tag.get("Dimensions"),
            "constant": (tag.get("Constant") or "false").lower(),
            "externalAccess": tag.get("ExternalAccess"),
        }
        for tag in container.findall(child)
    }


def _routine_body(routine: ET.Element) -> dict[str, object]:
    kind = routine.get("Type")
    body: dict[str, object] = {"type": kind}
    if kind == "ST":
        body["lines"] = len(routine.findall("STContent/Line"))
    elif kind == "RLL":
        body["rungs"] = len(routine.findall("RLLContent/Rung"))
    elif kind == "SFC":
        content = routine.find("SFCContent")
        body["steps"] = len(content.findall("Step")) if content is not None else 0
        body["transitions"] = len(content.findall("Transition")) if content is not None else 0
        body["branches"] = len(content.findall("Branch")) if content is not None else 0
    return body


def inventory(path: Path) -> dict[str, object]:
    try:
        root = ET.parse(path).getroot()
    except (OSError, ET.ParseError) as exc:
        raise InventoryError(f"cannot parse {path}: {exc}") from exc
    controller = root.find("Controller")
    if controller is None:
        raise InventoryError(f"{path} is not a full-project L5X document")

    data_types = {
        data_type.get("Name"): {
            "family": data_type.get("Family"),
            "class": data_type.get("Class"),
            "members": _members(data_type),
        }
        for data_type in controller.findall("DataTypes/DataType")
    }

    add_on_instructions = {}
    for definition in controller.findall("AddOnInstructionDefinitions/AddOnInstructionDefinition"):
        add_on_instructions[definition.get("Name")] = {
            "revision": definition.get("Revision"),
            "executePrescan": (definition.get("ExecutePrescan") or "false").lower(),
            "executePostscan": (definition.get("ExecutePostscan") or "false").lower(),
            "executeEnableInFalse": (definition.get("ExecuteEnableInFalse") or "false").lower(),
            "parameters": [
                {
                    "name": parameter.get("Name"),
                    "dataType": parameter.get("DataType"),
                    "usage": parameter.get("Usage"),
                    "required": (parameter.get("Required") or "false").lower(),
                    "dimensions": parameter.get("Dimensions"),
                }
                for parameter in definition.findall("Parameters/Parameter")
            ],
            "localTags": _tags(definition.find("LocalTags"), "LocalTag"),
            "routines": {
                routine.get("Name"): _routine_body(routine)
                for routine in definition.findall("Routines/Routine")
            },
        }

    programs = {}
    for program in controller.findall("Programs/Program"):
        programs[program.get("Name")] = {
            "mainRoutine": program.get("MainRoutineName"),
            "tags": _tags(program.find("Tags")),
            "routines": {
                routine.get("Name"): _routine_body(routine)
                for routine in program.findall("Routines/Routine")
            },
        }

    tasks = {
        task.get("Name"): {
            "type": task.get("Type"),
            "rate": task.get("Rate"),
            "priority": task.get("Priority"),
            "watchdog": task.get("Watchdog"),
            # In listed order: it is the order the programs run in (H-34).
            "scheduled": [scheduled.get("Name") for scheduled in task.findall("ScheduledPrograms/ScheduledProgram")],
        }
        for task in controller.findall("Tasks/Task")
    }

    return {
        "DataTypes": data_types,
        "AddOnInstructions": add_on_instructions,
        "ControllerTags": _tags(controller.find("Tags")),
        "Programs": programs,
        "Tasks": tasks,
        "DescriptionCount": _description_count(controller),
    }


# --- Read-back normalization & initial values -------------------------------

def normalized(text: str) -> str:
    # Keep quoted operands intact. Ignore only presentation whitespace/comments.
    pattern = r"\(\*.*?\*\)|//[^\n]*(?:\n|$)|'(?:\$[^\r\n]|''|[^'])*'|\s+"
    return re.sub(pattern, lambda m: m.group() if m.group().startswith("'") else "", text, flags=re.DOTALL)


def executable(root: ET.Element) -> dict:
    """Each ST and ladder routine's code by (AOI or Program, owner, routine).

    An Add-On and a program may share a name; keyed by name alone one hid the
    other's routine, so a change to the hidden body passed (H-35)."""
    result = {}
    for kind, owners in (("AOI", ".//Controller/AddOnInstructionDefinitions/AddOnInstructionDefinition"),
                         ("Program", ".//Controller/Programs/Program")):
        for owner in root.findall(owners):
            for routine in owner.findall("Routines/Routine"):
                key = (kind, owner.get("Name"), routine.get("Name"))
                if routine.get("Type") == "ST":
                    result[key] = normalized("\n".join(n.text or "" for n in routine.findall("STContent/Line")))
                elif routine.get("Type") == "RLL":
                    result[key] = tuple(normalized(n.text or "") for n in routine.findall("RLLContent/Rung/Text"))
    return result


def ascii_payload(value: str) -> bytes:
    """Logix dollar-escaped ASCII initializers, independent of spelling."""
    if not value or value == "''":
        return b""
    if not (value.startswith("'") and value.endswith("'")):
        raise ValueError("invalid ASCII initializer")
    text, result, index = value[1:-1], bytearray(), 0
    while index < len(text):
        ch = text[index]
        if ch == "$":
            index += 1
            if index >= len(text):
                raise ValueError("truncated ASCII escape")
            if text[index] in ("'", "$"):
                result.append(ord(text[index]))
            elif index + 1 < len(text) and re.fullmatch("[0-9A-Fa-f]{2}", text[index:index + 2]):
                result.append(int(text[index:index + 2], 16))
                index += 1
            else:
                raise ValueError("unrecognized ASCII escape")
        else:
            result.append(ord(ch))
        index += 1
    return bytes(result)


def string_form(data: ET.Element) -> bytes:
    """The bytes of a ``Format="String"`` value, which is a Logix string literal."""
    payload = ascii_payload("".join(data.itertext()).strip())
    declared = data.get("Length")
    if declared is not None and declared != str(len(payload)):
        raise ValueError("String form length differs from its literal")
    return payload


def _authored(root: ET.Element, tag: ET.Element, element: str, path: str, walk) -> dict:
    """One tag's value in whichever of the three forms its file writes it.

    Studio and the generator write L5K beside Decorated, or beside String for a
    string. Decorated is walked as it always was; without one the value is read
    from String, else from L5K, so none is skipped (H-35). A tag that carries no
    value element authors nothing."""
    data = tag.find(f"{element}[@Format='Decorated']")
    if data is not None:
        values: dict = {}
        walk(data, path, None, values)
        return values
    data = tag.find(f"{element}[@Format='String']")
    if data is not None:
        payload = string_form(data)
        return {path + "/LEN": str(len(payload)), path + "/DATA": payload}
    data = tag.find(f"{element}[@Format='L5K']")
    if data is None:
        return {}
    if element != "Data":                 # the L5K decoder reads an element named Data
        compatible = deepcopy(tag)
        for data in compatible.findall(element):
            data.tag = "Data"
        tag = compatible
    return decode_l5k(root, tag, path, ascii_payload)


def initials(root: ET.Element) -> dict:
    """Every authored initial value: controller and program tags, and each
    Add-On's local tags (``AOI/``) and parameter defaults (``Parameter/``)."""
    result = {}

    def walk(node, path, kind, values):
        kind = node.get("DataType") or kind
        suffix = node.get("Name") or node.get("Index")
        if suffix:
            path += "/" + suffix
        if "Value" in node.attrib:
            if node.get("Radix") == "ASCII":
                values[path] = ascii_payload(node.get("Value"))
            else:
                values[path] = native_value(kind, node.get("Value"))
        elif node.tag in ("DataValueMember", "DataValue") and node.get("Radix") == "ASCII":
            value = "".join(node.itertext()).strip()
            values[path] = ascii_payload(value)
        for child in node:
            walk(child, path, kind, values)

    for owner in [root.find("Controller"), *root.findall(".//Controller/Programs/Program")]:
        if owner is None:
            continue
        for tag in owner.findall("Tags/Tag"):
            path = owner.get("Name", "") + "/" + tag.get("Name", "")
            result.update(_authored(root, tag, "Data", path, walk))

    for owner in root.findall("Controller/AddOnInstructionDefinitions/AddOnInstructionDefinition"):
        for tag in owner.findall("LocalTags/LocalTag"):
            path = "AOI/" + owner.get("Name", "") + "/" + tag.get("Name", "")
            result.update(_authored(root, tag, "DefaultData", path, walk))
        for parameter in owner.findall("Parameters/Parameter"):
            path = "Parameter/" + owner.get("Name", "") + "/" + parameter.get("Name", "")
            result.update(_authored(root, parameter, "DefaultData", path, walk))
    return result
