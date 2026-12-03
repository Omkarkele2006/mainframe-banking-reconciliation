# Ledgerline V3

Ledgerline reconciles fixed-width transaction and settlement records on IBM
z/OS. Operators open the COBOL menu through TSO CALL in CryptoTerm, generate
run-specific JCL, and submit it through TSO. Batch execution uses JCL,
Enterprise COBOL, DFSORT, ICETOOL, IDCAMS, VSAM and IEBGENER.

- [Install and run](native/README.md) covers compilation, dataset allocation,
  terminal invocation, submission and SDSF verification.
- [Demonstration cases](native/DEMO.md) give fixtures, expected step codes,
  counts and outcomes.
- [Word user guide](LEDGERLINE_USER_GUIDE.docx) covers the complete operator workflow.
- Local static checks: `python -B -m unittest discover -s native/tests -v`.
  Python is only a development test runner.

| | V1 | V3 |
|---|---|---|
| Operator interface | React, Express, MongoDB and Zowe CLI | COBOL menu under TSO CALL, manual TSO SUBMIT and SDSF |
| Batch control | Separate jobs with API verification | One JCL job with predecessor gates and direct COBOL steps |
| Evidence | MongoDB, JES and datasets | Run-scoped datasets and JES |

V3 reuses the 38-byte contract and RECONCIL. It has no REXX, web, Node.js,
database or external language runtime dependency. V1 remains available on
main and at v1.0.0. Its sources, historical examples and deferred Db2 work
remain in the repository. The native V2 baseline remains on
`v2-native-mainframe`. The V3 menu banner and datasets still use the V2 and
LLV2 identifiers shown in the deployment guide.

This COBOL-menu revision must be compiled and validated on the target
system. SETTLED is a verified record-level decision; no funds move.
