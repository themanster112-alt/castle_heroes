// Adds the 💡 explanations written for existing questions (owner approved
// them without a review round on 2026-11-11) and records an audit, so the
// historical bank tests can undo it like the other audits.
// Usage: node tools/merge_explanations.cjs [--write]
const fs = require('node:fs');
const crypto = require('node:crypto');
const write = process.argv.includes('--write');
const sources = {
  children: ['explanations_children_1.json', 'explanations_children_2.json'],
  adults: ['explanations_adults_1.json', 'explanations_adults_2.json', 'explanations_adults_3.json'],
};
const audit = {
  reviewedAt: '2026-11-11',
  reason: 'Explanations (💡) for existing questions, approved by the owner without a review round.',
  updated: [], removed: [], afterHashes: {},
};
for (const [bank, files] of Object.entries(sources)) {
  const file = `data/${bank}_questions.json`;
  const raw = fs.readFileSync(file, 'utf8');
  const rows = JSON.parse(raw);
  const byId = new Map(rows.map(row => [row.id, row]));
  for (const name of files) {
    for (const [id, text] of Object.entries(JSON.parse(fs.readFileSync(`data/imports/${name}`, 'utf8')))) {
      const row = byId.get(id);
      if (!row) throw Error(`${bank}/${id} not in the bank`);
      if (row.explanation) throw Error(`${bank}/${id} already explained`);
      const clean = text.trim();
      if (!clean || clean.length > 200) throw Error(`${bank}/${id} bad length`);
      const before = {...row};
      row.explanation = clean;
      audit.updated.push({bank, id, before, after: {...row}});
    }
  }
  const content = JSON.stringify(rows, null, 2) + (raw.endsWith('\n') ? '\n' : '');
  audit.afterHashes[bank] = crypto.createHash('sha256').update(content).digest('hex');
  const missing = rows.filter(row => !row.explanation).map(row => row.id);
  console.log(`${bank}: +${audit.updated.filter(u => u.bank === bank).length}, still without: ${missing.join(',') || 'none'}`);
  if (write) fs.writeFileSync(file, content);
}
if (write) fs.writeFileSync('data/imports/question_explanations_2026-11-11.json', JSON.stringify(audit, null, 2) + '\n');
