"""Make your own station from the copy templates: `Templates.L5X` under your names.

usage: python fraktal_ab_template_copy.py <Templates.L5X> <new.L5X> --unit Press --em Gripper --cm Jaw
           [--not-on 20001 --not-off 20002] [--texts <texts.csv> <new.csv>] [--into <your station.L5X>]

`AnalogInput.L5X` is copied the same way; it has no reason codes of its own.
Studio renames a tag and its operands, but a station also publishes its names
as text: string tags with their length, bytes that a routine writes one by one,
and one pool of characters read by offset. This changes all of them together.
With `--into`, the copy becomes one more Unit of a project you already have.
It needs Python's standard library and the public fraktal_ab_native_l5x.py beside
it. It reads one file and writes a new one.
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

import fraktal_ab_native_l5x as l5x

NAME = re.compile(r"[A-Z][A-Za-z0-9]*")
IDENTIFIER = re.compile(r"[A-Za-z_]\w*")
LIBRARY = re.compile(r"<AddOnInstructionDefinitions>.*?</AddOnInstructionDefinitions>", re.S)
LINE = re.compile(r'<Line Number="\d+">\s*<!\[CDATA\[(.*?)\]\]>\s*</Line>', re.S)
SLICE = re.compile(r'(Name="Offset"[^>]*? Value=")(\d+)("/>\s*<DataValueMember Name="Length"[^>]*? Value=")(\d+)(")')
LITERAL = re.compile(r"(\s*)(\S+)\.LEN := (\d+);")
STRING = re.compile(r'(Name="LEN" DataType="DINT" Radix="Decimal" Value=")(\d+)("/>\s*<DataValueMember Name="DATA"[^>]*>'
                    r"\s*<!\[CDATA\[')(.*?)('\]\])", re.S)
COMPACT = re.compile(r"\[(\d+),'([^'$]*)((?:\$00)*)'")


class Names:
    """The three names, their text keys and the two reason codes."""

    def __init__(self, unit: str, em: str, cm: str, not_on: int = 0, not_off: int = 0):
        for name in (unit, em, cm):
            if not NAME.fullmatch(name) or name.startswith(("Template", "Tmpl")):
                raise ValueError(f"{name!r}: a name starts with a capital and has letters and digits only")
        if len({name.lower() for name in (unit, em, cm)}) != 3:
            raise ValueError("the three names must differ")
        given = (not_on, not_off) != (0, 0)
        if given and (not_on == not_off or not all(20000 <= code <= 29999 for code in (not_on, not_off))):
            raise ValueError("take two free reason codes of the project's block, 20000 to 29999")
        key = lambda name: name[0].lower() + name[1:]
        self.words = {"TemplateStation": unit, "templateStation": key(unit), "TemplateGroup": em, "templateGroup": key(em),
                      "TemplateDevice": cm, "templateDevice": key(cm), "templateRun": key(em) + "Run",
                      "templateHome": key(unit) + "Home", "Templates": unit, "Tmpl": unit, "Group": em, "Device": cm}
        self.last = {"tmpl": unit, "group": em, "device": cm}
        self.codes = {"29001": str(not_on), "29002": str(not_off)} if given else {}
        self.pattern = re.compile("|".join(self.words))

    def text(self, text: str) -> str:
        # in one pass: a new name may be an old name of another module
        text = re.sub(r"(project\.module\.)(tmpl|group|device)(?![A-Za-z0-9.])", lambda m: m[1] + self.last[m[2]].lower(), text)
        return self.pattern.sub(lambda m: self.words[m[0]], text)

    def code(self, found) -> str:
        if not self.codes:
            raise ValueError("this template has two reason codes: name them with --not-on and --not-off")
        return self.codes[found[0]]

    def source(self, text: str) -> str:
        text = self.text(text)
        return re.sub(r"(?<![\w#.])(29001|29002)(?![\w.])", self.code, text)


class Pool:
    """The characters `FRK_<Unit>_CanonicalText` holds. A changed text goes to the end; no other offset moves."""

    def __init__(self, tag: str, names: Names):
        cells = re.findall(r'<Element Index="\[\d+\]" Value="(-?\d+)"/>', tag)
        self.start, self.names, self.moved = bytes(int(c) & 255 for c in cells).decode("latin-1"), names, {}
        self.end = self.start

    def slice(self, offset: int, length: int) -> tuple[int, int]:
        old = self.start[offset:offset + length]
        if len(old) != length:
            raise ValueError(f"the text slice {offset}, {length} leaves the pool")
        new = self.names.text(old)
        if new == old:
            return offset, length
        if new not in self.moved:
            self.moved[new] = len(self.end)
            self.end += new
        return self.moved[new], len(new)

    def tag(self, tag: str) -> str:
        cells = "".join(f'<Element Index="[{n}]" Value="{(ord(c) ^ 128) - 128}"/>\n' for n, c in enumerate(self.end))  # a SINT is signed
        tag = re.sub(r'(?:<Element Index="\[\d+\]" Value="-?\d+"/>\s*)+', lambda _: cells, tag, count=1)
        return tag.replace(f'Dimensions="{len(self.start)}"', f'Dimensions="{len(self.end)}"')


def _code(block: str, names: Names, pool: Pool) -> str:
    """One routine: its symbols, the bytes it writes as text, and the pool offsets it names."""
    lines, out, i = LINE.findall(block), [], 0
    while i < len(lines):
        line = lines[i]
        text = LITERAL.fullmatch(line)
        count = int(text[3]) if text else 0
        if count and i + 1 < len(lines) and lines[i + 1].strip().startswith(f"{text[2]}.DATA[0] := "):
            data = []
            for n in range(count):
                cell = re.fullmatch(rf"\s*{re.escape(text[2])}\.DATA\[{n}\] := (\d+);", lines[i + 1 + n])
                if not cell:
                    raise ValueError(f"unexpected line in a text: {lines[i + 1 + n]!r}")
                data.append(chr(int(cell[1])))
            new, target = names.text("".join(data)), text[1] + names.source(text[2])
            out.append(f"{target}.LEN := {len(new)};")
            out += [f"{target}.DATA[{n}] := {ord(c)};" for n, c in enumerate(new)]
            i += 1 + count
            continue
        offset = re.fullmatch(r"(\s*\S+\.Offset := )(\d+);", line)
        if offset:
            length = re.fullmatch(r"(\s*\S+\.Length := )(\d+);", lines[i + 1])
            if not length:
                raise ValueError(f"an offset without its length: {line!r}")
            start, size = pool.slice(int(offset[2]), int(length[2]))
            out += [names.source(f"{offset[1]}{start};"), names.source(f"{length[1]}{size};")]
            i += 2
            continue
        out.append(names.source(line))
        i += 1
    body = "\n".join(f'<Line Number="{n}">\n<![CDATA[{line}]]>\n</Line>' for n, line in enumerate(out))
    return f"<STContent>\n{body}\n</STContent>"


def _tag(tag: str, names: Names, pool: Pool) -> str:
    """One tag. A value written twice keeps only its decorated form, because Studio reads the L5K one first."""
    def pooled(m):
        start, size = pool.slice(int(m[2]), int(m[4]))
        return f"{m[1]}{start}{m[3]}{size}{m[5]}"

    def string(m):
        new = names.text(m[4])
        return m[0] if new == m[4] else f"{m[1]}{len(new)}{m[3]}{new}{m[5]}"

    def compact(m):
        size, new = int(m[1]), names.text(m[2])
        if new == m[2]:
            return m[0]
        room = len(m[2]) + len(m[3]) // 3
        if len(m[2]) != size or len(new) > room:
            raise ValueError(f"the text {m[2]!r} cannot become {new!r}")
        return f"[{len(new)},'{new}{'$00' * (room - len(new))}'"
    head = re.match(r"<Tag [^>]*>", tag)[0]
    decorated = re.search(r'<Data Format="Decorated">.*</Data>', tag, re.S)
    if not decorated:  # Studio exports a very large tag in its compact form only
        value = COMPACT.sub(compact, tag[len(head):])
        rest = COMPACT.sub("", value)  # a new name may contain an old one
        if names.source(rest) != rest:
            raise ValueError(f"no value to rename in {head}")
        return names.source(head) + value
    value = STRING.sub(string, SLICE.sub(pooled, decorated[0]))
    value = re.sub(r'(?<= Value=")(29001|29002)(?=")', names.code, value)
    value = re.sub(r'((?:DataType|Name)=")([^"]*)', lambda m: m[1] + names.text(m[2]), value)
    if value == decorated[0]:
        return names.source(head) + tag[len(head):]
    tag = re.sub(r'<Data Format="L5K">.*?</Data>\s*', "", tag, flags=re.S)
    decorated = re.search(r'<Data Format="Decorated">.*</Data>', tag, re.S)
    return names.source(head) + tag[len(head):decorated.start()] + value + tag[decorated.end():]


def copy(text: str, names: Names) -> str:
    """The whole project under the new names; the library's own definitions stay as released."""
    library = LIBRARY.search(text)
    parts = [text[:library.start()], text[library.end():]]
    at = re.search(r'<Tag Name="FRK_Tmpl_CanonicalText".*?</Tag>', parts[1], re.S)
    if not at:
        raise ValueError("this is not the template station: FRK_Tmpl_CanonicalText is missing")
    pool = Pool(at[0], names)
    piece = re.compile(r"<STContent>.*?</STContent>|<Tag [^>]*?/>|<Tag .*?</Tag>", re.S)

    def one(m):
        if m[0].startswith("<STContent>"):
            return _code(m[0], names, pool)
        if m.start() == at.start():
            return "\0POOL\0"
        return _tag(m[0], names, pool)
    out, end = [], 0
    for m in piece.finditer(parts[1]):
        out += [names.source(parts[1][end:m.start()]), one(m)]
        end = m.end()
    tail = "".join(out) + names.source(parts[1][end:])
    pooled = pool.tag(re.sub(r'<Data Format="L5K">.*?</Data>\s*', "", at[0], flags=re.S))
    tail = tail.replace("\0POOL\0", names.text(re.match(r"<Tag [^>]*>", pooled)[0]) + pooled[pooled.index(">") + 1:])
    text = names.source(parts[0]) + library[0] + tail
    long = sorted({word for word in IDENTIFIER.findall(re.sub(r"'[^'\n]*'", "", names.source(parts[0]) + tail)) if len(word) > 40
                   and any(name in word for name in names.words.values())})
    if long:
        raise ValueError(f"Studio allows 40 characters; use shorter names: {', '.join(long[:3])}")
    return text


SHARED = ("NativeManifest", "NativeBegin", "NativeEmptyCatalog", "NativeRegistrationStage", "NativeSealStart", "NativeSeal",
          "USE_SIMULATION")
PERIOD = ("FRK_TaskPeriodMs", "FRK_TaskPeriodUs")  # one for the station; starters before 0.2.15 have none
STAGE = re.compile(r"    (\d+):")
NEXT = "NativeRegistrationStage := {};"


def _items(text: str, kind: str) -> dict[str, str]:
    """The project's own data types or programs, or its controller tags, by name."""
    if kind == "Tag":
        text = text[text.index("</AddOnInstructionDefinitions>"):text.index("<Programs>")]
    whole = re.compile(rf'<{kind} Name="([^"]+)"[^>]*?/>|<{kind} Name="([^"]+)".*?</{kind}>', re.S)
    if kind == "DataType":
        text = text[:text.index("</DataTypes>")]
    return {m[1] or m[2]: m[0] for m in whole.finditer(text)}


def _main(program: str) -> tuple[int, int, list[str]]:
    start = program.index('<Routine Name="Main"')
    end = program.index("</Routine>", start)
    return start, end, LINE.findall(program[start:end])


def _write(lines: list[str]) -> str:
    body = "\n".join(f'<Line Number="{n}">\n<![CDATA[{line}]]>\n</Line>' for n, line in enumerate(lines))
    return f'<Routine Name="Main" Type="ST">\n<STContent>\n{body}\n</STContent>\n'


def _stages(lines: list[str]) -> tuple[list[str], list[list[str]], list[str]]:
    """The registration routine: what stands before stage 0, the stages, and the ELSE that starts the seal."""
    first = next(i for i, line in enumerate(lines) if STAGE.fullmatch(line))
    last = max(i for i, line in enumerate(lines) if line.strip() == "ELSE" and line.startswith("    ELSE"))
    stages: list[list[str]] = []
    for line in lines[first:last]:
        number = STAGE.fullmatch(line)
        if number:
            if int(number[1]) != len(stages):
                raise ValueError("the registration stages are not numbered 0, 1, 2 and so on")
            stages.append([])
        elif line.strip():
            stages[-1].append(line)
    for n, stage in enumerate(stages):
        if [line.strip() for line in stage if "NativeRegistrationStage :=" in line] != [NEXT.format(n + 1)]:
            raise ValueError(f"registration stage {n} does not go on to stage {n + 1}")
    return lines[:first], stages, lines[last:]


def _highest(tags: dict[str, str], stem: str) -> int:
    """0 if there is none: a Unit without editable values has no view."""
    return max((int(m[1]) for m in (re.match(rf"{stem}(\d+)", name) for name in tags) if m), default=0)


def _library(text: str) -> dict[str, str]:
    """Each Add-On Instruction's revision note: the release it belongs to."""
    notes = {}
    for m in re.finditer(r'<AddOnInstructionDefinition Name="([^"]+)".*?</AddOnInstructionDefinition>', text, re.S):
        note = re.search(r"<RevisionNote>\s*<!\[CDATA\[(.*?)\]\]>", m[0], re.S)
        notes[m[1]] = note[1].strip() if note else ""
    return notes


def add_unit(station: str, unit: str) -> str:
    """`unit`, a one-Unit project of this file, as the next Unit of `station`. Both use the same released library;
    each may have Add-On Instructions of its own, and the Unit brings those that the station lacks."""
    held, brought = _library(station), _library(unit)
    own = [name for name in brought if name not in held and not name.startswith("FRK_")]
    if any(held.get(name) != note for name, note in brought.items() if name not in own):
        raise ValueError("the station does not hold the template's library; use a station of the same release")
    tags, programs = _items(station, "Tag"), _items(station, "Program")
    if "FRK_NativeRegistration" not in programs or "FRK_NativeMailbox" not in programs:
        raise ValueError("the project to extend is not a Fraktal station")
    root, module, view = (_highest(tags, stem) for stem in ("NativeR", "NativeModule", "NativeView"))

    def renumber(text: str) -> str:
        text = re.sub(r"\bNativeR1(?=[A-Z])", f"NativeR{root + 1}", text)
        text = re.sub(r"\bNativeModule(\d+)\b", lambda m: f"NativeModule{module + int(m[1])}", text)
        text = re.sub(r"\bNativeView1\b", f"NativeView{view + 1}", text)
        return re.sub(r"\bNativeRoot1\b", f"NativeRoot{module + 1}", text)
    codes = lambda all_tags: {int(c) for name, tag in all_tags.items() if name.endswith("_AlarmMetadata")
                              for c in re.findall(r'Name="ReasonCode"[^>]*? Value="(2\d{4})"', tag)}
    new_tags = {renumber(n): renumber(t) for n, t in _items(unit, "Tag").items()
                if n not in SHARED and not (n in PERIOD and n in tags)}
    taken = sorted(set(new_tags) & set(tags)) + sorted(map(str, codes(new_tags) & codes(tags)))
    if taken:
        raise ValueError(f"the station already uses {', '.join(taken[:3])}; choose other names or reason codes")
    types = _items(station, "DataType")
    added = []
    for name, definition in _items(unit, "DataType").items():
        if name not in types:
            added.append(definition)
        elif re.findall(r'<Member Name="([^"]+)" DataType="([^"]+)" Dimension="(\d+)"', types[name]) != re.findall(
                r'<Member Name="([^"]+)" DataType="([^"]+)" Dimension="(\d+)"', definition):
            raise ValueError(f"the data type {name} differs between the two projects")
    new_programs = {n: renumber(p) for n, p in _items(unit, "Program").items()}

    before, stages, seal = _stages(_main(programs["FRK_NativeRegistration"])[2])
    reads, extra, _ = _stages(_main(new_programs["FRK_NativeRegistration"])[2])
    if PERIOD[0] in new_tags:  # the station does not read its period from the task yet
        before = reads[:next(n for n, line in enumerate(reads) if line.startswith("IF S:FS"))] + before
    is_view = lambda stage: "FRK_NativeRegisterViewV1" in stage[0]
    at = next((n for n, stage in enumerate(stages) if n > 1 and is_view(stage)), len(stages))
    restarts = [line for line in extra[0] if ".Restart := 1;" in line]
    joined = [stages[0][:-1] + restarts + stages[0][-1:]] + stages[1:at] + [s for s in extra[2:] if not is_view(s)] + stages[at:] + [
        s for s in extra[2:] if is_view(s)]
    calls = [sum(f"FRK_NativeRegister{kind}V1(" in line for stage in joined for line in stage) for kind in ("Root", "Module", "View")]
    if excess := l5x.capacity(*calls):
        raise ValueError(f"the station would have {'; '.join(excess)}")
    lines = list(before)
    for n, stage in enumerate(joined):
        lines += [f"    {n}:"] + [re.sub(r"NativeRegistrationStage := \d+;", NEXT.format(n + 1), line) for line in stage] + [""]
    start, end, _ = _main(programs["FRK_NativeRegistration"])
    registration = programs["FRK_NativeRegistration"][:start] + _write(lines[:-1] + seal) + programs["FRK_NativeRegistration"][end:]

    start, end, extra_lines = _main(new_programs["FRK_NativeMailbox"])
    others = new_programs["FRK_NativeMailbox"][:start] + new_programs["FRK_NativeMailbox"][end + len("</Routine>"):]
    out, inside = [], False
    for line in extra_lines:
        if re.fullmatch(rf"\s*CASE NativeR{root + 1}Request\.DurationMs OF", line):
            inside = True
        found = re.fullmatch(r"(\s*)(\d+):(.*)", line) if inside else None
        if found:
            line = f"{found[1]}{module + int(found[2])}:{found[3]}"
        if inside and line.strip() == "ELSE":
            inside = False
        out.append(line)
    start, end, mail = _main(programs["FRK_NativeMailbox"])
    routines = re.findall(r'<Routine Name=.*?</Routine>', others, re.S)
    mailbox = (programs["FRK_NativeMailbox"][:start] + _write(mail + out) + "</Routine>\n" + "\n".join(routines)
               + programs["FRK_NativeMailbox"][end + len("</Routine>"):])
    owner = next(n for n in new_programs if n.endswith("Owner"))
    if owner in programs:
        raise ValueError(f"the station already has a program {owner}")
    for old, new in ((programs["FRK_NativeRegistration"], registration), (programs["FRK_NativeMailbox"], mailbox)):
        station = station.replace(old, new)
    station = station.replace("</DataTypes>", "\n".join(added) + "\n</DataTypes>", 1)
    for name in own:
        definition = re.search(rf'<AddOnInstructionDefinition Name="{name}".*?</AddOnInstructionDefinition>', unit, re.S)[0]
        station = station.replace("</AddOnInstructionDefinitions>", definition + "\n</AddOnInstructionDefinitions>", 1)
    at = station.rindex("</Tags>", 0, station.index("<Programs>"))
    station = station[:at] + "\n".join(new_tags.values()) + "\n" + station[at:]
    station = station.replace("</Programs>", new_programs[owner] + "\n</Programs>", 1)
    scheduled = list(re.finditer(r'<ScheduledProgram Name="FRK_\w+Owner"\s*(?:/>|>\s*</ScheduledProgram>)', station))
    if not scheduled:
        raise ValueError("no owner program is scheduled in the station")
    return station[:scheduled[-1].end()] + f'\n<ScheduledProgram Name="{owner}"/>' + station[scheduled[-1].end():]


def texts(rows: str, names: Names) -> str:
    """The text file with the new keys. The values are yours to write."""
    return re.sub(r"(?m)^((?:[^,\n]*,){3})([^,\n]*)", lambda m: m[1] + names.text(m[2]), rows)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("template", type=Path)
    parser.add_argument("output", type=Path)
    for option in ("unit", "em", "cm"):
        parser.add_argument(f"--{option}", required=True)
    parser.add_argument("--not-on", default=0, type=int, help="reason code: the device did not switch on")
    parser.add_argument("--not-off", default=0, type=int, help="reason code: the device did not switch off")
    parser.add_argument("--texts", nargs=2, type=Path, metavar=("TEXTS", "NEW"), help="rename the keys of the text file too")
    parser.add_argument("--into", type=Path, metavar="STATION", help="add the copy to this project as its next Unit")
    args = parser.parse_args()
    for path in [args.output] + (args.texts[1:] if args.texts else []):
        if path.exists():
            parser.error(f"{path} exists; name a new file")
    try:
        names = Names(args.unit, args.em, args.cm, args.not_on, args.not_off)
        result = copy(args.template.read_bytes().decode("utf-8-sig"), names)
        if args.into:
            result = add_unit(args.into.read_bytes().decode("utf-8-sig"), result)
    except ValueError as problem:
        raise SystemExit(f"refused: {problem}")
    args.output.write_bytes(b"\xef\xbb\xbf" + result.encode("utf-8"))
    if args.texts:
        args.texts[1].write_bytes(texts(args.texts[0].read_bytes().decode("utf-8"), names).encode("utf-8"))
    print(args.output)


if __name__ == "__main__":
    main()
