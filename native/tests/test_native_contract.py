"""Offline checks for the native template and fixtures. No z/OS calls."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / "native"
TEMPLATE = (NATIVE / "jcl/LLV2JOB.jcl").read_text(encoding="ascii")
MENU = (NATIVE / "cobol/LLVMENU.cbl").read_text(encoding="ascii")
CHECK = (NATIVE / "cobol/LLVCHK.cbl").read_text(encoding="ascii")
EOD = (NATIVE / "cobol/LLVEOD.cbl").read_text(encoding="ascii")
BUILD = (NATIVE / "jcl/LLVBUILD.jcl").read_text(encoding="ascii")


def render_template():
    prefix = "LABUSER1.LLV2.L1234567"
    longest_dsn = "LABUSER1.ABCDEFGH.ABCDEFGH.ABCDEFGH.ABCDEF.X"
    assert len(longest_dsn) == 44
    values = dict(JOB="L1234567", CLASS="7", P=prefix, LOAD=longest_dsn,
                  APPL=longest_dsn, TXN=longest_dsn, SET=longest_dsn)
    return re.sub(r":([A-Z]+):", lambda match: values[match[1]], TEMPLATE)


def rows(relative_path):
    return (ROOT / relative_path).read_bytes().splitlines()


def valid(records):
    pattern = rb"[A-Za-z0-9]{20}[0-9]{17}[A-Za-z0-9]"
    return bool(records) and all(re.fullmatch(pattern, record) for record in records)


class NativeContract(unittest.TestCase):
    def test_all_sources_fit_fb80_and_generated_jcl_fits_column_71(self):
        for source in (MENU, CHECK, EOD):
            for line in source.splitlines():
                self.assertLessEqual(len(line), 72, line)
                self.assertTrue(not line or line.startswith("       "), line)
        self.assertTrue(all(len(line) <= 71 for line in BUILD.splitlines()))
        jcl = render_template()
        self.assertTrue(jcl.startswith("//L1234567 JOB "))
        self.assertTrue(all(len(line) <= 71 for line in jcl.splitlines()))
        self.assertNotIn(":", jcl)
        self.assertNotRegex(jcl, r"ZXP\.PUBLIC|\.BANK\.|\bREPLACE\b|DISP=MOD")
        self.assertCountEqual(set(re.findall(r":([A-Z]+):", TEMPLATE)),
                              set(re.findall(r'":([A-Z]+):"', MENU)))

    def test_all_instream_blocks_are_terminated(self):
        opened = False
        for line in render_template().splitlines():
            if opened:
                self.assertFalse(line.startswith("//"), line)
                opened = line != "/*"
            elif re.search(r"\sDD\s+\*\s*$", line):
                opened = True
            else:
                self.assertTrue(line.startswith("//"), line)
        self.assertFalse(opened)

    def test_steps_remain_nested_under_predecessor_checks(self):
        stack = []
        pending = ""
        rules = {}
        for line in TEMPLATE.splitlines():
            conditional = re.match(r"//\w+\s+IF (.+)", line)
            if conditional or pending:
                pending += conditional[1] if conditional else line[2:].strip()
                if pending.endswith(" THEN"):
                    stack.append(pending)
                    pending = ""
            elif line.strip() == "//         ENDIF":
                self.assertTrue(stack)
                stack.pop()
            else:
                step = re.match(r"//(\w+)\s+EXEC ", line)
                if step:
                    rules[step[1]] = tuple(stack)
        self.assertEqual(stack, [])
        clean_steps = "CLAIM INPUTCK TXNSORT SETSORT DUPSEL SORTCK DUPCNT VSAMCRT VSAMLOAD"
        expected = ()
        for step in clean_steps.split():
            self.assertEqual(rules[step], expected)
            expected += (f"({step}.RC = 0) THEN",)
        self.assertEqual(rules["RECONCIL"], expected)
        self.assertEqual(rules["EODPREP"], expected + ("(RECONCIL.RC = 0 | RECONCIL.RC = 4) THEN",))
        self.assertEqual(rules["EODCOUNT"][:-1], rules["EODPREP"])
        self.assertRegex(rules["EODCOUNT"][-1], r"RECONCIL\.RC = 0 & EODPREP\.RC = 0.*RECONCIL\.RC = 4 & EODPREP\.RC = 4")
        self.assertEqual(rules["EODRPT"], rules["EODCOUNT"] + ("(EODCOUNT.RC = 0) THEN",))

    def test_dataset_manifest_and_native_utility_contracts(self):
        writes = re.findall(r"DSN=:P:\.(\w+),(?:\n// +)?DISP=\(NEW,CATLG,KEEP\)", TEMPLATE)
        self.assertTrue(writes)
        self.assertCountEqual(writes, ["BATCH", "TXNIN", "SETIN", "TXNSORT",
                                      "SETSORT", "DUPES", "SORTINFO", "COBLOG",
                                      "MATCHOUT", "MISMOUT", "TXNMISS", "SETMISS", "EODRPT"])
        self.assertEqual(TEMPLATE.count("SUM FIELDS=NONE"), 1)
        self.assertEqual(TEMPLATE.count("SORT FIELDS=(1,10,CH,A)"), 2)
        self.assertIn("SELECT FROM(SETIN) TO(DUPES) ON(1,10,CH) ALLDUPS\n/*", TEMPLATE)
        self.assertIn("COUNT FROM(DUPIN) NOTEQUAL(0) RC8\n/*", TEMPLATE)
        self.assertIn("KEYS(10 0) RECORDSIZE(38 38) TRACKS(5 5)) -\n"
                      "    DATA (NAME(:P:.SETDATA)) -\n    INDEX (NAME(:P:.SETIDX))\n/*", TEMPLATE)
        self.assertIn("REPRO INFILE(INPUT) OUTDATASET(:P:.SETTLE)\n/*", TEMPLATE)
        for name, length in {"MATCHOUT": 38, "MISMOUT": 120, "TXNMISS": 120,
                             "SETMISS": 120, "EODRPT": 80}.items():
            self.assertRegex(TEMPLATE, rf"DSN=:P:\.{name},(?:\n// +)?DISP=\(NEW,CATLG,KEEP\),\n"
                                        rf"[^\n]+\n[^\n]+LRECL={length},")
        self.assertIn('") NOTEQUAL(" record-count(i) ") RC8"', EOD)
        self.assertIn('move "HOLD" to decision', EOD)

    def test_manual_submit_and_batch_reservation(self):
        self.assertIn('display "SUBMIT', MENU)
        self.assertEqual(re.findall(r"call (\S+) using", MENU), ["alloc-service"])
        self.assertIn('value "BPXWDYN"', MENU)
        self.assertIn("NEW CATALOG TRACKS SPACE(1,1)", MENU)
        self.assertIn("open input run-file", MENU)
        self.assertIn("DSN=:P:.BATCH,DISP=(NEW,CATLG,KEEP)", TEMPLATE)
        self.assertLess(TEMPLATE.index("//CLAIM"), TEMPLATE.index("//INPUTCK"))

    def test_only_the_menu_exit_choice_ends_the_loop(self):
        self.assertIn('perform until menu-choice = "0"', MENU)
        self.assertIn("accept menu-choice from sysin", MENU)
        self.assertIn("evaluate menu-choice", MENU)
        prompts = MENU.split("       select-run-id.", 1)[1]
        self.assertNotIn("menu-choice", prompts)

    def test_native_jcl_invokes_only_documented_programs(self):
        for source in (MENU, CHECK, EOD, TEMPLATE, BUILD):
            self.assertNotRegex(source, r"(?i)REXX|IKJEFT|SYSEXEC|SYSTSIN|LLV2BAT")
        programs = dict(re.findall(r"//(\w+) +EXEC PGM=(\w+)", TEMPLATE))
        self.assertEqual(programs["INPUTCK"], "LLVCHK")
        self.assertEqual(programs["SORTCK"], "LLVCHK")
        self.assertEqual(programs["EODPREP"], "LLVEOD")
        self.assertIn("//SYSIN    DD *\nINPUT\n/*", TEMPLATE)
        self.assertIn("//SYSIN    DD *\nSORTED\n/*", TEMPLATE)
        self.assertIn("//SYSIN    DD *\n:JOB:\n/*", TEMPLATE)
        for program in ("LLVMENU", "LLVCHK", "LLVEOD"):
            self.assertIn(f'.LLV2.SRC({program}),DISP=SHR', BUILD)
            self.assertIn(f'.LLV2.LOAD({program}),DISP=SHR', BUILD)

    def test_checker_dds_and_duplicate_path(self):
        for step, end, mode, expected in (
            ("INPUTCK", "IFINPUT", "INPUT", {"SRC1", "SRC2", "RAW1", "RAW2"}),
            ("SORTCK", "IFSORTCK", "SORTED",
             {"SRC1", "SRC2", "SORT1", "SORT2", "DUPES", "SORTINFO"}),
        ):
            body = TEMPLATE.split(f"//{step}", 1)[1].split(f"//{end}", 1)[0]
            actual = set(re.findall(r"//(\w+) +DD DSN=:(?:P|TXN|SET):", body))
            self.assertEqual(actual, expected)
            self.assertLessEqual(actual, set(re.findall(r"assign to (\w+)", CHECK)))
            self.assertIn(f'when "{mode}"', CHECK)
        self.assertIn('if slot < 5 and rows-seen(slot) = 0', CHECK)
        self.assertIn('rows-seen(5) not = duplicate-rows', CHECK)
        self.assertIn('compute removed-count = rows-seen(1) - rows-seen(3)', CHECK)

    def test_eod_reads_actual_cobol_labels_and_checks_all_six_dds(self):
        cobol = (ROOT / "cobol/RECONCIL.cbl").read_text(encoding="ascii")
        display = re.findall(r'DISPLAY "([A-Z -]+):\s*" WS-(?:COUNT-[TS]|MATCH|MISMATCH|TONLY|SONLY)', cobol)
        self.assertEqual(len(display), 6)
        self.assertEqual(re.findall(r'pic x\(24\) value "([^"]+)"', EOD), display)
        count_jcl = TEMPLATE.split("//EODCOUNT EXEC", 1)[1].split("//IFCOUNTS IF", 1)[0]
        count_dds = re.findall(r"//(\w+)\s+DD DSN=:P:\.\1,DISP=SHR", count_jcl)
        self.assertEqual(count_dds, ["TXNSORT", "SETSORT", "MATCHOUT", "MISMOUT", "TXNMISS", "SETMISS"])
        self.assertEqual(re.findall(r'pic x\(8\) value "([^"]+)"', EOD), count_dds)
        self.assertIn("MSGFILE(SYSOUT,VB,137,0,NOENQ)", TEMPLATE)
        self.assertIn("select cobol-log assign to COBLOG", EOD)
        self.assertIn("separators not = 1 or count-found(i) not = 0", EOD)
        self.assertIn("record-count(1) not = paired-count + record-count(5)", EOD)
        self.assertIn("record-count(2) not = paired-count + record-count(6)", EOD)
        self.assertIn("move business-code to return-code", EOD)

    def test_small_fixtures_support_documented_paths(self):
        normal, normal_set = (rows(f"test-data/normal/{kind}.txt")
                              for kind in ("TRANSACTION", "SETTLEMENT"))
        duplicate = rows("test-data/duplicate/TRANSACTION.txt")
        duplicate_set = rows("native/test-data/duplicate-settlement.txt")
        mismatch = rows("native/test-data/account-and-amount-mismatch.txt")
        mismatch_input = rows("test-data/mismatch/TRANSACTION.txt")
        one = rows("native/test-data/one-shared-record.txt")
        missing_txn, missing_set = (rows(f"test-data/missing/{kind}.txt")
                                   for kind in ("TRANSACTION", "SETTLEMENT"))
        for records in (normal, normal_set, duplicate, duplicate_set, mismatch,
                        mismatch_input, one, missing_txn, missing_set):
            self.assertTrue(valid(records))
            self.assertLessEqual(len(records), 20)
        self.assertEqual(normal, normal_set)
        self.assertEqual(set(duplicate), set(normal))
        self.assertEqual(len(duplicate) - len(set(duplicate)), 2)
        self.assertEqual(len(duplicate_set) - len(set(duplicate_set)), 1)
        self.assertEqual(mismatch[0][:10], mismatch_input[0][:10])
        self.assertNotEqual(mismatch[0][10:20], mismatch_input[0][10:20])
        self.assertEqual(mismatch[0][20:29], mismatch_input[0][20:29])
        self.assertEqual(mismatch[1][:20], mismatch_input[1][:20])
        self.assertNotEqual(mismatch[1][20:29], mismatch_input[1][20:29])
        self.assertEqual(len(set(missing_txn) - set(one)), 1)
        self.assertEqual(len(set(missing_set) - set(one)), 1)
        self.assertFalse(valid(rows("native/test-data/invalid-amount.txt")))


if __name__ == "__main__":
    unittest.main()
