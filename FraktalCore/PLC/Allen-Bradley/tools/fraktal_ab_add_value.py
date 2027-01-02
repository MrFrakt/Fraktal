"""Make one more setting of a module editable on the HMI, in the L5X of a Fraktal station.

usage: python fraktal_ab_add_value.py <station.L5X> <new.L5X> --like gripper.dwell --member Pause
           --key gripper.pause --label project.gripper.pause --minimum 0 --maximum 5000 --initial 100
       python fraktal_ab_add_value.py <station.L5X> <new.L5X> --like scale.timeout --record ScaleStationCfg
           --member Tare --key scale.tare --label std.config.analogInputTare --minimum -100 --maximum 100
           --decimals 3 [--unit 41] [--capture Scale.Gross Scale.Valid OutImm/Gross]

The new value is a DINT in the same configuration record as the value it is like,
with that value's kind and access levels. With `--record` it is a member that a
tag of your own already has, published as station data. With `--decimals` the HMI
shows and takes a number with a decimal point, and the DINT holds it in tenths,
hundredths or thousandths. With `--capture` the HMI may also take the value over
from a live REAL or DINT while the second tag is not 0.
An editable value is published in several tables and guarded in several routines
that all count the values; this changes every one of them. Your own code still
has to use it. It needs Python's standard library and its public sibling fraktal_ab_template_copy.py.
It reads one file and writes a new one.
"""
from __future__ import annotations

import argparse
import re
from decimal import Decimal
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


def _decimal_routines(text: str, unit: str, count: int) -> str:
    """Once for each Unit: the number of decimals of every value, read where a number is parsed or shown."""
    places, table, work = f"FRK_{unit}_ConfigPlaces", f"FRK_{unit}_ConfigDecimals", f"FRK_{unit}_CoreCommandWork"
    fraction, shown = f"FRK_{unit}_ConfigFraction", f"FRK_{unit}_CanonicalConfigWork"
    at = text.rindex("</Tags>", 0, text.index("<Programs>"))
    cells = "".join(f'<Element Index="[{n}]" Value="0"/>\n' for n in range(count))
    text = text[:at] + (
        f'<Tag Name="{table}" TagType="Base" DataType="DINT" Dimensions="{count}" Radix="Decimal" Constant="false" ExternalAccess="None">\n'
        f'<Data Format="Decorated">\n<Array DataType="DINT" Dimensions="{count}" Radix="Decimal">\n{cells}</Array>\n</Data>\n</Tag>\n'
        + "".join(f'<Tag Name="{name}" TagType="Base" DataType="DINT" Radix="Decimal" Constant="false" ExternalAccess="None"/>\n'
                  for name in (places, fraction))) + text[at:]

    def ask(body):
        return _sub(rf"\n( *)JSR\(FRK_{unit}_CoreCommandParseInteger, 0\);", lambda m: (
            f"\n{m[1]}{places} := 0;\n{m[1]}IF ({work}.Found >= 1) AND ({work}.Found <= {count}) THEN\n"
            f"{m[1]}    {places} := {table}[{work}.Found - 1];\n{m[1]}END_IF;{m[0]}"), body)

    def parse(body):
        w = re.escape(work)
        body = _sub(rf"({w}\.Match := 0;\n)", lambda m: f"{m[1]}{fraction} := 0;\n", body)
        body = _sub(rf"ELSIF {w}\.Match <> 0 THEN", f"ELSIF ({work}.Match <> 0) AND ({fraction} >= {places}) THEN", body)
        body = _sub(rf"\n( *){w}\.Matches := {w}\.Matches \+ 1;", lambda m: (
            f"\n{m[1]}IF {work}.Match <> 0 THEN\n{m[1]}    {work}.Match := 2;\n{m[1]}    {fraction} := {fraction} + 1;\n"
            f"{m[1]}ELSE\n{m[1]}    {work}.Matches := {work}.Matches + 1;\n{m[1]}END_IF;"), body)
        return _sub(rf"\nEND_FOR;\nIF \({w}\.Matches = 0\)", (
            f"\nEND_FOR;\nFOR {fraction} := {fraction} TO {places} - 1 DO\n    IF {work}.Magnitude < -214748364 THEN\n"
            f"        {work}.Valid := 0;\n    ELSE\n        {work}.Magnitude := {work}.Magnitude * 10;\n    END_IF;\nEND_FOR;\n"
            f"IF ({work}.Matches = 0)"), body)

    def show(body):
        w = re.escape(shown)
        body = _sub(rf"\nEND_FOR;\nIF {w}\.Negative <> 0 THEN", (
            f"\nEND_FOR;\nFOR {shown}.DigitCount := {shown}.DigitCount TO {places} DO\n"
            f"    {shown}.Digits[{shown}.DigitCount] := 48;\nEND_FOR;\nIF {shown}.Negative <> 0 THEN"), body)
        return _sub(rf"\n( *)FOR {w}\.Position := 1 TO {w}\.DigitCount DO\n", lambda m: (
            f"{m[0]}{m[1]}    IF ({places} > 0) AND ({shown}.Position = {shown}.DigitCount - {places} + 1) THEN\n"
            f"{m[1]}        IF {shown}.Render.LEN < 255 THEN\n{m[1]}            {shown}.Render.DATA[{shown}.Render.LEN] := 46;\n"
            f"{m[1]}            {shown}.Render.LEN := {shown}.Render.LEN + 1;\n{m[1]}        ELSE\n{m[1]}            NativeManifest.Valid := 0;\n"
            f"{m[1]}        END_IF;\n{m[1]}    END_IF;\n"), body)

    def before(index):
        return lambda body: _sub(rf"\n( *)JSR\(FRK_{unit}_CanonicalConfigNumber, 0\);",
                                 lambda m: f"\n{m[1]}{places} := {table}[{index}];{m[0]}", body)
    post, own, page = "FRK_NativeMailbox", f"FRK_{unit}Owner", f"FRK_{unit}_CanonicalConfigPage"
    text = _routine(text, post, "Main", ask)
    text = _routine(text, post, f"FRK_{unit}_CoreCommandParseInteger", parse)
    for program in (post, own):
        text = _routine(text, program, f"FRK_{unit}_CanonicalConfigNumber", show)
        text = _routine(text, program, page, before(f"{shown}.Index"))
    return _routine(text, own, "Main", before(f"FRK_{unit}_ConfigReadWork.DefinitionIndex"))


def _decimals(text: str, unit: str, ordinal: int, decimals: int) -> str:
    """The number of decimals of value `ordinal`; a Unit without a decimal value keeps its routines."""
    table = f"FRK_{unit}_ConfigDecimals"
    found = re.search(rf'<Tag Name="{table}".*?</Tag>', text, re.S)
    if not found and not decimals:
        return text
    if not found:
        text = _decimal_routines(text, unit, ordinal)
        found = re.search(rf'<Tag Name="{table}".*?</Tag>', text, re.S)
    else:
        row = f'<Element Index="[{ordinal - 1}]" Value="0"/>\n</Array>'
        tag = re.sub(r'<Data Format="L5K">.*?</Data>\s*', "", found[0], flags=re.S)
        tag = _sub(f'Dimensions="{ordinal - 1}"', f'Dimensions="{ordinal}"', _sub("</Array>", row, tag), 2)
        text = text.replace(found[0], tag)
        text = _routine(text, "FRK_NativeMailbox", "Main", lambda body: _sub(
            rf"(FRK_{unit}_CoreCommandWork\.Found <= ){ordinal - 1}\)(?= THEN\n *FRK_{unit}_ConfigPlaces)",
            lambda m: f"{m[1]}{ordinal})", body))
        found = re.search(rf'<Tag Name="{table}".*?</Tag>', text, re.S)
    return text.replace(found[0], _sub(rf'(Index="\[{ordinal - 1}\]" Value=")0', lambda m: f"{m[1]}{decimals}", found[0]))


def add_value(text: str, like: str, member: str, key: str, label: str, minimum: int, maximum: int, initial: int, *, record: str = "",
              decimals: int = 0, unit_code: int | None = None, capture: tuple[str, str, str] | None = None) -> str:
    """`minimum`, `maximum` and `initial` are the numbers that the DINT holds: with 3 decimals, 1500 is 1.5."""
    if not re.fullmatch(r"[A-Z][A-Za-z0-9_]{0,39}", member):
        raise ValueError(f"{member!r}: a member starts with a capital and has at most 40 characters")
    if not KEY.fullmatch(key) or not KEY.fullmatch(label) or not label.startswith(("project.", "std.config.")):
        raise ValueError("a key looks like gripper.pause, a label like project.gripper.pause")
    if not 0 <= decimals <= 3:
        raise ValueError("a value has at most three decimals")
    if capture and not all(re.fullmatch(r"[A-Za-z_][\w.]*", source) for source in capture[:2]):
        raise ValueError("a captured value and its condition are two tags")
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
    own_record, (record, sibling) = bool(record), (record or written[1], written[2])
    if record not in tags:
        raise ValueError(f"the station has no tag {record}")
    kind = re.search(r'DataType="([^"]+)"', tags[record])[1]
    definition = project._items(text, "DataType")[kind]
    holds = re.search(rf'<Member Name="{member}"[^>]*>', definition)
    if own_record and not (holds and ' DataType="DINT"' in holds[0] and ' Dimension="0"' in holds[0]):
        raise ValueError(f"{record} has no DINT member {member}")
    if holds and not own_record:
        raise ValueError(f"{kind} already has a member {member}")
    changed: dict[str, str] = {}
    plain = lambda tag: re.sub(r'<Data Format="L5K">.*?</Data>\s*', "", tags[tag], flags=re.S)
    if own_record:
        changed[record] = _set(plain(record), member, initial)
    else:
        row = re.search(rf'<Member Name="{sibling}"[^>]*?(?:/>|>.*?</Member>)', definition, re.S)[0]
        if ' DataType="DINT"' not in row:
            raise ValueError(f"{like} is not a DINT; name another value of the module")
        text = text.replace(definition, _sub(r"</Members>", lambda _: row.replace(f'Name="{sibling}"', f'Name="{member}"')
                                             + "\n</Members>", definition), 1)
        users = [t for t in tags.values() if f'DataType="{kind}"' in t]
        if len(users) != 1:
            raise ValueError(f"{len(users)} tags have the type {kind}; this handles a record that one module uses")
        line = re.search(rf'<DataValueMember Name="{sibling}"[^>]*/>', plain(record))[0]
        changed[record] = _sub(r"</Structure>", lambda _: _set(line.replace(f'"{sibling}"', f'"{member}"'), member, initial)
                               + "\n</Structure>", plain(record))

    # the texts: three keys for the manifest and one for a live source, and the same slices for the pages
    locale, count = plain(name("MfLocalization")), None
    registration = re.compile(rf"(FRK_NativeRegisterRootV1\(NativeRoot\d+, NativeManifest, {name('MfLocalization')}, {unit}\.Status,\s*"
                              r"(?:\d+|FRK_TaskPeriodUs),\s*)(\d+),\s*(\d+)\)")

    def root(body):
        nonlocal count
        found = registration.search(body)
        if not found or int(found[2]) != old:
            raise ValueError("the registration does not count the editable values as expected")
        count = int(found[3])
        return registration.sub(lambda m: f"{m[1]}{new}, {count + len(names)})", body)
    names = (f"{record if own_record else kind}.{member}", key, label, *(capture[2:] if capture else ()))
    text = _routine(text, "FRK_NativeRegistration", "Main", root)
    rows = _rows(locale)
    if count + len(names) > len(rows):
        raise ValueError("the station's table of text keys is full")
    for offset, value in enumerate(names):
        cell = rows[count + offset][0]
        if _member(cell, "NumericKey") != "0":
            raise ValueError("the station's table of text keys is not free where it should be")
        locale = locale.replace(cell, _text(_set(cell, "NumericKey", count + offset + 1), value), 1)
    changed[name("MfLocalization")] = locale

    shape = [("ConfigKind", 1)] if own_record else []  # E_ConfigKind.STATION_CFG
    shape += [("ValueType", 0)] if decimals else []    # E_ConfigValueType.NUMBER
    shape += [("UnitCode", unit_code or 0)] if decimals or unit_code is not None else []
    writes = plain(name("MfWriteCapabilities"))
    rows = _rows(writes)
    cell = rows[model][0]
    for field, value in (("CapabilityIndex", new), ("PathKey", count + 1), ("WriteKeyKey", count + 2), ("LabelKey", count + 3),
                         ("Minimum", minimum), ("Maximum", maximum), ("CaptureSourceKey", count + 4 if capture else 0), *shape):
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
    item = f"StationCfg/{member}" if own_record else item[:-len(sibling)] + member
    for field, value in (("Item", item), ("WriteKey", key), ("LabelKey", label), ("CaptureSource", capture[2] if capture else "")):
        cell = point(cell, field, value)
    for field, value in (("Minimum", minimum), ("Maximum", maximum)):
        shown = _member(cell, field)
        cell = _set(cell, field, value / 10**decimals if "." in shown or decimals else value)
    for field, value in (*shape, ("CanCapture", int(bool(capture)))):
        cell = _set(cell, field, value)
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
        pad, flags = found[1], int(found[2]) % 4 + (4 if capture else 0)
        last = re.compile(rf"\n *{old}:\n\s*{q(name('ConfigMinimum'))} := .*?\n\s*{q(name('ConfigFlags'))} := \d+;", re.S).search(body)
        body = body[:last.end()] + (f"\n\n{pad}{new}:\n{pad}    {name('ConfigMinimum')} := {minimum};\n{pad}    {name('ConfigMaximum')} := "
                                    f"{maximum};\n{pad}    {name('ConfigFlags')} := {flags};") + body[last.end():]
        if capture:
            body = _sub(rf"\n( *)IF {q(name('ConfigFlags'))} < 4 THEN\n.*?\n\1ELSE(?=\n)", take_over, body)
        last = re.compile(rf"\n( *){old}:\n\s*\w+\.\w+ := {q(name('ConfigCandidate'))};").search(body)
        return body[:last.end()] + f"\n\n{last[1]}{new}:\n{last[1]}    {record}.{member} := {name('ConfigCandidate')};" + body[last.end():]

    def take_over(found):
        """Core 3.8c: in MANUAL without an error, and only from a valid source. The mailbox has checked the revision."""
        source, valid, scale, limit = *capture[:2], 10**decimals, 2000000000 // 10**decimals
        response, owner_tag = "NativeR1Response.DiagnosticKey", name("Unit")
        return found[0] + "".join(f"\n{found[1]}    {line}" for line in (
            f"IF NativeR1Request.IntValue = {new} THEN",
            f"    IF ({owner_tag}.Mode <> 1) OR ({owner_tag}.Error <> 0) OR ({owner_tag}.Aborted <> 0) OR ({valid} = 0) THEN",
            f"        {response} := 2;",
            "        (* project.mailbox.refused.capture_needs_setup *)",
            f"    ELSIF ({source} >= -{limit}) AND ({source} <= {limit}) THEN",
            f"        {name('ConfigCandidate')} := {source} * {scale};",
            "    ELSE",
            f"        {response} := 9;",
            "        (* project.mailbox.refused.config_out_of_range *)",
            "    END_IF;",
            "END_IF;"))

    def source_key(body):
        row = rf"({q(name('ConfigAudit'))}\.SourceKey\[[^\]]*\] := )0;"
        return _sub(row, lambda m: (f"{m[0]}\nIF (NativeR1Request.Kind = 27) AND (NativeR1Request.IntValue = {new}) THEN\n"
                                    f"    {m[1]}{count + 4};\nEND_IF;"), body)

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
    if slot + 4 > int(capacity[1]):
        raise ValueError("the station already has its most editable values")
    post, own, total = "FRK_NativeMailbox", f"FRK_{unit}Owner", len(rows)
    text = _routine(text, post, "Main", mailbox)
    if capture:
        text = _routine(text, post, name("ConfigRecordAudit"), source_key)
    text = _routine(text, post, name("CanonicalConfigPage"), page)
    text = _routine(text, own, name("CanonicalConfigPage"), page)
    text = _routine(text, post, name("DataRefreshLevels"), levels)
    text = _routine(text, post, name("CoreCommandFind"), lambda b: _sub(
        rf"(CoreCommandWork\.Cursor := 0 TO ){total - 1} DO", lambda m: f"{m[1]}{total} DO", b))
    text = _routine(text, own, name("CanonicalAccessAudit"), lambda b: _sub(
        rf"(DataCapability\[[^\]]+\] <= ){old}\)", lambda m: f"{m[1]}{new})", b))
    text = _routine(text, own, "Main", owner)
    return _decimals(text, unit, new, decimals)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("station", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--like", required=True, help="the key of an editable value of the same module")
    parser.add_argument("--member", required=True, help="the new member of its configuration record")
    parser.add_argument("--key", required=True)
    parser.add_argument("--label", required=True, help="the text key of its name on the HMI")
    for option in ("minimum", "maximum", "initial"):
        parser.add_argument(f"--{option}", required=True, type=Decimal)
    parser.add_argument("--record", default="", help="a tag of your own that already has the member; the value becomes station data")
    parser.add_argument("--decimals", default=0, type=int, choices=range(4))
    parser.add_argument("--unit", type=int, help="the unit's number in E_EngUnit; a decimal value has none unless you name it")
    parser.add_argument("--capture", nargs=3, metavar=("SOURCE", "VALID", "NAME"),
                        help="a live tag, the tag that says it is valid, and the name that the HMI shows for it")
    args = parser.parse_args()
    if args.output.exists():
        parser.error(f"{args.output} exists; name a new file")
    numbers = [getattr(args, option) * 10**args.decimals for option in ("minimum", "maximum", "initial")]
    if any(number != int(number) for number in numbers):
        parser.error(f"the numbers have at most {args.decimals} decimals")
    try:
        text = add_value(args.station.read_bytes().decode("utf-8-sig"), args.like, args.member, args.key, args.label,
                         *map(int, numbers), record=args.record, decimals=args.decimals, unit_code=args.unit, capture=args.capture)
    except ValueError as problem:
        raise SystemExit(f"refused: {problem}")
    args.output.write_bytes(b"\xef\xbb\xbf" + text.encode("utf-8"))
    print(args.output)


if __name__ == "__main__":
    main()
