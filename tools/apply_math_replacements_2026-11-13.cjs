// Owner's decision of 2026-11-13: long arithmetic/logic questions cannot be
// solved in the 20-second answer time, so each is replaced by a short one that
// keeps the old id, level and category. The replacements are read from the
// reviewed document, and an audit is written so the historical bank tests can
// undo the change like the other audits.
// Usage: node tools/apply_math_replacements_2026-11-13.cjs [--write]
const fs = require('node:fs');
const crypto = require('node:crypto');
const write = process.argv.includes('--write');
const auditFile = 'data/imports/math_replacements_2026-11-13.json';
const doc = fs.readFileSync('docs/QUESTION_REPLACEMENTS_MATH_2026-11-13.md', 'utf8').split(/\r?\n/);
const banks = { 'كبار': 'adults', 'صغار': 'children' };

const replacements = [];
for (let i = 0; i < doc.length; i++) {
  const head = doc[i].match(/^\d+\. \*\*(كبار|صغار) (\d+)\*\* — القديم: (.+)$/);
  if (!head) continue;
  if (/إبقاء/.test(doc[i])) continue;
  const question = doc[i + 1].match(/^\s+- الجديد: (.+)$/)?.[1].trim();
  const options = doc[i + 2].match(/^\s+- \*\*(.+) ✔\*\* · (.+) · (.+)$/)?.slice(1).map(o => o.trim());
  const explanation = doc[i + 3].match(/^\s+- _(.+)_$/)?.[1].trim();
  if (!question || !options || !explanation) throw Error(`Cannot read the replacement of ${head[1]} ${head[2]}`);
  if (new Set(options).size !== 3) throw Error(`Repeated option in ${head[1]} ${head[2]}`);
  replacements.push({ bank: banks[head[1]], id: head[2], old: head[3].trim(), question, options, explanation });
}

const normalized = text => text.replace(/[\sً-ٟـ؟?!.,،]/g, '').toLowerCase();
const audit = {
  reviewedAt: '2026-11-13',
  reason: 'Owner: arithmetic/logic questions too long for the 20-second timer are replaced by short ones (same id, level and category).',
  updated: [], removed: [], afterHashes: {},
};
for (const bank of ['children', 'adults']) {
  const file = `data/${bank}_questions.json`;
  const raw = fs.readFileSync(file, 'utf8');
  const rows = JSON.parse(raw);
  for (const change of replacements.filter(r => r.bank === bank)) {
    const row = rows.find(r => r.id === change.id);
    if (!row) throw Error(`${bank}/${change.id} not found`);
    if (row.question !== change.old) throw Error(`${bank}/${change.id}: the bank's text differs from the reviewed one`);
    const before = JSON.parse(JSON.stringify(row));
    // Spread the correct answer over the three places, by the question's number.
    const correct = Number(change.id) % 3;
    const wrong = change.options.slice(1);
    row.question = change.question;
    row.options = [0, 1, 2].map(place => place === correct ? change.options[0] : wrong.shift());
    row.correctOptionIndex = correct;
    row.explanation = change.explanation;
    audit.updated.push({ bank, id: row.id, before, after: JSON.parse(JSON.stringify(row)) });
  }
  const seen = new Map();
  for (const row of rows) {
    const key = normalized(row.question) + (row.flagUrl ? `#${row.flagUrl}` : '');
    if (seen.has(key)) throw Error(`${bank}: ${row.id} repeats ${seen.get(key)}`);
    seen.set(key, row.id);
  }
  const content = JSON.stringify(rows, null, 2) + (raw.endsWith('\n') ? '\n' : '');
  audit.afterHashes[bank] = crypto.createHash('sha256').update(content).digest('hex');
  console.log(`${bank}: ${audit.updated.filter(u => u.bank === bank).length} replaced`);
  if (write) fs.writeFileSync(file, content);
}
if (write) fs.writeFileSync(auditFile, JSON.stringify(audit, null, 2) + '\n');
