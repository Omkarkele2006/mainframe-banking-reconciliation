# Ledgerline V2

Ledgerline reconciles fixed-width transaction and settlement records on IBM
z/OS. Operators use the native TSO/E REXX menu through an ISPF terminal session
such as CryptoTerm. Processing uses JCL, DFSORT, ICETOOL, IDCAMS, VSAM and the
existing COBOL program. The menu has no external runtime dependencies.

## Start here

- [Deployment and operator guide](native/README.md) covers libraries, input
  preparation, menu invocation, SDSF evidence and recovery.
- [Demonstration matrix](native/DEMO.md) gives the input pairs, expected counts,
  job codes and decisions. The fixtures are fictional.
- Run the local static suite with
  `python -B -m unittest discover -s native/tests -v`. Python is used solely
  for repository checks.

## V1 and V2

| | V1 | V2 |
|---|---|---|
| Operator interface | React console with Express, MongoDB and Zowe CLI | TSO/E REXX menu and SDSF |
| Batch control | Separate submitted jobs with API verification | One JCL job with predecessor return-code gates |
| Durable evidence | MongoDB operation records, JES and datasets | Run-scoped PS metadata, JES and datasets |
| Results | Verified EOD report and web downloads | FB/80 EOD report and native ISPF Browse |

Both use the 38-byte record contract and the same COBOL reconciliation logic.
V1 remains available on `main` and at tag `v1.0.0`. Its web source and historical
documents are retained on this branch pending V2 target validation. Db2 remains
deferred. The legacy jobs outside `native/` target the earlier smoke setup.

**Verification status:** V2 has local static checks. It has yet to be deployed or
run on z/OS. SETTLED means that record counts passed with zero discrepancies.
It does not perform funds transfer, currency validation or monetary balancing.
