// Facts tables, second set (draft for owner review, 2026-11-23): Arab
// countries, the solar system, the human body, the prophets (only the order
// scholars agree on) and sports. Each table feeds several games: spy rounds
// and ordering sets for the journey, numeric questions for the vault and
// ordinary questions for the bank.
// Writes docs/FACTS_CONTENT_2026-11-23c.md and the bank drafts
// data/imports/batch_2026-11-23c_{children,adults}.json; with --merge (after
// the owner's approval) appends the journey sets under the tag "f2".
const fs = require('node:fs');
const path = require('node:path');

const tag = 'f2';
const dir = path.join(__dirname, '../data/journey');
let seed = 2323;
const random = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const pick = (list, n) => {
  const copy = [...list];
  const out = [];
  while (out.length < n && copy.length) out.push(copy.splice(Math.floor(random() * copy.length), 1)[0]);
  return out;
};
function near(right, spread, min = 0) {
  const out = new Set();
  while (out.size < 2) {
    const step = 1 + Math.floor(random() * spread);
    const value = right + (random() < .5 ? -step : step);
    if (value >= min && value !== right) out.add(value);
  }
  return [...out].map(String);
}

// ───────────── Tables ─────────────
// [country, capital, currency, region, capital's longitude (east +)]
const countries = [
  ['السعودية', 'الرياض', 'الريال السعودي', 'gulf', 46.7], ['الإمارات', 'أبوظبي', 'الدرهم الإماراتي', 'gulf', 54.4],
  ['الكويت', 'الكويت', 'الدينار الكويتي', 'gulf', 48.0], ['قطر', 'الدوحة', 'الريال القطري', 'gulf', 51.5],
  ['البحرين', 'المنامة', 'الدينار البحريني', 'gulf', 50.6], ['عُمان', 'مسقط', 'الريال العُماني', 'gulf', 58.4],
  ['اليمن', 'صنعاء', 'الريال اليمني', 'other', 44.2], ['العراق', 'بغداد', 'الدينار العراقي', 'other', 44.4],
  ['سوريا', 'دمشق', 'الليرة السورية', 'levant', 36.3], ['لبنان', 'بيروت', 'الليرة اللبنانية', 'levant', 35.5],
  ['الأردن', 'عمّان', 'الدينار الأردني', 'levant', 35.9], ['فلسطين', 'القدس', null, 'levant', 35.2],
  ['مصر', 'القاهرة', 'الجنيه المصري', 'nile', 31.2], ['السودان', 'الخرطوم', 'الجنيه السوداني', 'nile', 32.5],
  ['ليبيا', 'طرابلس', 'الدينار الليبي', 'maghreb', 13.2], ['تونس', 'تونس', 'الدينار التونسي', 'maghreb', 10.2],
  ['الجزائر', 'الجزائر', 'الدينار الجزائري', 'maghreb', 3.1], ['المغرب', 'الرباط', 'الدرهم المغربي', 'maghreb', -6.8],
  ['موريتانيا', 'نواكشوط', 'الأوقية', 'maghreb', -16.0], ['الصومال', 'مقديشو', 'الشلن الصومالي', 'horn', 45.3],
  ['جيبوتي', 'جيبوتي', 'الفرنك الجيبوتي', 'horn', 43.1], ['جزر القمر', 'موروني', 'الفرنك القمري', 'horn', 43.3],
];
const regions = {gulf: 'دول مجلس التعاون الخليجي', levant: 'بلاد الشام', maghreb: 'المغرب العربي', nile: 'وادي النيل', horn: 'القرن الأفريقي وجزره'};
// [planet, order from the Sun, diameter in km, kind]
const planets = [
  ['عطارد', 1, 4879, 'rock'], ['الزهرة', 2, 12104, 'rock'], ['الأرض', 3, 12742, 'rock'], ['المريخ', 4, 6779, 'rock'],
  ['المشتري', 5, 139820, 'gas'], ['زحل', 6, 116460, 'gas'], ['أورانوس', 7, 50724, 'gas'], ['نبتون', 8, 49244, 'gas'],
];
// [organ, body system]
const systems = {digest: 'الجهاز الهضمي', breath: 'الجهاز التنفسي', blood: 'الجهاز الدوري', nerves: 'الجهاز العصبي', bones: 'الجهاز الهيكلي'};
const organs = [
  ['المعدة', 'digest'], ['الأمعاء', 'digest'], ['المريء', 'digest'], ['الكبد', 'digest'],
  ['الرئتان', 'breath'], ['القصبة الهوائية', 'breath'], ['الحنجرة', 'breath'],
  ['القلب', 'blood'], ['الشرايين', 'blood'], ['الأوردة', 'blood'],
  ['الدماغ', 'nerves'], ['الحبل الشوكي', 'nerves'], ['الأعصاب', 'nerves'],
  ['الجمجمة', 'bones'], ['العمود الفقري', 'bones'], ['الأضلاع', 'bones'],
];
const senses = [['العين', 'البصر'], ['الأذن', 'السمع'], ['الأنف', 'الشم'], ['اللسان', 'التذوق'], ['الجلد', 'اللمس']];
// The prophets in the order scholars agree on.
const prophets = ['آدم', 'نوح', 'هود', 'صالح', 'إبراهيم', 'إسماعيل', 'يعقوب', 'يوسف', 'موسى', 'داود', 'سليمان', 'زكريا', 'يحيى', 'عيسى'];
// [sport, players of a team on the field]
const sports = [
  ['الكرة الطائرة الشاطئية', 2], ['كرة السلة', 5], ['الكرة الطائرة', 6], ['هوكي الجليد', 6], ['كرة اليد', 7],
  ['كرة الماء', 7], ['البيسبول', 9], ['كرة القدم', 11], ['هوكي الميدان', 11], ['الرغبي', 15],
];

// ───────────── Journey: spies ─────────────
const spies = [];
const usedSpy = new Set();
function spy(age, level, group, odd, reason) {
  const key = [...group].sort().join('|');
  if (usedSpy.has(key)) return;
  usedSpy.add(key);
  spies.push([age, level, group, odd, reason]);
}
for (const region of ['gulf', 'levant', 'maghreb']) {
  const inside = countries.filter((c) => c[3] === region);
  for (let k = 0; k < 2; k++) {
    const three = pick(inside, 3);
    const outside = pick(countries.filter((c) => c[3] !== region && c[3] !== 'other'), 1)[0];
    spy(k ? 'adult' : 'all', k ? 3 : 2, three.map((c) => c[0]), outside[0], `كلها من ${regions[region]}، أما ${outside[0]} فمن ${regions[outside[3]]}.`);
  }
}
spy('adult', 3, ['السعودية', 'الكويت', 'عُمان'], 'العراق', 'كلها من دول مجلس التعاون الخليجي، والعراق ليس منها رغم أنه يطل على الخليج.');
spy('adult', 3, ['الأردن', 'الكويت', 'العراق'], 'قطر', 'عملة كل منها الدينار، وعملة قطر الريال.');
spy('adult', 3, ['السعودية', 'قطر', 'عُمان'], 'الإمارات', 'عملة كل منها الريال، وعملة الإمارات الدرهم.');
spy('adult', 3, ['مصر', 'السودان', 'جنوب السودان'], 'لبنان', 'عملة كل منها الجنيه، وعملة لبنان الليرة.');
spy('all', 2, ['عطارد', 'الزهرة', 'المريخ'], 'زحل', 'كلها كواكب صخرية صغيرة، وزحل عملاق غازي.');
spy('adult', 3, ['المشتري', 'أورانوس', 'نبتون'], 'الأرض', 'كلها كواكب غازية عملاقة، والأرض كوكب صخري.');
spy('child', 2, ['الشمس', 'القمر', 'المريخ'], 'البحر', 'كلها أجرام في السماء، والبحر على الأرض.');
for (const sys of Object.keys(systems)) {
  const three = pick(organs.filter((o) => o[1] === sys), 3);
  if (three.length < 3) continue;
  const odd = pick(organs.filter((o) => o[1] !== sys), 1)[0];
  spy(sys === 'digest' || sys === 'breath' ? 'all' : 'adult', 2, three.map((o) => o[0]), odd[0], `كلها من ${systems[sys]}، و${odd[0]} من ${systems[odd[1]]}.`);
}
spy('child', 1, ['البصر', 'السمع', 'الشم'], 'النوم', 'كلها حواس، والنوم ليس حاسة.');
spy('adult', 3, ['نوح', 'إبراهيم', 'موسى'], 'يوسف', 'كلهم من أولي العزم من الرسل، ويوسف عليه السلام ليس منهم.');
spy('all', 2, ['إسماعيل', 'إسحاق', 'يعقوب'], 'نوح', 'كلهم من ذرية إبراهيم عليه السلام، ونوح قبله بزمن طويل.');
spy('all', 2, ['التنس', 'الريشة الطائرة', 'الاسكواش'], 'الغولف', 'كلها تُلعب بالمضرب، والغولف يُلعب بالعصا.');
spy('all', 2, ['كرة القدم', 'كرة السلة', 'الكرة الطائرة'], 'الملاكمة', 'كلها رياضات جماعية بالكرة، والملاكمة رياضة فردية.');
spy('adult', 3, ['الرغبي', 'كرة القدم الأمريكية', 'كرة القدم'], 'كرة السلة', 'كلها تُلعب على ملعب عشبي واسع، وكرة السلة في صالة.');

// ───────────── Journey: ordering ─────────────
const ordering = [];
const usedOrder = new Set();
function orderFrom(age, level, prompt, pool, value, note, count, check = () => true) {
  for (let made = 0, tries = 0; made < count && tries < 1000; tries++) {
    const four = pick(pool, 4).sort((a, b) => value(a) - value(b));
    if (new Set(four.map(value)).size < 4 || !check(four)) continue;
    const name = (x) => (typeof x === 'string' ? x : x[5] ?? x[0]);
    const key = prompt + four.map(name).join('|');
    if (usedOrder.has(key)) continue;
    usedOrder.add(key);
    ordering.push([age, level, prompt, four.map((x) => [name(x), note(x)])]);
    made++;
  }
}
const gaps = (value, gap) => (four) => four.every((x, i) => !i || value(x) - value(four[i - 1]) >= gap);
const capitals = countries.map((c) => [...c, c[1]]);
orderFrom('adult', 2, 'رتّب العواصم من الغرب إلى الشرق', capitals, (c) => c[4], (c) => (c[0] === c[1] ? 'دولة ' + c[0] : c[0]), 3, gaps((c) => c[4], 6));
orderFrom('adult', 3, 'رتّب العواصم من الغرب إلى الشرق', capitals, (c) => c[4], (c) => (c[0] === c[1] ? 'دولة ' + c[0] : c[0]), 3, gaps((c) => c[4], 2.5));
orderFrom('all', 2, 'رتّب الكواكب من الأقرب إلى الشمس', planets, (p) => p[1], (p) => `الكوكب ${p[1]}`, 3);
orderFrom('adult', 3, 'رتّب الكواكب من الأصغر حجمًا', planets, (p) => p[2], (p) => `قطره نحو ${p[2].toLocaleString('en')} كم`, 3,
  (four) => four.every((p, i) => !i || p[2] / four[i - 1][2] > 1.03));
const prophetIndex = (p) => prophets.indexOf(p);
orderFrom('all', 2, 'رتّب الأنبياء من الأقدم زمنًا', prophets, prophetIndex, () => null, 3, gaps(prophetIndex, 2));
orderFrom('adult', 3, 'رتّب الأنبياء من الأقدم زمنًا', prophets, prophetIndex, () => null, 3, gaps(prophetIndex, 1));
orderFrom('all', 2, 'رتّب من الأقل لاعبين في الفريق إلى الأكثر', sports, (s) => s[1], (s) => `${s[1]} لاعبين`.replace(/^(\d+) لاعبين$/, (_, n) => (n === '2' ? 'لاعبان' : n >= 11 ? `${n} لاعبًا` : `${n} لاعبين`)), 3);

// ───────────── Bank: vault and ordinary questions ─────────────
const children = [];
const adults = [];
// Currencies.
for (const c of countries.filter((c) => c[2])) {
  const wrong = pick(countries.filter((o) => o[2] && o[2] !== c[2]), 2).map((o) => o[2]);
  const famous = ['السعودية', 'مصر', 'الأردن', 'الكويت', 'الإمارات', 'المغرب'].includes(c[0]);
  (famous ? children : adults).push(['الجغرافيا', famous ? 2 : 3, `ما عملة ${c[0]}؟`, [c[2], ...wrong], `عملة ${c[0]} ${c[2]}، وعاصمتها ${c[1]}.`]);
}
// Regions.
for (const c of pick(countries.filter((c) => c[3] !== 'other'), 8)) {
  const wrong = pick(Object.keys(regions).filter((r) => r !== c[3]), 2).map((r) => regions[r]);
  adults.push(['الجغرافيا', 2, `من أي منطقة عربية ${c[0]}؟`, [regions[c[3]], ...wrong], `${c[0]} من ${regions[c[3]]}.`]);
}
// Planets.
for (const p of planets) {
  const row = ['العلوم', p[1] === 3 ? 1 : 3, `ما ترتيب كوكب ${p[0]} من الشمس؟`, [String(p[1]), ...near(p[1], 2, 1).map((v) => String(Math.min(8, Number(v))))], `${p[0]} هو الكوكب رقم ${p[1]} بعدًا عن الشمس.`];
  if (new Set(row[3]).size < 3) continue;
  (p[1] <= 4 ? children : adults).push(row);
}
adults.push(['العلوم', 2, 'كم كوكبًا صخريًا في المجموعة الشمسية؟', ['4', '5', '3'], 'الكواكب الصخرية أربعة: عطارد والزهرة والأرض والمريخ، والأربعة الباقية غازية عملاقة.']);
// The body.
for (const [organ, sys] of organs) {
  const wrong = pick(Object.keys(systems).filter((s) => s !== sys), 2).map((s) => systems[s]);
  const easy = ['المعدة', 'القلب', 'الرئتان', 'الدماغ', 'الجمجمة'].includes(organ);
  (easy ? children : adults).push(['العلوم', easy ? 2 : 3, `في أي جهاز من أجهزة الجسم ${organ}؟`, [systems[sys], ...wrong], `${organ} من ${systems[sys]}.`]);
}
for (const [organ, sense] of senses) {
  const wrong = pick(senses.filter((s) => s[1] !== sense), 2).map((s) => s[1]);
  children.push(['العلوم', 1, `ما الحاسة التي نستعمل لها ${organ}؟`, [sense, ...wrong], `بـ${organ} نحسّ بـ${sense}.`.replace('بـال', 'بال')]);
}
children.push(['العلوم', 2, 'كم حجرة في قلب الإنسان؟', ['4', '2', '3'], 'للقلب أربع حجرات: أذينان وبطينان.']);
adults.push(['العلوم', 3, 'كم زوجًا من الأضلاع في جسم الإنسان؟', ['12', '10', '14'], 'للإنسان 12 زوجًا من الأضلاع، أي 24 ضلعًا.']);
adults.push(['العلوم', 3, 'كم فقرة في رقبة الإنسان؟', ['7', '5', '9'], 'في رقبة الإنسان 7 فقرات، وهو العدد نفسه في رقبة الزرافة.']);
// Prophets.
for (const [q, right, wrong, why, level] of [
  ['من والد يوسف عليه السلام؟', 'يعقوب', ['إسحاق', 'إبراهيم'], 'يوسف ابن يعقوب بن إسحاق بن إبراهيم عليهم السلام.', 2],
  ['من والد يحيى عليه السلام؟', 'زكريا', ['عمران', 'داود'], 'بشّر الله زكريا بيحيى وهو شيخ كبير.', 2],
  ['من والد سليمان عليه السلام؟', 'داود', ['زكريا', 'موسى'], 'سليمان ابن داود عليهما السلام، وكلاهما نبي وملك.', 2],
  ['من والد إسماعيل عليه السلام؟', 'إبراهيم', ['نوح', 'يعقوب'], 'إسماعيل ابن إبراهيم، وساعد أباه في بناء الكعبة.', 1],
  ['أي الأنبياء أُرسل إلى قوم عاد؟', 'هود', ['صالح', 'شعيب'], 'أُرسل هود إلى عاد، وصالح إلى ثمود.', 3],
  ['أي الأنبياء أُرسل إلى قوم ثمود؟', 'صالح', ['هود', 'لوط'], 'أُرسل صالح إلى ثمود، وكانت معجزته الناقة.', 3],
]) {
  (level < 3 ? children : adults).push(['الدين والقرآن', level, q, [right, ...wrong], why]);
}
// Sports (vault).
for (const [sport, players] of sports) {
  if (['كرة القدم', 'كرة السلة', 'الكرة الطائرة', 'كرة اليد'].includes(sport)) continue; // in the bank already
  const n = String(players);
  adults.push(['الرياضة', 3, `كم لاعبًا من كل فريق داخل الملعب في ${sport}؟`, [n, ...near(players, 2, 1)], `يلعب في ${sport} ${players === 2 ? 'لاعبان' : players >= 11 ? `${players} لاعبًا` : `${players} لاعبين`} من كل فريق.`]);
}
adults.push(['الرياضة', 2, 'كم دقيقة مدة مباراة كرة اليد دون وقت إضافي؟', ['60', '40', '90'], 'شوطان كل منهما 30 دقيقة.']);
children.push(['الرياضة', 2, 'كم دقيقة مدة مباراة كرة القدم دون وقت إضافي؟', ['90', '60', '80'], 'شوطان كل منهما 45 دقيقة.']);

const norm = (s) =>
  s.replace(/[ً-ْ«»؟?،,.:!']/g, '').replace(/[إأآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه').replace(/\s+/g, ' ').trim();
function build(rows, collection, out, prefix) {
  const raw = JSON.parse(fs.readFileSync(`data/${collection}.json`, 'utf8'));
  const pending = fs.readdirSync('data/imports')
    .filter((f) => f.startsWith('batch_2026-11-2') && f.endsWith(`_${out}.json`) && !f.startsWith('batch_2026-11-23c'))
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
  fs.writeFileSync(`data/imports/batch_2026-11-23c_${out}.json`, JSON.stringify({
    collection, status: 'draft',
    purpose: 'Facts tables, second set (Arab countries, planets, the body, prophets, sports), 2026-11-23.',
    difficultyMethod: 'Familiar facts medium; numbers and look-alikes hard.',
    questions, merged: false,
  }, null, 2) + '\n');
  return questions;
}
const kids = build(children, 'children_questions', 'children', 'b20261123c-c');
const grown = build(adults, 'adults_questions', 'adults', 'b20261123c-a');

const pad = (i) => String(i + 1).padStart(2, '0');
function merge(file, items) {
  const target = path.join(dir, file);
  const old = JSON.parse(fs.readFileSync(target, 'utf8')).filter((item) => !item.id.includes(`-${tag}-`));
  fs.writeFileSync(target, JSON.stringify([...old, ...items], null, 1) + '\n');
  return old.length + items.length;
}
for (const [, , group, odd] of spies) if (group.length !== 3 || group.includes(odd)) throw new Error(odd);
const totals = !process.argv.includes('--merge') ? 'draft only (not merged)' : {
  spies: merge('spies.json', spies.map(([age, level, group, s, reason], i) => ({id: `spy-${tag}-${pad(i)}`, age, level, group, spy: s, reason}))),
  ordering: merge('ordering.json', ordering.map(([age, level, prompt, items], i) => ({
    id: `o-${tag}-${pad(i)}`, age, level, prompt, items: items.map(([text, note]) => (note ? {text, note} : {text})),
  }))),
};

const ages = {all: 'الجميع', child: 'الأطفال', adult: 'الكبار'};
const levels = ['', 'سهل', 'متوسط', 'صعب'];
let md = '# محتوى من جداول الحقائق (2): الدول العربية، والكواكب، وجسم الإنسان، والأنبياء، والرياضة (مسودة 23 نوفمبر 2026)\n\n';
md += '**الحالة: بانتظار مراجعة المالك.** احذف ما لا يعجبك أو عدّله هنا مباشرة، ثم قل "اعتمد".\n\n';
md += `## 🕵️ الجاسوس (${spies.length})\n\n| # | العمر | المستوى | الحرّاس | 🕵️ الجاسوس | السبب |\n|---|---|---|---|---|---|\n`;
spies.forEach(([age, level, group, s, reason], i) => {
  md += `| ${i + 1} | ${ages[age]} | ${levels[level]} | ${group.join('، ')} | **${s}** | ${reason} |\n`;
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
list('❓ أسئلة الأطفال', kids);
list('❓ أسئلة الكبار', grown);
fs.writeFileSync(path.join(__dirname, '../docs/FACTS_CONTENT_2026-11-23c.md'), md);
console.log(totals, {spies: spies.length, ordering: ordering.length, children: kids.length, adults: grown.length});
