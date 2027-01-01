import os
import unittest
from pathlib import Path

# check_consistency stays at the repository root (it spans PLC, HMI and
# Specification) but reaches into the TwinCAT binding's own tools for the
# ladder readers; importing it first is what puts them on sys.path.
from tools.check_consistency import (
    Finding,
    _ab_localization_keys,
    _absent_reason,
    _is_test_source,
    _ld_chain,
    _mapper_surface,
    _reference_roots,
    _st_chain,
    _st_step_writes,
    check_inventory,
    check_localization,
    check_parity,
    check_read_surface,
    emit_stubs,
)

PLC_ROOT = Path("FraktalCore/PLC/TwinCAT")

# The free-edition export runs this suite with FRAKTAL_CHECK_PROFILE=public. It
# carries no Allen-Bradley binding and no internal press bench, so the tests
# that need them are skipped there BY NAME. In the private home (the default
# "full" profile) they run, and a missing input fails them - never a skip.
PUBLIC_PROFILE = os.environ.get("FRAKTAL_CHECK_PROFILE", "full") == "public"
needs_private_home = unittest.skipIf(
    PUBLIC_PROFILE, "needs private-home inputs (AB binding or internal press bench)")
# Tests that run a check against the real tree run it in the active profile.
ACTIVE_PROFILE = "public" if PUBLIC_PROFILE else "full"


class LocalizationTests(unittest.TestCase):
    """A key with no catalogue entry renders on the HMI as the raw key."""

    def test_shipping_code_is_measured_and_test_fixtures_are_not(self):
        # The distinction is the whole point: a probe FB may use a throwaway
        # key, but anything an operator can reach may not.
        self.assertTrue(_is_test_source(Path("x/FB_Unit_Tests.TcPOU")))
        self.assertTrue(_is_test_source(Path("x/FB_ProbeCM.TcPOU")))
        self.assertTrue(_is_test_source(Path("Tests/Templates/ControlModule/FB_TemplateDeviceCM.TcPOU")))
        self.assertFalse(_is_test_source(Path("x/FB_PressDemoUnit.TcPOU")))

    def test_a_key_prefix_completed_at_run_time_is_not_a_key(self):
        import tools.check_consistency as cc
        # 'std.config.modePolicy.' + ordinal: the literal is a prefix, never a key.
        found = [m.group(1) for m in cc.KEY_LITERAL.finditer(
            "LabelKey := CONCAT('std.config.modePolicy.', x); K := 'std.a.b';")]
        self.assertEqual(found, ['std.a.b'])

    def test_findings_are_warnings_so_the_gate_stays_usable(self):
        # The catalogue has a real backlog. A check that turns the gate red on
        # the day it lands teaches everyone to skip the gate.
        findings, _ = check_localization(PLC_ROOT, ACTIVE_PROFILE)
        self.assertTrue(all(f.severity == "warning" for f in findings),
                        "localization findings must not fail the run yet")

    def test_emit_produces_pasteable_dart_for_every_missing_key(self):
        _, missing = check_localization(PLC_ROOT, ACTIVE_PROFILE)
        stubs = emit_stubs(missing)
        for key in missing:
            self.assertIn(f"'{key}': 'TODO',", stubs)
        self.assertIn("Replace every TODO", stubs)


class InventoryTests(unittest.TestCase):
    """A suite that no runner instantiates does not run, and says nothing."""

    def test_the_shipped_inventory_is_consistent(self):
        # This is the check that would have caught 84/26 drifting from 94/29
        # while two of the three new suites did not even compile.
        errors = [f for f in check_inventory(PLC_ROOT, ACTIVE_PROFILE) if f.severity == "error"]
        self.assertEqual(errors, [], "\n".join(str(f) for f in errors))

    def test_an_unregistered_suite_is_an_error(self):
        # Guard the guard: if the rule silently stopped firing it would look
        # exactly like a clean repository.
        from tools import check_consistency
        original = check_consistency._sources
        fake = Path("FB_Orphan_Tests.TcPOU")
        try:
            check_consistency._sources = lambda root: [fake]
            check_consistency._read = lambda path: (
                "EXTENDS TcUnit.FB_TestSuite\nTEST('a');\nTEST('b');")
            findings = check_inventory(PLC_ROOT, ACTIVE_PROFILE)
        finally:
            check_consistency._sources = original
            check_consistency._read = lambda path: path.read_text(
                encoding="utf-8-sig", errors="replace")
        self.assertTrue(any("no TcUnit runner" in f.message for f in findings))


class ParityTests(unittest.TestCase):
    """A chain carried in two languages is the same chain in both."""

    def test_the_shipped_renditions_agree(self):
        errors = [f for f in check_parity(PLC_ROOT, ACTIVE_PROFILE) if f.severity == "error"]
        self.assertEqual(errors, [], "\n".join(str(f) for f in errors))

    def test_st_chain_reads_labels_and_advance_targets(self):
        source = """CASE _step OF
    0:
        M_Advance(OnAdvance := 100);
    100:
        M_Advance(OnAdvance := 200, OnJump1 := 185);
ELSE
"""
        self.assertEqual(_st_chain(source), {0: {100}, 100: {200, 185}})

    @needs_private_home
    def test_parity_compares_the_real_ladder_against_its_real_twin(self):
        # Not a fixture: the point of the check is that it reads the artifacts.
        ladder = (PLC_ROOT / "Examples/PressDemo/Fraktal_Press_Demo/01_PneumaticPress"
                  / "Sequences/FB_LD_PressDemoAuto.TcPOU")
        twin = ladder.with_name("FB_PressDemoAuto.TcPOU")
        self.assertTrue(ladder.is_file() and twin.is_file())
        import xml.etree.ElementTree as ET

        from ld_dump import split_networks
        st = _st_chain(twin.read_text(encoding="utf-8-sig"))
        ld = _ld_chain(ladder.read_text(encoding="utf-8-sig"), split_networks, ET)
        self.assertEqual(sorted(st), sorted(ld))
        self.assertEqual(len(ld), 16)
        # A rung whose gate was `EQ(215, 0)` would simply be absent here - that
        # is exactly how two dead rungs passed every other gate.
        self.assertIn(215, ld)


class ChartParityTests(unittest.TestCase):
    """The SFC rendition, and what each step calls."""

    def _findings(self, change=lambda text: text):
        import tempfile
        from tools.check_consistency import _check_chart
        home = PLC_ROOT / "Starter/Fraktal_Starter/01_Cell/Sequences/Mode"
        with tempfile.TemporaryDirectory() as temporary:
            for name in ("FB_CellAuto.TcPOU", "FB_SFC_CellAuto.TcPOU"):
                text = (home / name).read_text(encoding="utf-8-sig")
                changed = change(text) if "SFC" in name else text
                (Path(temporary) / name).write_text(changed, encoding="utf-8")
            return [f.message for f in _check_chart(Path(temporary) / "FB_SFC_CellAuto.TcPOU")]

    def test_the_shipped_chart_agrees(self):
        self.assertEqual(self._findings(), [])

    def test_a_result_the_step_never_produces_is_an_error(self):
        # The press chart shipped this: a transition waiting for ADVANCE while
        # its step only ever returned JUMP1.
        found = self._findings(lambda text: text.replace(
            "_retVal := E_StepResult.ADVANCE;", "_retVal := E_StepResult.JUMP1;"))
        self.assertTrue(any("never produces" in message for message in found), found)

    def test_a_dropped_method_call_is_an_error(self):
        from tools.check_consistency import _call_findings
        found = _call_findings(Path("FB_LD_X.TcPOU"), "FB_X.TcPOU",
                               {150: {"M_Step", "M_PartStarted"}}, {150: {"M_Step"}})
        self.assertEqual([f.message for f in found],
                         ["step 150 calls M_PartStarted in FB_X.TcPOU but not here"])


class StepEffectTests(unittest.TestCase):
    """Same steps and same transitions is not yet the same chain.

    `FB_LD_PressDemoAuto` step 190 agreed on both and still dropped
    `_startLatched := FALSE`, which looped the machine after a two-hand abort.
    """

    def test_only_state_that_escapes_the_chain_is_compared(self):
        declaration = """FUNCTION_BLOCK FB_X EXTENDS FB_SequenceBase
VAR
    _scratch, _partProcessed : BOOL;
    _door : REFERENCE TO FB_CylinderCM;
    _startLatched : REFERENCE TO BOOL;
END_VAR]]"""
        self.assertEqual(_reference_roots(declaration),
                         {"_door", "_startLatched"})

    def test_step_writes_ignore_named_arguments_and_locals(self):
        source = """CASE _step OF
    190:
        M_Step(StepNo := 190, Awaits := _partSlide, Branch := 0);
        _scratch := M_TryIssue(Steppable := TRUE);
        IF _partSlide.Done THEN
            _door.Execute := FALSE;
            _startLatched := FALSE;
        END_IF
ELSE
"""
        roots = {"_door", "_startLatched", "_partSlide"}
        # `StepNo :=` and `Steppable :=` bind parameters; `_scratch` is a local.
        self.assertEqual(_st_step_writes(source, roots),
                         {190: {"_door.Execute", "_startLatched"}})

    @needs_private_home
    def test_the_dropped_effect_that_shipped_is_now_an_error(self):
        # Rebuild the exact regression: the ladder rung for step 190 without its
        # `_startLatched` reset coil, against the real ST twin.
        import xml.etree.ElementTree as ET

        from tools.check_consistency import _ld_step_writes
        from ld_dump import _value
        from ld_dump import split_networks

        ladder = (PLC_ROOT / "Examples/PressDemo/Fraktal_Press_Demo/01_PneumaticPress"
                  / "Sequences/FB_LD_PressDemoAuto.TcPOU")
        text = ladder.read_text(encoding="utf-8-sig")
        per_step, continuous = _ld_step_writes(text, split_networks, ET, _value)
        self.assertIn("_startLatched", per_step[190],
                      "the shipped rung must carry the abort's start-latch reset")
        # A plain coil drives its symbol every scan, so the ST twin's explicit
        # clears in other steps have no ladder counterpart to find and must not
        # be reported. `_outCmd` is written by exactly such a coil.
        self.assertIn("_outCmd", continuous)


class GeneratedTests(unittest.TestCase):
    def test_the_committed_pages_are_current(self):
        from tools.check_consistency import check_generated
        self.assertEqual([], check_generated(Path("."), "full"))
        self.assertEqual([], check_generated(Path("."), "public"))

    def test_a_function_block_without_availability_is_reported(self):
        from tools import module_catalog
        items = module_catalog.modules()
        availability = {"types": {i["name"]: {"tia": "no", "ab": "no"} for i in items[1:]}}
        availability["types"]["FB_NotInTheLibrary"] = {"tia": "yes", "ab": "maybe"}
        problems = module_catalog.problems(items, availability)
        self.assertIn(f"{items[0]['name']}: no brand availability in compatibility.json modules.types", problems)
        self.assertIn("FB_NotInTheLibrary: listed in compatibility.json modules.types but not a library function block", problems)
        self.assertIn("FB_NotInTheLibrary: bad ab status 'maybe'", problems)

    def test_a_library_version_that_the_starter_does_not_require_is_reported(self):
        from tools.check_consistency import _library_versions
        requires = {"Fraktal_Core": "0.0.0.0", "Fraktal_Modules": "0.0.0.0"}
        found = _library_versions({"components": {"starter-tc3": {"requires": requires}}})
        self.assertEqual(len(found), 2)
        self.assertIn("requires Fraktal_Core 0.0.0.0", found[0].message)

    def test_a_stale_catalog_is_an_error(self):
        from tools import check_consistency, module_catalog
        original = module_catalog.render
        module_catalog.render = lambda items, availability: original(items, availability) + "drift\n"
        try:
            findings = check_consistency.check_generated(Path("."), "full")
        finally:
            module_catalog.render = original
        self.assertTrue(any(f.check == "generated" and "module_catalog.py" in f.message for f in findings))


class ContractCoverageTests(unittest.TestCase):
    def test_every_contract_section_is_explained_by_a_guide(self):
        from tools.check_consistency import check_contract_coverage
        self.assertEqual([], [str(f) for f in check_contract_coverage(Path("."), "full")])
        self.assertEqual([], [str(f) for f in check_contract_coverage(Path("."), "public")])

    def test_anchors_match_the_github_slugger(self):
        from tools.check_consistency import _heading_slug
        self.assertEqual("write-surface-deliberately-narrow-14",
                         _heading_slug("Write surface (deliberately narrow, §14)"))
        self.assertEqual("tree--theming-client-behaviour",
                         _heading_slug("Tree & theming (client behaviour)"))
        self.assertEqual("access-levels-77--how-the-flutter-client-behaves",
                         _heading_slug("Access levels (§7.7) — how the Flutter client behaves"))
        self.assertEqual("curve-record-modules-st_curverecord",
                         _heading_slug("Curve record (Modules `ST_CurveRecord`)"))
        self.assertEqual("connect-the-generic-hmi",
                         _heading_slug("Connect the [generic HMI](HMI.md)"))

    def test_an_unlinked_section_and_a_broken_anchor_are_errors(self):
        import tempfile
        import tools.check_consistency as cc
        contract = cc.HMI_CONTRACT.resolve().as_posix()
        with tempfile.TemporaryDirectory() as guides:
            Path(guides, "ONE.md").write_text(
                f"See [discovery]({contract}#discovery) and [gone]({contract}#no-such-section)"
                " and [missing](NOT_A_FILE.md).\n", encoding="utf-8")
            original = cc.HMI_GUIDES
            cc.HMI_GUIDES = Path(guides)
            try:
                findings = cc.check_contract_coverage(Path("."), "full")
            finally:
                cc.HMI_GUIDES = original
        messages = [f.where + " " + f.message for f in findings]
        self.assertTrue(all(f.severity == "error" for f in findings))
        self.assertTrue(any("no-such-section" in m and "no such heading" in m for m in messages))
        self.assertTrue(any("NOT_A_FILE.md" in m and "not a file" in m for m in messages))
        self.assertTrue(any(m.endswith("links this section; explain the task it serves in the guide that owns it")
                            and "#sequence-flow-chart-313" in m for m in messages))
        self.assertFalse(any("#discovery " in m for m in messages))
        self.assertFalse(any("#known-deferred-tracked" in m for m in messages))

    def test_station_guide_links_are_checked_but_do_not_count_as_coverage(self):
        import tempfile
        import tools.check_consistency as cc
        contract = cc.HMI_CONTRACT.resolve().as_posix()
        with tempfile.TemporaryDirectory() as station, tempfile.TemporaryDirectory() as hmi:
            Path(station, "SEQUENCES.md").write_text(
                f"[flow chart]({contract}#sequence-flow-chart-313) and [gone]({contract}#gone).\n",
                encoding="utf-8")
            originals = cc.LINKED_GUIDES, cc.HMI_GUIDES
            cc.LINKED_GUIDES, cc.HMI_GUIDES = (Path(station),), Path(hmi)
            try:
                findings = cc.check_contract_coverage(Path("."), "full")
            finally:
                cc.LINKED_GUIDES, cc.HMI_GUIDES = originals
        messages = [f.where + " " + f.message for f in findings]
        self.assertTrue(any("SEQUENCES.md" in m and "#gone" in m for m in messages))
        # linked only from a station guide: still reported as not covered by the HMI manual
        self.assertTrue(any("#sequence-flow-chart-313 no guide" in m for m in messages))


class DocLinkTests(unittest.TestCase):
    def findings(self, files):
        import tempfile
        from tools.check_consistency import check_doclinks
        with tempfile.TemporaryDirectory() as top:
            for name, text in files.items():
                path = Path(top, name)
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(text, encoding="utf-8")
            return [f.message for f in check_doclinks(Path("."), "full", Path(top))]

    def test_the_live_documents_are_clean(self):
        from tools.check_consistency import check_doclinks
        self.assertEqual([], [str(f) for f in check_doclinks(Path("."), ACTIVE_PROFILE)])

    def test_dead_links_and_references_are_errors(self):
        self.assertEqual(2, len(self.findings({
            "README.md": "[a](gone.md) [b](docs/ok.md#x) `[c](code.md)` [d](https://x.y)\n",
            "docs/ok.md": "[up](../README.md)\n",
            "docs/Evidence/old.md": "[a](gone.md)\n",
            "a.steps.yaml": '"evidence_reference": "Specification/gone.md"\n'})))


class StatusTests(unittest.TestCase):
    def findings(self, text, version="1.0.0"):
        import json
        import tempfile
        from tools.check_consistency import STATUS_BRANDS, check_status
        data = {"components": {key: {"version": version} for key in STATUS_BRANDS}}
        with tempfile.TemporaryDirectory() as top:
            Path(top, "Specification").mkdir()
            Path(top, "Specification/compatibility.json").write_text(json.dumps(data))
            Path(top, "README.md").write_text(text)
            return check_status(Path("."), "full", Path(top))

    def test_the_live_pages_are_clean(self):
        from tools.check_consistency import check_status
        self.assertEqual([], [str(f) for f in check_status(Path("."), ACTIVE_PROFILE)])

    def test_a_released_brand_is_never_called_unreleased(self):
        claim = "The Allen-Bradley starter is not yet\nreleased.\n"
        self.assertEqual(1, len(self.findings(claim)))
        self.assertEqual([], self.findings(claim, version=None))
        self.assertEqual([], self.findings("Siemens works.\n\nThe plugin is not yet released.\n"))


class CommandLineTests(unittest.TestCase):
    '''The invocation CI uses, which no test covered.

    `checks` is a nargs="*" positional. Give argparse a `choices=` alongside
    that and Python <= 3.12 validates the empty DEFAULT against choices, so the
    documented no-argument form ("run everything") dies with
    `invalid choice: '[]'` and exit 2 - a broken CLI, not a failing gate.
    Python 3.13 stopped doing it, so on a newer interpreter the bug is
    invisible. It survived because every caller either named all three checks
    explicitly or ran a new enough Python; the first hosted job to run the bare
    form found it immediately.

    These call the parser in-process rather than shelling out, so they assert
    the behaviour on whatever interpreter is running the suite.
    '''

    def _parse(self, argv):
        import tools.check_consistency as cc
        return cc.build_parser().parse_args(argv)

    def test_no_arguments_selects_every_check(self):
        self.assertEqual(self._parse([]).checks, [])

    def test_named_checks_are_kept(self):
        self.assertEqual(self._parse(["parity"]).checks, ["parity"])

    def test_an_unknown_check_is_still_rejected(self):
        import tools.check_consistency as cc
        with self.assertRaises(SystemExit) as raised:
            cc.main(["check_consistency.py", "bogus"])
        self.assertEqual(raised.exception.code, 2)




@needs_private_home
class AbLocalizationTests(unittest.TestCase):
    """The AB station's operator text, which this gate used not to see at all.

    `_sources` walks `.Tc*` objects, so the check covered TwinCAT and reported
    a clean run while 95 of the AB press's 96 keys resolved to nothing - the
    HMI rendered `project.module.press` at the operator, and the gate said
    fine.
    """

    def test_the_declaration_is_the_source_of_the_key_set(self):
        keys = _ab_localization_keys()
        self.assertIn('project.module.press', keys)
        # Fieldbus identity never reaches the manifest - the gateway projects
        # it - so a gate reading only the manifest would miss every channel.
        self.assertIn('project.io.door_closed', keys)
        # A registered reason (Core §8.8) carries TC3's std.reason keys.
        self.assertIn('std.reason.10101.action', keys)
        self.assertTrue(all(k.startswith(('project.', 'std.')) for k in keys))

    def test_every_key_the_ab_press_publishes_resolves_today(self):
        findings, _ = check_localization(PLC_ROOT)
        unresolved = [f for f in findings if 'fraktal_ab' in f.where]
        self.assertEqual([str(f) for f in unresolved], [])

    def test_a_projects_own_text_file_resolves_only_its_english_project_keys(self):
        import tempfile
        import tools.check_consistency as cc
        with tempfile.TemporaryDirectory() as folder:
            texts = Path(folder) / "Demo" / "texts"
            texts.mkdir(parents=True)
            (texts / "demo.csv").write_text(
                "schemaVersion,scope,locale,key,value\n"
                "1,project,en,project.demo.known,Known\n"
                "1,project,en,project.demo.empty,\n"
                "1,project,de,project.demo.german,Nur deutsch\n", encoding="utf-8")
            self.assertEqual(cc._project_csv_keys(Path(folder)), {"project.demo.known"})

    def test_an_unresolved_ab_key_is_reported(self):
        import tools.check_consistency as cc
        original = cc._ab_localization_keys
        cc._ab_localization_keys = lambda: {'project.io.nowhere_at_all'}
        try:
            findings, _ = cc.check_localization(PLC_ROOT)
        finally:
            cc._ab_localization_keys = original
        self.assertTrue(
            any('nowhere_at_all' in f.message for f in findings))

    def test_keys_published_outside_the_manifest_rows_are_collected(self):
        """The type, model, flag and decision keys reach the HMI from the
        declaration; the press resolved them only because TC3 had catalogued
        them, so a new station shipped them raw with the gate green."""
        keys = _ab_localization_keys()
        for key in ('project.moduleType.pneumaticPress', 'std.moduleType.cylinder',
                    'project.model.m100', 'project.state.pressAtLoadPosition',
                    'project.decision.pressNotReached', 'project.decision.scrapPart'):
            self.assertIn(key, keys)


@needs_private_home
class AbStationSelectionTests(unittest.TestCase):
    """FRAKTAL_AB_DECLARATION selects whose KEYS are checked - a new station's,
    before it ships - and never the binding's read surface."""

    TEMPLATE = 'fraktal_ab_station_template'

    def test_the_selected_station_is_the_key_source(self):
        import os
        from unittest import mock

        import tools.check_consistency as cc
        with mock.patch.dict(os.environ, {'FRAKTAL_AB_DECLARATION': self.TEMPLATE}):
            keys = cc._ab_localization_keys()
            source = cc._ab_station_source()
        self.assertEqual(source, f'{self.TEMPLATE}.py')
        self.assertIn('project.module.cell', keys)
        self.assertNotIn('project.module.press', keys)
        for key in ('project.moduleType.cell', 'project.model.cellC1',
                    'project.state.cellAtLoadPosition'):
            self.assertIn(key, keys)

    def test_the_read_surface_stays_on_the_reference_station(self):
        """In a fresh interpreter, because the projection binds its station at
        import: in this one it may already be the press, proving nothing."""
        import os
        import subprocess
        import sys

        env = dict(os.environ, FRAKTAL_AB_DECLARATION=self.TEMPLATE)
        done = subprocess.run(
            [sys.executable, '-B', '-c',
             "import tools.check_consistency as cc;"
             "print(sorted(k for k in cc._ab_projection()['values']"
             " if k.endswith('/Status/Name'))[0])"],
            env=env, capture_output=True, text=True, timeout=300)
        self.assertEqual(done.returncode, 0, done.stderr)
        self.assertEqual(done.stdout.strip(), 'Press/AirPressureMonitor/Status/Name')


class ReadSurfaceTests(unittest.TestCase):
    """The mapper's read surface against what the AB projection publishes.

    The gate's first cut resolved the mapper position-blind, so every read
    through a rebound `prefix` was attributed to the last binding in the file;
    and it took `--root`, which points at the TwinCAT tree, so it found no
    mapper and reported a clean run while comparing nothing. Both are pinned
    here, because both passed review.
    """

    def test_a_prefix_resolves_to_the_binding_above_it_not_the_last_one(self):
        source = """
          final prefix = _indexedPrefix(values, '$base/Catalog', i);
          final a = _integer(values['$prefix/Label']);
          final prefix = _indexedPrefix(values, '$base/ModePolicy', i);
          final b = _integer(values['$prefix/Shield']);
        """
        modules, _, unresolved = _mapper_surface(source)
        self.assertEqual(unresolved, [])
        self.assertIn("Catalog[*]/Label", modules)
        self.assertIn("ModePolicy[*]/Shield", modules)

    def test_an_array_element_read_is_part_of_the_surface(self):
        modules, _, _ = _mapper_surface(
            "if (_arrayElement(values, '$base/SupportedModesPublished', i))")
        self.assertIn("SupportedModesPublished[*]", modules)

    def test_a_discovery_scan_is_part_of_the_surface(self):
        modules, _, _ = _mapper_surface("if (key.endsWith('/Status/Name'))")
        self.assertIn("Status/Name", modules)

    def test_an_unresolvable_read_is_reported_not_dropped(self):
        modules, _, unresolved = _mapper_surface(
            "final x = _integer(values['$mystery/Thing']);")
        self.assertEqual(modules, set())
        self.assertEqual(unresolved, ["$mystery/Thing"])

    def test_optional_config_read_is_resolved_to_its_manifest_authority(self):
        modules, _, unresolved = _mapper_surface("""
            for (final field in configByModulePath[path] ?? const <CfgField>[])
              // Published capability, with a manifest fallback.
              if (values['$base/${field.name}'] case final Object measured
                  when field.readable && field.accepts('$measured'))
                field.withValue('$measured')
              else field,
        """)
        self.assertEqual(unresolved, [])
        self.assertEqual(modules, {
            'HmiResponse/ConfigPage/Entries[*]/Scope',
            'HmiResponse/ConfigPage/Entries[*]/Item',
            'HmiResponse/ConfigPage/Entries[*]/ValueText',
        })

    def test_arbitrary_dynamic_field_read_remains_unresolved(self):
        for source in (
            "values['$base/${field.name}']",
            """for (final field in arbitrary[path] ?? const <CfgField>[])
                 if (values['$base/${field.name}'] case final Object measured
                     when field.readable) field.withValue('$measured')""",
        ):
            modules, _, unresolved = _mapper_surface(source)
            self.assertEqual(modules, set())
            self.assertEqual(unresolved, ['${field.name}'])

    def test_the_fieldbus_root_is_kept_apart_from_module_suffixes(self):
        source = """
          final prefix = _indexedPrefix(values, '$topology/Nodes', i);
          final n = _string(values['$prefix/Name']);
        """
        modules, topology, _ = _mapper_surface(source)
        self.assertEqual(modules, set())
        self.assertIn("Nodes[*]/Name", topology)

    def test_an_absent_entry_covers_its_children_and_its_elements(self):
        self.assertIsNotNone(_absent_reason("Nameplate"))
        self.assertIsNotNone(_absent_reason("Nameplate/Manufacturer"))
        self.assertIsNotNone(_absent_reason("Safety/Devices[*]/Name"))
        self.assertIsNone(_absent_reason("GoodCount"))

    @needs_private_home
    def test_a_dropped_publication_is_caught_by_name(self):
        import tools.check_consistency as cc
        published = cc._ab_published()
        original = cc._ab_published
        cc._ab_published = lambda: published - {"SupportedModesPublished[*]"}
        try:
            findings = cc.check_read_surface(Path("."))
        finally:
            cc._ab_published = original
        self.assertEqual(len(findings), 1)
        self.assertIn("SupportedModesPublished", findings[0].message)

    @needs_private_home
    def test_background_login_flag_is_consumed_by_repository(self):
        import tools.check_consistency as cc
        published = cc._ab_published()
        original = cc._ab_published
        cc._ab_published = lambda: published - {"Access/LoginBusy"}
        try:
            findings = cc.check_read_surface(Path("."))
        finally:
            cc._ab_published = original
        self.assertEqual(len(findings), 1)
        self.assertIn("Access/LoginBusy", findings[0].message)

    @needs_private_home
    def test_a_host_publication_the_projection_dropped_is_stale(self):
        """AB_PUBLISHED_FOR_HOSTS excuses an unread path only while it is
        published; dropped, the excuse is reported, not kept."""
        import tools.check_consistency as cc
        published = cc._ab_published()
        original = cc._ab_published
        cc._ab_published = lambda: published - {"Oee/IdleMs"}
        try:
            findings = cc.check_read_surface(Path("."))
        finally:
            cc._ab_published = original
        self.assertEqual(len(findings), 1)
        self.assertIn("AB_PUBLISHED_FOR_HOSTS declares 'Oee/IdleMs'", findings[0].message)

    def test_an_unbuildable_projection_is_a_finding_not_a_clean_run(self):
        import tools.check_consistency as cc

        def boom():
            raise ImportError("no fixture")

        original = cc._ab_published
        cc._ab_published = boom
        try:
            findings = cc.check_read_surface(Path("."))
        finally:
            cc._ab_published = original
        self.assertTrue(findings)
        self.assertIn("nothing was compared", findings[0].message)

    @needs_private_home
    def test_a_fieldbus_absence_is_judged_against_the_fieldbus_surface(self):
        """A 'Topology/...' entry is read through the fieldbus root, so the
        staleness check must look there too - and a publication there makes
        the declaration stale like any other."""
        import tools.check_consistency as cc
        self.assertIn("Topology/Nodes[*]/Channels[*]/UnitCode", cc.AB_ABSENT)
        self.assertEqual([f for f in cc.check_read_surface(Path("."))
                          if "UnitCode" in f.message], [])
        topology = cc._ab_topology()
        original = cc._ab_topology
        cc._ab_topology = lambda: topology | {"Nodes[*]/Channels[*]/UnitCode"}
        try:
            findings = cc.check_read_surface(Path("."))
        finally:
            cc._ab_topology = original
        self.assertEqual(len(findings), 1)
        self.assertIn("the reason is stale", findings[0].message)

    @needs_private_home
    def test_the_tree_agrees_today(self):
        self.assertEqual([str(f) for f in check_read_surface(Path("."))], [])


class FindingTests(unittest.TestCase):
    def test_severity_is_visible_at_a_glance(self):
        self.assertTrue(str(Finding("x", "error", "f", "m")).startswith("ERROR"))
        self.assertTrue(str(Finding("x", "warning", "f", "m")).startswith("warn"))


class ProfileTests(unittest.TestCase):
    """The public profile skips by name and says so; full requires its inputs."""

    def test_public_profile_skips_the_read_surface(self):
        self.assertEqual(check_read_surface(PLC_ROOT, "public"), [])

    def test_public_profile_does_not_grade_ci_counts(self):
        import tools.check_consistency as cc
        calls = []
        original = cc._check_ci_counts
        cc._check_ci_counts = lambda *args: calls.append(args) or []
        try:
            check_inventory(PLC_ROOT, "public")
            self.assertEqual(calls, [])
            check_inventory(PLC_ROOT, "full")
            self.assertTrue(calls, "the full profile grades the ci.yml counts")
        finally:
            cc._check_ci_counts = original

    def _localization_without_ab(self, profile):
        import tools.check_consistency as cc
        original = cc.AB_TOOLS
        cc.AB_TOOLS = Path("no/such/allen-bradley/tools")
        try:
            findings, _ = check_localization(PLC_ROOT, profile)
        finally:
            cc.AB_TOOLS = original
        return [f for f in findings if "station declaration is missing" in f.message]

    def test_full_profile_requires_the_ab_station(self):
        missing = self._localization_without_ab("full")
        self.assertEqual([f.severity for f in missing], ["error"])

    def test_public_profile_does_not_require_the_ab_station(self):
        self.assertEqual(self._localization_without_ab("public"), [])

    def test_cli_announces_every_public_skip(self):
        import contextlib
        import io
        import tools.check_consistency as cc
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            cc.main(["check_consistency.py", "inventory", "readsurface", "--profile", "public"])
        text = out.getvalue()
        self.assertIn("skip  [inventory] public profile", text)
        self.assertIn("skip  [readsurface] public profile", text)
        self.assertIn("(profile: public)", text)

    def test_the_environment_sets_the_default_and_unknown_profiles_are_rejected(self):
        import contextlib
        import io
        import tools.check_consistency as cc
        saved = os.environ.get("FRAKTAL_CHECK_PROFILE")
        try:
            os.environ.pop("FRAKTAL_CHECK_PROFILE", None)
            self.assertEqual(cc.build_parser().parse_args([]).profile, "full")
            os.environ["FRAKTAL_CHECK_PROFILE"] = "public"
            self.assertEqual(cc.build_parser().parse_args([]).profile, "public")
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                cc.build_parser().parse_args(["--profile", "partial"])
            os.environ["FRAKTAL_CHECK_PROFILE"] = "partial"
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                cc.main(["check_consistency.py", "inventory"])
        finally:
            if saved is None:
                os.environ.pop("FRAKTAL_CHECK_PROFILE", None)
            else:
                os.environ["FRAKTAL_CHECK_PROFILE"] = saved


if __name__ == "__main__":
    unittest.main()
