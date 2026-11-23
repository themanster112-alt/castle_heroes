// Seventh batch of journey content (draft for owner review, 2026-11-23):
// king's messages with long words (every message has a word of four
// letters or more, often one that takes all the letters), for real
// crosswords from the first kingdom on.
// Writes docs/JOURNEY_CONTENT_2026-11-23_b7.md; with --merge (after the
// owner's approval) appends to data/journey/messages.json under new ids.
const fs = require('node:fs');
const path = require('node:path');

const tag = 'b7';
const dir = path.join(__dirname, '../data/journey');

// [age, letters, [words to find], [other right words, a bonus]]
const messages = [
  // Children
  ['child', 'كتاب', ['كتاب', 'كتب', 'تاب', 'بات'], []],
  ['child', 'حصان', ['حصان', 'صحن', 'نصح', 'حان'], []],
  ['child', 'جمال', ['جمال', 'جمل', 'مال', 'جال'], []],
  ['child', 'شجرة', ['شجرة', 'شجر', 'جرة'], []],
  ['child', 'نجوم', ['نجوم', 'نجم', 'موج'], []],
  ['child', 'بحار', ['بحار', 'رحاب', 'بحر', 'حبر'], ['حرب', 'ربح', 'حار']],
  ['child', 'فراش', ['فراش', 'فرش', 'شرف'], []],
  ['child', 'قطار', ['قطار', 'قطر', 'طار', 'طرق'], []],
  ['child', 'مطبخ', ['مطبخ', 'طبخ', 'خبط'], []],
  ['child', 'سيارة', ['سيارة', 'سيرة', 'يسار', 'سير', 'سار'], []],
  ['child', 'طائرة', ['طائرة', 'طائر', 'رئة', 'طار'], []],
  ['child', 'نهار', ['نهار', 'نهر', 'نار'], []],
  ['child', 'صديق', ['صديق', 'صدق', 'صيد', 'قيد'], []],
  ['child', 'مدينة', ['مدينة', 'مدن', 'دين'], []],
  ['child', 'رسام', ['رسام', 'مسار', 'رسم', 'سار'], []],
  // Everyone
  ['all', 'صباح', ['صباح', 'صحب', 'صاح', 'باح'], []],
  ['all', 'نجاح', ['نجاح', 'جناح', 'حان'], []],
  ['all', 'سحاب', ['سحاب', 'حساب', 'سحب', 'حبس'], []],
  ['all', 'ربيع', ['ربيع', 'عرب', 'بيع'], []],
  ['all', 'خريف', ['خريف', 'خير', 'فخر', 'ريف'], []],
  ['all', 'جبال', ['جبال', 'جبل', 'بال'], []],
  // Adults
  ['adult', 'مصنع', ['مصنع', 'صنع', 'منع'], []],
  ['adult', 'مجتمع', ['مجتمع', 'مجمع', 'تجمع', 'جمع'], ['جمعت']],
  ['adult', 'معلم', ['معلم', 'علم', 'عمل', 'لمع'], []],
  ['adult', 'مسافر', ['مسافر', 'فارس', 'سافر', 'مسار', 'سفر'], []],
  ['adult', 'تجارة', ['تجارة', 'تجار', 'جار', 'جرة'], []],
  ['adult', 'مطار', ['مطار', 'مطر', 'طار'], []],
  ['adult', 'رمضان', ['رمضان', 'ضمان', 'رمان', 'نار'], []],
  ['adult', 'سلامة', ['سلامة', 'سلام', 'سالم', 'سلم'], []],
  ['adult', 'بركان', ['بركان', 'كبار', 'ركن', 'ركب', 'بنك'], []],
  ['adult', 'ميزان', ['ميزان', 'زمان', 'زين'], []],
];

// Every word uses the wheel letters, each at most once; one word has four
// letters or more; no message repeats the letters of one in the game.
const existing = new Set(
  JSON.parse(fs.readFileSync(path.join(dir, 'messages.json'), 'utf8'))
    .filter((m) => !m.id.includes(`-${tag}-`))
    .map((m) => [...m.letters].sort().join('')),
);
for (const [, letters, words, extra] of messages) {
  const all = [...words, ...extra];
  if (new Set(all).size !== all.length) throw new Error(`repeated word in ${letters}`);
  if (!words.some((w) => w.length >= 4)) throw new Error(`no long word in ${letters}`);
  if (existing.has([...letters].sort().join(''))) throw new Error(`letters already in the game: ${letters}`);
  for (const word of all) {
    const pool = [...letters];
    for (const ch of word) {
      const i = pool.indexOf(ch);
      if (i < 0) throw new Error(`${word} is not made of ${letters}`);
      pool.splice(i, 1);
    }
  }
}

const pad = (i) => String(i + 1).padStart(2, '0');
function merge(file, items) {
  const target = path.join(dir, file);
  const old = JSON.parse(fs.readFileSync(target, 'utf8')).filter((item) => !item.id.includes(`-${tag}-`));
  fs.writeFileSync(target, JSON.stringify([...old, ...items], null, 1) + '\n');
  return old.length + items.length;
}
const totals = !process.argv.includes('--merge') ? 'draft only (not merged)' : {
  messages: merge('messages.json', messages.map(([age, letters, words, extra], i) => ({
    id: `m-${tag}-${pad(i)}`, age, letters: [...letters], words, extra,
  }))),
};

const ages = {all: 'الجميع', child: 'الأطفال', adult: 'الكبار'};
let md = '# محتوى الرحلة — الدفعة السابعة: رسائل الملك بكلمات طويلة (مسودة 23 نوفمبر 2026)\n\n';
md += '**الحالة: بانتظار مراجعة المالك.** احذف ما لا يعجبك أو عدّله هنا مباشرة، ثم قل "اعتمد".\n\n';
md += 'كل رسالة فيها كلمة من أربعة حروف أو أكثر (وكثيرًا ما تأخذ كل الحروف)، لتصير الكلمات المتقاطعة أغنى من أول مملكة.\n\n';
messages.forEach(([age, letters, words, extra], i) => {
  md += `${i + 1}. **[${ages[age]}]** الحروف: ${[...letters].join(' • ')}\n   - المطلوب: ${words.join('، ')}${extra.length ? `\n   - تُقبل أيضًا: ${extra.join('، ')}` : ''}\n`;
});
fs.writeFileSync(path.join(__dirname, '../docs/JOURNEY_CONTENT_2026-11-23_b7.md'), md);
console.log(totals, messages.length);
