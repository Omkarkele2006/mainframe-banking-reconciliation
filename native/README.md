# Install and operate Ledgerline V2

## 1. Terminal and site prerequisites

1. In CryptoTerm, open the lab's approved 3270 session profile. Connect to the
   lab-provided host and port and use the lab's normal TSO logon. Enter
   credentials through the site logon screen.
2. Enter `ISPF` at the TSO READY prompt if ISPF is not already active. The
   operator needs an assigned HLQ, permission for PS and VSAM allocation,
   TSO/E REXX, JES submission, SDSF read access to their jobs, and access to
   DFSORT/ICETOOL, IDCAMS, IEFBR14, IEBGENER and the COBOL runtime.
3. The example uses the existing lab HLQ `Z73968`, class `7`, and
   `Z73968.LOAD(RECONCIL)`. Confirm availability in your ISPF session. The
   command accepts the approved HLQ, library names and class as arguments.
   The lab's previous JOB card omitted an accounting field. If the site
   requires one, use its approved JOB card fields in the installed template.

## 2. Allocate libraries and install source

In ISPF **3.2**, allocate the two source libraries below as PDS or PDSE,
RECFM FB, LRECL 80, system-determined block size, with space for the listed
members. For a PDS include directory space. Use site-approved storage
classes or allocation defaults.

| Repository file | Install as |
|---|---|
| `native/rexx/LLV2.rex` | `Z73968.LLV2.EXEC(LLV2)` |
| `native/rexx/LLV2BAT.rex` | `Z73968.LLV2.EXEC(LLV2BAT)` |
| `native/jcl/LLV2JOB.jcl` | `Z73968.LLV2.CNTL(LLV2JOB)` |
| `cobol/RECONCIL.cbl` | Existing deployed load module, or a source member such as `Z73968.LLV2.SRC(RECONCIL)` if rebuilding |

Use ISPF **2** to edit each empty member, or the lab's approved text transfer
option followed by ISPF Browse. Disable sequence numbering and preserve columns
1–71 of JCL and the first-line REXX comments. The template contains colon
placeholders. Only the expanded `RUNJCL` is a submit-ready job stream.

Reuse the known file-based COBOL load member when available. If missing,
compile the unchanged fixed-format source using the lab's Enterprise COBOL
compile/link-edit procedure. Give the compiler the source member in its
approved source DD and direct the binder output to
`Z73968.LLV2.LOAD(RECONCIL)` in an authorized load library (PDS/PDSE, RECFM U).
Use the site procedure's actual DD names and required library overrides.
Verify both compile and bind results and use that library in the invocation
below. The repository does not establish a portable cataloged compile
procedure or its site-specific libraries. Do not replace the V1 load member.

The batch capture uses Enterprise COBOL `OUTDD(SYSOUT)` and sets LE
`MSGFILE(SYSOUT,VB,137,0,NOENQ)` in the job's CEEOPTS. Confirm that the site
honors this setting and that `COBLOG` contains exactly
one occurrence of each of the six expected DISPLAY counts. If the local
compiler or LE uses a different destination, reconcile that configuration
with the batch DD before claiming EOD support. Missing or malformed counts
block report production. [IBM OUTDD](https://www.ibm.com/docs/en/cobol-zos/6.4.0?topic=options-outdd) ·
[IBM MSGFILE](https://www.ibm.com/docs/en/zos/3.1.0?topic=ulero-msgfile)

## 3. Prepare input and run

1. In ISPF **3.2**, allocate two new sequential inputs, for example
   `Z73968.LLV2.DEMO.POSTXN` and `Z73968.LLV2.DEMO.POSSET`. Use **PS, FB, LRECL
   38**, system-determined block size, and approved space. Use fresh names for
   additional fixtures. Do not edit the V1 smoke datasets.
2. In ISPF **2**, enter the fixture lines from [the demo matrix](DEMO.md) or
   use approved text-mode transfer. Verify columns 1–38 in Browse. Paste no
   headings, record numbers or blank rows. Input rules require alphanumeric
   IDs and status, and digits in the amount and date fields. The date field
   is checked structurally, without calendar or reconciliation comparison.
   FB can pad short input, so inspect the pasted bytes and the validator result.
3. Invoke the menu at TSO READY. In an ISPF command field use the same command
   prefixed with `TSO` (use READY if the panel command field is too short).

   ```text
   EXEC 'Z73968.LLV2.EXEC(LLV2)' 'Z73968 Z73968.LLV2.EXEC Z73968.LLV2.CNTL Z73968.LOAD 7' EXEC
   ```

4. Choose **1**, enter both fully qualified source DSNs without quotes, and
   note the assigned run ID. Choose **3** and type that ID to confirm. The
   menu generates the job card, saves `RUNJCL` and `INTENT`, then issues TSO
   `SUBMIT` for the exact run's sequential `RUNJCL` dataset. A command RC only
   acknowledges the request. Always continue with SDSF.
5. Exit the menu with **0**. Enter your site's SDSF option from ISPF. On **ST**
   filter to your owner and the displayed job name, and note the actual JES ID.
   Open the job and inspect JESJCL, JESMSGLG/JESYSMSG, and the step DD output.
   Verify the exact run prefix, all step RCs and the terminal completion code.
   Use the site's SDSF navigation if its panel or authorization differs.
6. Invoke the menu again, choose **2** and enter the run ID. Option **5** shows
   `SORTINFO` and `EODRPT`; option **6** records the job ID and terminal code
   you verified in SDSF. Option **7** lists cataloged run resources. Use
   ISPF **3.4**, filter to the exact prefix, and Browse the outputs and
   `COBLOG`. On a verified HOLD inspect the corresponding exception files.

## 4. Job flow and retained evidence

| Steps | Gate and evidence |
|---|---|
| CLAIM, INPUTCK | IEFBR14 reserves the run's `BATCH` dataset. REXX validates source attributes and reads the full data in 200-record chunks, copying validated records to fresh FB/38 inputs. Empty or invalid input returns 12. |
| TXNSORT, SETSORT, DUPSEL, SORTCK, DUPCNT | DFSORT orders both streams by bytes 1–10. Only transaction sort uses `SUM FIELDS=NONE`. ICETOOL writes all duplicate settlement rows to `DUPES`. REXX verifies sorted records and original/derived counts in `SORTINFO`. Nonempty `DUPES` yields RC 8 and blocks VSAM. |
| VSAMCRT, VSAMLOAD, RECONCIL | Define a new indexed KSDS with `KEYS(10 0)` and `RECORDSIZE(38 38)`; load with `REPRO`. COBOL writes `MATCHOUT` (FB/38) and `MISMOUT`, `TXNMISS`, `SETMISS` (FB/120). Its DISPLAY summary is retained in `COBLOG`. |
| EODPREP, EODCOUNT, EODRPT | REXX requires six valid COBOL counts and both count equations. Its outcome RC must agree with COBOL RC 0 or 4. ICETOOL independently checks the six physical counts using generated controls. IEBGENER copies the report to FB/80 `EODRPT` only on a successful count check. |

All created persistent datasets use `<HLQ>.LLV2.<RUNID>.<ROLE>`. `META`,
`RUNJCL`, `INTENT`, `BATCH`, `SORTINFO`, `EODRPT` and the manually recorded
`JESNOTE` are PS/FB/80. Raw inputs and sort/duplicate files are PS/FB/38.
`SETTLE` is the indexed cluster, with `SETDATA` and `SETIDX` as its named
components. `COBLOG` is PS/VB/137. The EOD draft and ICETOOL controls are
job-local temporary sequential files. Source data and source/load libraries
are read-only during the batch.

Counts come from the run, without fixed five- or 10,000-record expectations.
Actual capacity depends on SMS, extents and the existing COBOL seven-digit
count fields. The template uses five primary and five secondary tracks for
data allocations. Review authorized sizing before larger volumes. There is no
automatic deletion, replacement of a VSAM cluster, or final settlement-file
publication.

## 5. Troubleshooting and recovery

| Observation | What to inspect |
|---|---|
| Missing source/module, unavailable dataset, or collision | Check ISPF 3.4 and permissions for the exact name. An inconclusive catalog result blocks allocation. Leave existing resources intact. |
| RC 12 at INPUTCK or SORTCK | Check the step SYSTSPRT for names, attributes, record validity, order and counts. Inspect any partial run copies. |
| DUPCNT RC 8 | Browse DUPES and SORTINFO. Later steps must be flushed. This is a preflight rejection. |
| RECONCIL RC 4 | Inspect exception outputs and EOD steps. Only a verified EODRPT and supporting JES evidence give a completed business HOLD. |
| EODPREP RC 12 or EODCOUNT RC 8 | Inspect COBLOG, SYSTSPRT and TOOLMSG. No EODRPT may be accepted. |
| JCL error, abend, or submit timeout | Keep the namespace intact. Correlate using the job name, owner, RUNJCL, INTENT and SDSF. If identity or completion is unclear, retain unresolved status. Submitting through the menu again is blocked. |

The SDSF observation is manual and labeled as such in `JESNOTE`. There is no
claim of automated JES discovery or cryptographic binding of evidence. Preserve
spool according to lab policy. Protect deployed EXEC/CNTL libraries and restrict
editor access to run evidence. Do not replay RUNJCL manually. Use a fresh,
authorized run after correcting a conclusively diagnosed failure.

TSO/E EXIT propagation and EXECIO behavior are based on the IBM references for
[IKJEFT1B](https://www.ibm.com/docs/en/zos/3.1.0?topic=execution-exec-statement) and
[EXECIO](https://www.ibm.com/docs/en/zos/3.1.0?topic=commands-execio).
