# Ledgerline V4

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
integration. V4 performs validation in COBOL and runs without Db2.

## Overview

Ledgerline reconciles 38-byte transaction and settlement records on IBM
z/OS. V4 uses fixed datasets under `Z73968.LLV4` and two submitted JCL
members. COMJCL builds all four Enterprise COBOL modules, and RUNJCL
validates, sorts, reconciles and verifies the record counts before
publishing EODRPT. The interactive COBOL console runs separately under TSO.

## Verified IBM Z Xplore results

- **COMJCL JOB06992** returned overall RC0000 with RC 00 for each COBOL
  compile and binder step.
- **RUNJCL JOB06956** returned overall RC0000 in approximately 20 seconds.
  EOD recorded 10,000 transactions, 10,000 settlements, 10,000 matches,
  zero mismatches, zero transaction-only, zero settlement-only, and SETTLED.
- **Console** launched with a single TSO CALL. Input browsing, pagination,
  dataset inventory, the reconciliation submenu and EOD report display
  were verified.

Live coverage is pending for the console's VSAM browse and keyed retrieval,
the negative 10K run, and cleanup against existing V4 outputs.

## Faculty demonstration

1. In ISPF 3.4, edit `Z73968.LLV4.CNTL(COMJCL)`, enter `SUB`, and
   verify RC0000 in SDSF.
2. Edit `Z73968.LLV4.CNTL(RUNJCL)`, enter `SUB`, and verify RC0000
   in SDSF.
3. In ISPF option 6, enter `CALL 'Z73968.LLV4.LOAD(LLVMENU)'`. Demonstrate
   options 1 through 7 and exit with option 0. The verified launch requires
   no manual DD allocations, run ID, or dataset name inputs.

See the [V4 deployment guide](v4/README.md) for allocation and upload
commands, the dataset inventory, and the expected negative result.
The previous native workflow is documented in the [V3 runbook](native/README.md)
and preserved at `v3-final-working`. The earlier web implementation is
available at `v1.0.0`.
