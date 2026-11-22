// Facts tables, each feeding several games at once (draft for owner review,
// 2026-11-23): animals (group, legs), the Hijri months, chemical elements.
// From every table: spy rounds and ordering sets for the journey, numeric
// questions for the vault and ordinary questions for the bank.
// Writes docs/FACTS_CONTENT_2026-11-23.md and the bank drafts
// data/imports/batch_2026-11-23b_{children,adults}.json; with --merge (after
// the owner's approval) appends the journey sets under the tag "f1".
const fs = require('node:fs');
const path = require('node:path');

const tag = 'f1';
const dir = path.join(__dirname, '../data/journey');
let seed = 2311;
const random = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const pick = (list, n) => {
  const copy = [...list];
  const out = [];
  while (out.length < n && copy.length) out.push(copy.splice(Math.floor(random() * copy.length), 1)[0]);
  return out;
};

// ───────────── Tables ─────────────
// Animal groups: [key, plural (كلها من …), singular (… من …)]
const groups = {
  mammal: 'الثدييات', bird: 'الطيور', reptile: 'الزواحف', amphibian: 'البرمائيات',
  fish: 'الأسماك', insect: 'الحشرات', arachnid: 'العنكبيات', crustacean: 'القشريات',
};
// [name, group, legs (null when the answer could be argued)]
const animals = [
  ['الأسد', 'mammal', 4], ['النمر', 'mammal', 4], ['الذئب', 'mammal', 4], ['الفيل', 'mammal', 4],
  ['الزرافة', 'mammal', 4], ['الحصان', 'mammal', 4], ['البقرة', 'mammal', 4], ['الجمل', 'mammal', 4],
  ['الأرنب', 'mammal', 4], ['القطة', 'mammal', 4], ['الدلفين', 'mammal', 0], ['الحوت', 'mammal', 0],
  ['الخفاش', 'mammal', null], ['الإنسان', 'mammal', 2],
  ['النسر', 'bird', 2], ['الحمامة', 'bird', 2], ['البطريق', 'bird', 2], ['النعامة', 'bird', 2],
  ['الدجاجة', 'bird', 2], ['البومة', 'bird', 2], ['الببغاء', 'bird', 2], ['البطة', 'bird', 2],
  ['التمساح', 'reptile', 4], ['السلحفاة', 'reptile', 4], ['الثعبان', 'reptile', 0],
  ['السحلية', 'reptile', 4], ['الحرباء', 'reptile', 4],
  ['الضفدع', 'amphibian', 4],
  ['القرش', 'fish', 0], ['سمك السلمون', 'fish', 0], ['سمك التونة', 'fish', 0],
  ['النحلة', 'insect', 6], ['النملة', 'insect', 6], ['الفراشة', 'insect', 6], ['الذبابة', 'insect', 6],
  ['الجرادة', 'insect', 6], ['الخنفساء', 'insect', 6],
  ['العنكبوت', 'arachnid', 8], ['العقرب', 'arachnid', 8],
  ['السلطعون', 'crustacean', 10], ['الروبيان', 'crustacean', 10],
];
const months = ['محرم', 'صفر', 'ربيع الأول', 'ربيع الآخر', 'جمادى الأولى', 'جمادى الآخرة',
  'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'];
const sacred = ['محرم', 'رجب', 'ذو القعدة', 'ذو الحجة'];
// [name, symbol, atomic number, kind at room temperature]
const elements = [
  ['الهيدروجين', 'H', 1, 'gas'], ['الهيليوم', 'He', 2, 'gas'], ['الليثيوم', 'Li', 3, 'metal'],
  ['الكربون', 'C', 6, 'solid'], ['النيتروجين', 'N', 7, 'gas'], ['الأكسجين', 'O', 8, 'gas'],
  ['الصوديوم', 'Na', 11, 'metal'], ['المغنيسيوم', 'Mg', 12, 'metal'], ['الألمنيوم', 'Al', 13, 'metal'],
  ['السيليكون', 'Si', 14, 'solid'], ['الفوسفور', 'P', 15, 'solid'], ['الكبريت', 'S', 16, 'solid'],
  ['الكلور', 'Cl', 17, 'gas'], ['البوتاسيوم', 'K', 19, 'metal'], ['الكالسيوم', 'Ca', 20, 'metal'],
  ['الحديد', 'Fe', 26, 'metal'], ['النحاس', 'Cu', 29, 'metal'], ['الخارصين (الزنك)', 'Zn', 30, 'metal'],
  ['الفضة', 'Ag', 47, 'metal'], ['القصدير', 'Sn', 50, 'metal'], ['اليود', 'I', 53, 'solid'],
  ['الذهب', 'Au', 79, 'metal'], ['الرصاص', 'Pb', 82, 'metal'], ['اليورانيوم', 'U', 92, 'metal'],
];
const kinds = {gas: 'غازات في درجة حرارة الغرفة', metal: 'فلزات', solid: 'لافلزات صلبة'};
const kindOne = {gas: 'غاز', metal: 'فلز', solid: 'لافلز صلب'};

// ───────────── Journey: spies ─────────────
const spies = [];
const usedSpy = new Set();
function spyFrom(age, level, pool, groupOf, reason, count) {
  for (let made = 0, tries = 0; made < count && tries < 800; tries++) {
    const [first] = pick(pool, 1);
    const same = pool.filter((x) => groupOf(x) === groupOf(first));
    const other = pool.filter((x) => groupOf(x) !== groupOf(first));
    if (same.length < 3 || !other.length) continue;
    const three = pick(same, 3);
    const [spy] = pick(other, 1);
    const key = [...three.map((x) => x[0])].sort().join('|');
    if (usedSpy.has(key)) continue;
    usedSpy.add(key);
    spies.push([age, level, three.map((x) => x[0]), spy[0], reason(three[0], spy)]);
    made++;
  }
}
const kidAnimals = animals.filter(([n]) => !['الخفاش', 'سمك السلمون', 'سمك التونة', 'الروبيان', 'الإنسان'].includes(n));
spyFrom('child', 2, kidAnimals, (a) => a[1],
  (a, s) => `كلها من ${groups[a[1]]}، و${s[0]} من ${groups[s[1]]}.`, 8);
// Hard: the look-alikes (a spider among insects, a whale among fish…).
const tricky = [
  ['adult', 3, ['النحلة', 'النملة', 'الفراشة'], 'العنكبوت', 'كلها حشرات لها ست أرجل، والعنكبوت من العنكبيات وله ثماني أرجل.'],
  ['adult', 3, ['القرش', 'سمك السلمون', 'سمك التونة'], 'الدلفين', 'كلها أسماك، والدلفين من الثدييات يتنفس الهواء ويرضع صغاره.'],
  ['adult', 3, ['التمساح', 'السحلية', 'الحرباء'], 'الضفدع', 'كلها من الزواحف، والضفدع من البرمائيات.'],
  ['all', 2, ['البطريق', 'النعامة', 'الدجاجة'], 'الخفاش', 'كلها طيور، والخفاش من الثدييات رغم أنه يطير.'],
];
spies.push(...tricky);
spyFrom('adult', 2, elements, (e) => e[3],
  (e, s) => `كلها ${kinds[e[3]]}، و${s[0]} ${kindOne[s[3]]}.`, 5);
spies.push(
  ['all', 2, ['محرم', 'رجب', 'ذو الحجة'], 'رمضان', 'كلها من الأشهر الحُرُم، ورمضان شهر الصيام وليس منها.'],
  ['adult', 3, ['محرم', 'رجب', 'ذو القعدة'], 'شعبان', 'كلها من الأشهر الحُرُم الأربعة، وشعبان ليس منها.'],
  ['adult', 3, ['ذو القعدة', 'ذو الحجة', 'محرم'], 'صفر', 'كلها أشهر حُرُم متتالية، وصفر ليس منها.'],
);

// ───────────── Journey: ordering ─────────────
const ordering = [];
const usedOrder = new Set();
function orderFrom(age, level, prompt, pool, value, note, count, check = () => true) {
  for (let made = 0, tries = 0; made < count && tries < 800; tries++) {
    const four = pick(pool, 4).sort((a, b) => value(a) - value(b));
    if (new Set(four.map(value)).size < 4 || !check(four)) continue;
    const key = prompt + four.map((x) => (typeof x === 'string' ? x : x[0])).join('|');
    if (usedOrder.has(key)) continue;
    usedOrder.add(key);
    ordering.push([age, level, prompt, four.map((x) => [(typeof x === 'string' ? x : x[0]), note(x)])]);
    made++;
  }
}
const legged = animals.filter((a) => a[2] !== null && !['الدلفين', 'الحوت'].includes(a[0]));
orderFrom('child', 2, 'رتّب من الأقل أرجلًا إلى الأكثر', legged, (a) => a[2], (a) => `${a[2]} أرجل`.replace(/^0 أرجل$/, 'بلا أرجل').replace(/^2 أرجل$/, 'رجلان'), 4);
orderFrom('adult', 3, 'رتّب من الأقل أرجلًا إلى الأكثر', legged, (a) => a[2], (a) => `${a[2]} أرجل`.replace(/^0 أرجل$/, 'بلا أرجل').replace(/^2 أرجل$/, 'رجلان'), 2,
  (four) => four.every((a) => a[2] >= 2));
const monthIndex = (m) => months.indexOf(m);
orderFrom('all', 2, 'رتّب الأشهر الهجرية', months, monthIndex, (m) => `الشهر ${monthIndex(m) + 1}`, 3);
orderFrom('adult', 3, 'رتّب الأشهر الهجرية', months, monthIndex, (m) => `الشهر ${monthIndex(m) + 1}`, 3,
  (four) => four.every((m, i) => !i || monthIndex(m) - monthIndex(four[i - 1]) <= 2));
orderFrom('adult', 3, 'رتّب العناصر حسب العدد الذري', elements, (e) => e[2], (e) => `${e[2]}`, 4);

// ───────────── Bank: vault and ordinary questions ─────────────
function near(right, spread, min = 0) {
  const out = new Set();
  while (out.size < 2) {
    const step = 1 + Math.floor(random() * spread);
    const value = right + (random() < .5 ? -step : step);
    if (value >= min && value !== right) out.add(value);
  }
  return [...out].map(String);
}
const children = [];
const adults = [];
// Legs (vault).
for (const [name, group, legs] of pick(legged.filter((a) => a[2] >= 6), 6)) {
  const row = ['عالم الحيوان', 2, `كم رِجلًا ${name === 'السلطعون' || name === 'الروبيان' ? 'لـ' : 'لـ'}${name}؟`.replace('لـال', 'لل'),
    [String(legs), ...near(legs, 2, 2)], `${name} من ${groups[group]}، وعدد أرجلها ${legs}.`.replace('أرجلها', /ة$/.test(name) ? 'أرجلها' : 'أرجله')];
  children.push(row);
}
// Group (ordinary).
for (const [name, group] of pick(animals.filter((a) => a[1] !== 'mammal' || ['الدلفين', 'الحوت', 'الخفاش'].includes(a[0])), 12)) {
  const wrong = pick(Object.keys(groups).filter((g) => g !== group), 2).map((g) => groups[g]);
  const row = ['عالم الحيوان', ['الدلفين', 'الحوت', 'الخفاش', 'العنكبوت', 'العقرب', 'الضفدع'].includes(name) ? 3 : 2,
    `من أي مجموعة حيوانية ${name}؟`, [groups[group], ...wrong], `${name} من ${groups[group]}.`];
  (children.length < 16 ? children : adults).push(row);
}
// Hijri months.
for (const m of pick(months, 8)) {
  const n = monthIndex(m) + 1;
  const row = ['الدين والقرآن', [1, 9, 12].includes(n) ? 2 : 3, `ما ترتيب شهر ${m} في السنة الهجرية؟`,
    [String(n), ...near(n, 2, 1).map((v) => String(Math.min(12, Number(v))))], `${m} هو الشهر رقم ${n} في السنة الهجرية.`];
  if (new Set(row[3]).size < 3) continue;
  (n === 9 || n === 12 ? children : adults).push(row);
}
for (const m of pick(months.slice(0, 11), 6)) {
  const next = months[monthIndex(m) + 1];
  const wrong = pick(months.filter((x) => x !== next && x !== m), 2);
  const row = ['الدين والقرآن', 2, `ما الشهر الهجري الذي يأتي بعد ${m}؟`, [next, ...wrong], `بعد ${m} يأتي شهر ${next}.`];
  (children.length < adults.length ? children : adults).push(row);
}
adults.push(['الدين والقرآن', 2, 'كم عدد الأشهر الحُرُم؟', ['4', '3', '6'], 'الأشهر الحرم أربعة: ذو القعدة وذو الحجة ومحرم ورجب.']);
// Elements (adults).
for (const [name, symbol, number] of elements) {
  const common = ['H', 'O', 'C', 'Fe', 'Au', 'Ag', 'Cu', 'Na'].includes(symbol);
  if (['Na', 'K'].includes(symbol)) continue; // already in the bank
  const wrong = pick(elements.filter((e) => e[1] !== symbol), 2).map((e) => e[1]);
  adults.push(['العلوم', common ? 2 : 3, `ما الرمز الكيميائي لعنصر ${name}؟`, [symbol, ...wrong], `رمز ${name} ${symbol}، وعدده الذري ${number}.`]);
}
for (const [name, , number] of pick(elements, 8)) {
  adults.push(['العلوم', 3, `ما العدد الذري لعنصر ${name}؟`, [String(number), ...near(number, 3, 1)], `العدد الذري لـ${name} ${number}، وهو عدد البروتونات في نواته.`.replace('لـال', 'لل')]);
}

const norm = (s) =>
  s.replace(/[ً-ْ«»؟?،,.:!']/g, '').replace(/[إأآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه').replace(/\s+/g, ' ').trim();
function build(rows, collection, out, prefix) {
  const raw = JSON.parse(fs.readFileSync(`data/${collection}.json`, 'utf8'));
  const pending = fs.readdirSync('data/imports')
    .filter((f) => f.startsWith('batch_2026-11-2') && f.endsWith(`_${out}.json`) && !f.startsWith('batch_2026-11-23b'))
    .flatMap((f) => JSON.parse(fs.readFileSync(`data/imports/${f}`, 'utf8')).questions);
  const bank = new Set([...raw, ...pending].map((q) => norm(q.question)));
  const questions = [];
  for (const [category, level, question, options, explanation] of rows) {
    if (bank.has(norm(question))) continue;
    if (new Set(options).size !== 3) throw new Error(question);
    bank.add(norm(question));
    questions.push({
      source: `${prefix}-${String(questions.length + 1).padStart(3, '0')}`,
      category, level, question, options, correctOptionIndex: 0, explanation,
    });
  }
  fs.writeFileSync(`data/imports/batch_2026-11-23b_${out}.json`, JSON.stringify({
    collection, status: 'draft',
    purpose: 'Facts tables (animals, Hijri months, elements) for the vault and the bank, 2026-11-23.',
    difficultyMethod: 'Familiar facts medium; look-alikes and numbers hard.',
    questions, merged: false,
  }, null, 2) + '\n');
  return questions;
}
const kids = build(children, 'children_questions', 'children', 'b20261123b-c');
const grown = build(adults, 'adults_questions', 'adults', 'b20261123b-a');

// ───────────── Merge and the review page ─────────────
const pad = (i) => String(i + 1).padStart(2, '0');
function merge(file, items) {
  const target = path.join(dir, file);
  const old = JSON.parse(fs.readFileSync(target, 'utf8')).filter((item) => !item.id.includes(`-${tag}-`));
  fs.writeFileSync(target, JSON.stringify([...old, ...items], null, 1) + '\n');
  return old.length + items.length;
}
for (const [, , group, spy] of spies) if (group.length !== 3 || group.includes(spy)) throw new Error(spy);
const totals = !process.argv.includes('--merge') ? 'draft only (not merged)' : {
  spies: merge('spies.json', spies.map(([age, level, group, spy, reason], i) => ({id: `spy-${tag}-${pad(i)}`, age, level, group, spy, reason}))),
  ordering: merge('ordering.json', ordering.map(([age, level, prompt, items], i) => ({
    id: `o-${tag}-${pad(i)}`, age, level, prompt, items: items.map(([text, note]) => (note ? {text, note} : {text})),
  }))),
};

const ages = {all: 'الجميع', child: 'الأطفال', adult: 'الكبار'};
const levels = ['', 'سهل', 'متوسط', 'صعب'];
let md = '# محتوى من جداول الحقائق: الحيوانات، والأشهر الهجرية، والعناصر (مسودة 23 نوفمبر 2026)\n\n';
md += '**الحالة: بانتظار مراجعة المالك.** احذف ما لا يعجبك أو عدّله هنا مباشرة، ثم قل "اعتمد".\n\n';
md += 'كل جدول يُنتج محتوى لأكثر من لعبة: الجاسوس، وترتيب الأحداث، والخزنة، وأسئلة القلعة والمباريات.\n\n';
md += `## 🕵️ الجاسوس (${spies.length})\n\n| # | العمر | المستوى | الحرّاس | 🕵️ الجاسوس | السبب |\n|---|---|---|---|---|---|\n`;
spies.forEach(([age, level, group, spy, reason], i) => {
  md += `| ${i + 1} | ${ages[age]} | ${levels[level]} | ${group.join('، ')} | **${spy}** | ${reason} |\n`;
});
md += `\n## ⏳ ترتيب الأحداث (${ordering.length})\n\n`;
ordering.forEach(([age, level, prompt, items], i) => {
  md += `${i + 1}. **[${ages[age]} • ${levels[level]}]** ${prompt}\n   - ${items.map(([t, n]) => (n ? `${t} (${n})` : t)).join(' ← ')}\n`;
});
const list = (title, qs) => {
  md += `\n## ${title} (${qs.length})\n\n`;
  qs.forEach((q, i) => {
    md += `${i + 1}. **[${levels[q.level]} • ${q.category}]** ${q.question}\n   - **${q.options[0]} ✔** · ${q.options.slice(1).join(' · ')}\n   - _${q.explanation}_\n`;
  });
};
list('❓ أسئلة الأطفال (الخزنة والقلعة)', kids);
list('❓ أسئلة الكبار (الخزنة والقلعة)', grown);
fs.writeFileSync(path.join(__dirname, '../docs/FACTS_CONTENT_2026-11-23.md'), md);
console.log(totals, {spies: spies.length, ordering: ordering.length, children: kids.length, adults: grown.length});
