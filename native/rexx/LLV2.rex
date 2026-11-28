/* REXX - Ledgerline V2 operator menu. Run from TSO READY or ISPF. */
address TSO
arg hlq execlib cntllib loadlib class extra
if extra <> '' | validQualifier(hlq) = 0 | length(class) <> 1 | ,
  verify(class,'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789') <> 0 then do
  say "Usage: EXEC 'hlq.LLV2.EXEC(LLV2)' 'hlq exec cntl load class' EXEC"
  exit 12
end
do k = 1 to 3
  lib = word(execlib cntllib loadlib,k)
  if validDsn(lib) = 0 | left(lib,length(hlq)+1) <> hlq'.' then exit 12
end
if sysdsn("'"execlib"(LLV2BAT)'") <> 'OK' | ,
  sysdsn("'"cntllib"(LLV2JOB)'") <> 'OK' | ,
  sysdsn("'"loadlib"(RECONCIL)'") <> 'OK' then do
  say 'Required LLV2BAT, LLV2JOB or RECONCIL member is unavailable.'
  exit 12
end
root = hlq'.LLV2'
run = ''
prefix = ''
roles = 'RUNJCL INTENT BATCH TXNIN SETIN TXNSORT SETSORT DUPES',
        'SORTINFO SETTLE SETDATA SETIDX COBLOG MATCHOUT MISMOUT',
        'TXNMISS SETMISS EODRPT JESNOTE'
do forever
  say '================================================'
  say '         LEDGERLINE V2 | TSO OPERATOR MENU'
  say '================================================'
  if run = '' then say 'Run: none selected'
  else say 'Run:' run '  Dataset prefix:' prefix
  say '1. Create run from two existing PS/FB/38 inputs'
  say '2. Select a saved run'
  say '3. Submit the complete gated batch'
  say '4. View run state and dataset names'
  say '5. Read sort and EOD evidence'
  say '6. Record terminal JES observation from SDSF'
  say '7. List cataloged runs'
  say '0. Exit'
  pull choice
  select
    when choice = '0' then exit 0
    when choice = '1' then call createRun
    when choice = '2' then call selectRun
    when choice = '7' then "LISTCAT LEVEL('"root"')"
    when run = '' then say 'Select or create a run first.'
    when choice = '3' then call submitRun
    when choice = '4' then call status
    when choice = '5' then call evidence
    when choice = '6' then call observe
    otherwise say 'Choose a listed option.'
  end
end

createRun:
  say 'Transaction input DSN (fully qualified, no quotes):'
  pull txn
  say 'Settlement input DSN (fully qualified, no quotes):'
  pull sett
  if validInput(txn) = 0 | validInput(sett) = 0 | txn = sett then do
    say 'Provide two distinct, accessible PS/FB/38 data sets.'
    return
  end
  do i = 1 to 12
    candidate = 'L'right(time('S'),5,'0')right(random(0,99),2,'0')
    base = root'.'candidate
    if available(base,'META 'roles) then leave
  end
  if i > 12 then do
    say 'Could not find an unused namespace. Inspect catalog access.'
    return
  end
  buf.0 = 3
  buf.1 = 'LLV2 'candidate
  buf.2 = txn
  buf.3 = sett
  if writeNew(base'.META') = 0 then return
  run = candidate
  prefix = base
  call status
  return

selectRun:
  say 'Enter the saved eight-character run identifier:'
  pull candidate
  if validRun(candidate) = 0 then do
    say 'Invalid run identifier.'
    return
  end
  if readMeta(root'.'candidate,candidate) = 0 then return
  run = candidate
  prefix = root'.'run
  call status
  return

submitRun:
  if readMeta(prefix,run) = 0 then return
  txn = buf.2
  sett = buf.3
  if validInput(txn) = 0 | validInput(sett) = 0 | txn = sett then do
    say 'Source attributes or access are no longer valid.'
    return
  end
  if available(prefix,roles) = 0 then do
    say 'An existing or inconclusive resource blocks submission.'
    say 'Inspect SDSF and this run. Never resubmit an uncertain run.'
    return
  end
  if readText(cntllib'(LLV2JOB)') = 0 then return
  if buf.0 < 1 | buf.0 > 300 then do
    say 'Template is empty or exceeds its supported size.'
    return
  end
  do i = 1 to buf.0
    row = strip(buf.i,'T')
    row = replaceToken(row,':JOB:',run)
    row = replaceToken(row,':CLASS:',class)
    row = replaceToken(row,':P:',prefix)
    row = replaceToken(row,':EXEC:',execlib)
    row = replaceToken(row,':LOAD:',loadlib)
    row = replaceToken(row,':TXN:',txn)
    row = replaceToken(row,':SET:',sett)
    if length(row) > 71 | pos(':',row) <> 0 then do
      say 'Invalid generated JCL at line' i
      return
    end
    buf.i = row
  end
  say 'Type' run 'to submit this batch exactly once, or press Enter.'
  pull confirmation
  if confirmation <> run then return
  if writeNew(prefix'.RUNJCL') = 0 then return
  /* Exclusive NEW allocations are the persisted no-resubmission guard. */
  buf.0 = 3
  buf.1 = 'SUBMISSION INTENT FOR 'run
  buf.2 = 'OPERATOR='userid()
  buf.3 = 'TSO DATE/TIME='date('S') time()
  if writeNew(prefix'.INTENT') = 0 then return
  "SUBMIT '"prefix".RUNJCL'"
  submitrc = rc
  say 'TSO SUBMIT RC='submitrc
  say 'Find job name' run 'in SDSF and confirm its actual JOB ID.'
  say 'Completion is unresolved until you inspect terminal JES evidence.'
  return

status:
  if readMeta(prefix,run) = 0 then return
  say 'Source transaction:' buf.2
  say 'Source settlement: ' buf.3
  say 'Run resources: 'prefix'.*'
  say 'Job name:       'run
  evidenceRoles = 'BATCH SORTINFO COBLOG EODRPT'
  do checkpoint = 1 to words(evidenceRoles)
    artifact = prefix'.'word(evidenceRoles,checkpoint)
    if sysdsn("'"artifact"'") = 'OK' then say 'Available:' artifact
  end
  select
    when sysdsn("'"prefix".JESNOTE'") = 'OK' then
      call showText prefix'.JESNOTE'
    when missing(prefix'.INTENT') = 0 then
      say 'Submission attempted or uncertain. Inspect JES; do not retry.'
    when missing(prefix'.RUNJCL') = 0 then
      say 'JCL already reserved. Inspect the run; do not retry.'
    otherwise say 'Prepared. No submission intent found.'
  end
  return

evidence:
  call showText prefix'.SORTINFO'
  call showText prefix'.EODRPT'
  say 'Use ISPF 3.4 Browse for MATCHOUT, MISMOUT, TXNMISS and SETMISS.'
  say 'A report alone is not terminal JES evidence; review SDSF.'
  return

observe:
  if sysdsn("'"prefix".INTENT'") <> 'OK' then do
    say 'No accessible submission intent for this run.'
    return
  end
  say 'In SDSF confirm the exact job name and owner, and open JESJCL.'
  say 'Verify its LLV2 prefix, terminal outcome and required step RCs.'
  say 'Enter JOBnnnnn and four-digit CC, or JOBnnnnn FAILED for an abend.'
  say 'Press Enter if uncertain. This is an operator observation.'
  pull jobid outcome more
  if more <> '' | left(jobid,3) <> 'JOB' | length(jobid) < 4 | ,
    length(jobid) > 11 | verify(substr(jobid,4),'0123456789') <> 0 then
    return
  observed = 'TECHNICAL FAILURE OR PREFLIGHT BLOCK'
  if outcome = '0000' | outcome = '0004' then do
    if readText(prefix'.EODRPT') = 0 then return
    if buf.0 <> 12 | strip(buf.2) <> 'RUN='run then return
    decision = 'SETTLED'
    if outcome = '0004' then decision = 'HOLD'
    if strip(buf.3) <> 'DECISION='decision | ,
      strip(buf.4) <> ('RECONCIL RC=' || (outcome+0)) then do
      say 'Report conflicts with the observed JES code.'
      return
    end
    say 'Confirm required steps succeeded, including EODCOUNT and EODRPT.'
    observed = decision
  end
  else if outcome <> 'FAILED' then do
    if length(outcome) <> 4 | verify(outcome,'0123456789') <> 0 then return
    if outcome < 8 then return
  end
  say 'Type RECORD to save the observed terminal result:'
  pull confirmation
  if confirmation <> 'RECORD' then return
  buf.0 = 4
  buf.1 = 'OPERATOR OBSERVATION, NOT AN AUTOMATED JES QUERY'
  buf.2 = 'RUN='run 'JES JOB='jobid 'OBSERVED CODE='outcome
  buf.3 = 'OBSERVED OUTCOME='observed
  buf.4 = 'OPERATOR='userid() 'TSO DATE/TIME='date('S') time()
  if writeNew(prefix'.JESNOTE') then call status
  return

showText:
  parse arg dataset
  if readText(dataset) = 0 then return
  say '---' dataset '---'
  do ln = 1 to buf.0
    say strip(buf.ln,'T')
  end
  return

readMeta: procedure expose buf.
  parse arg base, id
  if readText(base'.META') = 0 then return 0
  if buf.0 <> 3 | strip(buf.1) <> 'LLV2 'id then do
    say 'Invalid or unrecognized run metadata.'
    return 0
  end
  buf.2 = strip(buf.2)
  buf.3 = strip(buf.3)
  return 1

readText: procedure expose buf.
  parse arg dsn
  drop buf.
  "ALLOC FI(LLV2IO) DA('"dsn"') SHR"
  if rc <> 0 then do
    say 'Cannot read' dsn
    return 0
  end
  'EXECIO 301 DISKR LLV2IO (STEM BUF. FINIS'
  readrc = rc
  'FREE FI(LLV2IO)'
  if rc <> 0 | readrc <> 2 then do
    say 'Unable to read bounded input' dsn
    return 0
  end
  return 1

writeNew: procedure expose buf.
  parse arg dsn
  if missing(dsn) = 0 then do
    say 'Allocation refused; target exists or cannot be verified:' dsn
    return 0
  end
  "ALLOC FI(LLV2IO) DA('"dsn"') NEW CATALOG DSORG(PS)",
    'RECFM(F B) LRECL(80) TRACKS SPACE(1,1) UNIT(SYSDA)'
  if rc <> 0 then do
    say 'Exclusive allocation failed for' dsn
    return 0
  end
  'EXECIO' buf.0 'DISKW LLV2IO (STEM BUF. FINIS'
  writerc = rc
  'FREE FI(LLV2IO)'
  if rc <> 0 | writerc <> 0 then do
    say 'Write incomplete; retain and inspect' dsn
    return 0
  end
  return 1

available: procedure
  parse arg base, list
  do j = 1 to words(list)
    if missing(base'.'word(list,j)) = 0 then return 0
  end
  return 1

missing: procedure
  parse arg name
  return sysdsn("'"name"'") = 'DATASET NOT FOUND'

validInput: procedure
  parse arg dsn
  if validDsn(dsn) = 0 then return 0
  if sysdsn("'"dsn"'") <> 'OK' then return 0
  if listdsi("'"dsn"'") <> 0 then return 0
  return sysdsorg = 'PS' & sysrecfm = 'FB' & syslrecl = 38

validDsn: procedure
  parse arg dsn
  if length(dsn) > 44 | pos('.',dsn) = 0 | right(dsn,1) = '.' then return 0
  do until dsn = ''
    parse var dsn part '.' dsn
    if validQualifier(part) = 0 then return 0
  end
  return 1

validQualifier: procedure
  parse arg q
  alpha = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
  return length(q) >= 1 & length(q) <= 8 & ,
    verify(left(q,1),alpha) = 0 & verify(q,alpha'0123456789') = 0

validRun: procedure
  parse arg id
  return length(id) = 8 & left(id,1) = 'L' & ,
    verify(substr(id,2),'0123456789') = 0

replaceToken: procedure
  parse arg row, token, value
  p = pos(token,row)
  do while p > 0
    row = substr(row,1,p-1) || value || substr(row,p+length(token))
    p = pos(token,row)
  end
  return row
