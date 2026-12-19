// Picture questions of 2026-12-17: copies the checked photos into
// assets/question_photos, writes the two batch drafts and the review page.
// usage: node tools/draft_photos_2026-12-19.cjs <fetch output folder>
const fs = require('node:fs');
const path = require('node:path');
const work = process.argv[2];
const rows = require('./draft_photos_2026-12-19_rows.cjs');
const fetched = Object.fromEntries(JSON.parse(fs.readFileSync(path.join(work, 'result.json'), 'utf8')).map((r) => [r.slug, r]));
const photos = path.join(__dirname, '../assets/question_photos');
const norm = (s) => String(s).replace(/[\u064B-\u0652]/g, '').replace(/\s+/g, ' ').trim();
const lv = { 1: 'سهل', 2: 'متوسط', 3: 'صعب' };

// Photos already in the game (tracked by git) are reused as they are.
const tracked = new Set(require('node:child_process').execSync('git ls-files assets/question_photos', { encoding: 'utf8' }).split('\n').filter(Boolean).map((f) => path.basename(f, '.jpg')));
const credits = {};
const used = [];
for (const [slug] of rows) {
  const dest = path.join(photos, slug + '.jpg');
  if (tracked.has(slug)) { used.push([slug, 'existing']); continue; }
  const r = fetched[slug];
  if (!r || r.error) throw new Error('no photo for ' + slug);
  fs.copyFileSync(path.join(work, slug + '.jpg'), dest);
  credits[slug] = { author: r.author, license: r.license, source: r.page };
  used.push([slug, 'new']);
}
fs.writeFileSync(path.join(__dirname, '../data/imports/photos_2026-12-19_credits.json'), JSON.stringify(credits, null, 1) + '\n');

function build(collection, out, index, prefix) {
  const bank = JSON.parse(fs.readFileSync(`data/${collection}.json`, 'utf8'));
  const have = new Set(bank.map((q) => norm(q.question) + '#' + (q.flagUrl || '')));
  const questions = [];
  for (const row of rows) {
    const [slug, category, , , question, options, explanation] = row;
    const level = row[index];
    if (!level) continue;
    const isExisting = used.find((u) => u[0] === slug)[1] === 'existing';
    // A picture already asked in the adults' bank is not asked there again.
    if (isExisting && collection === 'adults_questions') continue;
    const flagUrl = `assets/question_photos/${slug}.jpg`;
    if (have.has(norm(question) + '#' + flagUrl)) continue;
    if (new Set(options).size !== 3) throw new Error(slug);
    questions.push({
      source: `${prefix}-${slug}`, category, level, question, options,
      correctOptionIndex: 0, flagUrl, explanation,
    });
  }
  fs.writeFileSync(`data/imports/batch_2026-12-19_ramadan_photos_${out}.json`, JSON.stringify({
    collection, status: 'draft',
    purpose: 'Ramadan picture questions: sweets, drinks, customs and mosques (free-licence Commons photos). They need a new app version.',
    difficultyMethod: 'Everyday animals, food and famous landmarks easy; well-known but less common ones medium; rare species and sites hard.',
    questions, merged: false,
  }, null, 2) + '\n');
  return questions;
}
const kids = build('children_questions', 'children', 2, 'b20261219p-c');
const adults = build('adults_questions', 'adults', 3, 'b20261219p-a');
console.log('children', kids.length, 'adults', adults.length, 'new photos', Object.keys(credits).length);

let md = '# أسئلة صور رمضان (مسودة 19 ديسمبر 2026)\n\n';
md += '**الحالة: مسودة بانتظار مراجعة المالك.** كل الصور من ويكيميديا كومنز برخص حرة (تُذكر في «حقوق الصور» داخل اللعبة). أسئلة الصور تحتاج **نسخة جديدة من التطبيق** (النسخ القديمة تتجاهلها).\n\n';
md += 'احذف أي سطر لا يعجبك، أو غيّر الخيارات أو المستوى، ثم قل «اعتمد».\n\n';
const count = (a) => [1, 2, 3].map((l) => a.filter((q) => q.level === l).length).join(' / ');
md += `الأطفال: ${kids.length} (سهل/متوسط/صعب = ${count(kids)}). الكبار: ${adults.length} (${count(adults)}).\n\n`;
for (const [title, list] of [['الأطفال', kids], ['الكبار', adults]]) {
  md += `## ${title}\n\n| # | الصورة | السؤال | الجواب ✔ | الخيارات الخاطئة | المستوى | القسم |\n|---|---|---|---|---|---|---|\n`;
  list.forEach((q, i) => {
    md += `| ${i + 1} | <img src="../${q.flagUrl}" width="110"> | ${q.question} | **${q.options[0]}** | ${q.options.slice(1).join('، ')} | ${lv[q.level]} | ${q.category} |\n`;
  });
  md += '\n';
}
fs.writeFileSync(path.join(__dirname, '../docs/QUESTION_BATCH_2026-12-19_ramadan_photos.md'), md);
