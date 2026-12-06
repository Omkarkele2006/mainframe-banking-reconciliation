# Install and operate Ledgerline V3

## 1. Prerequisites

Open the lab's approved CryptoTerm 3270 profile, sign in through the site
logon screen, and enter ISPF. Use your assigned HLQ and the approved JES
class. The examples use Z73968 and class 7. The site must provide TSO CALL,
SDSF read access, DFSORT/ICETOOL, IDCAMS, IEFBR14, IEBGENER, Enterprise COBOL,
Language Environment, and IBM BPXWDYN. Storage allocation and job submission
need the corresponding site permissions.

## 2. Allocate, install, compile and link

In ISPF 3.2, allocate these libraries under the assigned HLQ. Use approved
storage classes or defaults and system-selected block sizes for FB. A PDS
requires directory space; a PDSE does not require a fixed directory size.

| Dataset | Type and attributes | Repository source and member |
|---|---|---|
| Z73968.LLV2.SRC | PDS/PDSE, FB/80 | native/cobol/LLVMENU.cbl (LLVMENU), LLVCHK.cbl (LLVCHK), LLVEOD.cbl (LLVEOD) |
| Z73968.LLV2.CNTL | PDS/PDSE, FB/80 | native/jcl/LLVBUILD.jcl (LLVBUILD), LLV2JOB.jcl (LLV2JOB) |
| Z73968.LLV2.LOAD | Program-object PDSE, RECFM U, LRECL 0 | Binder output for LLVMENU, LLVCHK and LLVEOD |
| Z73968.LOAD | Existing authorized load library | RECONCIL, the deployed module for cobol/RECONCIL.cbl |

Copy the source as text. Keep COBOL columns 1-72 and JCL columns 1-71
intact, disable editor sequence numbering, and use ISPF Browse to confirm.
Install the V3 COBOL and JCL members in the LLV2 libraries listed above.
Keep legacy source and existing run datasets separate.

In the LLVBUILD member, verify the JOB card, HLQ and the cataloged compiler
procedure. From TSO READY, submit:

    SUBMIT 'Z73968.LLV2.CNTL(LLVBUILD)'

The supplied build uses IBM's standard IGYWCL interface with COBOL.SYSIN and
LKED.SYSLMOD overrides. In SDSF check all three compile and link listings,
and confirm the three member names in the target LOAD library. If IGYWCL
is unavailable, substitute the lab's approved Enterprise COBOL
compile/link procedure and its corresponding overrides. The site procedure
name and availability are not established by this repository. The source
uses fixed format and standard AMODE 31 Enterprise COBOL, not LP(64).
[IBM IGYWCL example](https://www.ibm.com/docs/en/zos-basic-skills?topic=procedures-cobol-compile-link-procedure)

If the compile listing reports `IGYDS1089-S` on `BINARY-LONG` along with
`IGYDS1159-E`, check that all three source members are current. They use
`PIC S9(9) COMP-5` for native binary work fields. Refresh LLVMENU, LLVCHK
and LLVEOD in the SRC library, then resubmit the same LLVBUILD member.

The job uses the existing RECONCIL module read-only. If it is missing,
compile the unchanged source using the approved procedure and link it to
the authorized <HLQ>.LOAD(RECONCIL) member. Do not replace a working V1
module. For a different approved library, change the template's RECONCIL
STEPLIB only. The batch declares COBLOG as VB/137 and configures
MSGFILE(SYSOUT,VB,137,0,NOENQ) so LLVEOD can read the six DISPLAY counts.
The deployed RECONCIL must use OUTDD(SYSOUT). Confirm actual COBLOG contents
on the first run. [IBM OUTDD](https://www.ibm.com/docs/en/cobol-zos/6.4.0?topic=options-outdd)
[IBM MSGFILE](https://www.ibm.com/docs/en/zos/3.1.0?topic=ulero-msgfile)

## 3. Prepare inputs and open the menu

Allocate two fresh PS/FB/38 datasets through ISPF 3.2, e.g.
Z73968.LLV2.DEMO.POSTXN and Z73968.LLV2.DEMO.POSSET. Use ISPF 2 to enter the
fixture records from [the demo matrix](DEMO.md). Use system-selected block
sizes. Verify DSORG=PS, RECFM=FB and LRECL=38 in ISPF 3.4 dataset information
before selecting each input. This is the catalog attribute check. LLVCHK
independently opens the inputs as fixed 38-byte QSAM files and rejects
incompatible I/O, empty inputs, and malformed fields. It does not query
catalog attributes or distinguish unblocked F from FB on its own. The source
DDs omit DCB overrides so existing characteristics are used.

Use TSO READY for the menu. In an ISPF command field, prefix each command with
TSO. Use an isolated session so the DD names below do not replace another
application's allocations.

    ALLOC FI(SYSIN) DA(*)
    ALLOC FI(SYSOUT) DA(*)
    ALLOC FI(LLTMPL) DA('Z73968.LLV2.CNTL(LLV2JOB)') SHR
    CALL 'Z73968.LLV2.LOAD(LLVMENU)'

If SYSIN/SYSOUT are already bound to the terminal, reuse the existing
allocation. If the command fails, check the current DD ownership first.
The menu uses ACCEPT FROM SYSIN and DISPLAY to SYSOUT. IBM documents TSO
CALL for a fully qualified load-library member and terminal allocations via
DA(*). [IBM TSO CALL](https://www.ibm.com/docs/en/zos/3.2.0?topic=tsoe-using-call-command-run-your-application)
[IBM terminal example](https://www.redbooks.ibm.com/redbooks/pdfs/sg246366.pdf#page=498)

1. Enter the assigned HLQ and approved class when prompted.
2. Choose **1**. Enter an unused ID in the format L plus seven digits, e.g.
   L9000001, then enter the two verified, fully qualified input DSNs without
   quotes. Type CREATE.
3. The menu expands LLTMPL, checks the 71-column JCL limit, and calls IBM
   BPXWDYN to allocate a fresh PS/FB/80 RUNJCL dataset. The write uses NEW
   and has no replace or reuse option. If the ID collides, use a fresh ID
   after checking the catalog. Protect the LLTMPL member from unauthorized
   edits. [IBM BPXWDYN COBOL calling convention](https://www.ibm.com/docs/en/zos/2.5.0?topic=conventions-conventional-mvs-parameter-list)
4. Choose **2** and enter the same ID to review the saved job card, source
   DSN comments, run prefix, SORTINFO and EODRPT when accessible. Use ISPF
   3.4 to browse the complete RUNJCL
   and check that the job's output namespace is unused. Choose **0** to exit.
5. Submit the generated sequential dataset once from TSO READY. Substitute
   the ID shown by the menu:

       SUBMIT 'Z73968.LLV2.L9000001.RUNJCL'

   Never submit the unexpanded LLV2JOB template. Do not resubmit after an
   ambiguous acknowledgement. Check SDSF ST by job name (the run ID) and
   owner, then open JESJCL and match the run prefix before recording the
   actual JES ID. Only free the terminal/DD allocations created for this
   session, e.g. FREE FI(LLTMPL), when finished.

## 4. Evidence and troubleshooting

| Steps | Gate and evidence |
|---|---|
| CLAIM, INPUTCK | IEFBR14 allocates the run's BATCH marker using DISP=NEW. LLVCHK in INPUT mode checks all rows and copies them into TXNIN and SETIN. I/O, malformed records and empty inputs fail with RC 12. |
| TXNSORT, SETSORT, DUPSEL, SORTCK, DUPCNT | DFSORT orders both streams by the 10-byte key and deduplicates transactions only. ICETOOL writes duplicate settlement rows to DUPES. LLVCHK in SORTED mode checks order, unique transaction keys and input/duplicate counts, and writes SORTINFO. DUPCNT RC 8 blocks VSAM. |
| VSAMCRT, VSAMLOAD, RECONCIL | IDCAMS defines the run's 38-byte KSDS with KEYS(10 0) and loads SETSORT with REPRO. The existing COBOL module writes four output datasets and COBLOG. RC 0 is clean; RC 4 is a business discrepancy; other codes block EOD. |
| EODPREP, EODCOUNT, EODRPT | LLVEOD reads six unique counts, checks the two balance equations and writes control/draft records. Its RC must agree with RECONCIL (0 or 4). ICETOOL checks the physical counts. IEBGENER copies the draft only after all checks pass. |

Use SDSF to inspect JESJCL, JESYSMSG, and the relevant SYSOUT, TOOLMSG, and
SYSPRINT DDs. Browse the exact <HLQ>.LLV2.<RUNID>.* prefix in ISPF 3.4:
RUNJCL, BATCH, SORTINFO and EODRPT are PS/FB/80; input, sorted, duplicate
and matched rows are PS/FB/38; MISMOUT, TXNMISS and SETMISS are PS/FB/120;
COBLOG is PS/VB/137. SETTLE is the VSAM cluster, with SETDATA and SETIDX
components. EOD controls and draft are job-local sequential datasets.

A completed report can say HOLD even when EODCOUNT returns RC 0. That
means the counts agree and verify discrepancies. Missing/inconsistent
COBLOG counts or EODCOUNT RC 8 are technical failures. Preserve partial
datasets and inspect the relevant step. No automatic cleanup, in-place
reload, automatic JES polling, or automatic resubmission is performed.
BATCH reserves execution once its NEW allocation succeeds. Jobs rejected
by JES before CLAIM can leave no BATCH marker, so the operator must check
SDSF even when no marker exists. Do not remove markers to rerun a namespace.

Counts come from each run. Storage uses the template track allocations,
and the existing COBOL count fields have seven digits. There is no
monetary balancing, external settlement, or separate final-file publication.

## 5. Offline and target verification

From the repository root run:

    python -B -m unittest discover -s native/tests -v
    git diff --check

These are source and JCL contract checks. They do not invoke COBOL on z/OS,
resolve site compiler procedures, or prove TSO terminal or BPXWDYN behavior.
Perform the two acceptance runs in [the demo matrix](DEMO.md) after compiling
and linking. Retain the actual JES and dataset evidence from those runs.
