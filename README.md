# Ledgerline V3

**Mainframe-Based Banking Transaction Reconciliation and EOD Settlement Validation System**

## Project details

| | |
|---|---|
| Project group | TY MT B2 5 |
| Institute | BRAC(T)'s Vishwakarma Institute of Technology, Pune |
| Department | Computer Engineering, TY Division F |
| Course | Mainframe Technology (ID3002), PEC-I |
| Academic year | 2026–27, Semester I |
| Mentor | Mr. Y. K. Sharma |
| Team | Om Karkele, Kartik Mandhane, Atharv Katkar, Krushna Kodgirwar |
| Repository | [Ledgerline on GitHub](https://github.com/Omkarkele2006/mainframe-banking-reconciliation) |

## Work contributions

| Team member | Course project contribution | Related files in the V3 workflow |
|---|---|---|
| **Om Karkele** | Batch JCL, job sequencing and return-code gates, EOD record-count validation, and end-to-end integration (A1 and A4). | [Batch template](native/jcl/LLV2JOB.jcl) and [EOD preparation](native/cobol/LLVEOD.cbl) |
| **Kartik Mandhane** | COBOL reconciliation by transaction ID, account and amount checks, file-status handling, and matched, mismatched and missing-record outputs (A2). | [Reconciliation program](cobol/RECONCIL.cbl) |
| **Atharv Katkar** | Fixed-width input layouts and test fixtures, DFSORT ordering and transaction deduplication, and input/output count checks (A1). | [Record layout](docs/RECORD_LAYOUT_PROPOSAL.md), [DFSORT controls](sort/), and [test fixtures](test-data/) |
| **Krushna Kodgirwar** | Input validation and preprocessing, and VSAM KSDS setup and loading for settlement records (A3 and VSAM extension). | [COBOL validation in V3](native/cobol/LLVCHK.cbl) and [IDCAMS steps in the batch template](native/jcl/LLV2JOB.jcl) |

The original work distribution included REXX validation and planned Db2
integration. V3 performs validation in COBOL and runs without Db2.

## Overview

Ledgerline reconciles 38-byte transaction and settlement records on IBM
z/OS. Operators open the COBOL menu in CryptoTerm, generate a run-specific
JCL deck, submit it through TSO, and review the results in SDSF and ISPF.
V3 runs with Enterprise COBOL, JCL and IBM z/OS utilities. It requires no
REXX, web application, or database.

## Run on IBM Z Xplore

1. Verify that `Z73968.LLV2.SRC` contains `LLVMENU`, `LLVCHK` and `LLVEOD`,
   and `Z73968.LLV2.CNTL` contains `LLVBUILD` and `LLV2JOB`. The batch also
   uses the existing `Z73968.LOAD(RECONCIL)` load module.
2. If updating only the menu, run this from PowerShell at the repository
   root using the configured Zowe profile. Zowe is a deployment option.

   ```powershell
   zowe zos-files upload file-to-data-set "native/cobol/LLVMENU.cbl" "Z73968.LLV2.SRC(LLVMENU)" --zosmf-profile zosmf --rfj
   ```

3. At TSO READY, run `SUBMIT 'Z73968.LLV2.CNTL(LLVBUILD)'` and check
   the individual compile and link results in SDSF. Prepare two distinct,
   nonempty PS/FB/38 input datasets. The clean fixture pair is in
   [test-data/normal](test-data/normal/).
4. At TSO READY, run the following. Reuse any `SYSIN` or `SYSOUT` DD
   already allocated to the terminal. From an ISPF command field, prefix
   each command with `TSO `.

   ```text
   ALLOC FI(SYSIN) DA(*)
   ALLOC FI(SYSOUT) DA(*)
   ALLOC FI(LLTMPL) DA('Z73968.LLV2.CNTL(LLV2JOB)') SHR
   CALL 'Z73968.LLV2.LOAD(LLVMENU)'
   ```

5. Enter `Z73968` and the approved job class (`7` in the supplied build).
   Choose **1**, enter an unused ID such as `L9000001`, enter both input
   dataset names without quotes, then type `CREATE`. Choose **2** to
   review the run and **0** to exit. Browse the full generated deck in
   ISPF 3.4 before submitting it.
6. Submit the generated dataset once, using the actual run ID:
   `SUBMIT 'Z73968.LLV2.L9000001.RUNJCL'`. **`LLV2JOB` is a template.**
   Submitting that member directly sends unresolved placeholders to JES
   and fails JCL conversion. If submission is uncertain, check SDSF before
   retrying.

## Results and verification

The batch validates both inputs, sorts them and removes duplicate
transaction IDs. Duplicate settlement keys stop the run before VSAM
creation. IDCAMS defines and loads the run-specific settlement KSDS.
`RECONCIL` pairs records by ID and compares account and amount. `LLVEOD`
checks the six reconciliation counts, ICETOOL verifies them against the
datasets, and IEBGENER copies the validated report to `EODRPT`.

| Case | Expected result |
|---|---|
| Clean five-record pair | Five matches, `CC 0000`, `EODRPT` says `SETTLED`. |
| Business discrepancies | `RECONCIL` and `EODPREP` return 4. If count checks pass and the report is written, `EODRPT` says `HOLD`. |
| Duplicate settlement keys | `DUPCNT` returns 8. VSAM and reconciliation do not run. |

Use SDSF to check the JES job ID and step return codes. In ISPF 3.4, browse
`SORTINFO`, the reconciliation outputs and `EODRPT` under
`Z73968.LLV2.<RUNID>`. `SETTLED` is a record-level decision. No funds move.

The latest menu fix expands the template in an 80-byte working-storage
buffer and writes to `RUNJCL` only after the output file opens successfully.
The native tests cover this sequence and fixed-format source constraints.
Confirm the updated menu with an IBM compile/link and a fresh `CREATE`
run on z/OS.

```powershell
python -B -m unittest discover -s native/tests -v
git diff --check
```

## Documentation

- [Install and run](native/README.md) covers compilation, dataset allocation,
  terminal invocation, submission and SDSF verification.
- [Demonstration cases](native/DEMO.md) give fixtures, expected step codes,
  counts and outcomes.
- [Word user guide](LEDGERLINE_USER_GUIDE.docx) covers the complete operator workflow.

The V3 deployment retains the `LLV2` library names and V2 menu banner.
The earlier web implementation remains available at `v1.0.0`, and the
native V2 baseline remains on `v2-native-mainframe`.
