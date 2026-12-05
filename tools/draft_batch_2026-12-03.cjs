// Draft bank questions, 2026-12-03: the thin categories again (see the two
// files with the questions). Drops any question already in the bank or in a
// pending batch and lists bank questions with the same answer for a look.
// Writes data/imports/batch_2026-12-03_{children,adults}.json.
const fs = require('node:fs');
const norm = (s) => String(s).replace(/[\u064B-\u0652]/g, '').replace(/\s+/g, ' ').trim();

function build(rows, collection, out, prefix) {
  const raw = JSON.parse(fs.readFileSync(`data/${collection}.json`, 'utf8'));
  const pending = fs.readdirSync('data/imports')
    .filter((f) => f.startsWith('batch_2026-') && f.endsWith(`_${out}.json`) && !f.startsWith('batch_2026-12-03'))
    .flatMap((f) => JSON.parse(fs.readFileSync(`data/imports/${f}`, 'utf8')))
    .flatMap((b) => (b.merged ? [] : b.questions));
  const known = [...raw, ...pending];
  const bank = new Set(known.map((q) => norm(q.question)));
  const questions = [];
  const seen = new Set();
  for (const [category, level, question, options, explanation] of rows) {
    if (bank.has(norm(question)) || seen.has(norm(question))) {
      console.log('already there:', question);
      continue;
    }
    seen.add(norm(question));
    if (new Set(options).size !== 3) throw new Error(question);
    for (const q of known) {
      if (norm(q.options[q.correctOptionIndex]) === norm(options[0]) &&
          question.split(' ').filter((w) => w.length > 3 && q.question.includes(w)).length >= 3) {
        console.log(`  similar? ${question}\n       ~ ${q.question}`);
      }
    }
    questions.push({
      source: `${prefix}-${String(questions.length + 1).padStart(3, '0')}`,
      category, level, question, options, correctOptionIndex: 0, explanation,
    });
  }
  fs.writeFileSync(`data/imports/batch_2026-12-03_${out}.json`, JSON.stringify({
    collection,
    status: 'draft',
    purpose: 'The thin categories, 2026-12-03: proverbs, brands, cars, general knowledge, cartoons, history, food, animals, easy science (text only).',
    difficultyMethod: 'Everyday things easy; brand countries and authors medium; less known facts hard.',
    questions,
    merged: false,
  }, null, 2) + '\n');
  return questions.length;
}
console.log('children', build(require('./draft_batch_2026-12-03_children.cjs'), 'children_questions', 'children', 'b20261203-c'));
console.log('adults', build(require('./draft_batch_2026-12-03_adults.cjs'), 'adults_questions', 'adults', 'b20261203-a'));
