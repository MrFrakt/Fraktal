import tempfile
import unittest

_NL = chr(10)
from pathlib import Path

from plc_lint import (
    _test_hygiene,
    _parse_dart_enum,
    _parse_plc_enum,
    iter_sources,
    lint_file,
    lint_repository,
)


def _pou(name: str, declaration: str, body: str = "", methods: str = "") -> str:
    return f'''<?xml version="1.0" encoding="utf-8"?>
<TcPlcObject><POU Name="{name}" Id="{{00000000-0000-0000-0000-{name[-1:].encode().hex():0>12}}}">
<Declaration><![CDATA[{declaration}]]></Declaration>
<Implementation><ST><![CDATA[{body}]]></ST></Implementation>
{methods}</POU></TcPlcObject>'''


def _method(name: str, code: str) -> str:
    return f'''<Method Name="{name}" Id="{{10000000-0000-0000-0000-{name[-1:].encode().hex():0>12}}}">
<Declaration><![CDATA[METHOD PROTECTED {name} : DINT]]></Declaration>
<Implementation><ST><![CDATA[{code}]]></ST></Implementation></Method>'''


def _sim_hook(name: str, guarded: bool) -> str:
    body = ("{IF defined (SIM_HOOKS)}\n_force := NOT Ok;\n{END_IF}"
            if guarded else "_force := NOT Ok;")
    return f'''<Method Name="{name}" Id="{{20000000-0000-0000-0000-000000000001}}">
<Declaration><![CDATA[METHOD {name} : BOOL
VAR_INPUT
    Ok : BOOL;
END_VAR]]></Declaration>
<Implementation><ST><![CDATA[{body}]]></ST></Implementation></Method>'''


def _contract(extra: str = "") -> str:
    return f'''VAR_INPUT
    ParCfg : ST_TestParCfg;
    ParCmd : DINT;
END_VAR
VAR_OUTPUT
    OutCmd : DINT;
    OutImm : DINT;
END_VAR
{extra}'''


class PlcLintConformanceTests(unittest.TestCase):
    def _root(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        return Path(temp.name)

    def _write(self, root: Path, relative: str, text: str) -> Path:
        path = root / relative
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def _rules(self, root: Path):
        return {finding.rule for finding in lint_repository([root])}

    def _file_rules(self, path: Path):
        """Per-file rules. lint_repository carries only the cross-file ones
        (those that resolve an EXTENDS chain or a manifest), so a rule that
        is decidable from a single file has to be asked for directly."""
        return {finding.rule for finding in lint_file(path)}

    def test_d1_contract_and_schema_negative_fixtures(self):
        root = self._root()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase",
            "Cyclic();"))
        self._write(root, "Framework/ST_BadParCfg.TcDUT", '''<TcPlcObject>
<DUT Name="ST_BadParCfg"><Declaration><![CDATA[TYPE ST_BadParCfg : STRUCT
Speed : LREAL; SchemaVersion : UINT; END_STRUCT END_TYPE]]></Declaration></DUT>
</TcPlcObject>''')
        self.assertIn("D1", self._rules(root))

    def test_h1_hook_and_body_negative_fixtures(self):
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic(); OutCmd := 1;",
            _method("OnInit", "OnInit := 0;")))
        self.assertIn("H1", self._rules(root))

    def test_h1_covers_the_reset_hooks(self):
        root = self._root()
        for base, hook in (("FB_UnitBase", "OnOperatorReset"),
                           ("FB_SequenceBase", "OnChainReset")):
            self._write(root, f"Framework/{base}.TcPOU", _pou(
                base, f"FUNCTION_BLOCK ABSTRACT {base}\n", "",
                _method(hook, "")))
            self._write(root, f"Framework/FB_Bad{hook}.TcPOU", _pou(
                f"FB_Bad{hook}", f"FUNCTION_BLOCK FB_Bad{hook} EXTENDS {base}\n"
                + _contract(), "Cyclic();", _method(hook, "x := 0;")))
        hits = [f for f in lint_repository([root]) if f.rule == "H1" and "SUPER^" in f.message]
        self.assertEqual(len(hits), 2)

    def test_n3_section_order(self):
        root = self._root()
        good = "FUNCTION_BLOCK FB_Good\nVAR_INPUT\n a : INT;\nEND_VAR\nVAR\n b : INT;\nEND_VAR\nVAR CONSTANT\n C : INT := 1;\nEND_VAR"
        path = self._write(root, "Framework/FB_Good.TcPOU", _pou("FB_Good", good, ";", ""))
        self.assertNotIn("N3", self._file_rules(path))
        bad = "FUNCTION_BLOCK FB_Late\nVAR\n b : INT;\nEND_VAR\nVAR_OUTPUT\n a : INT;\nEND_VAR"
        path = self._write(root, "Framework/FB_Late.TcPOU", _pou("FB_Late", bad, ";", ""))
        self.assertIn("N3", self._file_rules(path))

    def test_c5_case_requires_else(self):
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Check", "CASE OutCmd OF 0: OutCmd := 1; END_CASE")))
        self.assertIn("C5", self._rules(root))

    def test_c2_rejects_reserved_enum_member(self):
        for keyword in ("TIME", "CLASS", "ANY"):
            root = self._root()
            path = self._write(root, "Framework/E_Bad.TcDUT", f'''<TcPlcObject>
<DUT Name="E_Bad"><Declaration><![CDATA[{{attribute 'qualified_only'}}
TYPE E_Bad : (READY := 0, {keyword} := 1) DINT; END_TYPE
]]></Declaration></DUT></TcPlcObject>''')
            with self.subTest(keyword=keyword):
                self.assertIn("C2", {finding.rule for finding in lint_file(path)})

    def test_c2_rejects_iec_standard_function_names_as_identifiers(self):
        # A METHOD input named `Sub` parsed as the subtraction operator and
        # produced ~40 cascading syntax errors on innocent lines. The word list
        # had been inconsistent: MOD/MAX/MIN were present, ADD/SUB/DIV were not.
        # Variable identifiers only — a qualified enum member does not collide
        # (E_CylinderPosition.MID compiles), so RESERVED_FUNCTIONS is not applied
        # to enum members.
        for keyword in ("Sub", "Add", "Len", "Sel", "Insert", "From"):
            root = self._root()
            path = self._write(root, "Framework/FB_Bad.TcPOU", _pou(
                "FB_Bad", "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase",
                "Cyclic();",
                f'''<Method Name="M_Take" Id="{{10000000-0000-0000-0000-00000000000e}}">
<Declaration><![CDATA[METHOD M_Take : DINT
VAR_INPUT
    {keyword} : REFERENCE TO FB_SequenceBase;
END_VAR]]></Declaration>
<Implementation><ST><![CDATA[;]]></ST></Implementation></Method>'''))
            with self.subTest(keyword=keyword):
                self.assertIn("C2", {f.rule for f in lint_file(path)})

    def test_c2_allows_a_function_name_as_a_qualified_enum_member(self):
        # E_CylinderPosition.MID is real, shipped and compiles: qualification
        # keeps it clear of the MID() string function.
        root = self._root()
        path = self._write(root, "Framework/E_Pos.TcDUT", '''<TcPlcObject>
<DUT Name="E_Pos"><Declaration><![CDATA[{attribute 'qualified_only'}
TYPE E_Pos : (LOW := 0, MID := 1, HIGH := 2) DINT; END_TYPE
]]></Declaration></DUT></TcPlcObject>''')
        self.assertNotIn("C2", {f.rule for f in lint_file(path)})

    def test_c6_rejects_string_case_labels(self):
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Check",
                    "CASE TextValue OF\n'0': OutCmd := 1;\nELSE OutCmd := 0;\nEND_CASE")))
        self.assertIn("C6", self._rules(root))

    def test_c7_rejects_null_call_guarded_by_the_same_condition(self):
        # The real defect from FB_AsciiDeviceCM.SendRequest: without
        # short-circuit evaluation _chan.State() is called when _chan is 0.
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Send",
                    "IF _chan = 0 OR (_chan.State() <> 1) THEN\nRETURN;\nEND_IF")))
        self.assertIn("C7", self._rules(root))

    def test_c7_rejects_one_based_index_guarded_by_the_same_condition(self):
        # The real defect from FB_LocalRecipeProvider.Load: _size[0] is read on
        # the ordinary not-found path.
        root = self._root()
        declaration = ("FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n"
                       "VAR\n_size : ARRAY[1..16] OF UDINT;\nEND_VAR\n" + _contract())
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Load",
                    "IF (hit = 0) OR (_size[hit] <> Size) THEN\nRETURN;\nEND_IF")))
        self.assertIn("C7", self._rules(root))

    def test_c7_accepts_the_split_guard(self):
        # The shipped fix: sentinel test in its own statement.
        root = self._root()
        declaration = ("FUNCTION_BLOCK FB_Good EXTENDS FB_ControlModuleBase\n"
                       "VAR\n_size : ARRAY[1..16] OF UDINT;\nEND_VAR\n" + _contract())
        self._write(root, "Framework/FB_Good.TcPOU", _pou(
            "FB_Good", declaration, "Cyclic();",
            _method("M_Load",
                    "IF hit = 0 THEN\nRETURN;\nEND_IF\n"
                    "IF _size[hit] <> Size THEN\nRETURN;\nEND_IF")))
        self.assertNotIn("C7", self._rules(root))

    def _guard_case(self, condition):
        root = self._root()
        declaration = ("FUNCTION_BLOCK FB_Case EXTENDS FB_ControlModuleBase\n"
                       "VAR\n_size : ARRAY[0..15] OF UDINT;\nEND_VAR\n" + _contract())
        self._write(root, "Framework/FB_Case.TcPOU", _pou(
            "FB_Case", declaration, "Cyclic();",
            _method("M_Load", f"IF {condition} THEN\nRETURN;\nEND_IF")))
        return self._rules(root)

    def test_c7_rejects_bounds_and_reference_guards_in_one_condition(self):
        self.assertIn("C7", self._guard_case("(hit <= 15) AND (_size[hit] = 0)"))
        self.assertIn("C7", self._guard_case("(hit >= 1) AND (_size[hit] = 2)"))
        self.assertIn("C7", self._guard_case("__ISVALIDREF(r) AND r.Ok"))
        self.assertIn("C7", self._guard_case("(hit > 15) OR (_size[hit] = 0)"))
        self.assertIn("C7", self._guard_case("(15 >= hit) AND (_size[hit] = 0)".replace("15", "LAST")))
        self.assertIn("C7", self._guard_case("(hit > 16) OR (_size[hit - 1] = 0)"))
        self.assertIn("C7", self._guard_case("__ISVALIDREF(a.r) AND a.r.Ok"))
        # one AND_THEN elsewhere orders nothing here
        self.assertIn("C7", self._guard_case("(hit <= 15) AND (_size[hit] = 2) AND_THEN ready"))

    def test_c7_accepts_ordered_evaluation(self):
        self.assertNotIn("C7", self._guard_case("(hit <= 15) AND_THEN (_size[hit] = 2)"))
        self.assertNotIn("C7", self._guard_case("__ISVALIDREF(r) AND_THEN r.Ok"))
        self.assertNotIn("C7", self._guard_case(
            "(hit < 0) OR_ELSE (hit > 15) OR_ELSE (_size[hit] = 0) OR_ELSE (hit > used)"))

    def test_c10_rejects_a_hidden_persistent_variable(self):
        declaration = ("FUNCTION_BLOCK FB_Bad\nVAR PERSISTENT\n"
                       "{attribute 'hide'}\n_users : INT;\nEND_VAR\n")
        root = self._root()
        path = root / "FB_Bad.TcPOU"
        path.write_text(_pou("FB_Bad", declaration, ""), encoding="utf-8")
        self.assertIn("C10", self._file_rules(path))

    def test_p3_rejects_a_stale_pin_and_a_missing_core_reference(self):
        root = self._root()
        reference = ('<PlaceholderReference Include="Fraktal_Core"><DefaultResolution>'
                     'Fraktal_Core, {} (fraktal-automation)</DefaultResolution>'
                     '</PlaceholderReference>')
        core = self._write(root, "Fraktal_Core.plcproj",
                           "<Project><ProjectVersion>1.2.0.0</ProjectVersion></Project>")
        consumer = self._write(root, "App.plcproj", reference.format("1.1.0.0"))
        self.assertIn("P3", self._rules(root))
        self._write(root, "App.plcproj", reference.format("1.2.0.0"))
        self.assertNotIn("P3", self._rules(root))
        self._write(root, "Fraktal_Modules.plcproj", "<Project/>")
        self.assertIn("P3", self._rules(root))

    def test_d3_rejects_conditionally_published_state(self):
        root = self._root()
        for body, expected in (
                ("IF x THEN\nOutImm.A := _M_State(Idx := 1, Key := 'k', Ok := TRUE);\nEND_IF", True),
                ("if x then\nOutImm.A := _M_State(Idx := 1, Key := 'k', Ok := TRUE);\nend_if", True),
                ("IF x THEN\nRETURN;\nEND_IF\nOutImm.A := _M_State(Idx := 1, Key := 'k', Ok := x);", True),
                ("IF x THEN\ny := 1;\nEND_IF\nOutImm.A := _M_State(Idx := 1, Key := 'if', Ok := x);", False)):
            path = root / "FB_Case.TcPOU"
            path.write_text(_pou("FB_Case", "FUNCTION_BLOCK FB_Case", body), encoding="utf-8")
            self.assertEqual("D3" in self._file_rules(path), expected, body)

    def test_d4_keeps_publication_markers_at_the_instance(self):
        on, off = ("{attribute 'OPC.UA.DA' := '%s'}\n" % v for v in "10")
        same_on, same_off = on.replace("\n", " "), off.replace("\n", " ")
        for kind, expected in (
                (f"PROGRAM MAIN\nVAR\n{on}    Press : FB_Press;\nEND_VAR", False),
                (f"PROGRAM MAIN\n{on}VAR\n    Press : FB_Press;\nEND_VAR", True),
                (f"PROGRAM MAIN\nVAR\n    {same_on}Press : FB_Press;\nEND_VAR", False),
                (f"FUNCTION_BLOCK FB_X\nVAR\n    {same_on}Child : FB_Y;\nEND_VAR", True),
                (f"FUNCTION_BLOCK FB_X\nVAR\n    {same_on}{same_off}Child : FB_Y;\nEND_VAR", True),
                (f"FUNCTION_BLOCK FB_X\nVAR\n    {same_off}_p : POINTER TO BYTE;\nEND_VAR", False),
                (f"{on}FUNCTION_BLOCK FB_X\nVAR\nEND_VAR", True),
                (f"FUNCTION_BLOCK FB_X\nVAR\n{on}    Child : FB_Y;\nEND_VAR", True),
                (f"FUNCTION_BLOCK FB_X\nVAR\n{off}    _p : POINTER TO BYTE;\nEND_VAR", False),
                (f"FUNCTION_BLOCK FB_X\nVAR\n{off}{{attribute 'hide'}}\n    _i : I_Module;\nEND_VAR", False),
                ("FUNCTION_BLOCK FB_X\nVAR\n    _p : POINTER TO BYTE;\nEND_VAR", True),
                ("FUNCTION_BLOCK FB_X\nVAR\n    _i : ARRAY[1..4] OF I_Module;\nEND_VAR", True),
                ("FUNCTION_BLOCK FB_X\nVAR\n    _r : REFERENCE TO ST_A; // REFERENCE\nEND_VAR", True),
                ("FUNCTION F_X : DWORD\nVAR_INPUT\n    p : POINTER TO BYTE;\nEND_VAR", False)):
            path = self._root() / "FB_X.TcPOU"
            path.write_text(_pou("FB_X", kind, ""), encoding="utf-8")
            self.assertEqual("D4" in self._file_rules(path), expected, kind)
        gvl = "<TcPlcObject><GVL Name=\"GVL_X\"><Declaration><![CDATA[{}]]></Declaration></GVL></TcPlcObject>"
        for body, expected in (
                (f"VAR_GLOBAL\n{on}    Topology : ST_FieldbusTopology;\nEND_VAR", False),
                ("VAR_GLOBAL\n    Topology : ST_FieldbusTopology;\nEND_VAR", True),
                (f"{on}VAR_GLOBAL\n    A : INT;\nEND_VAR", True)):
            path = self._root() / "GVL_X.TcGVL"
            path.write_text(gvl.format(body), encoding="utf-8")
            self.assertEqual("D4" in self._file_rules(path), expected, body)

    def _shipped(self, name: str) -> Path:
        found = [p for p in iter_sources([Path(__file__).resolve().parents[1]])
                 if p.name == name]
        if not found:
            self.skipTest(f"{name} is not in this edition")
        return found[0]

    def test_s2_rejects_chart_settings_that_stall(self):
        text = self._shipped("FB_SFC_CellAuto.TcPOU").read_text(encoding="utf-8-sig")
        main, entry = ("700a583f-b4d4-43e4-8c14-629c7cd3bec8",
                       "a6b08bd8-b696-47e3-9cbf-7408b61c9ff8")
        used = '"AttributeId">{' + main
        self.assertIn(used, text)
        root = self._root()
        for label, changed in (
                ("shipped", text),
                ("entry action", text.replace(used, '"AttributeId">{' + entry)),
                ("renamed action", text.replace('Action Name="A100_Push"', 'Action Name="A100_Go"')),
                ("defaults", text.replace('<v n="UseDefaults">false', '<v n="UseDefaults">true'))):
            path = self._write(root, "FB_SFC_CellAuto.TcPOU", changed)
            self.assertEqual("S2" in self._file_rules(path), label != "shipped", label)

    def test_s3_rejects_dropping_a_running_child(self):
        root = self._root()
        head = "FUNCTION_BLOCK FB_Chain EXTENDS FB_SequenceBase"
        for body, expected in (
                ("IF _door.Done THEN\n_door.Execute := FALSE;\nEND_IF", False),
                ("IF a THEN\nx := 1;\nELSIF _door.Error THEN\n_door.Execute := FALSE;\nEND_IF", False),
                ("IF _door.Done AND (NOT held OR late) THEN\n_door.Execute := FALSE;\nEND_IF", False),
                ("IF _door.Done OR _door.Error THEN\n_door.Execute := FALSE;\nEND_IF", False),
                ("IF _door.Done OR late THEN\n_door.Execute := FALSE;\nEND_IF", True),
                ("IF NOT _door.Done THEN\n_door.Execute := FALSE;\nEND_IF", True),
                ("IF _door.Done THEN\nx := 1;\nELSE\n_door.Execute := FALSE;\nEND_IF", True),
                ("if late then\n_cell.door.Execute := false;\nend_if", True),
                ("IF NOT held THEN\n_door.Execute := FALSE;\nEND_IF", True),
                ("IF _ram.Done THEN\nx := 1;\nEND_IF\n_ram.Execute := FALSE;", True)):
            path = self._write(root, "FB_Chain.TcPOU", _pou("FB_Chain", head, body))
            self.assertEqual("S3" in self._file_rules(path), expected, body)

    def test_s4_rejects_a_sub_chain_step_the_caller_also_uses(self):
        root = self._root()
        self._write(root, "FB_Sub.TcPOU", _pou(
            "FB_Sub", "FUNCTION_BLOCK FB_Sub EXTENDS FB_SequenceBase",
            "M_Step(StepNo := _baseStepNo + 60);"))
        for own, expected in ((300, True), (310, False)):
            self._write(root, "FB_Main.TcPOU", _pou(
                "FB_Main", "FUNCTION_BLOCK FB_Main EXTENDS FB_SequenceBase\nVAR\n_s : FB_Sub;\nEND_VAR",
                f"_retVal := M_RunSub(Chain := _s, BaseStepNo := 240);\nM_Step(StepNo := {own});"))
            self.assertEqual("S4" in self._rules(root), expected, own)

    def test_s4_rejects_two_sub_chains_with_one_step_number(self):
        root = self._root()
        self._write(root, "FB_Sub.TcPOU", _pou(
            "FB_Sub", "FUNCTION_BLOCK FB_Sub EXTENDS FB_SequenceBase",
            "M_Step(StepNo := _baseStepNo + 10);\nM_Step(StepNo := _baseStepNo + 20);"))
        for base, expected in ((110, True), (200, False)):
            self._write(root, "FB_Main.TcPOU", _pou(
                "FB_Main", "FUNCTION_BLOCK FB_Main EXTENDS FB_SequenceBase\nVAR\n_a : FB_Sub;\n_b : FB_Sub;\nEND_VAR",
                "_retVal := M_RunSub(Chain := _a, BaseStepNo := 100);\n"
                f"_retVal := M_RunSub(BaseStepNo := {base}, Chain := _b);"))
            self.assertEqual("S4" in self._rules(root), expected, base)

    def test_c9_sees_a_wide_member_declared_in_a_dut(self):
        root = self._root()
        self._write(root, "FB_Use.TcPOU", _pou(
            "FB_Use", "FUNCTION_BLOCK FB_Use", "n := LEN(rec.Line);"))
        for width, expected in ((480, True), (255, False)):
            self._write(root, "ST_Rec.TcDUT", f'''<TcPlcObject><DUT Name="ST_Rec" Id="{{1}}"><Declaration><![CDATA[TYPE ST_Rec : STRUCT
    Line : STRING({width});
END_STRUCT END_TYPE]]></Declaration></DUT></TcPlcObject>''')
            self.assertEqual("C9" in self._rules(root), expected, width)

    def test_c11_rejects_large_records_on_the_stack(self):
        root = self._root()
        for block, expected in (("VAR", True), ("VAR_INPUT", True),
                                ("VAR_IN_OUT", False), ("VAR_INST", False)):
            method = _method("M_Do", "").replace(
                "METHOD PROTECTED M_Do : DINT",
                f"METHOD M_Do : BOOL\n{block}\n    r : ST_ReleaseReport;\nEND_VAR")
            path = self._write(root, "FB_Big.TcPOU", _pou("FB_Big", "FUNCTION_BLOCK FB_Big", "", method))
            self.assertEqual("C11" in self._file_rules(path), expected, block)
        path = self._write(root, "FB_Big.TcPOU", _pou(
            "FB_Big", "FUNCTION_BLOCK FB_Big", "",
            _method("M_Do", "").replace(": DINT", ": ST_ReleaseReport")))
        self.assertIn("C11", self._file_rules(path))

    def test_t1_a_finished_test_parks_and_shares_no_buffer(self):
        def suite(*tests, helper=""):
            methods = "".join(
                f'<Method Name="{name}"><Declaration><![CDATA[METHOD {name}\n]]></Declaration><Implementation>'
                f"<ST><![CDATA[{body}]]></ST></Implementation></Method>"
                for name, body in (*tests, ("_M_Next", helper)))
            return ('<TcPlcObject><POU Name="FB_X_Tests"><Declaration><![CDATA[FUNCTION_BLOCK FB_X_Tests\n'
                    "VAR\n_buf : ARRAY[0..9] OF BYTE;\n_s : INT;\nEND_VAR]]></Declaration>"
                    "<Implementation><ST><![CDATA[]]></ST></Implementation>" + methods + "</POU></TcPlcObject>")

        def steps(last, extra=""):
            return (f"TEST('a');\nCASE _s OF\n0:\n_s := 1;\n1:\n{extra}_s := 2;\n2:\n"
                    f"{last}\nEND_CASE")

        fill = "MEMSET(destAddr := ADR(_buf), fillByte := 0, n := 10);\n"
        for text, expected in (
                (suite(("A", steps("TEST_FINISHED();"))), 1),
                (suite(("A", steps("TEST_FINISHED();\n_s := 2;"))), 1),
                (suite(("A", steps("TEST_FINISHED();\n_s := 99;"))), 0),
                (suite(("A", steps("IF ok THEN\nTEST_FINISHED();\n_s := 99;\nELSE\nTEST_FINISHED();\nEND_IF"))), 1),
                (suite(("A", steps("IF ok THEN\nTEST_FINISHED();\n_s := 99;\nEND_IF\nELSE\nTEST_FINISHED();"))), 0),
                (suite(("A", "IF _n <> 3 THEN RETURN; END_IF\n" + steps("_M_Next(); TEST_FINISHED();")),
                       helper="_n := _n + 1;"), 0),
                (suite(*((n, steps("TEST_FINISHED();\n_s := 99;", fill)) for n in "AB")), 1),
                (suite(("A", steps("TEST_FINISHED();\n_s := 99;", fill))), 0)):
            found = _test_hygiene(Path("FB_X_Tests.TcPOU"), text)
            self.assertEqual(len(found), expected, text)

    def test_c12_requires_a_finite_check_before_dividing(self):
        root = self._root()
        for body, expected in (
                ("y := x / span;", True), ("y := x / 100.0;", False),
                ("y := x / TIME_TO_LREAL(t);", False),
                ("// ABS(span) <= CM_FINITE\ny := x / span;", True),
                ("IF ABS(span) <= CM_FINITE THEN\ny := x / span;\nEND_IF", False)):
            path = self._write(root, "Fraktal_Modules/FB_Div.TcPOU",
                               _pou("FB_Div", "FUNCTION_BLOCK FB_Div", body))
            self.assertEqual("C12" in self._file_rules(path), expected, body)

    def test_pou_qualifiers_do_not_hide_inheritance(self):
        # `FUNCTION_BLOCK INTERNAL FB_X EXTENDS FB_SequenceBase` used to parse as
        # name="INTERNAL" with no base, so every inheritance-keyed rule silently
        # skipped the object. A rule that does not apply must not look like a pass.
        root = self._root()
        self._write(root, "Fraktal_Press_Demo/FB_QualBad.TcPOU", _pou(
            "FB_QualBad",
            "FUNCTION_BLOCK INTERNAL FB_QualBad EXTENDS FB_SequenceBase", ""))
        self.assertIn("S1", self._rules(root))

    def test_s1_chart_body_is_not_held_to_the_st_skeleton(self):
        # An SFC chart's runtime owns the transition, so CASE _step OF / M_Advance
        # are the wrong requirement; it must still carry the shared result, record
        # steps, and clear the result once per scan.
        root = self._root()
        good = _pou("FB_Chart", "FUNCTION_BLOCK FB_Chart EXTENDS FB_SequenceBase", "")
        good = good.replace("<ST><![CDATA[]]></ST>",
                            "<SFC><![CDATA[_retVal M_Step(]]></SFC>")
        self._write(root, "Fraktal_Press_Demo/FB_Chart.TcPOU", good)
        self.assertNotIn("S1", self._rules(root))

    def test_s1_ladder_chain_uses_the_integer_state_machine_contract(self):
        # TwinCAT writes a ladder body as <LADDER>, not <LD>. Missing that spelling
        # made S1 demand the ST skeleton of every ladder chain. A ladder chain's
        # rungs dispatch but do not evaluate transitions, so unlike SFC its actions
        # still commit through M_Advance.
        root = self._root()
        good = _pou("FB_Rung", "FUNCTION_BLOCK FB_Rung EXTENDS FB_SequenceBase", "")
        good = good.replace("<ST><![CDATA[]]></ST>",
                            "<LADDER><![CDATA[_retVal M_Step( M_Advance(]]></LADDER>")
        self._write(root, "Fraktal_Press_Demo/FB_Rung.TcPOU", good)
        self.assertNotIn("S1", self._rules(root))

    def test_l1_library_type_no_library_object_owns_is_rejected(self):
        # ST_PneumaticPress* sat in Fraktal_Modules while only the press project
        # used them: every consumer of the library carried four structs for a
        # machine they do not have.
        root = self._root()
        self._write(root, "Framework/Fraktal_Modules/DUTs/ST_OnlyAppUses.TcDUT",
                    "<TcPlcObject><DUT Name=\"ST_OnlyAppUses\"><Declaration>"
                    "<![CDATA[TYPE ST_OnlyAppUses : STRUCT x : BOOL; END_STRUCT END_TYPE]]>"
                    "</Declaration></DUT></TcPlcObject>")
        self._write(root, "Fraktal_Press_Demo/FB_App.TcPOU", _pou(
            "FB_App", "FUNCTION_BLOCK FB_App" + _NL + "VAR" + _NL
            + "  d : ST_OnlyAppUses;" + _NL + "END_VAR"))
        self.assertIn("L1", self._rules(root))

    def test_l1_accepts_a_type_another_library_owns(self):
        # Cross-library ownership is correct layering: ST_IoPointIdentity lives
        # in Fraktal_Core and is owned by Fraktal_Modules. Only "no library at
        # all" is misfiling.
        root = self._root()
        self._write(root, "Framework/Fraktal_Core/DUTs/ST_Shared.TcDUT",
                    "<TcPlcObject><DUT Name=\"ST_Shared\"><Declaration>"
                    "<![CDATA[TYPE ST_Shared : STRUCT x : BOOL; END_STRUCT END_TYPE]]>"
                    "</Declaration></DUT></TcPlcObject>")
        self._write(root, "Framework/Fraktal_Modules/FB_Owner.TcPOU", _pou(
            "FB_Owner", "FUNCTION_BLOCK FB_Owner" + _NL + "VAR" + _NL
            + "  d : ST_Shared;" + _NL + "END_VAR"))
        self.assertNotIn("L1", self._rules(root))

    def test_l1_accepts_ownership_through_array_of(self):
        # ST_BusNode owns ST_IoChannel as `ARRAY[..] OF`; matching only `: Name`
        # made three correctly-placed Core types look misfiled.
        root = self._root()
        self._write(root, "Framework/Fraktal_Core/DUTs/ST_Elem.TcDUT",
                    "<TcPlcObject><DUT Name=\"ST_Elem\"><Declaration>"
                    "<![CDATA[TYPE ST_Elem : STRUCT x : BOOL; END_STRUCT END_TYPE]]>"
                    "</Declaration></DUT></TcPlcObject>")
        self._write(root, "Framework/Fraktal_Core/DUTs/ST_Holder.TcDUT",
                    "<TcPlcObject><DUT Name=\"ST_Holder\"><Declaration>"
                    "<![CDATA[TYPE ST_Holder : STRUCT items : ARRAY[1..4] OF ST_Elem; END_STRUCT END_TYPE]]>"
                    "</Declaration></DUT></TcPlcObject>")
        self._write(root, "Fraktal_Press_Demo/FB_App3.TcPOU", _pou(
            "FB_App3", "FUNCTION_BLOCK FB_App3" + _NL + "VAR" + _NL
            + "  d : ST_Elem;" + _NL + "END_VAR"))
        self.assertNotIn("L1", self._rules(root))

    def test_s1_ladder_may_drive_step_directly(self):
        # The integer-state-machine form: a rung MOVEs the next state into _step.
        # It needs neither _retVal nor M_Advance, and demanding them would have
        # forced a rung through a transition mechanism ladder does not use.
        root = self._root()
        good = _pou("FB_Rung2", "FUNCTION_BLOCK FB_Rung2 EXTENDS FB_SequenceBase", "")
        good = good.replace("<ST><![CDATA[]]></ST>",
                            '<LADDER><![CDATA[<v n="BoxType">"M_Step"</v>'
                            '<v n="Operand">"_step"</v>]]></LADDER>')
        self._write(root, "Fraktal_Press_Demo/FB_Rung2.TcPOU", good)
        self.assertNotIn("S1", self._rules(root))

    def test_s1_chart_that_cannot_progress_at_all_is_rejected(self):
        # Records steps but has no way to leave one: no M_Advance, no _retVal for a
        # chart runtime to read, no _step for a rung to write.
        root = self._root()
        bad = _pou("FB_Rung3", "FUNCTION_BLOCK FB_Rung3 EXTENDS FB_SequenceBase", "")
        bad = bad.replace("<ST><![CDATA[]]></ST>",
                          '<LADDER><![CDATA[<v n="BoxType">"M_Step"</v>]]></LADDER>')
        self._write(root, "Fraktal_Press_Demo/FB_Rung3.TcPOU", bad)
        self.assertIn("S1", self._rules(root))

    def test_s1_follows_the_inheritance_chain_to_fb_sequencebase(self):
        # FB_SequenceBaseLd sits between the ladder chains and FB_SequenceBase.
        # A direct-equality test on the base name skipped every POU behind it, so
        # the ladder chain was never checked at all.
        root = self._root()
        self._write(root, "Framework/FB_MidBase.TcPOU", _pou(
            "FB_MidBase", "FUNCTION_BLOCK ABSTRACT FB_MidBase EXTENDS FB_SequenceBase", ""))
        self._write(root, "Fraktal_Press_Demo/FB_Chain.TcPOU", _pou(
            "FB_Chain", "FUNCTION_BLOCK FB_Chain EXTENDS FB_MidBase", ""))
        self.assertIn("S1", self._rules(root))

    def test_s1_skips_abstract_bases(self):
        # An ABSTRACT base is scaffolding, not a chain: it carries no steps.
        root = self._root()
        self._write(root, "Framework/FB_AbstractBase.TcPOU", _pou(
            "FB_AbstractBase",
            "FUNCTION_BLOCK ABSTRACT FB_AbstractBase EXTENDS FB_SequenceBase", ""))
        self.assertNotIn("S1", self._rules(root))

    def test_s1_accepts_a_network_list_ladder_body(self):
        # TwinCAT stores a ladder body as <NWL> and a call appears as a BoxType
        # string ("M_Step"), never the ST call syntax "M_Step(".
        root = self._root()
        good = _pou("FB_Nwl", "FUNCTION_BLOCK FB_Nwl EXTENDS FB_SequenceBase", "")
        good = good.replace("<ST><![CDATA[]]></ST>",
                            '<NWL><![CDATA[<v n="BoxType">"M_Step"</v>'
                            '<v n="BoxType">"M_Advance"</v>_retVal]]></NWL>')
        self._write(root, "Fraktal_Press_Demo/FB_Nwl.TcPOU", good)
        self.assertNotIn("S1", self._rules(root))

    def test_s1_chart_still_needs_the_shared_result_and_step_record(self):
        # A chart object can only prove what it contains. The per-scan clear is
        # the owner's call (M_BeginScan) or an editor-wired exit action, neither
        # of which is visible here - so S1 checks the two things that are.
        root = self._root()
        bad = _pou("FB_Chart2", "FUNCTION_BLOCK FB_Chart2 EXTENDS FB_SequenceBase", "")
        bad = bad.replace("<ST><![CDATA[]]></ST>", "<SFC><![CDATA[nothing useful]]></SFC>")
        self._write(root, "Fraktal_Press_Demo/FB_Chart2.TcPOU", bad)
        self.assertIn("S1", self._rules(root))

    def test_s1_sequence_skeleton_negative_fixture(self):
        root = self._root()
        self._write(root, "Fraktal_Press_Demo/FB_BadSeq.TcPOU", _pou(
            "FB_BadSeq", "FUNCTION_BLOCK FB_BadSeq EXTENDS FB_SequenceBase",
            "", _method("M_Run", "CASE _step OF 0: _retVal := E_StepResult.ADVANCE; ELSE RETURN; END_CASE")))
        self.assertIn("S1", self._rules(root))

    def test_a1_em_cannot_contain_unit(self):
        root = self._root()
        self._write(root, "Framework/FB_TestUnit.TcPOU", _pou(
            "FB_TestUnit", "FUNCTION_BLOCK FB_TestUnit EXTENDS FB_UnitBase\n" + _contract(),
            "Cyclic();"))
        self._write(root, "Framework/FB_TestEM.TcPOU", _pou(
            "FB_TestEM", "FUNCTION_BLOCK FB_TestEM EXTENDS FB_EquipmentModuleBase\n" +
            _contract("Child : FB_TestUnit;"), "Cyclic();"))
        self.assertIn("A1", self._rules(root))

    def test_r1_reason_band_and_collision(self):
        root = self._root()
        for index, value in ((1, 9999), (2, 9999)):
            self._write(root, f"Framework/PL_Type{index}Reasons.TcGVL", f'''<TcPlcObject>
<GVL Name="PL_Type{index}Reasons"><Declaration><![CDATA[VAR_GLOBAL CONSTANT
BAD_REASON : DINT := {value}; END_VAR]]></Declaration></GVL></TcPlcObject>''')
        self.assertIn("R1", self._rules(root))

    def test_e1_enum_parsers_expose_reordering(self):
        plc = "TYPE E_Test : (READY := 0, BUSY := 1) DINT; END_TYPE"
        dart = "enum Test { busy, ready }"
        self.assertEqual(_parse_plc_enum(plc, "E_Test"),
                         [("READY", 0), ("BUSY", 1)])
        self.assertEqual(_parse_dart_enum(dart, "Test"), ["busy", "ready"])

    def test_p1_compile_coverage_and_root_marker(self):
        root = self._root()
        app = root / "Fraktal_Demo"
        unit = self._write(root, "Fraktal_Demo/FB_TestUnit.TcPOU", _pou(
            "FB_TestUnit", "FUNCTION_BLOCK FB_TestUnit EXTENDS FB_UnitBase\n" + _contract(),
            "Cyclic();"))
        main = self._write(root, "Fraktal_Demo/MAIN.TcPOU", _pou(
            "MAIN", "PROGRAM MAIN\nVAR\nRoot : FB_TestUnit;\nEND_VAR", "Root();"))
        self._write(root, "Fraktal_Demo/Fraktal_Demo.plcproj", f'''<Project>
<Compile Include="{unit.name}"/><Compile Include="{main.name}"/></Project>''')
        self.assertIn("P1", self._rules(root))

    def test_p1_common_ancestor_manifest_owns_only_matching_source_folder(self):
        # TwinCAT rejects '..' in linked Compile paths, so an aggregate manifest
        # must be allowed at the common ancestor without claiming every sibling
        # project's authored files as its own.
        root = self._root()
        runner = self._write(root,
            "Tests/Fraktal_Tests/PRG_TcUnitRunner.TcPOU",
            _pou("PRG_TcUnitRunner", "PROGRAM PRG_TcUnitRunner", ""))
        linked = self._write(root,
            "Examples/Fraktal_Press_Demo/PRG_Linked.TcPOU",
            _pou("PRG_Linked", "PROGRAM PRG_Linked", ""))
        demo = self._write(root,
            "Examples/Fraktal_Demo/MAIN.TcPOU",
            _pou("MAIN", "PROGRAM MAIN", ""))
        self._write(root, "Fraktal_Tests.plcproj", f'''<Project>
<Compile Include="Tests\\Fraktal_Tests\\{runner.name}"/>
<Compile Include="Examples\\Fraktal_Press_Demo\\{linked.name}"/></Project>''')
        self._write(root,
            "Examples/Fraktal_Press_Demo/Fraktal_Press_Demo.plcproj",
            f'<Project><Compile Include="{linked.name}"/></Project>')
        self._write(root, "Examples/Fraktal_Demo/Fraktal_Demo.plcproj",
            f'<Project><Compile Include="{demo.name}"/></Project>')
        self.assertNotIn("P1", self._rules(root))

    def test_p1_rejects_parent_relative_compile_include(self):
        root = self._root()
        linked = self._write(root, "Sibling/PRG_Linked.TcPOU",
            _pou("PRG_Linked", "PROGRAM PRG_Linked", ""))
        self._write(root, "Aggregate/Aggregate.plcproj", f'''<Project>
<Compile Include="..\\Sibling\\{linked.name}"/></Project>''')
        self.assertIn("P1", self._rules(root))

    def test_p1_rejects_duplicate_source_loaded_by_two_xae_plc_projects(self):
        root = self._root()
        shared = self._write(root, "Fixture/Shared/PRG_Shared.TcPOU",
            _pou("PRG_Shared", "PROGRAM PRG_Shared", ""))
        for name in ("App", "Tests"):
            self._write(root, f"Fixture/{name}.plcproj", f'''<Project>
<Compile Include="Shared\\{shared.name}"/></Project>''')
        self._write(root, "Fixture/Both.tsproj", '''<TcSmProject><Project><Plc>
<Project PrjFilePath="App.plcproj"/><Project PrjFilePath="Tests.plcproj"/>
</Plc></Project></TcSmProject>''')
        self.assertIn("P1", self._rules(root))

    def _borrowing_fixture(self, root: Path, borrow_the_dut: bool):
        """Bench owns a Unit plus the DUT it declares; BenchTests borrows them.

        This is the PressTests/Fraktal_Press_Demo shape: the test manifest links
        the shipping Unit source directly rather than copying it.
        """
        self._write(root, "Bench/DUTs/ST_BenchParCfg.TcDUT", '''<TcPlcObject>
<DUT Name="ST_BenchParCfg"><Declaration><![CDATA[TYPE ST_BenchParCfg : STRUCT
SchemaVersion : UINT; Speed : LREAL; END_STRUCT END_TYPE]]></Declaration></DUT>
</TcPlcObject>''')
        self._write(root, "Bench/FB_BenchUnit.TcPOU", _pou(
            "FB_BenchUnit",
            "FUNCTION_BLOCK FB_BenchUnit EXTENDS FB_UnitBase" + _NL
            + "VAR" + _NL + "Cfg : ST_BenchParCfg;" + _NL + "END_VAR",
            "Cyclic();"))
        self._write(root, "Bench/Bench.plcproj", '''<Project>
<Compile Include="DUTs\\ST_BenchParCfg.TcDUT"/>
<Compile Include="FB_BenchUnit.TcPOU"/></Project>''')
        self._write(root, "BenchTests/FB_Bench_Tests.TcPOU", _pou(
            "FB_Bench_Tests",
            "FUNCTION_BLOCK FB_Bench_Tests" + _NL + "VAR" + _NL
            + "Unit : FB_BenchUnit;" + _NL + "END_VAR", ""))
        borrowed_dut = ('<Compile Include="Bench\\DUTs\\ST_BenchParCfg.TcDUT"/>'
                        if borrow_the_dut else "")
        self._write(root, "BenchTests.plcproj", f'''<Project>
<Compile Include="BenchTests\\FB_Bench_Tests.TcPOU"/>
<Compile Include="Bench\\FB_BenchUnit.TcPOU"/>
{borrowed_dut}</Project>''')

    def test_p2_rejects_incomplete_cross_project_borrowing(self):
        # The historical break: a DUT moves INTO the lender's tree, the lender's
        # own manifest gains it (so P1 stays green), and the borrower does not.
        root = self._root()
        self._borrowing_fixture(root, borrow_the_dut=False)
        self.assertIn("P2", self._rules(root))

    def test_p2_accepts_a_complete_borrow(self):
        root = self._root()
        self._borrowing_fixture(root, borrow_the_dut=True)
        self.assertNotIn("P2", self._rules(root))

    def test_p2_ignores_types_that_come_from_a_library_reference(self):
        # Framework types are consumed through an installed library, never
        # borrowed as source: a project that borrows nothing has no lender, and
        # one that borrows from a bench must not be judged against the library.
        root = self._root()
        self._borrowing_fixture(root, borrow_the_dut=True)
        self._write(root, "Framework/Fraktal_Core/ST_Diagnostic.TcDUT", '''<TcPlcObject>
<DUT Name="ST_Diagnostic"><Declaration><![CDATA[TYPE ST_Diagnostic : STRUCT
Reason : DINT; END_STRUCT END_TYPE]]></Declaration></DUT></TcPlcObject>''')
        self._write(root, "Framework/Fraktal_Core/Fraktal_Core.plcproj",
                    '<Project><Compile Include="ST_Diagnostic.TcDUT"/></Project>')
        self.assertNotIn("P2", self._rules(root))

    # ---- regression fixtures for the three rules corrected after the audit ----
    # Each pair proves the fix narrowed the rule to the CORRECT invariant rather
    # than disabling it: the legitimate pattern passes, the real defect still
    # fails. Before these, all three rules produced false positives against the
    # shipped tree while the fixture suite stayed green.

    def test_d1_accepts_contract_inherited_from_a_base(self):
        # 2.2: a device variant may declare none of the four itself and inherit
        # them (FB_Iv3VisionCM EXTENDS FB_TcpVisionCM). Must NOT be reported.
        root = self._root()
        self._write(root, "Framework/FB_Base.TcPOU", _pou(
            "FB_Base",
            "FUNCTION_BLOCK FB_Base EXTENDS FB_ControlModuleBase\n" + _contract(),
            "Cyclic();"))
        self._write(root, "Framework/FB_Variant.TcPOU", _pou(
            "FB_Variant", "FUNCTION_BLOCK FB_Variant EXTENDS FB_Base",
            "Cyclic();"))
        self.assertNotIn("D1", self._rules(root))

    def test_d1_still_fails_when_no_ancestor_declares_the_contract(self):
        root = self._root()
        self._write(root, "Framework/FB_Middle.TcPOU", _pou(
            "FB_Middle", "FUNCTION_BLOCK FB_Middle EXTENDS FB_ControlModuleBase",
            "Cyclic();"))
        self._write(root, "Framework/FB_Leaf.TcPOU", _pou(
            "FB_Leaf", "FUNCTION_BLOCK FB_Leaf EXTENDS FB_Middle", "Cyclic();"))
        self.assertIn("D1", self._rules(root))

    def test_c5_accepts_defaulted_target_with_guard(self):
        # The M_Advance idiom: safe default before, guard after. 5.6 asks for a
        # defined safe reaction, not empty ELSE boilerplate.
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Ok EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Ok.TcPOU", _pou(
            "FB_Ok", declaration, "Cyclic();",
            _method("M_Advance2",
                    "target := -1;\n"
                    "CASE OutCmd OF\n 0: target := 10;\n 1: target := 20;\n"
                    "END_CASE\n"
                    "IF target >= 0 THEN OutCmd := target; END_IF")))
        self.assertNotIn("C5", self._rules(root))

    def test_c5_still_fails_without_a_guard(self):
        # Same shape but the result is used unguarded: an unmatched selector
        # silently keeps the default, which is the defect C5 exists to catch.
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Check",
                    "target := -1;\n"
                    "CASE OutCmd OF\n 0: target := 10;\n END_CASE\n"
                    "OutCmd := target;")))
        self.assertIn("C5", self._rules(root))

    def test_s1_accepts_a_terminal_step_without_advance(self):
        # 6.8: the terminal step ends the chain (M_Complete / Done := TRUE) and
        # must not advance. Requiring M_Advance there inverts the contract.
        root = self._root()
        body = ("CASE _step OF\n"
                "  0: M_Step(); _retVal := 1; M_Advance(OnAdvance := 999);\n"
                "  999: M_Step(); M_Complete();\n"
                "END_CASE")
        self._write(root, "Framework/FB_Seq.TcPOU", _pou(
            "FB_Seq", "FUNCTION_BLOCK FB_Seq EXTENDS FB_SequenceBase",
            "", _method("M_Run", body)))
        self.assertNotIn("S1", self._rules(root))

    def test_s1_still_fails_when_a_mid_chain_step_cannot_advance(self):
        root = self._root()
        body = ("CASE _step OF\n"
                "  0: M_Step(); _retVal := 1; M_Advance(OnAdvance := 10);\n"
                "  10: M_Step();\n"
                "  999: M_Step(); M_Complete();\n"
                "END_CASE")
        self._write(root, "Framework/FB_Seq.TcPOU", _pou(
            "FB_Seq", "FUNCTION_BLOCK FB_Seq EXTENDS FB_SequenceBase",
            "", _method("M_Run", body)))
        self.assertIn("S1", self._rules(root))

    def _wide_method(self, name: str, declaration: str, code: str) -> str:
        return f'''<Method Name="{name}" Id="{{30000000-0000-0000-0000-000000000001}}">
<Declaration><![CDATA[{declaration}]]></Declaration>
<Implementation><ST><![CDATA[{code}]]></ST></Implementation></Method>'''

    def test_c9_catches_the_codec_that_truncated_set_lines(self):
        '''The shape that exported broken JSON (IMPLEMENTATION_NOTES §143):
        CONCAT into, and LEN over, a STRING(480) line.'''
        root = self._root()
        codec = self._write(root, "Framework/Fraktal_Core/FB_Json.TcPOU", _pou(
            "FB_Json", "FUNCTION_BLOCK FB_Json", "",
            self._wide_method(
                "M_Record",
                "METHOD M_Record : STRING(480)\nVAR\n    line : STRING(480);\n"
                "    key : STRING(80);\nEND_VAR",
                "line := CONCAT('{', key);\nM_Record := line;")))
        self.assertIn("C9", self._file_rules(codec))
        measure = self._write(root, "Framework/Fraktal_Core/FB_Len.TcPOU", _pou(
            "FB_Len", "FUNCTION_BLOCK FB_Len\nVAR\n    _part : STRING(480);\nEND_VAR",
            "IF LEN(_part) > 10 THEN\n    ;\nEND_IF"))
        self.assertIn("C9", self._file_rules(measure), "a wide member, measured")

    def test_c9_leaves_short_strings_comments_and_literals_alone(self):
        root = self._root()
        short = self._write(root, "Framework/Fraktal_Core/FB_Short.TcPOU", _pou(
            "FB_Short",
            "FUNCTION_BLOCK FB_Short\nVAR\n    line : STRING(480);\n"
            "    token : STRING(40);\n    name : STRING(80);\nEND_VAR",
            "token := CONCAT(name, 'line');  // CONCAT(line) in a comment\n"
            "Status.Text := CONCAT(Status.line, name);"))
        self.assertNotIn("C9", self._file_rules(short))

    def test_c5_a_nested_if_else_is_not_the_case_else(self):
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Check",
                    "CASE OutCmd OF\n 0: IF ParCmd > 0 THEN OutImm := 1;\n"
                    "    ELSE OutImm := 2; END_IF\nEND_CASE")))
        self.assertIn("C5", self._rules(root))

    def test_c5_sees_a_case_nested_in_a_case(self):
        # A lazy END_CASE match closed the outer block at the inner END_CASE:
        # the outer ELSE was missed and the inner CASE was never checked.
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase\n" + _contract()
        self._write(root, "Framework/FB_Bad.TcPOU", _pou(
            "FB_Bad", declaration, "Cyclic();",
            _method("M_Check",
                    "CASE OutCmd OF\n 0: CASE ParCmd OF 1: OutImm := 1; END_CASE\n"
                    "ELSE\n OutImm := 0;\nEND_CASE")))
        self.assertIn("C5", self._rules(root))
        ok = self._root()
        self._write(ok, "Framework/FB_Ok.TcPOU", _pou(
            "FB_Ok", declaration.replace("FB_Bad", "FB_Ok"), "Cyclic();",
            _method("M_Check",
                    "CASE OutCmd OF\n 0: CASE ParCmd OF 1: OutImm := 1;\n"
                    "  ELSE OutImm := 2; END_CASE\nELSE\n OutImm := 0;\nEND_CASE")))
        self.assertNotIn("C5", self._rules(ok))

    def test_comment_stripping_keeps_a_url_literal(self):
        from plc_lint import _without_comments
        code = "url := 'http://host/x'; (* a\nb *) n := 1; // tail\nm := 2;"
        self.assertEqual(_without_comments(code),
                         "url := 'http://host/x'; \n n := 1; \nm := 2;")

    def test_s1_does_not_count_a_token_named_in_a_comment(self):
        root = self._root()
        body = ("// M_Advance( and CASE _step OF are only mentioned here\n"
                "_step := 0; _retVal := 1; M_Step();")
        self._write(root, "Framework/FB_Seq.TcPOU", _pou(
            "FB_Seq", "FUNCTION_BLOCK FB_Seq EXTENDS FB_SequenceBase",
            "", _method("M_Run", body)))
        self.assertIn("S1", self._rules(root))

    def test_starter_is_linted_as_shipping_code(self):
        root = self._root()
        self._write(root, "Starter/Fraktal_Starter/FB_Bad.TcPOU", _pou(
            "FB_Bad", "FUNCTION_BLOCK FB_Bad EXTENDS FB_ControlModuleBase",
            "Cyclic();"))
        self.assertIn("D1", self._rules(root))

    def test_c9_covers_actions_properties_wstring_and_arrays(self):
        root = self._root()
        action = self._write(root, "Framework/Fraktal_Core/FB_Act.TcPOU", _pou(
            "FB_Act", "FUNCTION_BLOCK FB_Act\nVAR\n    _w : WSTRING(400);\nEND_VAR", "",
            '<Action Name="A_Measure" Id="{40000000-0000-0000-0000-000000000001}">\n'
            "<Implementation><ST><![CDATA[n := WLEN(_w);]]></ST></Implementation>"
            "</Action>"))
        self.assertIn("C9", self._file_rules(action), "WLEN on a WSTRING(400) in an action")
        lines = self._write(root, "Framework/Fraktal_Core/FB_Arr.TcPOU", _pou(
            "FB_Arr",
            "FUNCTION_BLOCK FB_Arr\nVAR\n    _a, _lines : ARRAY[0..3] OF STRING(300);\nEND_VAR",
            "n := LEN(_lines[0]);"))
        self.assertIn("C9", self._file_rules(lines), "an array of wide strings")
        prop = self._write(root, "Framework/Fraktal_Core/FB_Prop.TcPOU", _pou(
            "FB_Prop", "FUNCTION_BLOCK FB_Prop", "",
            '<Property Name="Text" Id="{50000000-0000-0000-0000-000000000001}">\n'
            "<Declaration><![CDATA[PROPERTY Text : STRING(500)]]></Declaration>\n"
            '<Get Name="Get" Id="{50000000-0000-0000-0000-000000000002}">\n'
            "<Declaration><![CDATA[VAR\nEND_VAR]]></Declaration>\n"
            "<Implementation><ST><![CDATA[Text := CONCAT('a', 'b');]]></ST>"
            "</Implementation></Get></Property>"))
        self.assertIn("C9", self._file_rules(prop), "a wide property getter")

    def test_d2_rejects_a_second_published_diagnostic(self):
        '''The copy every module type used to write (audit P15).'''
        root = self._root()
        copy = self._write(root, "Framework/Fraktal_Modules/FB_Copy.TcPOU", _pou(
            "FB_Copy", "FUNCTION_BLOCK FB_Copy",
            "OutImm.Diagnostic := Status.Diagnostic;"))
        self.assertIn("D2", self._file_rules(copy))
        member = self._write(root, "Framework/Fraktal_Modules/ST_CopyOutImm.TcDUT",
            '<?xml version="1.0" encoding="utf-8"?>\n<TcPlcObject><DUT Name="ST_CopyOutImm" '
            'Id="{40000000-0000-0000-0000-000000000001}"><Declaration><![CDATA['
            'TYPE ST_CopyOutImm :\nSTRUCT\n    Ready : BOOL;\n    Diagnostic : ST_Diagnostic;\n'
            'END_STRUCT\nEND_TYPE]]></Declaration></DUT></TcPlcObject>')
        self.assertIn("D2", self._file_rules(member))

    def test_d2_leaves_status_and_domain_diagnostics_alone(self):
        root = self._root()
        fine = self._write(root, "Framework/Fraktal_Modules/FB_Fine.TcPOU", _pou(
            "FB_Fine", "FUNCTION_BLOCK FB_Fine",
            "Status.Diagnostic := d;\nOutImm.Status.Diagnostic := Status.Diagnostic;"
            "  // OutImm.Diagnostic := x in a comment"))
        self.assertNotIn("D2", self._file_rules(fine))

    def test_c8_catches_the_sim_hook_that_actually_shipped(self):
        '''Two cylinder CMs carried a SimForceInterlock whose only guard was a
        comment telling a future reader to add one, so a release build shipped a
        method that forced an interlock result. Reproduce that exact shape.
        '''
        root = self._root()
        hook = self._write(root, "Framework/Fraktal_Modules/FB_Cyl.TcPOU", _pou(
            "FB_Cyl",
            "// SIM hook - wrap in {IF defined (SIM_HOOKS)} for release\n"
            "FUNCTION_BLOCK FB_Cyl\nVAR\n    _force : BOOL;\nEND_VAR",
            "", _sim_hook("SimForceInterlock", guarded=False)))
        self.assertIn("C8", self._file_rules(hook))

    def test_c8_accepts_a_properly_guarded_hook(self):
        root = self._root()
        hook = self._write(root, "Framework/Fraktal_Modules/FB_Cyl.TcPOU", _pou(
            "FB_Cyl", "FUNCTION_BLOCK FB_Cyl\nVAR\n    _force : BOOL;\nEND_VAR",
            "", _sim_hook("SimForceInterlock", guarded=True)))
        self.assertNotIn("C8", self._file_rules(hook))

    def test_c8_leaves_simulation_driver_types_and_test_projects_alone(self):
        '''A whole simulation DRIVER is a legitimate library object, and a test
        project may hold whatever scaffolding it likes. The rule is about a
        Sim-prefixed METHOD hanging off a shipping module type.
        '''
        root = self._root()
        driver = self._write(root, "Framework/Fraktal_Modules/FB_CylSim.TcPOU", _pou(
            "FB_CylSim", "FUNCTION_BLOCK FB_CylSim", "",
            _sim_hook("M_Refresh", guarded=False)))
        probe = self._write(root, "Tests/Fraktal_Tests/FB_Probe.TcPOU", _pou(
            "FB_Probe", "FUNCTION_BLOCK FB_Probe", "",
            _sim_hook("SimForceInterlock", guarded=False)))
        self.assertNotIn("C8", self._file_rules(driver))
        self.assertNotIn("C8", self._file_rules(probe))

    def test_linter_is_clean_against_the_real_repository(self):
        """The guard that was missing.

        The suite previously exercised only synthetic snippets, so every rule
        could pass its fixtures while failing against the tree it gates - which
        is exactly what happened (6 false positives, undetected). Running the
        real source here means a rule encoding the wrong invariant fails at the
        moment it is written, not after it blocks a release.
        """
        # The TwinCAT tree this tool ships in: a skip here once hid this test
        # for good, so an empty or missing tree is a failure.
        source = Path(__file__).resolve().parents[1]
        self.assertTrue((source / "Framework").is_dir(), source)
        self.assertTrue(list(iter_sources([source])), f"no PLC sources under {source}")
        # Mirror main(): per-file rules take the profile, cross-file rules do not.
        for legacy in (False, True):
            findings = []
            for path in iter_sources([source]):
                findings.extend(lint_file(path, legacy_4024=legacy))
            findings.extend(lint_repository([source]))
            self.assertEqual(
                [], [str(f) for f in findings],
                f"linter must be clean against the shipped tree "
                f"(profile={'4024' if legacy else 'modern'})")

    def test_positive_module_fixture_is_clean_for_new_source_rules(self):
        root = self._root()
        declaration = "FUNCTION_BLOCK FB_Good EXTENDS FB_ControlModuleBase\n" + _contract()
        methods = _method("OnInit", "OnInit := SUPER^.OnInit();") + _method(
            "M_Check", "CASE OutCmd OF 0: OutCmd := 1; ELSE OutCmd := 0; END_CASE")
        self._write(root, "Framework/FB_Good.TcPOU", _pou(
            "FB_Good", declaration, "Cyclic();", methods))
        self._write(root, "Framework/ST_TestParCfg.TcDUT", '''<TcPlcObject>
<DUT Name="ST_TestParCfg"><Declaration><![CDATA[TYPE ST_TestParCfg : STRUCT
SchemaVersion : UINT; Speed : LREAL; END_STRUCT END_TYPE]]></Declaration></DUT>
</TcPlcObject>''')
        self.assertFalse(self._rules(root) & {"D1", "H1", "C5", "S1", "A1", "R1"})


if __name__ == "__main__":
    unittest.main()
