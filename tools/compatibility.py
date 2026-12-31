"""Render and check the published compatibility and feature tables.

Specification/compatibility.json is the one source. This tool writes
Specification/COMPATIBILITY.md from it and, with --check, proves that

  * the HMI and gateway versions equal their pubspec.yaml,
  * the TwinCAT starter's library pins equal its .plcproj, and its version is
    the one the starter's own nameplate publishes,
  * the TIA starter's version is the one its Cell Unit's nameplate publishes,
  * the AB starter's version is the one its exported root's nameplate
    publishes (Starter/Starter.L5X, the root tag's L5K data),
  * the committed Markdown is exactly what the JSON renders.

    python tools/compatibility.py            # rewrite the Markdown
    python tools/compatibility.py --check    # exit 1 on any disagreement
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "Specification" / "compatibility.json"
TARGET = ROOT / "Specification" / "COMPATIBILITY.md"
# Where a feature is, in words a reader needs no legend for; ◐ marks a stated limit.
MARK = {"starter": "Starter", "starter-limited": "Starter ◐", "library": "Library",
        "library-limited": "Library ◐", "no": "—"}
BRAND = {"tc3": "TwinCAT 3", "tia": "Siemens TIA", "ab": "Allen-Bradley"}


def render(data):
    c = data["components"]
    req = data["requirements"]
    out = ["# Versions, compatibility and features", "",
           "<!-- Generated from compatibility.json by tools/compatibility.py. Edit the JSON, never this file. -->",
           f"Last updated {data['updated']}.", "",
           "## Requirements", "", req["note"], "",
           "### PLC side", "",
           "| Brand | Engineering tool | Controller and runtime | Licences | Transport to the HMI |",
           "|---|---|---|---|---|"]
    out += [f"| {BRAND[r['brand']]} | {r['engineering']} | {r['runtime']} | {r['licences']} | {r['transport']} |"
            for r in req["plc"]]
    out += ["", "### HMI and gateway", "", "| Target | Needs | Status |", "|---|---|---|"]
    out += [f"| {r['target']} | {r['requires']} | {r['status']} |" for r in req["platforms"]]
    out += ["", "### Network", "", "| Connection | What it needs |", "|---|---|"]
    out += [f"| {r['link']} | {r['detail']} |" for r in req["network"]]
    out += ["", "## How Fraktal is versioned", "", data["versioning"]["rule"], "",
           "| Step | When |", "|---|---|"]
    out += [f"| {k} | {v} |" for k, v in data["versioning"]["steps"].items()]
    out += ["", "## Current versions", "", "| Deliverable | Version | Tag form | Status |", "|---|---|---|---|"]
    for key, item in c.items():
        out.append(f"| {item['name']} | {item['version'] or 'not released'} | `{data['versioning']['tags'][key]}` | {item['status']} |")
    out += ["", f"Gateway protocol: `{c['gateway']['protocol']}`, which carries "
            f"`{c['gateway']['wire_protocol']}` snapshots, the format every PLC transport produces.", "",
            "## Compatibility", "",
            "Each row is a combination that was run together. A combination that is not listed has not been verified.", "",
            "| Base project | PLC libraries | Engineering tool | HMI | Gateway | Transport | Verified |",
            "|---|---|---|---|---|---|---|"]
    for r in data["compatibility"]:
        out.append("| " + " | ".join(r[k] for k in ("base_project", "libraries", "engineering_tool", "hmi", "gateway", "transport", "verified")) + " |")
    f = data["features"]
    out += ["", "## Features by PLC brand", "",
            "Where each feature is in the brand's current public version.", "",
            *(f"- **{MARK[k]}**: {v}." for k, v in f["legend"].items()), "",
            "| Feature | " + " | ".join(BRAND[b] for b in f["brands"]) + " | Note |",
            "|---|" + ":-:|" * len(f["brands"]) + "---|"]
    for r in f["rows"]:
        out.append(f"| {r['feature']} | " + " | ".join(MARK[r[b]] for b in f["brands"]) + f" | {r['note']} |")
    return "\n".join(out) + "\n"


def facts(data):
    """Disagreements between the JSON and the sources that own each fact."""
    errors = []
    c = data["components"]
    for key, path in (("hmi", "FraktalCore/HMI/pubspec.yaml"), ("gateway", "FraktalCore/HMI/gateway/pubspec.yaml")):
        found = re.search(r"^version:\s*(\S+)", (ROOT / path).read_text(encoding="utf-8"), re.M)
        if not found or found.group(1) != c[key]["version"]:
            errors.append(f"{key}: compatibility.json says {c[key]['version']}, {path} says {found.group(1) if found else 'nothing'}")
    server = ROOT / "FraktalCore/HMI/gateway/lib/src/fraktal_gateway_server.dart"
    if f"kFraktalGatewayProtocol = '{c['gateway']['protocol']}';" not in server.read_text(encoding="utf-8"):
        errors.append(f"gateway: compatibility.json protocol differs from kFraktalGatewayProtocol in {server.relative_to(ROOT).as_posix()}")
    starter = ROOT / "FraktalCore/PLC/TwinCAT/Starter/Fraktal_Starter"
    project = (starter / "Fraktal_Starter.plcproj").read_text(encoding="utf-8", errors="replace")
    for library in ("Fraktal_Core", "Fraktal_Modules"):
        found = re.search(rf"<DefaultResolution>{library}, ([0-9.]+) ", project)
        if not found or found.group(1) != c["starter-tc3"]["requires"][library]:
            errors.append(f"starter-tc3: {library} pin {found.group(1) if found else 'missing'} in the .plcproj differs from compatibility.json")
    plate = (starter / "00_System/MAIN.TcPOU").read_text(encoding="utf-8", errors="replace")
    if f"'starter-tc3-v{c['starter-tc3']['version']}'" not in plate:
        errors.append("starter-tc3: MAIN's nameplate SoftwareVersion differs from compatibility.json")
    # A tree that does not carry a starter (the public export, until the owner
    # releases it) has no source to compare; the version stays what the JSON says.
    tia = c["starter-tia"]["version"]
    tia_unit = ROOT / "FraktalCore/PLC/Siemens/Starter/src/Cell/29_FB_CellUnit.scl"
    if tia and tia_unit.is_file():
        unit = tia_unit.read_text(encoding="ascii")
        if f"#Nameplate.SoftwareVersion := 'starter-tia-v{tia}';" not in unit:
            errors.append("starter-tia: FB_CellUnit's nameplate SoftwareVersion differs from compatibility.json")
    ab = c["starter-ab"]["version"]
    ab_export = ROOT / "FraktalCore/PLC/Allen-Bradley/Starter/Starter.L5X"
    if ab and ab_export.is_file():
        export = ab_export.read_text(encoding="utf-8-sig")
        # Studio stores a STRING as [length,'text$00…'] in L5K data.
        if f"[{len('starter-ab-v' + ab)},'starter-ab-v{ab}$00" not in export:
            errors.append("starter-ab: Starter.L5X's nameplate SoftwareVersion differs from compatibility.json")
    for row in data["features"]["rows"]:
        for brand in data["features"]["brands"]:
            if row.get(brand) not in MARK:
                errors.append(f"feature '{row['feature']}': bad status for {brand}")
    return errors


def main(argv):
    data = json.loads(SOURCE.read_text(encoding="utf-8"))
    text = render(data)
    if "--check" not in argv:
        TARGET.write_bytes(text.encode("utf-8"))
        print(f"wrote {TARGET.relative_to(ROOT).as_posix()}")
        return 0
    errors = facts(data)
    if not TARGET.exists() or TARGET.read_bytes() != text.encode("utf-8"):
        errors.append("Specification/COMPATIBILITY.md is stale: run python tools/compatibility.py")
    for error in errors:
        print("ERROR " + error)
    print(f"compatibility: {len(errors)} error(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
