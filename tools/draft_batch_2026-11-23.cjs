// Draft bank questions, 2026-11-23: numeric questions about the surahs for
// the vault ("كم آية في سورة…؟", "ما رقم سورة… في المصحف؟"), medium and
// hard, made from tools/quran_surahs.cjs (never typed by hand). Drops any
// question already in the bank or the pending batches.
// Writes data/imports/batch_2026-11-23_{children,adults}.json.
const fs = require('node:fs');
const surahs = require('./quran_surahs.cjs');

const number = (name) => {
  const i = surahs.findIndex(([n]) => n === name);
  if (i < 0) throw new Error(name);
  return i + 1;
};
const verses = (name) => surahs[number(name) - 1][1];
const versesText = (v) => (v <= 10 ? `${v} آيات` : `${v} آية`);

// Two wrong numbers near the right one (none below 1, none equal).
let seed = 11;
const random = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
function near(right, spread) {
  const out = new Set();
  while (out.size < 2) {
    const step = 1 + Math.floor(random() * spread);
    const value = right + (random() < .5 ? -step : step);
    if (value >= 1 && value !== right) out.add(value);
  }
  return [...out].map(String);
}

const shortOnes = ['الكوثر', 'الإخلاص', 'الناس', 'الفلق', 'العصر', 'الفيل', 'قريش', 'الماعون', 'الكافرون', 'النصر', 'المسد', 'القدر'];
const longOnes = ['يس', 'الكهف', 'الملك', 'الرحمن', 'مريم', 'يوسف', 'البقرة', 'الواقعة', 'النبأ'];
const numbered = ['يس', 'الكهف', 'مريم', 'الملك', 'الرحمن', 'الواقعة', 'يوسف', 'الإسراء', 'طه', 'النور', 'لقمان'];

const versesQuestion = (name, level, spread) => [
  'الدين والقرآن', level, `كم آية في سورة ${name}؟`,
  [String(verses(name)), ...near(verses(name), spread)],
  `سورة ${name} ${versesText(verses(name))}، وترتيبها ${number(name)} في المصحف.`,
];
const numberQuestion = (name, level) => [
  'الدين والقرآن', level, `ما ترتيب سورة ${name} في المصحف؟`,
  [String(number(name)), ...near(number(name), 4)],
  `سورة ${name} هي السورة رقم ${number(name)}، وعدد آياتها ${verses(name)}.`,
];

const children = [
  ...shortOnes.map((name) => versesQuestion(name, 2, 2)),
  versesQuestion('البقرة', 3, 14),
  versesQuestion('الملك', 3, 5),
];
const adults = [
  ...shortOnes.slice(0, 8).map((name) => versesQuestion(name, 2, 2)),
  ...longOnes.map((name) => versesQuestion(name, 3, name === 'البقرة' ? 14 : 6)),
  ...numbered.slice(0, 8).map((name) => numberQuestion(name, 3)),
];

const norm = (s) =>
  s.replace(/[ً-ْ«»؟?،,.:!']/g, '').replace(/[إأآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه').replace(/\s+/g, ' ').trim();
function build(rows, collection, out, prefix) {
  const raw = JSON.parse(fs.readFileSync(`data/${collection}.json`, 'utf8'));
  const pending = fs.readdirSync('data/imports')
    .filter((f) => f.startsWith('batch_2026-11-2') && f.endsWith(`_${out}.json`) && !f.startsWith('batch_2026-11-23'))
    .flatMap((f) => JSON.parse(fs.readFileSync(`data/imports/${f}`, 'utf8')).questions);
  const bank = [...raw, ...pending].map((q) => norm(q.question));
  const questions = [];
  for (const [category, level, question, options, explanation] of rows) {
    if (bank.includes(norm(question))) {
      console.log('already in the bank:', question);
      continue;
    }
    if (new Set(options).size !== 3) throw new Error(question);
    questions.push({
      source: `${prefix}-${String(questions.length + 1).padStart(3, '0')}`,
      category, level, question, options, correctOptionIndex: 0, explanation,
    });
  }
  fs.writeFileSync(`data/imports/batch_2026-11-23_${out}.json`, JSON.stringify({
    collection,
    status: 'draft',
    purpose: 'Surah verses and order for the vault, 2026-11-23 (from tools/quran_surahs.cjs).',
    difficultyMethod: 'Short surahs medium; long surahs and the order in the mushaf hard.',
    questions,
    merged: false,
  }, null, 2) + '\n');
  return questions.length;
}
console.log('children', build(children, 'children_questions', 'children', 'b20261123-c'));
console.log('adults', build(adults, 'adults_questions', 'adults', 'b20261123-a'));
