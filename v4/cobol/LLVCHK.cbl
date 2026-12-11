       identification division.
       program-id. LLVCHK.
       environment division.
       input-output section.
       file-control.
           select TX-RAW assign to SRC1
               organization is sequential
               file status is io-status.
           select ST-RAW assign to SRC2
               organization is sequential
               file status is io-status.
           select TX-SORT assign to SORT1
               organization is sequential
               file status is io-status.
           select ST-SORT assign to SORT2
               organization is sequential
               file status is io-status.
           select DUP-ROW assign to DUPES
               organization is sequential
               file status is io-status.
           select SORT-INFO assign to SORTINFO
               organization is sequential
               file status is io-status.
           select catalog-log assign to CATLOG
               organization is sequential
               file status is io-status.
       data division.
       file section.
       fd  TX-RAW
           block contains 0 records
           recording mode is F
           record contains 38 characters.
       01  TX-RAW-record pic x(38).
       fd  ST-RAW
           block contains 0 records
           recording mode is F
           record contains 38 characters.
       01  ST-RAW-record pic x(38).
       fd  TX-SORT
           block contains 0 records
           recording mode is F
           record contains 38 characters.
       01  TX-SORT-record pic x(38).
       fd  ST-SORT
           block contains 0 records
           recording mode is F
           record contains 38 characters.
       01  ST-SORT-record pic x(38).
       fd  DUP-ROW
           block contains 0 records
           recording mode is F
           record contains 38 characters.
       01  DUP-ROW-record pic x(38).
       fd  SORT-INFO
           block contains 0 records
           recording mode is F
           record contains 80 characters.
       01  SORT-INFO-record pic x(80).
       fd  catalog-log
           block contains 0 records
           recording mode is V
           record is varying in size from 1 to 121 characters
               depending on catalog-length.
       01  catalog-line pic x(121).
       01  catalog-control-only pic x.
       working-storage section.
       01  catalog-result pic 9.
       01  catalog-length pic 9(4) comp.
       01  catalog-text-length pic 9(4) comp.
       01  io-status pic xx.
       01  mode-card pic x(80).
       01  slot pic s9(9) comp-5.
       01  last-slot pic s9(9) comp-5.
       01  row-data.
           05 row-key pic x(10).
           05 row-account pic x(10).
           05 row-amount pic x(9).
           05 row-date pic x(8).
           05 row-state pic x.
       01  previous-key pic x(10).
       01  char-value pic x.
       01  matches-found pic s9(9) comp-5.
       01  i pic s9(9) comp-5.
       01  count-table.
           05 rows-seen pic 9(7) occurs 5 times.
       01  removed-count pic 9(7).
       01  duplicate-rows pic 9(7).
       01  duplicate-group pic 9.
       01  invalid-row pic 9.
       01  alnum.
           05 filler pic x(26) value "ABCDEFGHIJKLMNOPQRSTUVWXYZ".
           05 filler pic x(26) value "abcdefghijklmnopqrstuvwxyz".
           05 filler pic x(10) value "0123456789".
       procedure division.
       main.
           accept mode-card from sysin
           if mode-card = "CATALOG"
               perform check-catalog
               goback
           end-if
           initialize count-table duplicate-rows invalid-row
           evaluate mode-card
               when "INPUT" move 2 to last-slot
               when "SORTED" move 5 to last-slot
               when other
                   display "Expected INPUT or SORTED"
                   move 12 to return-code
                   goback
           end-evaluate
           perform varying slot from 1 by 1 until slot > last-slot
               or invalid-row = 1
               perform scan-input
           end-perform
           if invalid-row = 1
               move 12 to return-code
               goback
           end-if
           if mode-card = "SORTED"
               perform write-summary
           else
               display "TRANSACTIONS ORIGINAL=" rows-seen(1)
               display "SETTLEMENTS ORIGINAL=" rows-seen(2)
           end-if
           move 0 to return-code
           goback.
       check-catalog.
           move 0 to catalog-result
           open input catalog-log
           perform require-ok
           read catalog-log
           perform until io-status = "10"
               perform require-ok
               if catalog-length > 1
                   perform check-catalog-line
               end-if
               read catalog-log
           end-perform
           close catalog-log
           perform require-ok
           if catalog-result = 1
               move 0 to return-code
           else
               display "Could not confirm old settlement KSDS removal"
               move 12 to return-code
           end-if.
       check-catalog-line.
      *    QSAM supplies the record without its RDW. Byte 1 is ASA.
           compute catalog-text-length = catalog-length - 1
           display catalog-line(2:catalog-text-length)
           evaluate function trim(
               catalog-line(2:catalog-text-length))
             when "IDC3012I ENTRY Z73968.LLV4.SETTLE NOT FOUND"
             when "IDC0550I ENTRY (C) Z73968.LLV4.SETTLE DELETED"
               move 1 to catalog-result
           end-evaluate.
       scan-input.
           evaluate slot
               when 1 open input TX-RAW
               when 2 open input ST-RAW
               when 3 open input TX-SORT
               when 4 open input ST-SORT
               when 5 open input DUP-ROW
           end-evaluate
           perform require-ok
           move spaces to previous-key
           move 0 to duplicate-group
           perform read-row
           perform until io-status = "10" or invalid-row = 1
               perform require-ok
               perform validate-row
               if invalid-row = 0 perform read-row end-if
           end-perform
           evaluate slot
               when 1 close TX-RAW
               when 2 close ST-RAW
               when 3 close TX-SORT
               when 4 close ST-SORT
               when 5 close DUP-ROW
           end-evaluate
           perform require-ok
           if slot < 5 and rows-seen(slot) = 0
               display "Unexpected empty input, slot " slot
               move 12 to return-code
               goback
           end-if.
       read-row.
           evaluate slot
               when 1 read TX-RAW into row-data
               when 2 read ST-RAW into row-data
               when 3 read TX-SORT into row-data
               when 4 read ST-SORT into row-data
               when 5 read DUP-ROW into row-data
           end-evaluate.
       validate-row.
           add 1 to rows-seen(slot) on size error
               display "Seven-digit record count exceeded"
               move 12 to return-code
               goback
           end-add
           if row-amount is not numeric or row-date is not numeric
               perform bad-record
               exit paragraph
           end-if
           perform varying i from 1 by 1
               until i > 20 or invalid-row = 1
               move row-data(i:1) to char-value
               perform require-alnum
           end-perform
           if invalid-row = 1 exit paragraph end-if
           move row-state to char-value
           perform require-alnum
           if invalid-row = 1 exit paragraph end-if
           if slot = 3 or slot = 4
               if rows-seen(slot) > 1
                   if row-key < previous-key
                       perform bad-record
                       exit paragraph
                   end-if
                   if row-key = previous-key
                       if slot = 3
                           perform bad-record
                           exit paragraph
                       end-if
                       if duplicate-group = 0
                           add 2 to duplicate-rows
                           move 1 to duplicate-group
                       else
                           add 1 to duplicate-rows
                       end-if
                   else
                       move 0 to duplicate-group
                   end-if
               end-if
               move row-key to previous-key
           end-if.
       require-alnum.
           move 0 to matches-found
           inspect alnum tallying matches-found for all char-value
           if matches-found = 0
               perform bad-record
           end-if.
       bad-record.
           display "Invalid record or order, slot " slot
               " row " rows-seen(slot)
           move 1 to invalid-row.
       require-ok.
           if io-status not = "00"
               display "QSAM I/O error, slot " slot
                   " file status " io-status
               move 12 to return-code
               goback
           end-if.
       write-summary.
           if rows-seen(3) > rows-seen(1) or
              rows-seen(4) not = rows-seen(2) or
              rows-seen(5) not = duplicate-rows
               display "Sort counts contradict input counts"
               move 12 to return-code
               goback
           end-if
           compute removed-count = rows-seen(1) - rows-seen(3)
           open output SORT-INFO
           perform require-ok
           move spaces to SORT-INFO-record
           string "TRANSACTIONS ORIGINAL="
               rows-seen(1) delimited by size into SORT-INFO-record
           end-string
           write SORT-INFO-record
           perform require-ok
           move spaces to SORT-INFO-record
           string "TRANSACTIONS SORTED="
               rows-seen(3) delimited by size into SORT-INFO-record
           end-string
           write SORT-INFO-record
           perform require-ok
           move spaces to SORT-INFO-record
           string "TRANSACTION DUPLICATES ELIMINATED="
               removed-count delimited by size into SORT-INFO-record
           end-string
           write SORT-INFO-record
           perform require-ok
           move spaces to SORT-INFO-record
           string "SETTLEMENTS ORIGINAL="
               rows-seen(2) delimited by size into SORT-INFO-record
           end-string
           write SORT-INFO-record
           perform require-ok
           move spaces to SORT-INFO-record
           string "SETTLEMENTS SORTED="
               rows-seen(4) delimited by size into SORT-INFO-record
           end-string
           write SORT-INFO-record
           perform require-ok
           move spaces to SORT-INFO-record
           string "SETTLEMENT RECORDS WITH DUPLICATE KEYS="
               rows-seen(5) delimited by size into SORT-INFO-record
           end-string
           write SORT-INFO-record
           perform require-ok
           close SORT-INFO
           perform require-ok.
