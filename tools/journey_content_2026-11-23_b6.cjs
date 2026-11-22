// Sixth batch of journey content (draft for owner review, 2026-11-23):
// ordering sets, medium and hard: the surahs in mushaf order and by number
// of verses (made from tools/quran_surahs.cjs, never typed by hand), bite
// strength, sting pain, wind strength, and a few from the Quran and Sunnah.
// Writes docs/JOURNEY_CONTENT_2026-11-23_b6.md; with --merge (after the
// owner's approval) appends to data/journey/ordering.json under new ids.
const fs = require('node:fs');
const path = require('node:path');
const surahs = require('./quran_surahs.cjs');

const tag = 'b6';
const dir = path.join(__dirname, '../data/journey');

// A fixed random (the same sets every run).
let seed = 23;
const random = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const pick = (list, n) => {
  const copy = [...list];
  const out = [];
  while (out.length < n && copy.length) out.push(copy.splice(Math.floor(random() * copy.length), 1)[0]);
  return out;
};
const name = (n) => surahs[n - 1][0];
const verses = (n) => surahs[n - 1][1];
// 3 to 10 take the plural (آيات); 11 and more the singular (آية).
const versesText = (n) => { const v = verses(n); return v <= 10 ? `${v} آيات` : `${v} آية`; };

// Surahs children and adults know well.
const juzAmma = Array.from({length: 37}, (_, i) => 78 + i);
const famous = [1, 2, 3, 4, 12, 18, 19, 20, 24, 31, 36, 55, 56, 67, 71, 78, 97, 108, 112, 113, 114];
const middle = Array.from({length: 60}, (_, i) => 10 + i);

const sets = [];
const used = new Set();
// Four surahs, in mushaf order; [gap] keeps them apart.
function byMushaf(age, level, pool, count, gap) {
  for (let made = 0, tries = 0; made < count && tries < 500; tries++) {
    const four = pick(pool, 4).sort((a, b) => a - b);
    if (four.some((n, i) => i && n - four[i - 1] < gap)) continue;
    const key = 'm' + four.join(',');
    if (used.has(key)) continue;
    used.add(key);
    sets.push([age, level, 'رتّب السور كما في المصحف', four.map((n) => [name(n), `رقم ${n}`])]);
    made++;
  }
}
// Four surahs from the fewest verses to the most; [ratio] keeps the counts apart.
function byVerses(age, level, pool, count, ratio) {
  for (let made = 0, tries = 0; made < count && tries < 500; tries++) {
    const four = pick(pool, 4).sort((a, b) => verses(a) - verses(b));
    if (four.some((n, i) => i && verses(n) < verses(four[i - 1]) * ratio)) continue;
    const key = 'v' + [...four].sort((a, b) => a - b).join(',');
    if (used.has(key)) continue;
    used.add(key);
    sets.push([age, level, 'رتّب السور من الأقل آيات إلى الأكثر', four.map((n) => [name(n), versesText(n)])]);
    made++;
  }
}
byMushaf('child', 2, juzAmma, 6, 3);
byMushaf('adult', 2, famous, 6, 2);
byMushaf('adult', 3, middle, 8, 2);
byVerses('child', 2, [...famous, ...juzAmma.slice(-12)], 4, 2);
byVerses('adult', 2, famous, 4, 1.6);
byVerses('adult', 3, middle, 6, 1.15);

// [age, level, prompt, [[text, note] x4]] in the right order
const written = [
  // How hard animals bite (commonly cited bite force, PSI).
  ['all', 2, 'رتّب من الأضعف عضّة إلى الأقوى', [['الإنسان', 'نحو 160'], ['الكلب', 'نحو 240'], ['الأسد', 'نحو 650'], ['التمساح', 'نحو 3700']]],
  ['all', 2, 'رتّب من الأضعف عضّة إلى الأقوى', [['الإنسان'], ['الأسد'], ['فرس النهر', 'نحو 1800'], ['تمساح المياه المالحة', 'أقوى عضّة معروفة']]],
  ['adult', 3, 'رتّب من الأضعف عضّة إلى الأقوى', [['الأسد', 'نحو 650'], ['النمر', 'نحو 1050'], ['الغوريلا', 'نحو 1300'], ['فرس النهر', 'نحو 1800']]],
  ['adult', 3, 'رتّب من الأضعف عضّة إلى الأقوى', [['الكلب', 'نحو 240'], ['الضبع', 'نحو 1100'], ['الجاغوار', 'نحو 1500'], ['التمساح', 'نحو 3700']]],
  // Sting pain (Schmidt sting pain index, 1 to 4).
  ['adult', 3, 'رتّب من الأخف لسعة إلى الأشد ألمًا', [['النملة النارية', '1'], ['نحلة العسل', '2'], ['الدبور الورقي', '3'], ['نملة الرصاصة', '4، الأشد']]],
  // Wind.
  ['child', 2, 'رتّب من الأضعف إلى الأقوى', [['النسيم'], ['الريح'], ['العاصفة'], ['الإعصار']]],
  // From the Quran and Sunnah.
  ['all', 2, 'رتّب أركان الإسلام كما في حديث جبريل', [['الشهادتان'], ['إقامة الصلاة'], ['إيتاء الزكاة'], ['صوم رمضان']]],
  ['all', 3, 'رتّب مراحل خلق الإنسان كما في سورة المؤمنون', [['النطفة'], ['العلقة'], ['المضغة'], ['العظام']]],
  ['adult', 3, 'رتّب أيام الحج', [['يوم التروية', '8 ذو الحجة'], ['يوم عرفة', '9 ذو الحجة'], ['يوم النحر', '10 ذو الحجة'], ['أيام التشريق', '11–13 ذو الحجة']]],
];

const all = [...sets, ...written];
// No set repeats one already in the game (same cards).
const existing = new Set(
  JSON.parse(fs.readFileSync(path.join(dir, 'ordering.json'), 'utf8'))
    .filter((s) => !s.id.includes(`-${tag}-`))
    .map((s) => s.items.map((i) => i.text).join('|')),
);
for (const [, , prompt, items] of all) {
  if (items.length !== 4) throw new Error(prompt);
  if (existing.has(items.map(([t]) => t).join('|'))) throw new Error(`already in the game: ${prompt}`);
}

const pad = (i) => String(i + 1).padStart(2, '0');
function merge(file, items) {
  const target = path.join(dir, file);
  const old = JSON.parse(fs.readFileSync(target, 'utf8')).filter((item) => !item.id.includes(`-${tag}-`));
  fs.writeFileSync(target, JSON.stringify([...old, ...items], null, 1) + '\n');
  return old.length + items.length;
}
const totals = !process.argv.includes('--merge') ? 'draft only (not merged)' : {
  ordering: merge('ordering.json', all.map(([age, level, prompt, items], i) => ({
    id: `o-${tag}-${pad(i)}`, age, level, prompt,
    items: items.map(([text, note]) => (note ? {text, note} : {text})),
  }))),
};

const ages = {all: 'الجميع', child: 'الأطفال', adult: 'الكبار'};
const levels = ['', 'سهل', 'متوسط', 'صعب'];
let md = '# محتوى الرحلة — الدفعة السادسة: ترتيب السور والعضّات واللسعات (مسودة 23 نوفمبر 2026)\n\n';
md += '**الحالة: بانتظار مراجعة المالك.** احذف ما لا يعجبك أو عدّله هنا مباشرة، ثم قل "اعتمد".\n\n';
md += 'أرقام السور وعدد آياتها مأخوذة من جدول واحد للسور الـ114 (برواية حفص، مجموعها 6236 آية)، والبرنامج يختار منها. ما بين القوسين يظهر بعد التحقق.\n\n';
all.forEach(([age, level, prompt, items], i) => {
  md += `${i + 1}. **[${ages[age]} • ${levels[level]}]** ${prompt}\n   - ${items.map(([t, n]) => (n ? `${t} (${n})` : t)).join(' ← ')}\n`;
});
fs.writeFileSync(path.join(__dirname, '../docs/JOURNEY_CONTENT_2026-11-23_b6.md'), md);
console.log(totals, all.length);
