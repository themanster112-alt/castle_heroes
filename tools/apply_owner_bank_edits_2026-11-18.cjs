// The owner reviewed the whole bank in Excel (Desktop CSV, saved 2026-11-18):
// levels, one question's wording, two wrong options, and one question deleted.
// Cells Excel itself rewrote on saving (fractions turned into dates, "9:55"
// into "09:55") are ignored. Writes an audit, so the historical bank tests can
// undo the change like the other audits.
// Usage: node tools/apply_owner_bank_edits_2026-11-18.cjs <edited.csv> [--write]
const fs = require('node:fs');
const crypto = require('node:crypto');
const [file] = process.argv.slice(2).filter(a => !a.startsWith('--'));
const write = process.argv.includes('--write');
const auditFile = 'data/imports/owner_bank_edits_2026-11-18.json';

const text = fs.readFileSync(file, 'utf8').replace(/^﻿/, '');
const rows = [];
let row = [], field = '', quoted = false;
for (let i = 0; i < text.length; i++) {
  const c = text[i];
  if (quoted) {
    if (c === '"') { if (text[i + 1] === '"') { field += '"'; i++; } else quoted = false; } else field += c;
  } else if (c === '"') quoted = true;
  else if (c === ';') { row.push(field); field = ''; }
  else if (c === '\n') { row.push(field.replace(/\r$/, '')); rows.push(row); row = []; field = ''; }
  else field += c;
}
if (field || row.length) { row.push(field); rows.push(row); }
rows.shift();

const months = 'كانون|شباط|آذار|نيسان|أيار|حزيران|تموز|آب|أيلول|تشرين';
const excelMangled = (before, after) =>
  new RegExp(`^\\d{2}-(${months})`).test(after) || after === `0${before}`;
const levels = { 'سهل': 1, 'متوسط': 2, 'صعب': 3 };
const banksByName = { 'صغار': 'children', 'كبار': 'adults' };
const edited = new Map(rows.filter(r => r.length >= 11).map(r => [`${banksByName[r[0]]}/${r[1]}`, r]));

const audit = {
  reviewedAt: '2026-11-18',
  reason: "Owner's review of the whole bank in Excel (after the three 2026-11-17 batches): levels, wording, wrong options, one deleted question.",
  updated: [], removed: [], ignoredExcelChanges: [], afterHashes: {},
};
for (const bank of ['children', 'adults']) {
  const path = `data/${bank}_questions.json`;
  const raw = fs.readFileSync(path, 'utf8');
  const kept = [];
  for (const q of JSON.parse(raw)) {
    const r = edited.get(`${bank}/${q.id}`);
    if (!r) { audit.removed.push({ bank, id: q.id, record: q, reasons: ['Deleted by the owner in the bank review'] }); continue; }
    const before = JSON.parse(JSON.stringify(q));
    if (r[3] !== q.category || (r[10] || '') !== (q.explanation || '')) {
      throw Error(`${bank}/${q.id}: category or explanation changed; not handled here`);
    }
    if (r[4].trim() !== q.question) q.question = r[4].trim();
    q.level = levels[r[2]];
    const options = r.slice(5, 8);
    if (options.some((o, k) => o !== q.options[k] && excelMangled(q.options[k], o))) {
      audit.ignoredExcelChanges.push({ bank, id: q.id, options: q.options, excel: options });
    } else if (options.join('\u0001') !== q.options.join('\u0001')) {
      if (r[8] !== options[q.correctOptionIndex]) throw Error(`${bank}/${q.id}: the correct answer moved`);
      q.options = options;
    }
    if (JSON.stringify(before) !== JSON.stringify(q)) audit.updated.push({ bank, id: q.id, before, after: JSON.parse(JSON.stringify(q)) });
    kept.push(q);
  }
  const content = JSON.stringify(kept, null, 2) + (raw.endsWith('\n') ? '\n' : '');
  audit.afterHashes[bank] = crypto.createHash('sha256').update(content).digest('hex');
  console.log(`${bank}: ${audit.updated.filter(u => u.bank === bank).length} changed, ${audit.removed.filter(u => u.bank === bank).length} deleted`);
  if (write) fs.writeFileSync(path, content);
}
console.log(`Ignored Excel rewrites: ${audit.ignoredExcelChanges.map(c => `${c.bank}/${c.id}`).join(', ')}`);
if (write) fs.writeFileSync(auditFile, JSON.stringify(audit, null, 2) + '\n');
