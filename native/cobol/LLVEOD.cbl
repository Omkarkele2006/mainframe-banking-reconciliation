       identification division.
       program-id. LLVEOD.
       environment division.
       input-output section.
       file-control.
           select cobol-log assign to COBLOG
               organization sequential file status io-status.
           select count-control assign to CHKCTL
               organization sequential file status io-status.
           select draft-report assign to DRAFT
               organization sequential file status io-status.
       data division.
       file section.
       fd  cobol-log
           block contains 0 records
           recording mode is V
           record is varying in size from 1 to 133 characters
               depending on log-length.
       01  log-record pic x(133).
       01  log-short-record pic x.
       fd  count-control
           block contains 0 records
           recording mode is F
           record contains 80 characters.
       01  control-record pic x(80).
       fd  draft-report
           block contains 0 records
           recording mode is F
           record contains 80 characters.
       01  report-record pic x(80).
       working-storage section.
       01  io-status pic xx.
       01  io-file pic x(8).
       01  log-length pic 9(4) comp.
       01  run-card pic x(80).
       01  run-id pic x(8).
       01  i pic s9(9) comp-5.
       01  field-label pic x(133).
       01  field-value pic x(133).
       01  separators pic s9(9) comp-5.
       01  paired-count pic 9(8).
       01  business-code pic 9.
       01  decision pic x(7).
       01  labels-source.
           05 filler pic x(24) value "TRANSACTION INPUT COUNT".
           05 filler pic x(24) value "SETTLEMENT INPUT COUNT".
           05 filler pic x(24) value "MATCHED COUNT".
           05 filler pic x(24) value "MISMATCHED COUNT".
           05 filler pic x(24) value "TRANSACTION-ONLY COUNT".
           05 filler pic x(24) value "SETTLEMENT-ONLY COUNT".
       01  labels-table redefines labels-source.
           05 count-label pic x(24) occurs 6 times.
       01  dd-source.
           05 filler pic x(8) value "TXNSORT".
           05 filler pic x(8) value "SETSORT".
           05 filler pic x(8) value "MATCHOUT".
           05 filler pic x(8) value "MISMOUT".
           05 filler pic x(8) value "TXNMISS".
           05 filler pic x(8) value "SETMISS".
       01  dd-table redefines dd-source.
           05 count-dd pic x(8) occurs 6 times.
       01  evidence-table.
           05 evidence occurs 6 times.
               10 record-count pic 9(7).
               10 count-found pic 9.
       procedure division.
       main.
           accept run-card from sysin
           move run-card(1:8) to run-id
           if run-id(1:1) not = "L" or run-id(2:7) is not numeric
               or run-card(9:) not = spaces
               display "Invalid run identity in EOD SYSIN"
               move 12 to return-code
               goback
           end-if
           initialize evidence-table
           perform load-counts
           compute paired-count = record-count(3) + record-count(4)
           if record-count(1) = 0 or record-count(2) = 0 or
              record-count(1) not = paired-count + record-count(5) or
              record-count(2) not = paired-count + record-count(6)
               display "COBOL counts do not balance by record"
               move 12 to return-code
               goback
           end-if
           move 0 to business-code
           move "SETTLED" to decision
           if record-count(4) > 0 or record-count(5) > 0 or
              record-count(6) > 0
               move 4 to business-code
               move "HOLD" to decision
           end-if
           perform write-controls
           perform write-report
           move business-code to return-code
           goback.
       load-counts.
           move "COBLOG" to io-file
           open input cobol-log
           perform require-ok
           read cobol-log
           perform until io-status = "10"
               perform require-ok
               move spaces to field-label field-value
               unstring log-record(1:log-length)
                   delimited by ":" into field-label field-value
               end-unstring
               perform varying i from 1 by 1 until i > 6
                   if function trim(field-label) = count-label(i)
                       perform save-count
                   end-if
               end-perform
               read cobol-log
           end-perform
           close cobol-log
           perform require-ok
           perform varying i from 1 by 1 until i > 6
               if count-found(i) = 0
                   display "Missing COBOL count: " count-label(i)
                   move 12 to return-code
                   goback
               end-if
           end-perform.
       save-count.
           move 0 to separators
           inspect log-record(1:log-length) tallying separators
               for all ":"
           if separators not = 1 or count-found(i) not = 0 or
              function length(function trim(field-value)) not = 7
              or function trim(field-value) is not numeric
               display "Invalid or duplicate count: " count-label(i)
               move 12 to return-code
               goback
           end-if
           move 1 to count-found(i)
           compute record-count(i) = function numval(field-value).
       write-controls.
           move "CHKCTL" to io-file
           open output count-control
           perform require-ok
           perform varying i from 1 by 1 until i > 6
               move spaces to control-record
               string "  COUNT FROM(" function trim(count-dd(i))
                   ") NOTEQUAL(" record-count(i) ") RC8"
                   delimited by size into control-record
               end-string
               write control-record
               perform require-ok
           end-perform
           close count-control
           perform require-ok.
       write-report.
           move "DRAFT" to io-file
           open output draft-report
           perform require-ok
           move "LEDGERLINE V2 - EOD RECORD VALIDATION"
               to report-record
           perform emit-report
           string "RUN=" run-id delimited by size into report-record
           end-string
           perform emit-report
           string "DECISION=" decision delimited by size
               into report-record
           end-string
           perform emit-report
           string "RECONCIL RC=" business-code delimited by size
               into report-record
           end-string
           perform emit-report
           perform varying i from 1 by 1 until i > 6
               string function trim(count-label(i)) "="
                   record-count(i) delimited by size into report-record
               end-string
               perform emit-report
           end-perform
           move "RULE: SIX PHYSICAL COUNTS MUST PASS BEFORE COPY."
               to report-record
           perform emit-report
           if business-code = 0
               move "REASON: ZERO RECONCILIATION EXCEPTIONS."
                   to report-record
           else
               move "REASON: VERIFIED RECONCILIATION EXCEPTIONS."
                   to report-record
           end-if
           perform emit-report
           close draft-report
           perform require-ok.
       emit-report.
           write report-record
           perform require-ok
           move spaces to report-record.
       require-ok.
           if io-status not = "00"
               display "QSAM I/O error " io-file " status " io-status
               move 12 to return-code
               goback
           end-if.
