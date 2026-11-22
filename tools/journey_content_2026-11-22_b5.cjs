// Fifth batch of journey content (draft for owner review, 2026-11-22):
// longer king's messages for the crossword (more letters, more words).
// Writes docs/JOURNEY_CONTENT_2026-11-22_b5.md; with --merge (after the
// owner's approval) appends to data/journey/messages.json under new ids.
const fs = require('node:fs');
const path = require('node:path');

const tag = 'b5';
const dir = path.join(__dirname, '../data/journey');

// [age, letters, [words to find], [other right words, a bonus]]
const messages = [
  // Children: 4 to 6 letters
  ['child', 'بحرق', ['بحر', 'برق', 'حبر', 'قرب'], ['بقر', 'حرب', 'ربح']],
  ['child', 'نجمل', ['نجم', 'جمل', 'نمل'], []],
  ['child', 'قطرة', ['قطرة', 'قطر', 'طرق', 'رقة'], []],
  ['child', 'مدرسة', ['مدرسة', 'مدرس', 'درس', 'رسم'], ['سرد', 'سدرة', 'دسم']],
  ['child', 'فراشة', ['فراشة', 'شرفة', 'فراش', 'فرش'], ['شفرة']],
  ['child', 'سفينة', ['سفينة', 'سفن', 'نفس', 'سنة'], []],
  ['child', 'كرسي', ['كرسي', 'سكر', 'سير', 'كيس'], []],
  ['child', 'جريدة', ['جريدة', 'جدة', 'دير'], ['جرد']],
  ['child', 'قلبم', ['قلب', 'قلم', 'قبل'], []],
  ['child', 'سمكة', ['سمكة', 'سمك', 'مسك'], []],
  ['child', 'حليب', ['حليب', 'حبل', 'بلح', 'حلي'], []],
  ['child', 'بطيخ', ['بطيخ', 'طبخ', 'خيط', 'خبط'], []],
  ['child', 'نحلة', ['نحلة', 'نحل', 'لحن'], []],
  ['child', 'عصفور', ['عصفور', 'صوف', 'فرع', 'صور', 'عصر'], ['عرف', 'فرو']],
  ['child', 'تمساح', ['تمساح', 'سماح', 'مسح', 'سمح'], ['حسم', 'ماس']],
  ['all', 'تفاحة', ['تفاحة', 'تفاح', 'فتاة', 'فتح'], []],

  // Adults: 5 to 7 letters
  ['adult', 'برتقال', ['برتقال', 'قلب', 'برق', 'قال', 'بقر'], ['قرب', 'قبل', 'ربت', 'تبر', 'قبر']],
  ['adult', 'مكتبة', ['مكتبة', 'مكتب', 'كتبة', 'كتب'], ['كتم', 'بكت']],
  ['adult', 'سلطان', ['سلطان', 'لسان', 'نسل', 'نال', 'سال'], ['طال']],
  ['adult', 'مستقبل', ['مستقبل', 'مقبل', 'قلب', 'قلم', 'سبق', 'سلم'], ['قبل', 'تقبل', 'لبس', 'بسم']],
  ['adult', 'جزيرة', ['جزيرة', 'جزر', 'زجر', 'جرة'], []],
  ['adult', 'حضارة', ['حضارة', 'حاضر', 'حضر', 'حارة', 'رضا'], ['ضار', 'حرة']],
  ['adult', 'كاتبة', ['كاتبة', 'كاتب', 'كتاب', 'كتب'], ['بكت']],
  ['adult', 'معرفة', ['معرفة', 'عرفة', 'عرف', 'رفع', 'فرع', 'عمر'], []],
  ['adult', 'قنطرة', ['قنطرة', 'نقطة', 'قطن', 'نطق', 'قرن', 'طرق'], ['قطر', 'نقر', 'رنة']],
  ['adult', 'مهندس', ['مهندس', 'همس', 'سند', 'ندم', 'سهم'], ['مسند', 'هدم', 'دهن']],
  ['adult', 'رسالة', ['رسالة', 'سلة', 'رسل', 'سار'], ['سال']],
  ['adult', 'قاموس', ['قاموس', 'قوس', 'سوق', 'قسم', 'قام'], ['سام']],
  ['adult', 'شجاعة', ['شجاعة', 'شجاع', 'عاش', 'جاع'], []],
  ['adult', 'محارب', ['محارب', 'محراب', 'حمار', 'بحر', 'حرب'], ['ربح', 'حبر', 'رحاب']],
];

// Every word uses the wheel letters, each at most once; no word twice.
for (const [, letters, words, extra] of messages) {
  const all = [...words, ...extra];
  if (new Set(all).size !== all.length) throw new Error(`repeated word in ${letters}`);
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
  const old = JSON.parse(fs.readFileSync(target, 'utf8')).filter(
    (item) => !item.id.includes(`-${tag}-`),
  );
  fs.writeFileSync(target, JSON.stringify([...old, ...items], null, 1) + '\n');
  return old.length + items.length;
}
const totals = !process.argv.includes('--merge') ? 'draft only (not merged)' : {
  messages: merge('messages.json', messages.map(([age, letters, words, extra], i) => ({
    id: `m-${tag}-${pad(i)}`, age, letters: [...letters], words, extra,
  }))),
};

const ages = {all: 'الجميع', child: 'الأطفال', adult: 'الكبار'};
let md = '# محتوى الرحلة — الدفعة الخامسة: رسائل الملك الطويلة (مسودة 22 نوفمبر 2026)\n\n';
md += '**الحالة: بانتظار مراجعة المالك.** احذف ما لا يعجبك أو عدّله هنا مباشرة، ثم قل "اعتمد".\n\n';
md += 'رسائل بحروف أكثر وكلمات أكثر، لتصير الكلمات المتقاطعة أغنى. «المطلوب» يظهر في الشبكة؛ «تُقبل أيضًا» كلمات صحيحة تُحسب مكافأة.\n\n';
messages.forEach(([age, letters, words, extra], i) => {
  md += `${i + 1}. **[${ages[age]}]** الحروف: ${[...letters].join(' • ')}\n   - المطلوب: ${words.join('، ')}${extra.length ? `\n   - تُقبل أيضًا: ${extra.join('، ')}` : ''}\n`;
});
fs.writeFileSync(path.join(__dirname, '../docs/JOURNEY_CONTENT_2026-11-22_b5.md'), md);
console.log(totals, messages.length);
