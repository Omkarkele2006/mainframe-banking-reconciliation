       CBL OUTDD(SYSOUT)
       identification division.
       program-id. LLVMENU.
       environment division.
       input-output section.
       file-control.
           select short-file assign to V4SHORT
               organization sequential file status io-status.
           select detail-file assign to V4DETAIL
               organization sequential file status io-status.
           select report-file assign to V4REPORT
               organization sequential file status io-status.
           select settlement-file assign to V4KSDS
               organization indexed access mode dynamic
               record key settlement-key file status io-status.
       data division.
       file section.
       fd  short-file
           recording mode F record contains 38 characters.
       01  short-row pic x(38).
       fd  detail-file
           recording mode F record contains 120 characters.
       01  detail-row pic x(120).
       fd  report-file
           recording mode F record contains 80 characters.
       01  report-row pic x(80).
       fd  settlement-file
           record contains 38 characters.
       01  settlement-row.
           05 settlement-key pic x(10).
           05 filler pic x(28).
       working-storage section.
       01  io-status pic xx.
       01  choice pic x(80).
       01  answer pic x(80).
       01  search-key pic x(10).
       01  page-count pic 99.
       01  finished pic 9.
       01  row-text pic x(120).
       01  suffix-name pic x(8).
       01  dd-name pic x(8).
       01  file-kind pic x.
       01  alloc-service pic x(8) value 'BPXWDY2'.
       01  alloc-request pic x(128).
       01  alloc-rc pic s9(9) comp-5.
       01  dd-info.
           05 dd-info-length pic s9(4) comp value 9.
           05 dd-info-text pic x(9).
       01  inventory-data.
           05 filler pic x(8) value 'TXNIN'.
           05 filler pic x(8) value 'SETIN'.
           05 filler pic x(8) value 'TXNSORT'.
           05 filler pic x(8) value 'SETSORT'.
           05 filler pic x(8) value 'DUPES'.
           05 filler pic x(8) value 'SORTINFO'.
           05 filler pic x(8) value 'MATCHOUT'.
           05 filler pic x(8) value 'MISMOUT'.
           05 filler pic x(8) value 'TXNMISS'.
           05 filler pic x(8) value 'SETMISS'.
           05 filler pic x(8) value 'COBLOG'.
           05 filler pic x(8) value 'EODRPT'.
       01  inventory-table redefines inventory-data.
           05 ps-name pic x(8) occurs 12 times.
       01  item-number pic s9(4) comp.
       procedure division.
       main.
           perform prepare-terminal
           if alloc-rc not = 0
               move 12 to return-code
               goback
           end-if
           move spaces to choice
           perform until choice = '0'
               perform show-menu
               accept choice from sysin
               evaluate choice
                 when '1'
                   move 'TXNIN' to suffix-name
                   move 'S' to file-kind
                   perform browse-data
                 when '2'
                   move 'SETIN' to suffix-name
                   move 'S' to file-kind
                   perform browse-data
                 when '3'
                   move 'SETTLE' to suffix-name
                   move 'K' to file-kind
                   perform browse-data
                 when '4' perform search-settlement
                 when '5' perform show-inventory
                 when '6' perform show-results
                 when '7'
                   move 'EODRPT' to suffix-name
                   move 'R' to file-kind
                   perform browse-data
                 when '0' continue
                 when other display 'Choose 0 to 7.'
               end-evaluate
           end-perform
           move 0 to return-code
           goback.
       prepare-terminal.
      *    Set up the output route before any DISPLAY.
           move 'SYSOUT' to dd-name
           perform ensure-terminal-dd
           if alloc-rc = 0
               move 'SYSIN' to dd-name
               perform ensure-terminal-dd
           end-if
           if alloc-rc not = 0
               display 'Terminal allocation failed for '
                   function trim(dd-name) ' RC=' alloc-rc
               display 'Allocate this DD with TSO ALLOC FI('
                   function trim(dd-name) ') DA(*) and retry.'
           end-if.
       ensure-terminal-dd.
           move low-values to alloc-request
           string 'INFO FI(' function trim(dd-name) ')'
               delimited by size into alloc-request
           end-string
           move 9 to dd-info-length
           move 'RTDDN' to dd-info-text
           call alloc-service using by reference
               alloc-request dd-info returning alloc-rc
               on exception move -1 to alloc-rc
           end-call
           if alloc-rc = 0 and dd-info-text(1:6) = dd-name
               exit paragraph
           end-if
           move low-values to alloc-request
      *    DALTERM takes no values. Free only this new DD on close.
           string 'ALLOC FI(' function trim(dd-name)
               ') TU(00280000) CLOSE MSG(WTP)'
               delimited by size into alloc-request
           end-string
           perform call-allocation.
       show-menu.
           display '========================================'
           display '       LEDGERLINE OPERATIONS CONSOLE'
           display '========================================'
           display '1  View transaction input'
           display '2  View settlement input'
           display '3  Browse VSAM settlement records'
           display '4  Find VSAM record by transaction ID'
           display '5  View project datasets'
           display '6  View reconciliation results'
           display '7  View final EOD report'
           display '0  Exit'
           display 'Enter your choice:'.
       show-results.
           display '1 Matched     2 Mismatched'
           display '3 TXN only    4 Settlement only    0 Back'
           accept answer from sysin
           move 'D' to file-kind
           evaluate answer
             when '1'
               move 'S' to file-kind
               move 'MATCHOUT' to suffix-name
             when '2' move 'MISMOUT' to suffix-name
             when '3' move 'TXNMISS' to suffix-name
             when '4' move 'SETMISS' to suffix-name
             when '0' exit paragraph
             when other
               display 'Choose 0 to 4.'
               exit paragraph
           end-evaluate
           perform browse-data.
       show-inventory.
           display 'Libraries (predefined): SRC, CNTL, LOAD'
           display 'Sequential datasets under Z73968.LLV4:'
           perform varying item-number from 1 by 1
               until item-number > 12
               move ps-name(item-number) to suffix-name
               move 'V4PROBE' to dd-name
               perform allocate-dataset
               if alloc-rc = 0
                   display '  ' suffix-name '  Available'
                   perform free-dd
               else
                   display '  ' suffix-name '  Unverified'
               end-if
           end-perform
           move 'SETTLE' to suffix-name
           move 'V4PROBE' to dd-name
           perform allocate-dataset
           if alloc-rc = 0
               display 'VSAM cluster: SETTLE  Available'
               perform free-dd
           else
               display 'VSAM cluster: SETTLE  Unverified'
           end-if
           display 'VSAM components (predefined): SETDATA, SETIDX'.
       browse-data.
           perform open-dataset
           if alloc-rc not = 0 or io-status not = '00'
               exit paragraph
           end-if
           move 0 to finished page-count
           perform until finished = 1
               perform read-next-row
               evaluate io-status
                 when '00'
                   display function trim(row-text trailing)
                   add 1 to page-count
                   if page-count = 5 perform next-page end-if
                 when '10'
                   display 'End of dataset.'
                   move 1 to finished
                 when other
                   perform report-io
                   move 1 to finished
               end-evaluate
           end-perform
           perform close-dataset.
       next-page.
           display 'Enter N for next page, or Enter for menu.'
           accept answer from sysin
           if function upper-case(answer) = 'N'
               move 0 to page-count
           else
               move 1 to finished
           end-if.
       search-settlement.
           display 'Enter the 10-character transaction ID:'
           accept answer from sysin
           if function length(function trim(answer)) not = 10
               display 'Enter exactly 10 characters.'
               exit paragraph
           end-if
           move function trim(answer) to search-key
           move 'SETTLE' to suffix-name
           move 'K' to file-kind
           perform open-dataset
           if alloc-rc not = 0 or io-status not = '00'
               exit paragraph
           end-if
           move search-key to settlement-key
           read settlement-file key is settlement-key
           evaluate io-status
             when '00' display settlement-row
             when '23' display 'Transaction ID not found.'
             when other perform report-io
           end-evaluate
           perform close-dataset.
       open-dataset.
           evaluate file-kind
             when 'S' move 'V4SHORT' to dd-name
             when 'D' move 'V4DETAIL' to dd-name
             when 'R' move 'V4REPORT' to dd-name
             when 'K' move 'V4KSDS' to dd-name
           end-evaluate
           perform allocate-dataset
           if alloc-rc not = 0
               display 'Unavailable: Z73968.LLV4.' suffix-name
               exit paragraph
           end-if
           evaluate file-kind
             when 'S' open input short-file
             when 'D' open input detail-file
             when 'R' open input report-file
             when 'K' open input settlement-file
           end-evaluate
           if io-status not = '00'
               perform report-io
               perform free-dd
           end-if.
       read-next-row.
           evaluate file-kind
             when 'S' read short-file into row-text
             when 'D' read detail-file into row-text
             when 'R' read report-file into row-text
             when 'K' read settlement-file next record into row-text
           end-evaluate.
       close-dataset.
           evaluate file-kind
             when 'S' close short-file
             when 'D' close detail-file
             when 'R' close report-file
             when 'K' close settlement-file
           end-evaluate
           if io-status not = '00' perform report-io end-if
           perform free-dd.
       report-io.
           display 'File status ' io-status ' for ' suffix-name.
       allocate-dataset.
           move low-values to alloc-request
           string 'ALLOC FI(' function trim(dd-name)
               ') DA(''Z73968.LLV4.' function trim(suffix-name)
               ''') SHR MSG(WTP)' delimited by size into alloc-request
           end-string
           perform call-allocation.
       free-dd.
           move low-values to alloc-request
           string 'FREE FI(' function trim(dd-name) ')'
               delimited by size into alloc-request
           end-string
           perform call-allocation
           if alloc-rc not = 0
               display 'Could not free ' dd-name ' RC=' alloc-rc
           end-if.
       call-allocation.
           call alloc-service using by reference alloc-request
               returning alloc-rc
               on exception move -1 to alloc-rc
           end-call.
