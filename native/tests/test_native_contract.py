"""Offline checks for the native template and fixtures. No z/OS calls."""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]
NATIVE = ROOT / "native"
TEMPLATE = (NATIVE / "jcl/LLV2JOB.jcl").read_text(encoding="ascii")
MENU = (NATIVE / "rexx/LLV2.rex").read_text(encoding="ascii")
BATCH = (NATIVE / "rexx/LLV2BAT.rex").read_text(encoding="ascii")


def render_template():
    prefix = "LABUSER1.LLV2.L1234567"
    longest_dsn = "LABUSER1.ABCDEFGH.ABCDEFGH.ABCDEFGH.ABCDEF.X"
    assert len(longest_dsn) == 44
    values = dict(JOB="L1234567", CLASS="7", P=prefix, LOAD=longest_dsn,
                  EXEC=longest_dsn, TXN=longest_dsn, SET=longest_dsn)
    return re.sub(r":([A-Z]+):", lambda match: values[match[1]], TEMPLATE)


def rows(relative_path):
    return (ROOT / relative_path).read_bytes().splitlines()


def valid(records):
    pattern = rb"[A-Za-z0-9]{20}[0-9]{17}[A-Za-z0-9]"
    return bool(records) and all(re.fullmatch(pattern, record) for record in records)


class NativeContract(unittest.TestCase):
    def test_all_sources_fit_fb80_and_generated_jcl_fits_column_71(self):
        for source in (MENU, BATCH, TEMPLATE):
            self.assertTrue(all(len(line) <= 80 for line in source.splitlines()))
        jcl = render_template()
        self.assertTrue(jcl.startswith("//L1234567 JOB "))
        self.assertTrue(all(len(line) <= 71 for line in jcl.splitlines()))
        self.assertNotIn(":", jcl)
        self.assertNotRegex(jcl, r"ZXP\.PUBLIC|\.BANK\.|\bREPLACE\b|DISP=MOD")
        self.assertCountEqual(set(re.findall(r":([A-Z]+):", TEMPLATE)),
                              set(re.findall(r"'\:([A-Z]+)\:'", MENU)))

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
        manifest = MENU[MENU.index("roles ="):MENU.index("do forever")]
        for name in [*writes, "SETTLE", "SETDATA", "SETIDX"]:
            self.assertRegex(manifest, rf"\b{name}\b")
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
        self.assertIn("COUNT FROM('dd') NOTEQUAL('values.i') RC8", BATCH)
        self.assertIn("if values.4 + values.5 + values.6 > 0 then do", BATCH)
        self.assertIn("decision = 'HOLD'", BATCH)

    def test_submit_is_single_and_after_reservation(self):
        self.assertEqual(MENU.count('"SUBMIT '), 1)
        intent = MENU.index("if writeNew(prefix'.INTENT') = 0 then return")
        reservation = MENU.index("if writeNew(prefix'.RUNJCL') = 0 then return")
        self.assertLess(reservation, intent)
        self.assertLess(intent, MENU.index('"SUBMIT '))
        self.assertIn("NEW CATALOG DSORG(PS)", MENU)

    def test_no_quoted_rexx_literals_are_followed_by_a_call_parenthesis(self):
        literal = re.compile(r"""'(?:[^']|'')*'|"(?:[^"]|"")*["]""")
        for name, source in (("LLV2", MENU), ("LLV2BAT", BATCH)):
            for number, line in enumerate(source.splitlines(), 1):
                with self.subTest(member=name, line=number):
                    for token in literal.finditer(line):
                        self.assertNotEqual(line[token.end():token.end() + 1], "(", line)

    def test_computed_sort_count_and_jes_rc_use_explicit_concatenation(self):
        self.assertIn("'TRANSACTION DUPLICATES ELIMINATED=' || (rawt-txns)", BATCH)
        self.assertIn("strip(buf.4) <> ('RECONCIL RC=' || (outcome+0))", MENU)

    def test_eod_reads_actual_cobol_labels_and_checks_all_six_dds(self):
        cobol = (ROOT / "cobol/RECONCIL.cbl").read_text(encoding="ascii")
        display = re.findall(r'DISPLAY "([A-Z -]+):\s*" WS-(?:COUNT-[TS]|MATCH|MISMATCH|TONLY|SONLY)', cobol)
        self.assertEqual(len(display), 6)
        self.assertEqual(re.findall(r"labels\.\d = '([^']+)'", BATCH), display)
        count_jcl = TEMPLATE.split("//EODCOUNT EXEC", 1)[1].split("//IFCOUNTS IF", 1)[0]
        count_dds = re.findall(r"//(\w+)\s+DD DSN=:P:\.\1,DISP=SHR", count_jcl)
        self.assertEqual(count_dds, ["TXNSORT", "SETSORT", "MATCHOUT", "MISMOUT", "TXNMISS", "SETMISS"])
        self.assertIn("ddnames = '" + " ".join(count_dds) + "'", BATCH)
        self.assertIn("MSGFILE(SYSOUT,VB,137,0,NOENQ)", TEMPLATE)
        self.assertIn("EXECIO 100 DISKR COBLOG (STEM LOG. FINIS", BATCH)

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
