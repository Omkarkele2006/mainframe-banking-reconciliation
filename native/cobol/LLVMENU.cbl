       identification division.
       program-id. LLVMENU.
       environment division.
       input-output section.
       file-control.
           select template-file assign to LLTMPL
               organization sequential file status io-status.
           select run-file assign to LLRUN
               organization sequential file status io-status.
       data division.
       file section.
       fd  template-file
           block contains 0 records
           recording mode is F
           record contains 80 characters.
       01  template-record pic x(80).
       fd  run-file
           block contains 0 records
           recording mode is F
           record contains 80 characters.
       01  run-record pic x(80).
       working-storage section.
       01  answer pic x(256).
       01  menu-choice pic x(80).
       01  hlq pic x(8).
       01  job-class pic x.
       01  run-id pic x(8).
       01  candidate-id pic x(8).
       01  txn-name pic x(44).
       01  set-name pic x(44).
       01  build-library pic x(44).
       01  reconcile-library pic x(44).
       01  run-prefix pic x(44).
       01  run-name pic x(44).
       01  dsn pic x(256).
       01  name-size pic s9(9) comp-5.
       01  qualifier-size pic s9(9) comp-5.
       01  allow-dot pic 9.
       01  char-value pic x.
       01  matches-found pic s9(9) comp-5.
       01  letters-text pic x(26) value "ABCDEFGHIJKLMNOPQRSTUVWXYZ".
       01  digits-text pic x(10) value "0123456789".
       01  valid-name pic 9.
       01  io-status pic xx.
       01  failed pic 9.
       01  j pic s9(9) comp-5.
       01  source-col pic s9(9) comp-5.
       01  dest-col pic s9(9) comp-5.
       01  line-size pic s9(9) comp-5.
       01  token-size pic s9(9) comp-5.
       01  substitution pic x(44).
       01  line-count pic s9(9) comp-5.
       01  browse-limit pic s9(9) comp-5.
       01  expanded-line pic x(80).
       01  deck.
           05 deck-line pic x(80) occurs 300 times.
       01  alloc-service pic x(8) value "BPXWDYN".
       01  alloc-request pic x(256).
       01  alloc-rc pic s9(9) comp-5.
       01  alloc-display pic -(10)9.
       procedure division.
       main.
           move 0 to return-code
           display "Ledgerline V2 | native COBOL operator menu"
           display "Enter your authorized HLQ (example Z73968):"
           accept answer from sysin
           move function upper-case(function trim(answer)) to dsn
           move 0 to allow-dot
           perform check-name
           if valid-name = 0
               display "Invalid HLQ"
               move 12 to return-code
               goback
           end-if
           move dsn to hlq
           display "Enter approved JES class (example 7):"
           accept answer from sysin
           move function upper-case(function trim(answer)) to dsn
           perform check-name
           if function length(function trim(dsn)) not = 1
               move 0 to valid-name
           end-if
           if valid-name = 0 and dsn(1:1) is numeric
               and dsn(2:) = spaces
               move 1 to valid-name
           end-if
           if valid-name = 0
               display "Invalid job class"
               move 12 to return-code
               goback
           end-if
           move dsn to job-class
           move spaces to build-library reconcile-library
           string function trim(hlq) ".LLV2.LOAD"
               delimited by size into build-library end-string
           string function trim(hlq) ".LOAD"
               delimited by size into reconcile-library end-string
           move spaces to menu-choice
           perform until menu-choice = "0"
               display " "
               display "1 Create run and generate JCL"
               display "2 View an existing run and submission details"
               display "0 Exit"
               accept menu-choice from sysin
               evaluate menu-choice
                   when "1" perform create-run
                   when "2" perform view-run
                   when "0" continue
                   when other display "Choose 1, 2 or 0"
               end-evaluate
           end-perform
           move 0 to return-code
           goback.
       select-run-id.
           display "Enter a fresh or saved ID: L plus seven digits"
           accept answer from sysin
           move function upper-case(function trim(answer)) to answer
           move spaces to candidate-id
           if answer(1:1) = "L" and answer(2:7) is numeric
               and answer(9:) = spaces
               move answer(1:8) to candidate-id
               move candidate-id to run-id
               move spaces to run-prefix run-name
               string function trim(hlq) ".LLV2." run-id
                   delimited by size into run-prefix end-string
               string function trim(run-prefix) ".RUNJCL"
                   delimited by size into run-name end-string
           else
               display "Invalid run ID"
           end-if.
       create-run.
           perform select-run-id
           if candidate-id = spaces exit paragraph end-if
           move 1 to allow-dot
           display "Transaction DSN (unquoted, verified PS/FB/38):"
           accept answer from sysin
           move function upper-case(function trim(answer)) to dsn
           perform check-name
           if valid-name = 0
               display "Invalid transaction DSN"
               exit paragraph
           end-if
           move dsn to txn-name
           display "Settlement DSN (unquoted, verified PS/FB/38):"
           accept answer from sysin
           move function upper-case(function trim(answer)) to dsn
           perform check-name
           if valid-name = 0 or dsn = txn-name
               display "Invalid settlement DSN or same as transaction"
               exit paragraph
           end-if
           move dsn to set-name
           display "Type CREATE to save a fresh RUNJCL dataset:"
           accept answer from sysin
           if function upper-case(answer) not = "CREATE"
               exit paragraph
           end-if
           perform expand-template
           if failed = 1 exit paragraph end-if
           move low-values to alloc-request
           string "ALLOC FI(LLRUN) DA('" function trim(run-name)
               "') NEW CATALOG TRACKS SPACE(1,1) DSORG(PS)"
               " RECFM(F,B) LRECL(80) UNIT(SYSDA) MSG(WTP)"
               delimited by size into alloc-request
           end-string
           perform allocate-dd
           if alloc-rc not = 0
               display "RUNJCL unavailable. Choose an unused run ID."
               exit paragraph
           end-if
           open output run-file
           if io-status = "00"
               perform varying j from 1 by 1
                   until j > line-count or io-status not = "00"
                   write run-record from deck-line(j)
               end-perform
               if io-status not = "00" move 1 to failed end-if
               close run-file
           end-if
           if io-status not = "00" move 1 to failed end-if
           perform free-run
           if failed = 1 or alloc-rc not = 0
               display "Incomplete RUNJCL. Retain it and do not submit."
               exit paragraph
           end-if
           display "Ready for manual review and submission."
           perform show-submit.
       expand-template.
           move 0 to failed line-count
           open input template-file
           if io-status not = "00"
               display "Cannot open LLTMPL, status " io-status
               move 1 to failed
               exit paragraph
           end-if
           read template-file
           perform until io-status not = "00" or failed = 1
               if line-count = 300
                   move 1 to failed
               else
                   add 1 to line-count
                   perform expand-line
                   if failed = 0
                       move expanded-line to deck-line(line-count)
                       read template-file
                   end-if
               end-if
           end-perform
           if io-status not = "10" move 1 to failed end-if
           close template-file
           if failed = 1 or io-status not = "00" or line-count < 5
               display "Invalid LLTMPL or JCL exceeds column 71."
               move 1 to failed
           end-if.
       expand-line.
           compute line-size = function length(
               function trim(template-record trailing))
           move spaces to expanded-line
           move 1 to source-col dest-col
           perform until source-col > line-size or failed = 1
               if source-col > 71
                   move 1 to failed
               else
                 if template-record(source-col:1) = ":"
                   perform expand-token
                 else
                   move template-record(source-col:1)
                       to substitution
                   move 1 to token-size
                 end-if
               end-if
               if failed = 0
                   if template-record(source-col:1) = ":"
                       compute j = function length(
                           function trim(substitution trailing))
                   else
                       move 1 to j
                   end-if
                   if dest-col + j > 72
                       move 1 to failed
                   else
                       move substitution(1:j)
                           to expanded-line(dest-col:j)
                       add j to dest-col
                       add token-size to source-col
                   end-if
               end-if
           end-perform.
       expand-token.
           evaluate true
               when template-record(source-col:5) = ":JOB:"
                   move run-id to substitution
                   move 5 to token-size
               when template-record(source-col:7) = ":CLASS:"
                   move job-class to substitution
                   move 7 to token-size
               when template-record(source-col:3) = ":P:"
                   move run-prefix to substitution
                   move 3 to token-size
               when template-record(source-col:6) = ":APPL:"
                   move build-library to substitution
                   move 6 to token-size
               when template-record(source-col:6) = ":LOAD:"
                   move reconcile-library to substitution
                   move 6 to token-size
               when template-record(source-col:5) = ":TXN:"
                   move txn-name to substitution
                   move 5 to token-size
               when template-record(source-col:5) = ":SET:"
                   move set-name to substitution
                   move 5 to token-size
               when other move 1 to failed
           end-evaluate.
       view-run.
           perform select-run-id
           if candidate-id = spaces exit paragraph end-if
           move 4 to browse-limit
           perform browse-run-file
           display "Run prefix: " function trim(run-prefix)
           move spaces to run-name
           string function trim(run-prefix) ".SORTINFO"
               delimited by size into run-name end-string
           move 6 to browse-limit
           perform browse-run-file
           move spaces to run-name
           string function trim(run-prefix) ".EODRPT"
               delimited by size into run-name end-string
           move 12 to browse-limit
           perform browse-run-file
           display "Inspect datasets in ISPF 3.4 and jobs in SDSF.".
       browse-run-file.
           display "--- " function trim(run-name) " ---"
           move low-values to alloc-request
           string "ALLOC FI(LLRUN) DA('" function trim(run-name)
               "') SHR MSG(WTP)" delimited by size into alloc-request
           end-string
           perform allocate-dd
           if alloc-rc not = 0 exit paragraph end-if
           open input run-file
           if io-status = "00"
               perform browse-limit times
                   if io-status = "00"
                       read run-file
                       if io-status = "00" display run-record end-if
                   end-if
               end-perform
               close run-file
           else
               display "Cannot read dataset, status " io-status
           end-if
           perform free-run.
       show-submit.
           display "After review, submit once from TSO READY:"
           display "SUBMIT '" function trim(run-name) "'"
           display "If submission is uncertain, inspect SDSF first."
           display "The batch's BATCH dataset guards repeat execution.".
       free-run.
           move low-values to alloc-request
           string "FREE FI(LLRUN) MSG(WTP)"
               delimited by size into alloc-request end-string
           perform allocate-dd.
       allocate-dd.
           call alloc-service using by reference alloc-request
               returning alloc-rc
               on exception move -1 to alloc-rc
           end-call
           if alloc-rc not = 0
               move alloc-rc to alloc-display
               display "BPXWDYN failed with RC " alloc-display
           end-if.
       check-name.
           compute name-size = function length(function trim(dsn))
           move 0 to valid-name qualifier-size
           if name-size < 1 or name-size > 44 exit paragraph end-if
           perform varying j from 1 by 1 until j > name-size
               move dsn(j:1) to char-value
               if char-value = "."
                   if allow-dot = 0 or qualifier-size = 0
                       or j = name-size
                       exit paragraph
                   end-if
                   move 0 to qualifier-size
               else
                   move 0 to matches-found
                   inspect letters-text tallying matches-found
                       for all char-value
                   if qualifier-size > 0
                       inspect digits-text tallying matches-found
                           for all char-value
                   end-if
                   add 1 to qualifier-size
                   if matches-found = 0 or qualifier-size > 8
                       exit paragraph
                   end-if
               end-if
           end-perform
           if allow-dot = 1
               move 0 to matches-found
               inspect dsn tallying matches-found for all "."
               if matches-found = 0 exit paragraph end-if
           end-if
           move 1 to valid-name.
