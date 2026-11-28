/* REXX - Run-scoped batch validation and EOD controls for LLV2JOB. */
address TSO
arg mode run extra
if extra <> '' then exit 12
select
  when mode = 'INPUT' & run = '' then do
    n = scan('SRC1', 'RAW1', 'INPUT')
    if n < 1 then exit 12
    m = scan('SRC2', 'RAW2', 'INPUT')
    if m < 1 then exit 12
    say 'Original transaction records:' n
    say 'Original settlement records:' m
    exit 0
  end
  when mode = 'SORTED' & run = '' then do
    rawt = scan('RAW1', '', 'COUNT')
    raws = scan('RAW2', '', 'COUNT')
    txns = scan('SORT1', '', 'UNIQUE')
    sets = scan('SORT2', '', 'ORDER')
    dupes = scan('DUPES', '', 'COUNT')
    if rawt < 1 | raws < 1 | txns < 1 | sets < 1 | dupes < 0 then exit 12
    if txns > rawt | sets <> raws | dupes > sets then do
      say 'Sort/duplicate counts contradict the original inputs.'
      exit 12
    end
    info.1 = 'TRANSACTIONS ORIGINAL='rawt
    info.2 = 'TRANSACTIONS SORTED='txns
    info.3 = 'TRANSACTION DUPLICATES ELIMINATED=' || (rawt-txns)
    info.4 = 'SETTLEMENTS ORIGINAL='raws
    info.5 = 'SETTLEMENTS SORTED='sets
    info.6 = 'SETTLEMENT RECORDS WITH DUPLICATE KEYS='dupes
    do i = 1 to 6
      say info.i
    end
    'EXECIO 6 DISKW SORTINFO (STEM INFO. FINIS'
    if rc <> 0 then exit 12
    exit 0
  end
  when mode = 'EOD' then call eod
  otherwise say 'Unsupported LLV2BAT invocation.'
end
exit 12

/* Read FB/38 in bounded chunks. INPUT copies checked bytes verbatim.
 * ORDER uses the same native character collating sequence as DFSORT CH.
 * COUNT allows an empty file; callers require nonempty business inputs. */
scan: procedure
  parse arg src, dst, policy
  if listdsi(src 'FILE') <> 0 then do
    say 'Cannot inspect attributes for DD' src
    return -1
  end
  if sysdsorg <> 'PS' | sysrecfm <> 'FB' | syslrecl <> 38 then do
    say 'DD' src 'must be PS/FB/38.'
    return -1
  end
  digits = '0123456789'
  alnum = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz'digits
  total = 0
  previous = ''
  failed = 0
  do forever
    rows.0 = 0
    'EXECIO 200 DISKR' src '(STEM ROWS.'
    readrc = rc
    if readrc <> 0 & readrc <> 2 then do
      failed = 1
      leave
    end
    do i = 1 to rows.0
      row = rows.i
      key = left(row,10)
      if length(row) <> 38 | verify(left(row,20),alnum) <> 0 | ,
        verify(substr(row,21,17),digits) <> 0 | ,
        verify(right(row,1),alnum) <> 0 then do
        say 'Invalid fixed-width record in DD' src 'at row ' || (total+i)
        failed = 1
        leave
      end
      if previous <> '' & (policy = 'ORDER' | policy = 'UNIQUE') then do
        if previous >> key | (policy = 'UNIQUE' & previous == key) then do
          say 'Invalid key order or duplicate key in DD' src
          failed = 1
          leave
        end
      end
      previous = key
    end
    if failed then leave
    if dst <> '' & rows.0 > 0 then do
      'EXECIO' rows.0 'DISKW' dst '(STEM ROWS.'
      if rc <> 0 then do
        failed = 1
        leave
      end
    end
    total = total + rows.0
    if total > 9999999 then do
      say 'Input exceeds the seven-digit COBOL count capacity.'
      failed = 1
      leave
    end
    if readrc = 2 then leave
  end
  'EXECIO 0 DISKR' src '(FINIS'
  if rc <> 0 then failed = 1
  if dst <> '' & total > 0 then do
    'EXECIO 0 DISKW' dst '(FINIS'
    if rc <> 0 then failed = 1
  end
  if failed then do
    say 'Read, write or validation failed for DD' src
    return -1
  end
  if total = 0 & policy <> 'COUNT' then say 'Empty input DD' src
  return total

/* The six COBOL DISPLAY counts are the expectations, not the proof.
 * ICETOOL independently checks each physical dataset against them. */
eod: procedure expose run
  if length(run) <> 8 | left(run,1) <> 'L' | ,
    verify(run,'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789') <> 0 then exit 12
  labels.1 = 'TRANSACTION INPUT COUNT'
  labels.2 = 'SETTLEMENT INPUT COUNT'
  labels.3 = 'MATCHED COUNT'
  labels.4 = 'MISMATCHED COUNT'
  labels.5 = 'TRANSACTION-ONLY COUNT'
  labels.6 = 'SETTLEMENT-ONLY COUNT'
  ddnames = 'TXNSORT SETSORT MATCHOUT MISMOUT TXNMISS SETMISS'
  values. = ''
  'EXECIO 100 DISKR COBLOG (STEM LOG. FINIS'
  if rc <> 2 then do
    say 'Expected fewer than 100 COBOL evidence records; inspect COBLOG.'
    exit 12
  end
  do j = 1 to log.0
    parse var log.j label ':' value
    label = strip(label)
    do i = 1 to 6
      if label <> labels.i then iterate
      value = strip(value)
      if values.i <> '' | length(value) <> 7 | ,
        verify(value,'0123456789') <> 0 then do
        say 'Malformed or duplicate COBOL count:' label
        exit 12
      end
      values.i = value + 0
    end
  end
  do i = 1 to 6
    if values.i = '' then do
      say 'Missing COBOL count:' labels.i
      exit 12
    end
    dd = word(ddnames,i)
    ctl.i = '  COUNT FROM('dd') NOTEQUAL('values.i') RC8'
  end
  paired = values.3 + values.4
  if values.1 < 1 | values.2 < 1 | values.1 <> paired + values.5 | ,
    values.2 <> paired + values.6 then do
    say 'COBOL counts do not balance by record.'
    exit 12
  end
  decision = 'SETTLED'
  businessrc = 0
  if values.4 + values.5 + values.6 > 0 then do
    decision = 'HOLD'
    businessrc = 4
  end
  'EXECIO 6 DISKW CHKCTL (STEM CTL. FINIS'
  if rc <> 0 then exit 12
  rpt.1 = 'LEDGERLINE V2 - EOD RECORD VALIDATION'
  rpt.2 = 'RUN='run
  rpt.3 = 'DECISION='decision
  rpt.4 = 'RECONCIL RC='businessrc
  do i = 1 to 6
    j = i + 4
    rpt.j = labels.i'='values.i
  end
  rpt.11 = 'RULE: SIX PHYSICAL COUNTS MUST PASS BEFORE REPORT COPY.'
  if businessrc = 0 then rpt.12 = 'REASON: ZERO RECONCILIATION EXCEPTIONS.'
  else rpt.12 = 'REASON: VERIFIED RECONCILIATION EXCEPTIONS.'
  'EXECIO 12 DISKW DRAFT (STEM RPT. FINIS'
  if rc <> 0 then exit 12
  exit businessrc
