// Builds the "Information for the DRDA website" Excel workbook that DRDA staff fill in.
// One workbook per district, written to districts/<key>/staff-information/.
//
// Usage (from tools/staff-template, after "npm install"):
//   node build.js                 build every district that has districts/<key>/staff-information/config.json
//   node build.js <folder>        build one district (its folder name under districts/)
//
// Nothing about a district is written in this file. Names come from the district's config.json;
// mandals and villages come from the state-wide Local Government Directory CSVs in data/lgd/andhra_pradesh/.
const fs = require('fs');
const path = require('path');
const ExcelJS = require('exceljs');

const TEMPLATE_VERSION = 'v1.1';
const REPO = path.resolve(__dirname, '..', '..');
const LGD_DIR = path.join(REPO, 'data', 'lgd', 'andhra_pradesh');
const DISTRICTS_DIR = path.join(REPO, 'districts');

// Small CSV reader (quoted fields, doubled quotes, CRLF).
function readCsv(file) {
  const text = fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, '');
  const rows = []; let row = [], cell = '', q = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) { if (ch === '"') { if (text[i + 1] === '"') { cell += '"'; i++; } else q = false; } else cell += ch; }
    else if (ch === '"') q = true;
    else if (ch === ',') { row.push(cell); cell = ''; }
    else if (ch === '\n' || ch === '\r') { if (ch === '\r' && text[i + 1] === '\n') i++; row.push(cell); rows.push(row); row = []; cell = ''; }
    else cell += ch;
  }
  if (cell || row.length) { row.push(cell); rows.push(row); }
  const [h, ...body] = rows.filter((r) => r.length > 1 || r[0]);
  return body.map((r) => Object.fromEntries(h.map((k, j) => [k, r[j] ?? ''])));
}
let LGD_CACHE = null;
function lgd() {
  if (!LGD_CACHE) LGD_CACHE = { mandals: readCsv(path.join(LGD_DIR, 'mandals.csv')), villages: readCsv(path.join(LGD_DIR, 'villages.csv')) };
  return LGD_CACHE;
}

// districts/<key>/staff-information/config.json:
// { "lgd_district_name": "<name exactly as in data/lgd/andhra_pradesh/districts.csv>", "name": "<name shown in the workbook>",
//   "collector": "<optional: name the website has now>", "pd": "<optional>" }
// collector and pd are shown as "Name we have (please check)"; leave them out if unknown.
function loadDistrict(key) {
  const cfgFile = path.join(DISTRICTS_DIR, key, 'staff-information', 'config.json');
  if (!fs.existsSync(cfgFile)) throw new Error('No config.json for ' + key + ' (expected ' + cfgFile + ')');
  const d = JSON.parse(fs.readFileSync(cfgFile, 'utf8'));
  if (!d.name || !d.lgd_district_name) throw new Error(cfgFile + ' needs "name" and "lgd_district_name"');
  const L = lgd();
  const mandals = L.mandals.filter((m) => m.district_name === d.lgd_district_name)
    .sort((a, b) => a.subdistrict_name.localeCompare(b.subdistrict_name))
    .map((m) => [m.subdistrict_code, m.subdistrict_name]);
  if (!mandals.length) throw new Error('No mandals in the LGD data for "' + d.lgd_district_name + '". Check the spelling against districts.csv.');
  const villages = L.villages.filter((v) => v.district_name === d.lgd_district_name).length;
  return { d, mandals, villages };
}
const today = () => new Date().toLocaleDateString('en-GB', { day: 'numeric', month: 'short', year: 'numeric' });

const C = {
  head: 'FF0B3026', headTxt: 'FFFFFFFF', title: 'FF0B3026', mango: 'FFF4A41E',
  input: 'FFFFF8DC', example: 'FFEDEDED', exampleTxt: 'FF6B6B6B', prefill: 'FFE3EFE8',
  border: 'FFC9D3CD', note: 'FF4A5A52', warn: 'FFF6D0CC', amber: 'FFFCE8C4',
};
const FONT = 'Arial';
const thin = { style: 'thin', color: { argb: C.border } };
const BOX = { top: thin, left: thin, bottom: thin, right: thin };
const fill = (argb) => ({ type: 'pattern', pattern: 'solid', fgColor: { argb } });
const YESNO = ['Yes', 'No'];
const BLANK_ROWS = 40;

function colLetter(n) { let s = ''; while (n > 0) { const m = (n - 1) % 26; s = String.fromCharCode(65 + m) + s; n = Math.floor((n - 1) / 26); } return s; }
function quote(sheet) { return `'${sheet.replace(/'/g, "''")}'`; }

function header(ws, title, intro, width) {
  ws.mergeCells(1, 1, 1, width);
  const t = ws.getCell(1, 1);
  t.value = title; t.font = { name: FONT, size: 15, bold: true, color: { argb: C.title } };
  ws.getRow(1).height = 26;
  const span = Math.min(width, 8);
  ws.mergeCells(2, 1, 2, span);
  const i = ws.getCell(2, 1);
  i.value = intro; i.font = { name: FONT, size: 10, color: { argb: C.note } };
  i.alignment = { wrapText: true, vertical: 'top' };
  ws.getRow(2).height = Math.max(30, Math.ceil(intro.length / (span * 17)) * 14 + 8);
  const b = ws.getCell(3, 1);
  b.value = { text: '‹ Back to Checklist', hyperlink: "#'Checklist'!A1" };
  b.font = { name: FONT, size: 9, color: { argb: 'FF175A45' }, underline: true };
}

function headRow(ws, r, labels) {
  labels.forEach((h, k) => {
    const c = ws.getCell(r, k + 1);
    c.value = h; c.font = { name: FONT, size: 10, bold: true, color: { argb: C.headTxt } };
    c.fill = fill(C.head); c.border = BOX; c.alignment = { wrapText: true, vertical: 'middle' };
  });
  ws.getRow(r).height = Math.max(32, Math.max(...labels.map((h, k) => Math.ceil(String(h).length / Math.max(6, ((ws.getColumn(k + 1).width || 18) - 2))))) * 13 + 8);
}

function styleCell(c, kind) {
  c.border = BOX;
  c.alignment = { wrapText: true, vertical: 'top' };
  if (kind === 'example') { c.fill = fill(C.example); c.font = { name: FONT, size: 10, italic: true, color: { argb: C.exampleTxt } }; }
  else if (kind === 'prefill') { c.fill = fill(C.prefill); c.font = { name: FONT, size: 10 }; }
  else if (kind === 'formula') { c.font = { name: FONT, size: 10, color: { argb: C.note } }; }
  else { c.fill = fill(C.input); c.font = { name: FONT, size: 10 }; }
}

function validate(c, col) {
  if (col.list) c.dataValidation = { type: 'list', allowBlank: true, formulae: [`"${col.list.join(',')}"`], showErrorMessage: true, errorTitle: 'Please pick from the list', error: `Choose one of: ${col.list.join(', ')}` };
  if (col.date) { c.numFmt = 'dd-mmm-yyyy'; c.dataValidation = { type: 'date', operator: 'greaterThan', allowBlank: true, formulae: [new Date(2000, 0, 1)], showErrorMessage: true, errorTitle: 'Date', error: 'Please type a date, e.g. 25-Nov-2026' }; }
}

// Word-count formula for a long-text cell.
const words = (ref) => `IF(LEN(TRIM(${ref}))=0,0,LEN(TRIM(${ref}))-LEN(SUBSTITUTE(TRIM(${ref})," ",""))+1)`;

/** A list sheet: header rows, one example row, optional prefilled rows, then blank input rows. */
function table(wb, name, o) {
  const ws = wb.addWorksheet(name, { views: [{ state: 'frozen', ySplit: 4, xSplit: o.freezeCols || 0 }] });
  const cols = o.cols;
  header(ws, o.title, o.intro, cols.length);
  cols.forEach((c, k) => { ws.getColumn(k + 1).width = c.w || 18; });
  headRow(ws, 4, cols.map((c) => c.h));
  let r = 5;
  if (o.example) {
    o.example.forEach((v, k) => { const c = ws.getCell(r, k + 1); c.value = cols[k].wordsOf ? { formula: words(`${colLetter(cols[k].wordsOf)}${r}`) } : v; styleCell(c, 'example'); if (cols[k].date && v) c.numFmt = 'dd-mmm-yyyy'; });
    r++;
  }
  const first = r;
  const rows = (o.prefill || []).map((p) => ({ p })).concat(Array.from({ length: o.blank ?? BLANK_ROWS }, () => ({ p: null })));
  for (const { p } of rows) {
    cols.forEach((col, k) => {
      const c = ws.getCell(r, k + 1);
      if (col.wordsOf) { c.value = { formula: words(`${colLetter(col.wordsOf)}${r}`) }; styleCell(c, 'formula'); return; }
      const v = p ? p[k] : undefined;
      if (v !== undefined && v !== null && v !== '') { c.value = v; styleCell(c, 'prefill'); }
      else styleCell(c, 'input');
      validate(c, col);
    });
    r++;
  }
  const last = r - 1;
  if (o.rules) o.rules(ws, first, last);
  if (o.footer) {
    ws.mergeCells(r + 1, 1, r + 1, cols.length);
    const f = ws.getCell(r + 1, 1); f.value = o.footer; f.font = { name: FONT, size: 9, italic: true, color: { argb: C.note } }; f.alignment = { wrapText: true };
    ws.getRow(r + 1).height = 30;
  }
  const kc = colLetter(o.countCol || 1);
  return { sheet: name, count: `COUNTA(${quote(name)}!${kc}${first}:${kc}${last})`, of: o.countOf };
}

/** A form sheet: one row per item, label in column A. */
function form(wb, name, o) {
  const cols = o.cols || [{ h: 'Item', w: 34 }, { h: 'English', w: 48 }, { h: 'Telugu', w: 48 }, { h: 'Source / document', w: 26 }, { h: 'Notes', w: 26 }];
  const ws = wb.addWorksheet(name, { views: [{ state: 'frozen', ySplit: 4 }] });
  header(ws, o.title, o.intro, cols.length);
  cols.forEach((c, k) => { ws.getColumn(k + 1).width = c.w; });
  headRow(ws, 4, cols.map((c) => c.h));
  let r = 5; const first = r; let n = 0;
  for (const it of o.items) {
    if (it.group) {
      ws.mergeCells(r, 1, r, cols.length);
      const g = ws.getCell(r, 1); g.value = it.group; g.font = { name: FONT, size: 10, bold: true, color: { argb: C.title } }; g.fill = fill(C.amber); g.border = BOX;
      r++; continue;
    }
    n++;
    const a = ws.getCell(r, 1); a.value = it.label; styleCell(a, 'prefill'); a.font = { name: FONT, size: 10, bold: true };
    for (let k = 2; k <= cols.length; k++) {
      const c = ws.getCell(r, k);
      const col = cols[k - 1];
      if (it.noTe && col.h === 'Telugu') { c.value = '—'; styleCell(c, 'formula'); continue; }
      const pre = it.pre && it.pre[k - 2];
      if (pre) { c.value = pre; styleCell(c, 'prefill'); } else styleCell(c, 'input');
      if (it.list && k === 2) validate(c, { list: it.list });
      if (it.date && k === 2) validate(c, { date: true });
    }
    if (it.wordsTarget) {
      const c = ws.getCell(r, cols.length);
      c.value = { formula: `"Words: "&${words(`B${r}`)}&" (aim ${it.wordsTarget})"` }; styleCell(c, 'formula');
    }
    if (it.tall) ws.getRow(r).height = it.tall;
    r++;
  }
  return { sheet: name, count: `COUNTA(${quote(name)}!B${first}:B${r - 1})`, of: n, form: { first, last: r - 1 } };
}

async function build(key) {
  const { d, mandals, villages } = loadDistrict(key);
  const geo = { mandals };
  const wb = new ExcelJS.Workbook();
  wb.creator = 'DRDA website project';
  wb.title = `Information for the DRDA ${d.name} website`;
  wb.calcProperties.fullCalcOnLoad = true;

  // ---- Read me
  const rm = wb.addWorksheet('Read me', { views: [{ showGridLines: false }] });
  rm.getColumn(1).width = 4; rm.getColumn(2).width = 30; rm.getColumn(3).width = 90;
  let r = 2;
  const put = (b, cText, style = {}) => {
    const cb = rm.getCell(r, 2); const cc = rm.getCell(r, 3);
    cb.value = b; cc.value = cText;
    cb.font = { name: FONT, size: 10, bold: true, ...(style.bfont || {}) };
    cc.font = { name: FONT, size: 10, ...(style.cfont || {}) };
    cc.alignment = { wrapText: true, vertical: 'top' }; cb.alignment = { wrapText: true, vertical: 'top' };
    if (style.bfill) cb.fill = fill(style.bfill);
    if (style.bborder) { cb.border = BOX; }
    r++;
  };
  rm.getCell(r, 2).value = `Information for the new DRDA ${d.name} website`;
  rm.getCell(r, 2).font = { name: FONT, size: 18, bold: true, color: { argb: C.title } }; r++;
  rm.getCell(r, 2).value = 'Please fill this workbook with official, approved information. One tab for each section; the Checklist tab shows progress.';
  rm.getCell(r, 2).font = { name: FONT, size: 11, color: { argb: C.note } }; r += 2;

  put('District', d.name);
  put('Workbook version', `Template ${TEMPLATE_VERSION} · ${today()}`);
  r++;
  put('How to fill it', '');
  put('1', 'Start with the Checklist tab. Write who is collecting each section and by when.');
  put('2', 'Type only in the yellow cells. Add more rows below if you need them.');
  put('3', 'The grey italic row at the top of each table is an example. Leave it as it is; it is not used.');
  put('4', 'Green cells are filled in already from information we have (for example mandal names from the Local Government Directory). Please check them and correct anything that is wrong in the Notes column.');
  put('5', 'Give English and Telugu where there is a column for both. If you only have one language, fill that and leave the other empty.');
  put('6', 'For every fact, tell us where it came from (GO, circular, Census, office record) and who approved it.');
  put('7', 'Photos, PDFs and consent forms: send the files separately (original files, not WhatsApp copies) and type each file name in the sheet so we can match them.');
  put('8', 'When a section is ready, set its status to "Sent" on the Checklist. After the approving officer signs off, set it to "Approved" and fill tab 15.');
  r++;
  put('Colour legend', '');
  const legend = [[C.input, 'Yellow: please fill in'], [C.prefill, 'Green: filled in already, please check'], [C.example, 'Grey italic: example row, not used'], [C.warn, 'Red: something is missing, for example consent for a photo of identifiable people']];
  for (const [col, txt] of legend) { put('', txt, { bfill: col, bborder: true }); }
  r++;
  put('Please do NOT send', 'Aadhaar numbers · bank account numbers · beneficiary personal details · internal targets, achievements or budget figures · photos copied from newspapers or social media without the owner\'s written permission.', { cfont: { color: { argb: 'FFB3261E' }, bold: true } });
  put('Personal mobile numbers', 'Only with the officer\'s agreement. Prefer official office numbers.');
  put('Lots for buyers', 'Tab 8d: what producers can sell. Give exact tonnes for stock in hand and a range for expected harvests. Producer names, mandals and contacts stay with the DRDA and are never shown to buyers.');
  put('Photos of people', 'People who can be clearly identified, especially women and children, need written consent. Mark it in tab 12 and send the signed forms.');
  put('Questions', 'Ask the website nodal officer named in tab 1, or the website project team.');
  rm.getRow(2).height = 28;

  const ck2 = wb.addWorksheet('Checklist', { views: [{ state: 'frozen', ySplit: 6 }] });
  // ---- Section sheets
  const S = [];
  S.push(['1. Office details and contacts', form(wb, '1 Office', {
    title: '1. Office details and contacts',
    intro: 'Details shown on the Contact page and the footer of every page. Use only phone numbers and email IDs that may be shown to the public.',
    items: [
      { group: 'Office' },
      { label: 'Official name of the DRDA' },
      { label: 'Full postal address (with PIN code)', tall: 45 },
      { label: 'Google Maps link to the office', noTe: true },
      { label: 'Office hours and working days' },
      { label: 'Public phone number(s)', noTe: true },
      { label: 'Public email ID(s)', noTe: true },
      { group: 'Official social media (leave empty if none)' },
      { label: 'Facebook page link', noTe: true },
      { label: 'X (Twitter) link', noTe: true },
      { label: 'YouTube channel link', noTe: true },
      { label: 'Instagram link', noTe: true },
      { group: 'Website nodal officer (approves content and answers our questions)' },
      { label: 'Name' },
      { label: 'Designation' },
      { label: 'Official phone', noTe: true },
      { label: 'Official email', noTe: true },
      { group: 'Updates on the website' },
      { label: 'Person responsible for posting updates (designation)' },
      { label: 'How often updates will be sent', list: ['Daily', 'Weekly', 'Fortnightly', 'Monthly', 'As needed'], noTe: true },
    ],
  })]);

  S.push(['2. Leaders\' names and photos', table(wb, '2 Leaders', {
    title: '2. Leaders\' names and photos',
    intro: 'Names exactly as they should appear on the website. "Name we have" shows what the draft website uses now; please correct it in the next column. Send official portrait photos (recent, high resolution, plain background).',
    cols: [{ h: 'Position', w: 30 }, { h: 'Name we have (please check)', w: 30 }, { h: 'Correct name as it should appear', w: 32 }, { h: 'Honorific', w: 12, list: ['Sri', 'Smt.', 'Dr.', 'Kum.'] }, { h: 'Designation exactly as shown', w: 32 }, { h: 'Name in Telugu', w: 28 }, { h: 'Photo file name', w: 22 }, { h: 'Permission to publish photo', w: 14, list: YESNO }, { h: 'Notes', w: 24 }],
    example: ['EXAMPLE · District Collector', 'Sri A. B. Example, IAS', 'Sri A. B. Example, IAS', 'Sri', 'District Collector & Magistrate', '(Telugu name)', 'collector_portrait.jpg', 'Yes', 'Photo from I&PR'],
    prefill: [['District Collector', d.collector], ['Project Director, DRDA', d.pd], ['Chief Minister'], ['Minister for Rural Development'], ['CEO, SERP']],
    blank: 3, countCol: 3, countOf: 5,
  })]);

  S.push(['3. Staff shown on the website', table(wb, '3 Staff', {
    title: '3. Staff to show on the website',
    intro: 'Officers to list on the "Who\'s who" page. Show personal mobile numbers only if the officer agrees. Please also send the DRDA organogram (wings and sections) as a PDF or image.',
    cols: [{ h: 'Order on page', w: 9 }, { h: 'Name', w: 26 }, { h: 'Designation', w: 26 }, { h: 'Section / wing', w: 20 }, { h: 'Official phone', w: 16 }, { h: 'Official email', w: 26 }, { h: 'Show on website', w: 11, list: YESNO }, { h: 'Personal mobile shown (officer agreed)', w: 16, list: YESNO }, { h: 'Photo file name', w: 20 }, { h: 'Photo consent', w: 11, list: YESNO }, { h: 'Notes', w: 22 }],
    example: [1, 'Smt. K. Example', 'Additional Project Director', 'Livelihoods wing', '08922-XXXXXX', 'apd.example@ap.gov.in', 'Yes', 'No', 'apd_photo.jpg', 'Yes', ''],
    countCol: 2,
    footer: 'Organogram file name: write it in the Notes column of the first row.',
  })]);

  S.push(['4. District profile', form(wb, '4 District', {
    title: `4. ${d.name} district profile`,
    intro: 'Used on the About page and the "District in brief" section of the home page. Every number needs a source (Census, LGD, Statistical Abstract) and its year.',
    items: [
      { label: 'Write-up: history, geography and economy', wordsTarget: '150–200', tall: 120 },
      { label: 'Area (sq km)' , noTe: true },
      { label: 'Population (Census 2011 or later official figure)', noTe: true },
      { label: 'Number of mandals', noTe: true, pre: [null, null, null, `Local Government Directory shows ${geo.mandals.length}. Please confirm.`] },
      { label: 'Number of villages', noTe: true, pre: [null, null, null, `Local Government Directory shows ${villages}. Please confirm.`] },
      { label: 'Main crops' },
      { label: 'Main products and crafts' },
      { group: '3–5 places or traditions the district is proud of (with one line each)' },
      { label: 'Place / tradition 1' }, { label: 'Place / tradition 2' }, { label: 'Place / tradition 3' }, { label: 'Place / tradition 4' }, { label: 'Place / tradition 5' },
    ],
  })]);

  S.push(['5. DRDA profile', form(wb, '5 DRDA', {
    title: '5. DRDA profile',
    intro: 'What the DRDA does, in plain words for the public.',
    items: [
      { label: 'Role of the DRDA (2–3 lines)', tall: 60 },
      { label: 'Main functions (one per line)', tall: 90 },
      { label: 'Wings and sections', tall: 60 },
      { label: 'Short history', tall: 60 },
      { label: 'PD\'s message (optional)', wordsTarget: 'about 100', tall: 90 },
    ],
  })]);

  S.push(['6. Schemes running in the district', table(wb, '6 Schemes', {
    title: '6. Schemes currently running in the district',
    intro: 'One row per scheme. Write in plain words that a woman in a village can understand. The four priority schemes are listed already; add any district-specific schemes below them.',
    freezeCols: 1,
    cols: [{ h: 'Scheme name (English)', w: 26 }, { h: 'Scheme name (Telugu)', w: 24 }, { h: 'One-line description', w: 32 }, { h: 'What the person gets (loan, training, subsidy, equipment)', w: 32 }, { h: 'Who can apply', w: 32 }, { h: 'Documents needed', w: 28 }, { h: 'Steps to apply', w: 36 }, { h: 'Where to apply', w: 22 }, { h: 'Whom to contact (designation)', w: 22 }, { h: 'GO / circular reference', w: 22 }, { h: 'GO / circular date', w: 14, date: true }, { h: 'Status', w: 11, list: ['Open', 'Closed'] }, { h: 'Source / approved by', w: 22 }],
    example: ['EXAMPLE · Sample skills scheme', '(Telugu name)', 'Free short training for SHG members who want to start a business', '30-day training and a certificate', 'SHG members aged 18–45 in the district', 'SHG membership card, photo', '1. Tell your VO. 2. VO sends the list to the mandal office. 3. Training batch is announced.', 'Village Organisation', 'APM, mandal office', 'G.O.Ms.No. XX', new Date(2026, 0, 15), 'Open', 'Circular, approved by PD'],
    prefill: [['Stree Nidhi'], ['SHG Bank Linkage'], ['Unnathi'], ['One Family One Entrepreneur']],
    blank: 16, countCol: 4, countOf: 4,
  })]);

  S.push(['7a. Steps to start a business', table(wb, '7a Business steps', {
    title: '7a. Help for women starting a business: the steps',
    intro: 'The real steps from SHG member to running a business, and who helps at each step (CC, APM, bank, RSETI). This becomes the "journey" on the home page.',
    cols: [{ h: 'Step no.', w: 8 }, { h: 'Step', w: 28 }, { h: 'What happens', w: 44 }, { h: 'Who helps (designation)', w: 24 }, { h: 'Where', w: 22 }, { h: 'Documents needed', w: 26 }, { h: 'Notes', w: 22 }],
    example: [1, 'Join an SHG', 'Meet the group, save every month, keep the books', 'Community Coordinator (CC)', 'Village', '—', ''],
    blank: 10, countCol: 2,
  })]);

  S.push(['7b. Training centres and courses', table(wb, '7b Training', {
    title: '7b. Training centres and RSETI courses',
    intro: 'Training centres that SHG members and young people can join.',
    cols: [{ h: 'Centre name', w: 28 }, { h: 'Type', w: 14, list: ['RSETI', 'DDU-GKY', 'Other'] }, { h: 'Mandal', w: 18 }, { h: 'Address', w: 30 }, { h: 'Courses offered', w: 34 }, { h: 'Course length', w: 14 }, { h: 'How to join', w: 28 }, { h: 'Contact (designation and office phone)', w: 26 }, { h: 'Google Maps link', w: 24 }],
    example: ['Example Rural Self Employment Training Institute', 'RSETI', 'Example mandal', 'Main road, example town', 'Tailoring; dairy; mobile repair', '10–30 days', 'Apply at the centre with ID proof', 'Director, 08922-XXXXXX', 'https://maps.google.com/...'],
    blank: 15, countCol: 1,
  })]);

  S.push(['7c. Where SHG products are sold', table(wb, '7c Sales outlets', {
    title: '7c. Where SHG products are sold',
    intro: 'Bazaars, exhibitions and outlets where people can buy SHG products.',
    cols: [{ h: 'Name', w: 28 }, { h: 'Type', w: 14, list: ['Bazaar', 'Exhibition', 'Outlet', 'Online', 'Other'] }, { h: 'Mandal', w: 18 }, { h: 'Address', w: 30 }, { h: 'Days and timing', w: 22 }, { h: 'Products sold', w: 30 }, { h: 'Contact (designation and office phone)', w: 26 }],
    example: ['Example SHG Bazaar', 'Bazaar', 'Example mandal', 'Near bus stand', 'Every Sunday, 9 am–2 pm', 'Pickles, millet snacks, handloom', 'APM, 08922-XXXXXX'],
    blank: 15, countCol: 1,
  })]);

  const consentRule = (colA, colB) => (ws, f, l) => ws.addConditionalFormatting({ ref: `A${f}:${colLetter(ws.columnCount)}${l}`, rules: [{ type: 'expression', formulae: [`AND($${colA}${f}="Yes",$${colB}${f}<>"Yes")`], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.warn } } } }] });
  const needYes = (col) => (ws, f, l) => ws.addConditionalFormatting({ ref: `A${f}:${colLetter(ws.columnCount)}${l}`, rules: [{ type: 'expression', formulae: [`AND($A${f}<>"",$${col}${f}<>"Yes")`], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.warn } } } }] });

  S.push(['8a. FPOs', table(wb, '8a FPOs', {
    title: '8a. Farmer Producer Organisations (FPOs)',
    intro: 'Show a contact person only if they agree. Rows turn red when a contact is filled in without consent.',
    cols: [{ h: 'FPO name', w: 28 }, { h: 'Mandal', w: 18 }, { h: 'Village / office location', w: 22 }, { h: 'Crops or products', w: 26 }, { h: 'What they sell / services', w: 30 }, { h: 'Contact person', w: 20 }, { h: 'Contact phone', w: 16 }, { h: 'Contact agreed to be shown', w: 14, list: YESNO }, { h: 'Notes', w: 22 }],
    example: ['Example Farmer Producer Company Ltd', 'Example mandal', 'Example village', 'Mango, cashew', 'Collects, grades and sells mango', 'Sri X. Example (CEO)', '9XXXXXXXXX', 'Yes', ''],
    countCol: 1,
    rules: (ws, f, l) => ws.addConditionalFormatting({ ref: `A${f}:I${l}`, rules: [{ type: 'expression', formulae: [`AND($F${f}<>"",$H${f}<>"Yes")`], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.warn } } } }] }),
  })]);

  S.push(['8b. CHCs (Custom Hiring Centres)', table(wb, '8b CHCs', {
    title: '8b. Custom Hiring Centres (CHCs)',
    intro: 'One row per machine at each centre, so the website can show what is available and its hire rate.',
    cols: [{ h: 'Centre name', w: 26 }, { h: 'Mandal', w: 18 }, { h: 'Village', w: 18 }, { h: 'Equipment / machine', w: 24 }, { h: 'Hire rate (₹)', w: 11 }, { h: 'Rate per', w: 11, list: ['Hour', 'Acre', 'Day', 'Trip'] }, { h: 'How to book', w: 30 }, { h: 'Contact person', w: 20 }, { h: 'Contact phone', w: 16 }, { h: 'Contact agreed to be shown', w: 14, list: YESNO }],
    example: ['Example Village CHC', 'Example mandal', 'Example village', 'Rotavator', 600, 'Hour', 'Call the centre or tell your VO two days ahead', 'Smt. Y. Example (VOA)', '9XXXXXXXXX', 'Yes'],
    countCol: 1,
    rules: (ws, f, l) => ws.addConditionalFormatting({ ref: `A${f}:J${l}`, rules: [{ type: 'expression', formulae: [`AND($H${f}<>"",$J${f}<>"Yes")`], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.warn } } } }] }),
  })]);

  S.push(['8c. IFCs (Integrated Farming Clusters)', table(wb, '8c IFCs', {
    title: '8c. Integrated Farming Clusters (IFCs)',
    intro: 'Where each cluster is and what it does.',
    cols: [{ h: 'Cluster name', w: 26 }, { h: 'Mandal', w: 18 }, { h: 'Villages covered', w: 26 }, { h: 'Activities (crops, livestock, fish, etc.)', w: 32 }, { h: 'Short description (2–3 lines)', w: 44 }, { h: 'Contact (designation)', w: 22 }, { h: 'Notes', w: 22 }],
    example: ['Example IFC cluster', 'Example mandal', 'Village A, Village B', 'Paddy, backyard poultry, vegetables', 'Families grow vegetables and keep poultry alongside paddy for a steady income.', 'APM, mandal office', ''],
    blank: 20, countCol: 1,
  })]);

  const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const redIf = (ref, f) => ({ ref, rules: [{ type: 'expression', formulae: [f], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.warn } } } }] });
  S.push(['8d. Lots for buyers', table(wb, '8d Lots for buyers', {
    title: '8d. Lots for buyers ("For buyers" page)',
    intro: 'What FPOs, SHG enterprises and CHCs can sell or offer, so buyers can see what is coming, when, how much and of what quality. One row per lot. For stock already in hand give exact tonnes; for an expected harvest or production give a range (lowest and highest). The producer, mandal and contact columns (dark grey headings) are for the DRDA only: buyers see the district name only, and the DRDA introduces the producer after an enquiry is matched. Red cells: quantity missing or the range is the wrong way round.',
    freezeCols: 2,
    cols: [
      { h: 'Lot type', w: 11, list: ['Produce', 'Product', 'Service'] },
      { h: 'Item (crop, product or service)', w: 24 },
      { h: 'Variety / form', w: 22 },
      { h: 'Stage', w: 12, list: ['Expected', 'In stock', 'Service'] },
      { h: 'In stock: exact tonnes', w: 11 },
      { h: 'Expected: lowest tonnes', w: 11 },
      { h: 'Expected: highest tonnes', w: 11 },
      { h: 'Quantity per', w: 11, list: ['Season', 'Week', 'Month'] },
      { h: 'Service capacity (e.g. 10 t a day)', w: 18 },
      { h: 'Available from (month)', w: 11, list: MONTHS },
      { h: 'Available to (month)', w: 11, list: MONTHS },
      { h: 'Quality / grade', w: 24 },
      { h: 'Certifications (organic, FSSAI, etc.)', w: 20 },
      { h: 'Packing', w: 18 },
      { h: 'Usually sold to', w: 20 },
      { h: 'DRDA only: supplying FPO / SHG / CHC', w: 26, internal: true },
      { h: 'DRDA only: mandal', w: 16, internal: true },
      { h: 'DRDA only: contact person and phone', w: 22, internal: true },
      { h: 'Quantity checked by (name, designation)', w: 22 },
      { h: 'Show on website', w: 10, list: YESNO },
      { h: 'Notes', w: 20 },
    ],
    example: ['Produce', 'Mango', 'Banganapalli', 'Expected', null, 400, 600, 'Season', null, 'Apr', 'Jun', 'Graded by size, A and B', '', 'Plastic crates (20 kg)', 'Wholesale markets, pulp processors', 'Example Mango FPO Ltd', 'Example mandal', 'Sri X. Example, 9XXXXXXXXX', 'APM (Livelihoods)', 'Yes', ''],
    blank: 50, countCol: 2,
    rules: (ws, f, l) => {
      // in stock without exact tonnes · expected without a range · range the wrong way round
      ws.addConditionalFormatting(redIf(`E${f}:E${l}`, `AND($D${f}="In stock",$E${f}="")`));
      ws.addConditionalFormatting(redIf(`F${f}:G${l}`, `AND($D${f}="Expected",OR($F${f}="",$G${f}=""))`));
      ws.addConditionalFormatting(redIf(`F${f}:G${l}`, `AND(ISNUMBER($F${f}),ISNUMBER($G${f}),$F${f}>$G${f})`));
      ws.addConditionalFormatting(redIf(`I${f}:I${l}`, `AND($D${f}="Service",$I${f}="")`));
      for (let r = f; r <= l; r++) for (const c of ['E', 'F', 'G']) ws.getCell(`${c}${r}`).dataValidation = { type: 'decimal', operator: 'between', allowBlank: true, formulae: [0, 100000], showErrorMessage: true, errorTitle: 'Tonnes', error: 'Please type a number of tonnes, e.g. 12 or 0.5' };
      for (let k = 16; k <= 18; k++) ws.getCell(4, k).fill = fill('FF3A4A43');
    },
    footer: 'Buyers never see the producer, mandal, village or contact. Quantities are published only after the officer in "Quantity checked by" confirms them and "Show on website" is Yes.',
  })]);

  S.push(['9. Ongoing projects', table(wb, '9 Projects', {
    title: '9. Ongoing projects',
    intro: 'Status in words only. Do not include amounts, targets or budgets.',
    cols: [{ h: 'Project name', w: 30 }, { h: 'Mandal', w: 18 }, { h: 'Village / location', w: 20 }, { h: 'Purpose (one line)', w: 34 }, { h: 'Start date', w: 13, date: true }, { h: 'Current status in words', w: 30 }, { h: 'Expected completion (optional)', w: 14, date: true }, { h: 'Photo file name', w: 20 }, { h: 'Notes', w: 20 }],
    example: ['Example mango ripening chamber', 'Example mandal', 'Example village', 'Help FPO members ripen and sell mango at better prices', new Date(2026, 5, 1), 'Construction in progress', new Date(2027, 2, 31), 'ripening_chamber.jpg', ''],
    countCol: 1,
  })]);

  S.push(['10. Mandal offices', table(wb, '10 Mandal offices', {
    title: '10. Mandal offices (for the Contact page)',
    intro: `All ${geo.mandals.length} mandals of ${d.name} are listed from the Local Government Directory. Please fill one row per mandal office. If a mandal name is wrong, say so in Notes.`,
    freezeCols: 2,
    cols: [{ h: 'LGD code', w: 9 }, { h: 'Mandal', w: 22 }, { h: 'Office name', w: 28 }, { h: 'Address', w: 32 }, { h: 'Office phone', w: 16 }, { h: 'Office hours', w: 18 }, { h: 'Contact designation (e.g. APM)', w: 22 }, { h: 'Google Maps link', w: 26 }, { h: 'Notes', w: 22 }],
    example: ['0000', 'Example mandal', 'Example Mandal Mahila Samakhya office', 'MPDO complex, example town', '08922-XXXXXX', 'Mon–Sat, 10 am–5 pm', 'APM', 'https://maps.google.com/...', ''],
    prefill: mandals, blank: 0, countCol: 4, countOf: geo.mandals.length,
  })]);

  S.push(['11. Announcements, tenders and news', table(wb, '11 Updates', {
    title: '11. Announcements, tenders and news',
    intro: 'Current announcements and tenders (send each as a PDF), press releases from the last 6 months, and upcoming events.',
    cols: [{ h: 'Type', w: 16, list: ['Announcement', 'Tender', 'Press release', 'News', 'Event'] }, { h: 'Title (English)', w: 34 }, { h: 'Title (Telugu)', w: 30 }, { h: 'Issue date', w: 13, date: true }, { h: 'Last date / event date', w: 14, date: true }, { h: 'Place (for events)', w: 18 }, { h: 'PDF / photo file name', w: 24 }, { h: 'Contact (designation)', w: 22 }, { h: 'Notes', w: 20 }],
    example: ['Tender', 'Example: supply of stalls for SHG mela', '(Telugu title)', new Date(2026, 10, 20), new Date(2026, 11, 5), '', 'tender_stalls.pdf', 'APD (Livelihoods)', ''],
    countCol: 2,
  })]);

  S.push(['12. Photos and videos', table(wb, '12 Photos', {
    title: '12. Photos and videos (most important for the design)',
    intro: 'Front-page slideshow: 8–12 wide landscape photos, at least 1920 px wide, of DRDA work. Rows turn red if people can be identified but written consent is not marked "Yes", or if the DRDA does not own the photo.',
    cols: [{ h: 'File name (or YouTube link for videos)', w: 30 }, { h: 'Use', w: 14, list: ['Slideshow', 'Gallery', 'Page photo', 'Video'] }, { h: 'What it shows', w: 32 }, { h: 'Place (village / mandal)', w: 20 }, { h: 'Date taken', w: 13, date: true }, { h: 'Photographer', w: 18 }, { h: 'DRDA owns it (or has written permission)', w: 16, list: YESNO }, { h: 'Identifiable people in it', w: 13, list: YESNO }, { h: 'Written consent on file', w: 13, list: YESNO }, { h: 'Width (pixels)', w: 10 }, { h: 'Notes', w: 22 }],
    example: ['slide_shg_meeting.jpg', 'Slideshow', 'SHG members at a monthly meeting', 'Example village, example mandal', new Date(2026, 9, 12), 'DRDA staff', 'Yes', 'Yes', 'Yes', 4000, ''],
    blank: 60, countCol: 1,
    rules: (ws, f, l) => {
      ws.addConditionalFormatting({ ref: `A${f}:K${l}`, rules: [{ type: 'expression', priority: 1, formulae: [`AND($A${f}<>"",OR($G${f}<>"Yes",AND($H${f}="Yes",$I${f}<>"Yes")))`], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.warn } } } }] });
      ws.addConditionalFormatting({ ref: `J${f}:J${l}`, rules: [{ type: 'expression', priority: 2, formulae: [`AND($B${f}="Slideshow",$J${f}<>"",$J${f}<1920)`], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.amber } } } }] });
    },
    footer: 'Orange width cell: slideshow photo is narrower than 1920 px. No photos copied from newspapers, Facebook or Instagram unless the owner gives written permission.',
  })]);

  S.push(['13. Success stories', table(wb, '13 Stories', {
    title: '13. Success stories (3–6 to start)',
    intro: 'Each story needs a signed consent form from the person. Rows turn red until consent is marked "Yes". A first name only is fine.',
    cols: [{ h: 'Name (or first name only)', w: 20 }, { h: 'Village', w: 18 }, { h: 'Mandal', w: 18 }, { h: 'Business', w: 22 }, { h: 'How the DRDA helped', w: 30 }, { h: 'The story in her own words (English or Telugu)', w: 50 }, { h: 'Words', w: 8, wordsOf: 6 }, { h: 'Photo file name', w: 20 }, { h: 'Signed consent', w: 11, list: YESNO }, { h: 'Consent form file name', w: 22 }, { h: 'Approved by', w: 18 }],
    example: ['Lakshmi (example)', 'Example village', 'Example mandal', 'Millet snacks unit', 'Stree Nidhi loan and RSETI training', 'I started with two kilos of ragi a week. Now our group sells at the Sunday bazaar…', null, 'story_lakshmi.jpg', 'Yes', 'consent_lakshmi.pdf', 'PD'],
    blank: 10, countCol: 1,
    rules: needYes('I'),
  })]);

  S.push(['14. Government compliance (GIGW)', form(wb, '14 GIGW', {
    title: '14. Government compliance pages (required by GIGW)',
    intro: 'Officers named on the Contact, RTI and Grievance pages. We will draft the standard policies for your approval.',
    cols: [{ h: 'Item', w: 34 }, { h: 'Name', w: 30 }, { h: 'Designation', w: 30 }, { h: 'Official phone', w: 18 }, { h: 'Official email', w: 28 }, { h: 'Notes', w: 24 }],
    items: [
      { group: 'Officers' },
      { label: 'Web Information Manager' },
      { label: 'RTI: Public Information Officer (PIO)' },
      { label: 'RTI: Assistant PIO (APIO)' },
      { label: 'RTI: Appellate Authority' },
      { label: 'Grievance officer' },
      { label: 'Grievance process (how a citizen complains, and how long a reply takes)', tall: 60 },
      { group: 'Policies we will draft for approval (write the approving officer\'s name in "Name")' },
      { label: 'Privacy policy' }, { label: 'Copyright policy' }, { label: 'Hyperlinking policy' }, { label: 'Terms of use' }, { label: 'Accessibility statement' },
    ],
  })]);

  const sectionNames = S.map(([n]) => n);
  S.push(['15. Sign-off', table(wb, '15 Sign-off', {
    title: '15. Sign-off',
    intro: 'Who approves each section before it goes live, and who checks the Telugu.',
    cols: [{ h: 'Section', w: 36 }, { h: 'Approved by (name)', w: 24 }, { h: 'Designation', w: 24 }, { h: 'Date approved', w: 14, date: true }, { h: 'Telugu checked by', w: 22 }, { h: 'Notes', w: 24 }],
    prefill: sectionNames.map((n) => [n]), blank: 2, countCol: 2, countOf: sectionNames.length,
  })]);

  // ---- Checklist (second tab)
  const cw = [36, 14, 16, 22, 14, 20, 26]; cw.forEach((w, k) => { ck2.getColumn(k + 1).width = w; });
  ck2.mergeCells('A1:G1'); ck2.getCell('A1').value = `Checklist · DRDA ${d.name} website information`;
  ck2.getCell('A1').font = { name: FONT, size: 15, bold: true, color: { argb: C.title } }; ck2.getRow(1).height = 26;
  ck2.mergeCells('A2:G2'); ck2.getCell('A2').value = 'Click a section name to open its tab. "Filled so far" counts rows or items filled in each tab, not counting the example row. Set the status when a section is sent and when it is approved.';
  ck2.getCell('A2').font = { name: FONT, size: 10, color: { argb: C.note } }; ck2.getCell('A2').alignment = { wrapText: true }; ck2.getRow(2).height = 30;
  const n = S.length, firstRow = 7, lastRow = firstRow + n - 1;
  ck2.getCell('A4').value = 'Sections approved'; ck2.getCell('A4').font = { name: FONT, size: 10, bold: true };
  ck2.getCell('B4').value = { formula: `COUNTIF(B${firstRow}:B${lastRow},"Approved")&" of ${n}"` };
  ck2.getCell('C4').value = { formula: `COUNTIF(B${firstRow}:B${lastRow},"Approved")/${n}` }; ck2.getCell('C4').numFmt = '0%';
  ck2.getCell('D4').value = { formula: `"Sent or approved: "&(COUNTIF(B${firstRow}:B${lastRow},"Sent")+COUNTIF(B${firstRow}:B${lastRow},"Approved"))` };
  ['B4', 'C4', 'D4'].forEach((a) => { ck2.getCell(a).font = { name: FONT, size: 11, bold: true, color: { argb: 'FF175A45' } }; });
  headRow(ck2, 6, ['Section', 'Status', 'Filled so far', 'Collected by (name)', 'Due date', 'Approved by', 'Notes']);
  S.forEach(([label, info], i) => {
    const rr = firstRow + i;
    const a = ck2.getCell(rr, 1); a.value = { text: label, hyperlink: `#${quote(info.sheet)}!A1` };
    a.font = { name: FONT, size: 10, color: { argb: 'FF175A45' }, underline: true }; a.border = BOX; a.alignment = { vertical: 'top', wrapText: true };
    const b = ck2.getCell(rr, 2); b.value = 'Not started'; styleCell(b, 'input'); validate(b, { list: ['Not started', 'Collecting', 'Sent', 'Approved'] });
    const c = ck2.getCell(rr, 3);
    c.value = { formula: info.of ? `${info.count}&" of ${info.of}"` : `${info.count}&" rows"` }; styleCell(c, 'formula');
    for (let k = 4; k <= 7; k++) { const x = ck2.getCell(rr, k); styleCell(x, 'input'); if (k === 5) validate(x, { date: true }); }
  });
  ck2.addConditionalFormatting({ ref: `B${firstRow}:B${lastRow}`, rules: [
    { type: 'cellIs', operator: 'equal', priority: 1, formulae: ['"Approved"'], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: 'FFC8E6C9' } } } },
    { type: 'cellIs', operator: 'equal', priority: 2, formulae: ['"Sent"'], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: 'FFD6E4F5' } } } },
    { type: 'cellIs', operator: 'equal', priority: 3, formulae: ['"Collecting"'], style: { fill: { type: 'pattern', pattern: 'solid', bgColor: { argb: C.amber } } } },
  ] });

  wb.views = [{ activeTab: 0, firstSheet: 0 }];
  const out = path.join(DISTRICTS_DIR, key, 'staff-information');
  fs.mkdirSync(out, { recursive: true });
  const file = path.join(out, `DRDA_${d.name.replace(/\s+/g, '_')}_Website_Information.xlsx`);
  await wb.xlsx.writeFile(file);
  console.log('wrote', file, 'sheets', wb.worksheets.map((w) => w.name).join(' | '));
}

const wanted = process.argv.slice(2);
const keys = wanted.length ? wanted : fs.readdirSync(DISTRICTS_DIR).filter((k) => fs.existsSync(path.join(DISTRICTS_DIR, k, 'staff-information', 'config.json')));
if (!keys.length) { console.error('No districts with staff-information/config.json found under ' + DISTRICTS_DIR); process.exit(1); }
(async () => { for (const k of keys) await build(k); })().catch((e) => { console.error(e); process.exit(1); });
