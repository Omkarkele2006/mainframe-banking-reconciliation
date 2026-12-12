const $ = id => document.getElementById(id);
const configs = {
  KSDS: {
    description: 'A unique key identifies each record. The index maps that key to a record in the data component.',
    fields: [['key', 'Student ID'], ['value', 'Student name'], ['marks', 'Marks']],
    query: 'Student ID / key',
    hint: 'Try entering the same student ID twice to see a duplicate-key rejection.',
    format: 'CSV: key,name,marks (header optional). TXT also accepts fixed-width student records with a five-character key and three-digit marks.'
  },
  ESDS: {
    description: 'Records are appended in entry order. Each record starts at an illustrative relative byte address (RBA).',
    fields: [['value', 'Record text']], query: 'Illustrative record RBA',
    hint: 'Use the RBA shown beside a record.',
    format: 'TXT: one printable ASCII record per line.'
  },
  RRDS: {
    description: 'A relative record number (RRN) identifies a slot. Unused slots may be left empty.',
    fields: [['key', 'RRN'], ['value', 'Record text']], query: 'Relative record number',
    hint: 'Use a unique positive integer for each record slot.',
    format: 'CSV or TXT: one RRN,record per line (optional CSV header: rrn,record).'
  },
  LDS: {
    description: 'A linear dataset holds bytes in sequence, without record boundaries.',
    fields: [['value', 'Text bytes']], query: 'Byte offset (starting at 0)',
    hint: 'The model shows each stored byte in hexadecimal.',
    format: 'TXT: ASCII bytes. Spaces and line endings count toward the byte offsets.'
  }
};

const catalog = new Map();
const selected = new Map();
let current;
let active;

function feedback(id, message, error = false) {
  const box = $(id);
  box.hidden = !message;
  box.dataset.error = String(error);
  box.textContent = error ? 'REJECTED — ' + message : message;
}

function createDataset(name, type) {
  if (!/^[A-Z@#$][A-Z0-9@#$-]{0,7}(\.[A-Z@#$][A-Z0-9@#$-]{0,7})+$/.test(name) || name.length > 44) {
    throw Error('Use a qualified dataset name such as CLASS.VSAM.DEMO. Each qualifier has 1–8 characters and starts with a letter or @, #, or $.');
  }
  if (catalog.has(name)) throw Error(name + ' already exists in this lab.');
  const dataset = { name, type, rows: [] };
  catalog.set(name, dataset);
  return dataset;
}

function selectDataset(dataset) {
  active = dataset;
  selected.set(current, active);
  const choices = [...catalog.values()].filter(item => item.type === current);
  $('dataset-select').replaceChildren(...choices.map(item => new Option(item.name, item.name)));
  $('dataset-select').value = active.name;
  $('title').textContent = current + ' / ' + active.name;
  $('add').reset();
  $('query').value = '';
  $('result').textContent = 'Awaiting a request.';
  $('trace').textContent = 'No access request yet.';
  feedback('entry-message', '');
  feedback('dataset-message', '');
  render();
}

function openType(value) {
  const type = value.trim().toUpperCase();
  if (!Object.hasOwn(configs, type)) {
    $('error').textContent = 'Enter KSDS, ESDS, RRDS or LDS.';
    return;
  }
  current = type;
  $('type').value = type;
  $('error').textContent = '';
  $('workspace').hidden = false;
  $('intro').hidden = true;
  const config = configs[type];
  $('description').textContent = config.description;
  $('hint').textContent = config.hint;
  $('lookup-label').textContent = config.query;
  $('import-format').textContent = config.format;
  $('fields').replaceChildren();
  for (const [name, label] of config.fields) {
    const wrap = document.createElement('div');
    const caption = document.createElement('label');
    const input = document.createElement('input');
    caption.textContent = label;
    caption.htmlFor = 'field-' + name;
    input.id = caption.htmlFor;
    input.name = name;
    input.required = true;
    input.maxLength = 80;
    input.setAttribute('aria-describedby', 'entry-message');
    wrap.append(caption, input);
    $('fields').append(wrap);
  }
  document.querySelectorAll('nav button').forEach(button => {
    const isSelected = button.dataset.type === type;
    button.classList.toggle('active', isSelected);
    button.setAttribute('aria-pressed', String(isSelected));
  });
  const name = 'LAB.VSAM.' + type;
  selectDataset(selected.get(type) || catalog.get(name) || createDataset(name, type));
}

function appendEntry(type, rows, { key = '', value, marks = '' }) {
  key = key.trim();
  value = type === 'LDS' ? value : value.trim();
  marks = marks.trim();
  if (!value || (type === 'KSDS' && (!key || !marks))) throw Error('Complete every field.');
  if (type === 'LDS') {
    if (!/^[\x09\x0a\x0d\x20-\x7e]+$/.test(value)) throw Error('Use ASCII text for this byte model.');
    rows.push(...Array.from(value, char => char.charCodeAt(0)));
  } else if (type === 'ESDS') {
    if (!/^[\x20-\x7e]+$/.test(value)) throw Error('Use printable ASCII text.');
    const previous = rows.at(-1);
    rows.push({ value, rba: previous ? previous.rba + previous.value.length : 0 });
  } else {
    if (type === 'RRDS' && !/^[1-9]\d{0,6}$/.test(key)) throw Error('RRN must be a positive integer.');
    if (rows.some(record => record.key.toUpperCase() === key.toUpperCase())) {
      throw Error(type === 'KSDS'
        ? 'Duplicate KSDS key ' + key + '. The existing record was kept.'
        : 'RRN ' + key + ' is already occupied.');
    }
    rows.push({ key, value, marks });
  }
}

function parseImport(type, source, existing) {
  const rows = [...existing];
  if (!source.length) throw Error('The file is empty.');
  if (type === 'LDS') {
    appendEntry(type, rows, { value: source });
    return rows;
  }
  source.replace(/^\uFEFF/, '').split(/\r\n|\n|\r/).forEach((line, index) => {
    if (!line.trim()) return;
    if (index === 0 && (
      (type === 'KSDS' && /^(key|student id),\s*(name|student name),\s*marks$/i.test(line.trim())) ||
      (type === 'RRDS' && /^rrn,\s*record$/i.test(line.trim()))
    )) return;
    try {
      if (type === 'ESDS') {
        appendEntry(type, rows, { value: line });
        return;
      }
      const fields = !line.includes(',') && type === 'KSDS' && /^.{5}.+\d{3}\s*$/.test(line)
        ? [line.slice(0, 5), line.trimEnd().slice(5, -3), line.trimEnd().slice(-3)]
        : line.split(',');
      if (fields.length !== (type === 'KSDS' ? 3 : 2)) throw Error('Check the input format shown above.');
      appendEntry(type, rows, { key: fields[0], value: fields[1], marks: fields[2] });
    } catch (error) {
      throw Error('Line ' + (index + 1) + ': ' + error.message);
    }
  });
  if (rows.length === existing.length) throw Error('The file contains no records.');
  return rows;
}

function panel(title, rows, hit) {
  const panel = document.createElement('div');
  const heading = document.createElement('strong');
  panel.className = 'panel';
  heading.textContent = title;
  panel.append(heading);
  for (const [label, value, id] of rows.length ? rows : [['No data yet', '']]) {
    const entry = document.createElement('div');
    entry.className = 'entry' + (id !== undefined && hit === id ? ' hit' : '');
    entry.textContent = label + '  ' + value;
    panel.append(entry);
  }
  return panel;
}

function render(hit) {
  const rows = active.rows;
  const view = $('visual');
  $('state').textContent = rows.length + ' ' + (current === 'LDS' ? 'BYTES' : 'ENTRIES');
  if (current === 'KSDS') {
    const ordered = [...rows].sort((a, b) => a.key.localeCompare(b.key, 'en'));
    view.replaceChildren(
      panel('INDEX COMPONENT · KEY → RECORD', ordered.map((r, i) => [r.key, '→ Record ' + (i + 1), r.key]), hit),
      panel('DATA COMPONENT · RECORDS', ordered.map((r, i) => ['Record ' + (i + 1), r.key + ' / ' + r.value + ' / ' + r.marks, r.key]), hit)
    );
  } else if (current === 'ESDS') {
    view.replaceChildren(panel('DATA COMPONENT · ENTRY ORDER', rows.map(r => ['RBA ' + r.rba, r.value, String(r.rba)]), hit));
  } else if (current === 'RRDS') {
    const ordered = [...rows].sort((a, b) => Number(a.key) - Number(b.key));
    view.replaceChildren(panel('DATA COMPONENT · RELATIVE SLOTS', ordered.map(r => ['RRN ' + r.key, r.value, r.key]), hit));
  } else {
    const start = Math.floor(Number(hit || 0) / 64) * 64;
    const bytes = rows.slice(start, start + 64).map((byte, i) => [
      '+' + (start + i), byteText(byte), String(start + i)
    ]);
    const range = rows.length ? ' · OFFSETS ' + start + '–' + (start + bytes.length - 1) : '';
    view.replaceChildren(panel('LINEAR BYTE AREA · HEX / CHARACTER' + range, bytes, hit));
  }
}

function byteText(byte) {
  const names = { 9: 'TAB', 10: 'LF', 13: 'CR', 32: 'SPACE' };
  return byte.toString(16).toUpperCase().padStart(2, '0') + ' / ' + (names[byte] || String.fromCharCode(byte));
}

$('open').onclick = () => openType($('type').value);
$('type').addEventListener('keydown', event => {
  if (event.key === 'Enter') openType(event.target.value);
});
document.querySelectorAll('nav button').forEach(button => {
  button.onclick = () => openType(button.dataset.type);
});
$('dataset-select').onchange = event => selectDataset(catalog.get(event.target.value));

$('create').onsubmit = event => {
  event.preventDefault();
  try {
    const dataset = createDataset($('dataset-name').value.trim().toUpperCase(), current);
    selectDataset(dataset);
    event.target.reset();
    feedback('dataset-message', 'Created ' + dataset.name + '.');
  } catch (error) {
    feedback('dataset-message', error.message, true);
  }
};

$('add').onsubmit = event => {
  event.preventDefault();
  const fields = Object.fromEntries(new FormData(event.target));
  const keyInput = $('field-key');
  keyInput?.removeAttribute('aria-invalid');
  try {
    appendEntry(current, active.rows, fields);
    event.target.reset();
    feedback('entry-message', 'Entry added to ' + active.name + '.');
    render();
  } catch (error) {
    feedback('entry-message', error.message, true);
    if (keyInput) {
      keyInput.setAttribute('aria-invalid', 'true');
      keyInput.focus();
    }
  }
};

$('import').onsubmit = async event => {
  event.preventDefault();
  const form = event.target;
  const button = form.querySelector('button');
  const file = $('dataset-file').files[0];
  const destination = active;
  if (!file) return;
  button.disabled = true;
  try {
    if (file.size > 65536) throw Error('Choose a classroom fixture of 64 KiB or less.');
    const content = new TextDecoder('utf-8', { fatal: true, ignoreBOM: destination.type === 'LDS' })
      .decode(await file.arrayBuffer());
    const rows = parseImport(destination.type, content, destination.rows);
    const count = rows.length - destination.rows.length;
    destination.rows = rows;
    form.reset();
    render();
    feedback('dataset-message', 'Imported ' + count + (destination.type === 'LDS' ? ' byte(s)' : ' record(s)') + ' into ' + destination.name + '.');
  } catch (error) {
    feedback('dataset-message', destination.name + ': ' + error.message + ' No data imported.', true);
  } finally {
    button.disabled = false;
  }
};

$('lookup').onsubmit = event => {
  event.preventDefault();
  const query = $('query').value.trim();
  const rows = active.rows;
  let hit;
  let trace;
  let result;
  if (current === 'KSDS') {
    const ordered = [...rows].sort((a, b) => a.key.localeCompare(b.key, 'en'));
    const index = ordered.findIndex(record => record.key.toUpperCase() === query.toUpperCase());
    const record = ordered[index];
    hit = record?.key;
    trace = 'SEARCH KEY ' + query + ' → INDEX → ' + (record ? 'RECORD ' + (index + 1) + ' → DATA COMPONENT' : 'NO MATCH');
    result = record ? 'Record found: ' + record.key + ' / ' + record.value + ' / ' + record.marks : 'Key not found.';
  } else if (current === 'ESDS' || current === 'RRDS') {
    const relative = current === 'RRDS';
    const record = rows.find(row => String(relative ? row.key : row.rba) === query);
    hit = record ? query : undefined;
    trace = 'REQUEST ' + (relative ? 'RRN ' : 'RBA ') + query + ' → ' + (record ? 'DATA COMPONENT' : 'NO RECORD');
    result = record ? 'Record found: ' + record.value : (relative ? 'Record slot is empty or invalid.' : 'No record begins at this illustrative RBA.');
  } else {
    const valid = /^(0|[1-9]\d*)$/.test(query) && Number(query) < rows.length;
    hit = valid ? query : undefined;
    trace = 'REQUEST OFFSET ' + query + ' → ' + (valid ? 'BYTE ADDRESS' : 'OUTSIDE STORED RANGE');
    result = valid ? 'Byte ' + query + ': hex ' + byteText(rows[Number(query)]) : 'Byte offset not found.';
  }
  $('trace').textContent = trace;
  $('result').textContent = result;
  render(hit);
};

$('clear').onclick = () => {
  active.rows = [];
  $('result').textContent = 'Awaiting a request.';
  $('trace').textContent = 'No access request yet.';
  feedback('entry-message', 'Cleared ' + active.name + '.');
  render();
};
