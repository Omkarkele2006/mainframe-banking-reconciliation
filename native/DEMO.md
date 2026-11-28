# Native evaluation and test matrix

All input fixtures below contain at most seven records. Paths are relative to
the repository root. Allocate a different pair of PS/FB/38 source files as
needed and create a fresh Ledgerline run for every submission.

Count order in the table is **sorted transactions / sorted settlements /
matched / mismatched / transaction-only / settlement-only**. `RC` refers to
the named step; use the terminal JES code and step details to verify the outcome.

| Case | Transaction / settlement fixtures | Expected evidence |
|---|---|---|
| All matched | `test-data/normal/TRANSACTION.txt` / `test-data/normal/SETTLEMENT.txt` | `5/5/5/0/0/0`, RECONCIL 0, EODCOUNT and EODRPT 0, job CC 0000, SETTLED. |
| Transaction duplicates | `test-data/duplicate/TRANSACTION.txt` / `test-data/duplicate/SETTLEMENT.txt` | Original transaction count 7, sorted count 5, duplicates eliminated 2. `5/5/5/0/0/0`, clean RCs and SETTLED. |
| Account and amount mismatch | `test-data/mismatch/TRANSACTION.txt` / `native/test-data/account-and-amount-mismatch.txt` | `2/2/0/2/0/0`, RECONCIL and EODPREP 4, EODCOUNT and EODRPT 0, job CC 0004, HOLD. Inspect both rows in MISMOUT. |
| Missing settlement | `test-data/missing/TRANSACTION.txt` / `native/test-data/one-shared-record.txt` | `2/1/1/0/1/0`, RECONCIL 4, job CC 0004, HOLD and one TXNMISS record. |
| Missing transaction | `native/test-data/one-shared-record.txt` / `test-data/missing/SETTLEMENT.txt` | `1/2/1/0/0/1`, RECONCIL 4, job CC 0004, HOLD and one SETMISS record. |
| Settlement duplicate | `test-data/normal/TRANSACTION.txt` / `native/test-data/duplicate-settlement.txt` | TXNSORT 5, SETSORT 6, DUPES 2 rows for the repeated key, DUPCNT RC 8. No VSAM, COBOL or EOD report. |
| Invalid record or attributes | `native/test-data/invalid-amount.txt` / `native/test-data/one-shared-record.txt`; alternatively allocate a disposable input with a different LRECL | The valid-width record with a nondigit amount reaches INPUTCK and returns 12; wrong attributes are rejected by the menu before submission. No sort or EOD report. |
| EOD count failure | Normal pair above, using the isolated template exercise below | RECONCIL RC 0 with `5/5/5/0/0/0`, EODCOUNT RC 8, EODRPT flushed. Technical validation failure and no SETTLED report. |

All completed reconciliation jobs should catalog the four output datasets,
including zero-record exception or match outputs where applicable. All
completed EOD jobs should produce a single PS/FB/80 EODRPT. The negative
discrepancy cases demonstrate why a correct count check and the settlement
decision are separate.

## Isolated EOD count-rejection exercise

For an **authorized** failure test, copy the installed template into
`<HLQ>.LLV2.TESTCNTL(LLV2JOB)`, a separate FB/80 control library. In the
`EODCOUNT` step only, change the source of its `MATCHOUT` input DD from
`:P:.MATCHOUT` to `:P:.MISMOUT`, retaining `DISP=SHR`. Keep the COBOL DD
and all output targets unchanged. Invoke the menu with TESTCNTL as the
third argument, use the clean five-row input pair, and create a fresh run.
This deliberately points the check for five matches at the empty mismatch
file. Verify the resulting discrepancy in TOOLMSG and the flushed EODRPT
step in SDSF. Use the normal CNTL library for subsequent runs. No existing
run data needs to be altered.

## Professor-facing sequence

1. Show the CryptoTerm TSO menu and two small inputs in ISPF. Demonstrate
   creating the run and explain the 38-byte layout and catalog isolation.
2. Submit one clean run. In SDSF show the actual JES ID, predecessor gates,
   the VSAM creation/load and all required step codes. In ISPF Browse show
   SORTINFO, MATCHOUT and EODRPT. Record the observed terminal result.
3. Submit either the business mismatch case for a verified HOLD or the
   duplicate settlement case to show VSAM being blocked. Explain the other
   outcome using the matrix if time is limited.

| Assignment topic | Demonstration |
|---|---|
| Dataset creation, PS/PDS and DFSORT | ISPF allocation and editing, source members, TXNSORT/SETSORT, SORTINFO and duplicate fixtures. |
| COBOL and exception processing | Reused RECONCIL source and load module, VSAM settlement input, six counts and the four outputs. |
| REXX validation and automation | Interactive LLV2 menu, LLV2BAT field/attribute checks, sorted validation, native submission reservation and manual JES observation. |
| JCL and EOD | IEFBR14 namespace marker, nested IF gates, independent ICETOOL checks and conditional IEBGENER report creation. |

Record the run prefix, JES ID, terminal code, relevant step codes, TOOLMSG
and selected outputs for each executed case. This matrix is an acceptance
plan. It does not record executed results.
