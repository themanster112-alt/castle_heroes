// Applies docs/QUESTION_LEVEL_REVIEW_2026-11-12.md (owner approved as written):
// level changes, two duplicate children questions removed, wording fixes.
// Writes an audit so the historical bank tests can undo it.
// Usage: node tools/apply_level_review_2026-11-12.cjs [--write]
const fs = require('node:fs');
const crypto = require('node:crypto');
const write = process.argv.includes('--write');

const levels = {
  children: {271: 1, 303: 1, 24: 1, 272: 2, 276: 2, 287: 2, 289: 2, 295: 2, 300: 2, 304: 2, 111: 2, 99: 3, 155: 3, 98: 3},
  adults: {404: 1, 428: 1, 412: 2, 455: 2, 458: 2, 451: 2, 452: 2, 467: 2, 471: 2, 472: 2, 473: 2, 474: 2, 475: 2, 476: 2,
    299: 2, 190: 2, 214: 3, 231: 3, 254: 3, 342: 3, 345: 3, 394: 3},
};
const removed = {children: ['288', '296']};
const zakariya = {
  question: 'من النبي الذي جعل الله علامته ألا يكلّم الناس ثلاث ليالٍ؟',
  explanation: 'بشّر الله زكريا بيحيى، وجعل علامته ألا يكلّم الناس ثلاث ليالٍ وهو سليم، كما في سورة مريم.',
};
const edits = {
  children: {
    103: row => Object.assign(row, zakariya),
    274: row => { row.options = row.options.map((o, i) => i === row.correctOptionIndex ? o : null); const free = ['تونس', 'ليبيا']; row.options = row.options.map(o => o ?? free.shift()); },
  },
  adults: {
    174: row => Object.assign(row, zakariya),
    63: row => { row.options = row.options.map(o => o === 'المطفيين' ? 'المطففين' : o); },
  },
};

const audit = {
  reviewedAt: '2026-11-12',
  reason: 'Owner-approved level review of the whole bank (docs/QUESTION_LEVEL_REVIEW_2026-11-12.md).',
  updated: [], removed: [], afterHashes: {},
};
for (const bank of ['children', 'adults']) {
  const file = `data/${bank}_questions.json`;
  const raw = fs.readFileSync(file, 'utf8');
  let rows = JSON.parse(raw);
  for (const id of removed[bank] ?? []) {
    const record = rows.find(r => r.id === id);
    if (!record) throw Error(`${bank}/${id} missing`);
    audit.removed.push({bank, id, record});
  }
  rows = rows.filter(r => !(removed[bank] ?? []).includes(r.id));
  const touched = new Set([...Object.keys(levels[bank]), ...Object.keys(edits[bank])]);
  for (const id of touched) {
    const row = rows.find(r => r.id === id);
    if (!row) throw Error(`${bank}/${id} missing`);
    const before = JSON.parse(JSON.stringify(row));
    if (levels[bank][id]) {
      if (row.level === levels[bank][id]) throw Error(`${bank}/${id} already level ${row.level}`);
      row.level = levels[bank][id];
    }
    edits[bank][id]?.(row);
    if (JSON.stringify(before) === JSON.stringify(row)) throw Error(`${bank}/${id} unchanged`);
    audit.updated.push({bank, id, before, after: JSON.parse(JSON.stringify(row))});
  }
  const content = JSON.stringify(rows, null, 2) + (raw.endsWith('\n') ? '\n' : '');
  audit.afterHashes[bank] = crypto.createHash('sha256').update(content).digest('hex');
  const count = l => rows.filter(r => r.level === l).length;
  console.log(`${bank}: ${rows.length} questions, ${count(1)}/${count(2)}/${count(3)}`);
  if (write) fs.writeFileSync(file, content);
}
if (write) fs.writeFileSync('data/imports/question_levels_2026-11-12.json', JSON.stringify(audit, null, 2) + '\n');
