# Ledgerline V4

V4 runs on z/OS with Enterprise COBOL, JCL, and IBM utilities. Submit
COMJCL once to build four modules, then submit RUNJCL from the beginning
for each demonstration. Launch the read-only console separately under TSO.

## Verified on IBM Z Xplore

| Check | Observed result |
|---|---|
| COMJCL, JOB06992 | All four COBOL compile and binder steps RC 00. Overall RC0000. |
| RUNJCL, JOB06956 | Overall RC0000 in approximately 20 seconds. |
| Reconciliation | 10,000 transactions, 10,000 settlements, 10,000 matches, zero mismatches, zero transaction-only and zero settlement-only records. |
| EOD | SETTLED. |
| Interactive console | Single TSO CALL from ISPF option 6. Input browsing, pagination, dataset inventory, reconciliation submenu and EOD report display were verified. |

Live coverage is pending for menu options 3 and 4 (sequential browsing
and keyed retrieval through the console), the negative 10K run, and
repeat-run cleanup against existing V4 outputs.

## Fixed datasets

All permanent names below start with `Z73968.LLV4.`. Catalog and SMS
settings follow the assigned IBM Z Xplore environment.

| Suffix | Organization / record attributes | Purpose |
|---|---|---|
| SRC | PDSE LIBRARY, PO, FB/80, BLKSIZE 27920, 50 + 5 tracks | LLVMENU, LLVCHK, RECONCIL, LLVEOD sources |
| CNTL | PDSE LIBRARY, PO, FB/80, BLKSIZE 27920, 50 + 5 tracks | COMJCL and RUNJCL members |
| LOAD | Program-object PDSE, RECFM U, LRECL 0, 10 + 1 tracks | Binder output for the four programs |
| TXNIN, SETIN | PS, FB/38, BLKSIZE 27968, 30 + 3 tracks | Original 10K inputs |
| TXNSORT, SETSORT | PS, FB/38 | Ordered inputs, with transaction IDs deduplicated |
| DUPES | PS, FB/38 | All records with duplicate settlement keys |
| SETTLE | Indexed VSAM KSDS, 38-byte records, key length 10 at offset 0 | Cataloged settlement cluster |
| SETDATA, SETIDX | VSAM data and index components | Created and removed with SETTLE |
| MATCHOUT | PS, FB/38 | Matched transaction records |
| MISMOUT, TXNMISS, SETMISS | PS, FB/120 | Mismatched, transaction-only and settlement-only records |
| SORTINFO, EODRPT | PS, FB/80 | Sort audit counts and validated EOD report |
| COBLOG | PS, VB/137 | COBOL six-count log, with up to 133 bytes of text per record |

Job-local datasets are CATLOG (VBA/125 IDCAMS listing), CHKCTL and DRAFT
(both FB/80). CATLOG's LRECL includes a four-byte RDW and up to 121 bytes
delivered to COBOL. CATCHECK skips the first payload byte, which is the
ASA carriage-control character, and reads the message within the actual
record length. Input field widths are 10, 10, 9, 8 and 1 bytes for ID,
account, amount, date and status respectively.

## Manual deployment

Run these PowerShell commands from the repository root with the authorized
`zosmf` profile. Allocate each target once and inspect its returned
attributes. Uploads target only the named V4 members and inputs. Use text
transfer for the fixed-width files.

The original 1-track source/control PDSE sizing caused member-write
HTTP 500 and permanent directory-block I/O errors. Use the verified
50-track primary and 5-track secondary allocation for both libraries.

```powershell
zowe zos-files create data-set-classic Z73968.LLV4.SRC --data-set-type LIBRARY --size 50TRK --secondary-space 5 --record-format FB --record-length 80 --block-size 27920 --attributes --zosmf-profile zosmf
zowe zos-files create data-set-classic Z73968.LLV4.CNTL --data-set-type LIBRARY --size 50TRK --secondary-space 5 --record-format FB --record-length 80 --block-size 27920 --attributes --zosmf-profile zosmf
zowe zos-files create data-set-binary Z73968.LLV4.LOAD --data-set-type LIBRARY --size 10TRK --secondary-space 1 --record-format U --record-length 0 --attributes --zosmf-profile zosmf
zowe zos-files create data-set-sequential Z73968.LLV4.TXNIN --size 30TRK --secondary-space 3 --record-format FB --record-length 38 --block-size 27968 --attributes --zosmf-profile zosmf
zowe zos-files create data-set-sequential Z73968.LLV4.SETIN --size 30TRK --secondary-space 3 --record-format FB --record-length 38 --block-size 27968 --attributes --zosmf-profile zosmf

zowe zos-files upload file-to-data-set "v4/cobol/LLVMENU.cbl" "Z73968.LLV4.SRC(LLVMENU)" --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "v4/cobol/LLVCHK.cbl" "Z73968.LLV4.SRC(LLVCHK)" --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "v4/cobol/RECONCIL.cbl" "Z73968.LLV4.SRC(RECONCIL)" --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "v4/cobol/LLVEOD.cbl" "Z73968.LLV4.SRC(LLVEOD)" --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "v4/jcl/COMJCL.jcl" "Z73968.LLV4.CNTL(COMJCL)" --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "v4/jcl/RUNJCL.jcl" "Z73968.LLV4.CNTL(RUNJCL)" --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "test-data/demo-10k/positive-transactions.txt" Z73968.LLV4.TXNIN --encoding IBM-1047 --zosmf-profile zosmf --rfj
zowe zos-files upload file-to-data-set "test-data/demo-10k/positive-settlements.txt" Z73968.LLV4.SETIN --encoding IBM-1047 --zosmf-profile zosmf --rfj
```

If site allocation defaults or the CLI reject the LOAD attributes, use
ISPF 3.2 to allocate a program-object PDSE with RECFM U, LRECL 0,
and 10 primary plus 1 secondary track.
See the [Zowe allocation options](https://docs.zowe.org/stable/web_help/docs/zowe_zos-files_create)
and [text upload syntax](https://docs.zowe.org/stable/CLIReference_Zowe.pdf#page=1491).

## Faculty demonstration

1. In ISPF 3.4, open `Z73968.LLV4.CNTL(COMJCL)` in Edit, type `SUB` and
   press Enter. Confirm overall RC0000 in SDSF.
2. Open `Z73968.LLV4.CNTL(RUNJCL)` in Edit, type `SUB` and press Enter.
   Confirm overall RC0000 in SDSF. Use the positive 10K fixtures in
   TXNIN and SETIN and verify the published EOD counts.
3. In ISPF option 6, run `CALL 'Z73968.LLV4.LOAD(LLVMENU)'`. The verified
   launch takes one command with no manual DD allocation, run ID, or
   input dataset names.
4. Demonstrate options 1 and 2 for input browsing, 3 for KSDS browsing,
   4 for a 10-character transaction ID lookup, 5 for dataset inventory,
   6 for the four reconciliation outputs, and 7 for EODRPT. Enter N for
   the next page of up to five records, or press Enter to return.
5. Choose option 0 to exit.

For a separate negative test, preserve the positive evidence first.
Upload `test-data/demo-10k/negative-settlements.txt` to SETIN using the
same text-upload command and submit RUNJCL from the beginning. Expect
9,990 matches, 10 mismatches, zero missing records, RC 4 in RECONCIL and
EODPREP, and HOLD after the count checks pass. Restore the positive
settlement fixture before the faculty demonstration.

The menu uses standard COBOL DISPLAY routed to SYSOUT and ACCEPT from
SYSIN. It checks both DDs with BPXWDY2 and reuses existing allocations.
For each missing DD it requests a TSO terminal allocation using DALTERM,
with CLOSE so z/OS releases that allocation when Language Environment
closes the file. It opens the output route first and requests allocation
failure messages through MSG(WTP).

If automatic allocation fails, allocate only the missing DD from ISPF
option 6, then call the menu. For example, if only SYSOUT is missing:

```text
ALLOC FI(SYSOUT) DA(*)
CALL 'Z73968.LLV4.LOAD(LLVMENU)'
```

Use `ALLOC FI(SYSIN) DA(*)` for missing input. If both DDs need manual
allocation, issue both ALLOC commands before CALL. If an existing DD
is bound to a file rather than the terminal, use a fresh TSO session or
correct that allocation before calling the menu.

[IBM dynamic allocation](https://www.ibm.com/docs/en/zos/3.1.0?topic=output-requesting-dynamic-allocation)
and [COBOL DISPLAY routing](https://www.ibm.com/docs/en/cobol-zos/6.5.0?topic=options-outdd)
describe the services used. The fallback is for sessions where terminal
allocation fails or the existing DDs are redirected.

## Repeat runs and diagnosis

RUNJCL replaces prior V4 results. Preserve their JES IDs and export any
evidence you need before a rerun. Submit one run at a time, from the
beginning. CLEANPS takes the fixed inputs with DISP=OLD and uses IEFBR14
with MOD/DELETE on an exact list of sequential outputs only. CLEANVS
checks the fixed cluster and deletes it through IDCAMS if present.
The RC 4 LISTCAT path can continue only when CATCHECK sees the expected
absence or deletion evidence for this cluster. Delete failures are
retained. A conflicting orphan component prevents a subsequent DEFINE.

After cleanup, the flow is INPUTCK, TXNSORT, SETSORT, DUPSEL, SORTCK,
DUPCNT, VSAMCRT, VSAMLOAD, RECONCIL, EODPREP, EODCOUNT and EODRPT.
DUPCNT RC 8 blocks VSAM. Invalid inputs and inconsistent reconciliation
evidence return technical failures. EODRPT is copied only when
reconciliation and EOD agree on RC 0 or 4 and ICETOOL confirms all six
physical counts. Inspect actual SDSF step codes after each run, including
CATCHECK SYSOUT for the catalog messages and EODCOUNT TOOLMSG for counts.

Offline commands from the repository root:

```powershell
python -B -m unittest discover -s v4/tests -v
python -B -m unittest discover -s native/tests -v
git diff --check
```

Offline checks cover fixture contents and source contracts. Live
coverage is recorded above by job ID and observed menu behavior.
