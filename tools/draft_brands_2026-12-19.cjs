// Brands and cars, varied questions (no country-of-origin), 2026-12-19.
// pending batch and lists similar ones. Writes
// data/imports/batch_2026-12-19_{children,adults}.json.
const fs = require('node:fs');
const norm = (s) => String(s).replace(/[\u064B-\u0652]/g, '').replace(/\s+/g, ' ').trim();
function build(rows, collection, out, prefix) {
  const raw = JSON.parse(fs.readFileSync(`data/${collection}.json`, 'utf8'));
  const pending = fs.readdirSync('data/imports')
    .filter((f) => f.startsWith('batch_2026-') && f.endsWith(`_${out}.json`) && !f.startsWith('batch_2026-12-19_brands'))
    .flatMap((f) => JSON.parse(fs.readFileSync(`data/imports/${f}`, 'utf8')))
    .flatMap((b) => (b.merged ? [] : b.questions));
  const known = [...raw, ...pending];
  const bank = new Set(known.map((q) => norm(q.question)));
  const questions = [];
  const seen = new Set();
  // The review page groups questions by category; keep the batch in the same order.
  const groups = new Map();
  for (const row of rows) groups.set(row[0], [...(groups.get(row[0]) || []), row]);
  for (const [category, level, question, options, explanation] of [...groups.values()].flat()) {
    if (bank.has(norm(question)) || seen.has(norm(question))) { console.log('already there:', question); continue; }
    seen.add(norm(question));
    if (new Set(options).size !== 3) throw new Error(question);
    for (const q of known) {
      if (norm(q.options[q.correctOptionIndex]) === norm(options[0]) &&
          question.split(' ').filter((w) => w.length > 3 && q.question.includes(w)).length >= 3) {
        console.log(`  similar? ${question}\n       ~ ${q.question}`);
      }
    }
    questions.push({ source: `${prefix}-${String(questions.length + 1).padStart(3, '0')}`, category, level, question, options, correctOptionIndex: 0, explanation });
  }
  fs.writeFileSync(`data/imports/batch_2026-12-19_brands_${out}.json`, JSON.stringify({
    collection, status: 'draft',
    purpose: 'Brands and cars asked in many ways: founders, first names, slogans, logos, products (text only).',
    difficultyMethod: 'Everyday customs easy; rulings and well-known events medium; dates and details hard.',
    questions, merged: false,
  }, null, 2) + '\n');
  return questions.length;
}
console.log('children', build(require('./draft_brands_2026-12-19_children.cjs'), 'children_questions', 'children', 'b20261219b-c'));
console.log('adults', build(require('./draft_brands_2026-12-19_adults.cjs'), 'adults_questions', 'adults', 'b20261219b-a'));
