"""Make one more setting of a module editable on the HMI, in the L5X of a Fraktal station.

usage: python fraktal_ab_add_value.py <station.L5X> <new.L5X> --like gripper.dwell --member Pause
           --key gripper.pause --label project.gripper.pause --minimum 0 --maximum 5000 --initial 100

The new value is a DINT in the same configuration record as the value it is like,
with that value's kind and access levels. An editable value is
published in several tables and guarded in several routines that all count the
values; this changes every one of them. Your own code still has to use it.
It needs Python's standard library and its public sibling fraktal_ab_template_copy.py.
It reads one file and writes a new one.
"""
from __future__ import annotations

import argparse
import re
from pathlib import Path

import fraktal_ab_template_copy as project

ELEMENT = re.compile(r'<Element Index="\[(\d+)\]">.*?</Structure>\s*</Element>', re.S)
KEY = re.compile(r"[A-Za-z][A-Za-z0-9]*(?:\.[A-Za-z][A-Za-z0-9]*)+")


def _sub(pattern: str, new, text: str, count: int = 1) -> str:
    text, found = re.subn(pattern, new, text, flags=re.S)
    if found != count:
        raise ValueError(f"expected {count} of {pattern!r}, found {found}; the station differs from the released one")
    return text


def _member(row: str, name: str) -> str:
    return re.search(rf'Name="{name}"[^>]*? Value="([^"]*)"', row)[1]


def _set(row: str, name: str, value) -> str:
    return _sub(rf'(Name="{name}"[^>]*? Value=")[^"]*', lambda m: f"{m[1]}{value}", row)


def _text(row: str, value: str) -> str:
    """The row's one string. Studio writes an empty one without quotes."""
    return _sub(r"""(Name="LEN"[^>]*? Value=")\d+("/>\s*<DataValueMember Name="DATA"[^>]*>\s*<!\[CDATA\[)(?:'[^']*')?(\]\])""",
                lambda m: f"{m[1]}{len(value)}{m[2]}'{value}'{m[3]}", row)


def _rows(tag: str) -> list[re.Match]:
    return list(ELEMENT.finditer(tag))


def _append(tag: str, row: str, after: int) -> str:
    """One more row after row `after`; the rows behind it and both dimensions move up by one."""
    rows = _rows(tag)
    new = [m[0] for m in rows]
    new.insert(after + 1, row)
    new = [re.sub(r'Index="\[\d+\]"', f'Index="[{n}]"', r, count=1) for n, r in enumerate(new)]
    tag = tag[:rows[0].start()] + "\n".join(new) + tag[rows[-1].end():]
    return _sub(f'Dimensions="{len(rows)}"', f'Dimensions="{len(rows) + 1}"', tag, 2)


def _routine(text: str, program: str, name: str, change) -> str:
    at = text.index(f'<Program Name="{program}"')
    start = text.index(f'<Routine Name="{name}"', at)
    end = text.index("</Routine>", start)
    lines = change("\n".join(project.LINE.findall(text[start:end]))).split("\n")
    content = "\n".join(f'<Line Number="{n}">\n<![CDATA[{line}]]>\n</Line>' for n, line in enumerate(lines))
    head = text[start:text.index("<STContent>", start)]
    return text[:start] + f"{head}<STContent>\n{content}\n</STContent>\n" + text[end:]


def _checks(cache: str, body: str) -> list[re.Match]:
    """The change check's lines, one for each slot of `cache`."""
    found = list(re.finditer(rf"\n( *)IF {re.escape(cache)}\[(\d+)\] <> .*?END_IF;", body, re.S))
    if [int(m[2]) for m in found] != list(range(len(found))):
        raise ValueError("the change check does not number its values 0, 1, 2 and so on")
    return found


def add_value(text: str, like: str, member: str, key: str, label: str, minimum: int, maximum: int, initial: int) -> str:
    if not re.fullmatch(r"[A-Z][A-Za-z0-9_]{0,39}", member):
        raise ValueError(f"{member!r}: a member starts with a capital and has at most 40 characters")
    if not KEY.fullmatch(key) or not KEY.fullmatch(label) or not label.startswith("project."):
        raise ValueError("a key looks like gripper.pause, a label like project.gripper.pause")
    if not -2**31 <= minimum <= initial <= maximum < 2**31:
        raise ValueError("the initial value must lie within the limits")
    tags = project._items(text, "Tag")
    for tag in tags:
        found = re.fullmatch(r"FRK_(\w+)_CanonicalConfigDefs", tag)
        if not found:
            continue
        unit = found[1]
        pool = project.Pool(tags[f"FRK_{unit}_CanonicalText"], None)
        read = lambda row, name: pool.start[int(row[0]):int(row[0]) + int(row[1])] if (row := re.search(
            rf'Name="{name}"[^>]*>\s*<DataValueMember Name="Offset"[^>]*? Value="(\d+)"/>\s*<DataValueMember Name="Length"[^>]*? '
            r'Value="(\d+)"', row).groups()) else ""
        defs = [m[0] for m in _rows(tags[tag])]
        keys = [read(row, "WriteKey") for row in defs]
        if key in keys:
            raise ValueError(f"{key} is already editable")
        if like in keys:
            break
    else:
        raise ValueError(f"no Unit of this station has the editable value {like}")
    old, new, model = len(keys), len(keys) + 1, keys.index(like)
    name = lambda stem: f"FRK_{unit}_{stem}"

    if int(_member(defs[model], "ModelCache")) >= 0:
        raise ValueError(f"{like} has a value for each model; name another value of the module")
    owner_main = project._main(project._items(text, "Program")[f"FRK_{unit}Owner"])[2]
    slot = len(_checks(name("CanonicalConfigWork") + ".ValueCache", "\n".join(owner_main)))

    # the record, its type and its initial value
    main = "\n".join(project.LINE.findall(text[text.index('<Program Name="FRK_NativeMailbox"'):]))
    written = re.search(rf"\n\s*{model + 1}:\n\s*(\w+)\.(\w+) := {name('ConfigCandidate')};", main)
    record, sibling = written[1], written[2]
    kind = re.search(r'DataType="([^"]+)"', tags[record])[1]
    definition = project._items(text, "DataType")[kind]
    if re.search(rf'<Member Name="{member}"', definition):
        raise ValueError(f"{kind} already has a member {member}")
    row = re.search(rf'<Member Name="{sibling}"[^>]*?(?:/>|>.*?</Member>)', definition, re.S)[0]
    if ' DataType="DINT"' not in row:
        raise ValueError(f"{like} is not a DINT; name another value of the module")
    text = text.replace(definition, _sub(r"</Members>", lambda _: row.replace(f'Name="{sibling}"', f'Name="{member}"')
                                         + "\n</Members>", definition), 1)
    users = [t for t in tags.values() if f'DataType="{kind}"' in t]
    if len(users) != 1:
        raise ValueError(f"{len(users)} tags have the type {kind}; this handles a record that one module uses")

    changed: dict[str, str] = {}
    plain = lambda tag: re.sub(r'<Data Format="L5K">.*?</Data>\s*', "", tags[tag], flags=re.S)
    line = re.search(rf'<DataValueMember Name="{sibling}"[^>]*/>', plain(record))[0]
    changed[record] = _sub(r"</Structure>", lambda _: _set(line.replace(f'"{sibling}"', f'"{member}"'), member, initial)
                           + "\n</Structure>", plain(record))

    # the texts: three keys for the manifest, three slices for the pages
    locale, count = plain(name("MfLocalization")), None
    registration = re.compile(rf"(FRK_NativeRegisterRootV1\(NativeRoot\d+, NativeManifest, {name('MfLocalization')}, {unit}\.Status,\s*"
                              r"\d+, )(\d+), (\d+)\)")

    def root(body):
        nonlocal count
        found = registration.search(body)
        if not found or int(found[2]) != old:
            raise ValueError("the registration does not count the editable values as expected")
        count = int(found[3])
        return registration.sub(lambda m: f"{m[1]}{new}, {count + 3})", body)
    text = _routine(text, "FRK_NativeRegistration", "Main", root)
    path = f"{kind}.{member}"
    rows = _rows(locale)
    if count + 3 > len(rows):
        raise ValueError("the station's table of text keys is full")
    for offset, value in enumerate((path, key, label)):
        cell = rows[count + offset][0]
        if _member(cell, "NumericKey") != "0":
            raise ValueError("the station's table of text keys is not free where it should be")
        locale = locale.replace(cell, _text(_set(cell, "NumericKey", count + offset + 1), value), 1)
    changed[name("MfLocalization")] = locale

    writes = plain(name("MfWriteCapabilities"))
    rows = _rows(writes)
    cell = rows[model][0]
    for field, value in (("CapabilityIndex", new), ("PathKey", count + 1), ("WriteKeyKey", count + 2), ("LabelKey", count + 3),
                         ("Minimum", minimum), ("Maximum", maximum)):
        cell = _set(cell, field, value)
    if old < len(rows):
        cell = re.sub(r'Index="\[\d+\]"', f'Index="[{old}]"', cell, count=1)
        writes = writes.replace(rows[old][0], cell, 1)
    else:
        writes = _append(writes, cell, old - 1)
    changed[name("MfWriteCapabilities")] = writes

    def slice_of(value):
        pool.end += value
        return len(pool.end) - len(value), len(value)

    def point(row, field, value):
        start, size = slice_of(value)
        return _sub(rf'(Name="{field}"[^>]*>\s*<DataValueMember Name="Offset"[^>]*? Value=")\d+("/>\s*<DataValueMember '
                    r'Name="Length"[^>]*? Value=")\d+', lambda m: f"{m[1]}{start}{m[2]}{size}", row)
    item = read(defs[model], "Item")
    if not item.endswith(sibling):
        raise ValueError(f"the published item {item!r} does not name {sibling}")
    cell = defs[model]
    for field, value in (("Item", item[:-len(sibling)] + member), ("WriteKey", key), ("LabelKey", label)):
        cell = point(cell, field, value)
    for field, value in (("Minimum", minimum), ("Maximum", maximum)):
        shown = _member(cell, field)
        cell = _set(cell, field, f"{value}.0" if "." in shown else value)
    cell = _set(cell, "CacheIndex", slot)  # where the change check keeps the value; the pages show it from there
    changed[tag] = _append(plain(tag), cell, old - 1)
    audit = name("CanonicalAuditCapText")
    changed[audit] = _append(plain(audit), _rows(tags[audit])[model][0], old - 1)
    routes = name("CoreCommandRoutes")
    rows = _rows(plain(routes))
    config = [n for n, m in enumerate(rows) if _member(m[0], "Purpose") == "2"]
    if len(config) != old:
        raise ValueError("the command table does not count the editable values as expected")
    cell, (start, size) = rows[config[-1]][0], slice_of(key)
    for field, value in (("Offset", start), ("Length", size), ("Value", new)):
        cell = _set(cell, field, value)
    changed[routes] = _append(plain(routes), cell, config[-1])
    view = name("ConfigRead")
    if '<Data Format="Decorated">' in tags[view]:
        changed[view] = _set(plain(view), "DefinitionCount", new)
    else:  # Studio exports a tag of this size in its compact form only
        changed[view] = _sub(rf"(<!\[CDATA\[\[1,\s*\[{len(unit)},'[^']*'\s*\],\s*\d+,\s*){old}(?=\s*,)", lambda m: f"{m[1]}{new}",
                             tags[view])
    changed[name("CanonicalText")] = pool.tag(plain(name("CanonicalText")))
    for tag_name, tag in changed.items():
        if text.count(tags[tag_name]) != 1:
            raise ValueError(f"{tag_name} is not in the project once")
        text = text.replace(tags[tag_name], tag)

    # the routines that count
    index = model
    q = re.escape

    def mailbox(body):
        body = _sub(rf"{q(name('DataLevels'))}\.Count <> {old}\)", f"{name('DataLevels')}.Count <> {new})", body)
        limits = re.compile(rf"\n( *){model + 1}:\n\s*{q(name('ConfigMinimum'))} := .*?\n\s*{q(name('ConfigFlags'))} := (\d+);", re.S)
        found = limits.search(body)
        pad = found[1]
        last = re.compile(rf"\n *{old}:\n\s*{q(name('ConfigMinimum'))} := .*?\n\s*{q(name('ConfigFlags'))} := \d+;", re.S).search(body)
        body = body[:last.end()] + (f"\n\n{pad}{new}:\n{pad}    {name('ConfigMinimum')} := {minimum};\n{pad}    {name('ConfigMaximum')} := "
                                    f"{maximum};\n{pad}    {name('ConfigFlags')} := {found[2]};") + body[last.end():]
        last = re.compile(rf"\n( *){old}:\n\s*\w+\.\w+ := {q(name('ConfigCandidate'))};").search(body)
        return body[:last.end()] + f"\n\n{last[1]}{new}:\n{last[1]}    {record}.{member} := {name('ConfigCandidate')};" + body[last.end():]

    def page(body):
        return _sub(rf"(CanonicalConfigWork\.Ordinal <= ){old}\)", lambda m: f"{m[1]}{new})", body)

    def levels(body):
        body = _sub(rf"(DataLevels\.Count := ){old};", lambda m: f"{m[1]}{new};", body)
        body = _sub(rf"(DataWork\.Byte := 0 TO ){old - 1} DO", lambda m: f"{m[1]}{new - 1} DO", body)
        return _sub(rf"\n( *(?:\d+, )*{index}(?:, \d+)*):\n", lambda m: f"\n{m[1]}, {new - 1}:\n", body, 2)

    def owner(body):
        cache = name("CanonicalConfigWork") + ".ValueCache"
        found = _checks(cache, body)
        pad, extra = found[-1][1], ""
        sources = [f"{record}.{member}", *(f"{name('DataLevels')}.{part}[{new - 1}]" for part in ("ReadLevel", "WriteLevel", "Readable"))]
        for at, source in enumerate(sources, slot):
            extra += (f"\n{pad}IF {cache}[{at}] <> {source} THEN\n{pad}    {cache}[{at}] := {source};\n"
                      f"{pad}    {name('CanonicalConfigWork')}.Changed := 1;\n{pad}END_IF;")
        body = body[:found[-1].end()] + extra + body[found[-1].end():]
        for counter, first in (("ValueIndex", "0"), ("DefinitionIndex", "0"), ("ValueIndex", rf"{name('ConfigRead')}\.ValueCount")):
            body = _sub(rf"(ConfigReadWork\.{counter} := {first} TO ){old - 1} DO", lambda m: f"{m[1]}{new - 1} DO", body)
        return body
    capacity = re.search(r'<Member Name="ValueCache"[^>]*Dimension="(\d+)"', text)
    if 4 * new > int(capacity[1]):
        raise ValueError("the station already has its most editable values")
    post, own, total = "FRK_NativeMailbox", f"FRK_{unit}Owner", len(rows)
    text = _routine(text, post, "Main", mailbox)
    text = _routine(text, post, name("CanonicalConfigPage"), page)
    text = _routine(text, own, name("CanonicalConfigPage"), page)
    text = _routine(text, post, name("DataRefreshLevels"), levels)
    text = _routine(text, post, name("CoreCommandFind"), lambda b: _sub(
        rf"(CoreCommandWork\.Cursor := 0 TO ){total - 1} DO", lambda m: f"{m[1]}{total} DO", b))
    text = _routine(text, own, name("CanonicalAccessAudit"), lambda b: _sub(
        rf"(DataCapability\[[^\]]+\] <= ){old}\)", lambda m: f"{m[1]}{new})", b))
    return _routine(text, own, "Main", owner)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("station", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--like", required=True, help="the key of an editable value of the same module")
    parser.add_argument("--member", required=True, help="the new member of its configuration record")
    parser.add_argument("--key", required=True)
    parser.add_argument("--label", required=True, help="the text key of its name on the HMI")
    for option in ("minimum", "maximum", "initial"):
        parser.add_argument(f"--{option}", required=True, type=int)
    args = parser.parse_args()
    if args.output.exists():
        parser.error(f"{args.output} exists; name a new file")
    try:
        text = add_value(args.station.read_bytes().decode("utf-8-sig"), args.like, args.member, args.key, args.label,
                         args.minimum, args.maximum, args.initial)
    except ValueError as problem:
        raise SystemExit(f"refused: {problem}")
    args.output.write_bytes(b"\xef\xbb\xbf" + text.encode("utf-8"))
    print(args.output)


if __name__ == "__main__":
    main()
