from pathlib import Path
import re
import unittest

V4 = Path(__file__).resolve().parents[1]
ROOT = V4.parent
JCL = (V4 / "jcl/RUNJCL.jcl").read_text()
BUILD = (V4 / "jcl/COMJCL.jcl").read_text()
MENU = (V4 / "cobol/LLVMENU.cbl").read_text()
CHECK = (V4 / "cobol/LLVCHK.cbl").read_text()
EOD = (V4 / "cobol/LLVEOD.cbl").read_text()
RESULTS = {"TXNSORT", "SETSORT", "DUPES", "SORTINFO", "MATCHOUT",
           "MISMOUT", "TXNMISS", "SETMISS", "COBLOG", "EODRPT"}


def fixture(name):
    records = (ROOT / "test-data/demo-10k" / (name + ".txt")).read_bytes().splitlines()
    assert len(records) == 10_000
    assert all(re.fullmatch(rb"[a-zA-Z0-9]{20}[0-9]{17}[a-zA-Z0-9]", row)
               for row in records)
    keyed = {row[:10]: row[10:29] for row in records}
    assert len(keyed) == len(records)
    return keyed


class V4Contract(unittest.TestCase):
    def test_fixture_expectations_not_embedded_in_batch(self):
        txns = fixture("positive-transactions")
        self.assertEqual(txns, fixture("positive-settlements"))
        self.assertEqual(txns, fixture("negative-transactions"))
        settlements = fixture("negative-settlements")
        self.assertEqual(txns.keys(), settlements.keys())
        differences = [key for key in txns if txns[key] != settlements[key]]
        self.assertEqual((len(txns) - len(differences), len(differences)), (9990, 10))
        self.assertNotIn("10000", EOD + JCL)

    def test_build_contains_all_native_members(self):
        names = {"LLVCHK", "LLVEOD", "LLVMENU", "RECONCIL"}
        self.assertEqual({path.stem for path in (V4 / "cobol").glob("*.cbl")}, names)
        self.assertEqual(set(re.findall(r"LLV4.SRC\((\w+)\)", BUILD)), names)
        self.assertEqual(set(re.findall(r"LLV4.LOAD\((\w+)\)", BUILD)), names)
        self.assertIn("OUTDD(SYSOUT)", BUILD)
        self.assertNotIn("goback", CHECK.split("       bad-record.")[1].split("       require-ok.")[0])

    def test_fixed_format_and_two_executable_decks(self):
        self.assertEqual({p.name for p in (V4 / "jcl").iterdir()},
                         {"COMJCL.jcl", "RUNJCL.jcl"})
        for name, text in (("COMJCL", BUILD), ("RUNJCL", JCL)):
            self.assertRegex(text, rf"^//{name} +JOB .*CLASS=7\n")
            self.assertNotRegex(text, r":[A-Z]+:|LLV[23]|ZXP\.PUBLIC")
            self.assertTrue(all(len(line) <= 71 for line in text.splitlines()))
        for path in (V4 / "cobol").glob("*.cbl"):
            self.assertTrue(all(len(line) <= 72 and "\t" not in line
                                for line in path.read_text().splitlines()), path)

    def test_repeat_cleanup_is_exact_and_preserves_inputs(self):
        self.assertEqual(set(re.findall(r"DSN=Z73968\.LLV4\.(\w+),DISP=\(MOD,DELETE,KEEP\)", JCL)), RESULTS)
        self.assertEqual(set(re.findall(r"DSN=Z73968\.LLV4\.(\w+),(?:\n// +)?DISP=\(NEW,CATLG,KEEP\)", JCL)), RESULTS)
        self.assertEqual(re.findall(r"^    DELETE (.+)$", JCL, re.M),
                         ["Z73968.LLV4.SETTLE CLUSTER"])
        self.assertIn("IF LASTCC = 4 THEN SET MAXCC = 0", JCL)
        self.assertIn("IDC3012I ENTRY Z73968.LLV4.SETTLE NOT FOUND", CHECK)
        self.assertIn("IDC0550I ENTRY (C) Z73968.LLV4.SETTLE DELETED", CHECK)
        self.assertIn("DSN=Z73968.LLV4.TXNIN,DISP=OLD", JCL)

    def test_catalog_listing_matches_variable_record_reader(self):
        sysprint = JCL.split("//SYSPRINT DD DSN=&&CATLOG", 1)[1]
        self.assertIn("DCB=(RECFM=VBA,LRECL=125,BLKSIZE=0)",
                      sysprint.split("//SYSIN", 1)[0])
        self.assertIn("//CATLOG   DD DSN=*.CLEANVS.SYSPRINT", JCL)
        fd = CHECK.split("fd  catalog-log", 1)[1].split("working-storage", 1)[0]
        self.assertRegex(fd, r"recording mode is V\s+record is varying "
                            r"in size from 1 to 121 characters\s+"
                            r"depending on catalog-length\.")
        self.assertIn("catalog-line pic x(121).", fd)
        self.assertIn("catalog-control-only pic x.", fd)
        self.assertRegex(CHECK, r"perform require-ok\s+if catalog-length > 1"
                                r"\s+perform check-catalog-line")
        self.assertIn("catalog-text-length = catalog-length - 1", CHECK)
        self.assertRegex(CHECK, r"evaluate function trim\(\s+"
                                r"catalog-line\(2:catalog-text-length\)\)")
        self.assertRegex(CHECK, r"if catalog-result = 1\s+move 0 to "
                                r"return-code\s+else[^.]+move 12 to return-code")

    def test_step_dependencies(self):
        chain = ("CLEANPS CLEANVS CATCHECK INPUTCK TXNSORT SETSORT DUPSEL "
                 "SORTCK DUPCNT VSAMCRT VSAMLOAD RECONCIL").split()
        filters = []
        steps = {}
        card = False
        for line in JCL.splitlines():
            if card:
                self.assertFalse(line.startswith("//"), line)
                card = line != "/*"
            elif re.search(r"DD \*$", line):
                card = True
            elif match := re.match(r"//(\w+) +IF (.*)", line):
                filters.append(match[2])
                self.assertLessEqual(len(filters), 15)
            elif line.startswith("//             (RECONCIL"):
                filters[-1] += line[2:].strip()
            elif line == "//         ELSE":
                filters[-1] = "ELSE " + filters[-1]
            elif line == "//         ENDIF":
                filters.pop()
            elif match := re.match(r"//(\w+) +EXEC ", line):
                steps[match[1]] = filters[:]
        self.assertFalse(card)
        self.assertEqual(filters, [])
        for i, name in enumerate(chain):
            self.assertEqual(steps[name], [f"({previous}.RC = 0) THEN" for previous in chain[:i]])
        self.assertIn("DUPCNT.RC = 0", " ".join(steps["VSAMCRT"]))
        self.assertIn("RECONCIL.RC = 4 & EODPREP.RC = 4", steps["EODCOUNT"][-1])
        self.assertEqual(steps["EODRPT"][-1], "(EODCOUNT.RC = 0) THEN")
        self.assertIn("ELSE", steps["BADAGREE"][-1])
        self.assertEqual(JCL.count("SUM FIELDS=NONE"), 1)
        self.assertIn("COUNT FROM(DUPIN) NOTEQUAL(0) RC8", JCL)
        self.assertNotIn("REPLACE", JCL)

    def test_menu_browses_and_reads_the_actual_ksds(self):
        self.assertEqual(set(re.findall(r"when '(\d)'", MENU.split("       prepare-terminal.")[0])),
                         set("01234567"))
        self.assertIn("organization indexed access mode dynamic", MENU)
        self.assertIn("read settlement-file next record into row-text", MENU)
        self.assertIn("read settlement-file key is settlement-key", MENU)
        self.assertIn("when '23' display 'Transaction ID not found.'", MENU)
        self.assertIn("if page-count = 5 perform next-page end-if", MENU)

    def test_menu_uses_standard_tso_input_and_output(self):
        self.assertIn("CBL OUTDD(SYSOUT)", MENU)
        self.assertIn("accept choice from sysin", MENU)
        self.assertNotIn("upon console", MENU.lower())
        self.assertIn("BPXWDY2", MENU)
        startup = MENU.split("       prepare-terminal.", 1)[1]
        startup = startup.split("       show-menu.", 1)[0]
        self.assertRegex(startup, r"move 'SYSOUT' to dd-name\s+"
                                  r"perform ensure-terminal-dd\s+"
                                  r"if alloc-rc = 0\s+move 'SYSIN' to dd-name")
        self.assertRegex(startup, r"if alloc-rc = 0 and dd-info-text\(1:6\) "
                                  r"= dd-name\s+exit paragraph\s+end-if")
        self.assertIn("TU(00280000) CLOSE MSG(WTP)", startup)
        self.assertNotIn("REUSE", startup)
        self.assertNotRegex(MENU, r"move 'SYS(?:IN|OUT)' to dd-name\s+perform free-dd")

    def test_eod_uses_observed_counts_and_validates_vb_contract(self):
        self.assertIn("record is varying in size from 1 to 133", EOD)
        self.assertIn("log-short-record pic x.", EOD)
        self.assertIn("MSGFILE(SYSOUT,VB,137,0,NOENQ)", JCL)
        self.assertIn("move \"SETTLED\" to decision", EOD)
        self.assertIn("move \"HOLD\" to decision", EOD)
        self.assertIn("record-count(4) > 0 or record-count(5) > 0 or", EOD)
        self.assertIn('") NOTEQUAL(" record-count(i) ") RC8"', EOD)
        self.assertEqual(set(re.findall(r'pic x\(8\) value "(\w+)"', EOD)),
                         {"TXNSORT", "SETSORT", "MATCHOUT", "MISMOUT", "TXNMISS", "SETMISS"})


if __name__ == "__main__":
    unittest.main()
