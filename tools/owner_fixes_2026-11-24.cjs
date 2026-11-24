// Owner's notes, 2026-11-24: the letter puzzles ("رتّب الحروف") leave the
// bank (they belong to the king's message, not to true-or-false or the
// castle), and questions whose right answer repeats a word of the question
// are reworded (currencies now name the coin only: الفرنك, not الفرنك
// الجيبوتي). Usage: node tools/owner_fixes_2026-11-24.cjs [--write]
const fs = require('node:fs');

const coins = ['الريال', 'الدينار', 'الدرهم', 'الجنيه', 'الليرة', 'الفرنك', 'الشلن', 'الأوقية'];
const base = (name) => coins.find((c) => name.startsWith(c)) ?? name;

// [id, change]
const edits = {
  children: {
    89: {question: 'ما المادة التي نكتب بها على السبورة السوداء؟'},
    184: {question: 'أي هذه الحيوانات يعيش بين الثلوج في أقصى شمال الأرض؟', options: ['الدب القطبي', 'البطريق', 'الجمل']},
    320: {options: ['المزولة', 'البوصلة', 'المنظار']},
    384: {question: 'في أي رياضة نضرب بالمضرب قطعة خفيفة فوق شبكة عالية؟'},
    523: {question: 'ما الحيوان الشفاف الذي يشبه المظلة ويسبح في الماء وليس له عظام؟'},
    639: {question: 'ما اسم هذا الحيوان؟'},
    681: {options: ['بيغ بن', 'برج إيفل', 'برج بيزا']},
  },
  adults: {
    100: {question: 'أي هذه الحيوانات يعيش بين الثلوج في أقصى شمال الأرض؟', options: ['الدب القطبي', 'البطريق', 'الجمل']},
    845: {question: 'ما اسم المسرحية المصرية الشهيرة عن طلاب مشاكسين يتعبون أساتذتهم؟'},
    877: {question: 'ما اسم الاتفاق الذي عقده النبي ﷺ مع قريش في السنة السادسة للهجرة؟'},
    1055: {question: 'ما اسم هذا الحيوان ذي الناب الطويل؟'},
  },
};

const write = process.argv.includes('--write');
for (const [age, file] of [['children', 'children_questions'], ['adults', 'adults_questions']]) {
  const path = `data/${file}.json`;
  const bank = JSON.parse(fs.readFileSync(path, 'utf8'));
  const before = bank.length;
  // 1. The letter puzzles go.
  const kept = bank.filter((q) => !/^رتّب الحروف/.test(q.question));
  let changed = 0;
  for (const q of kept) {
    const edit = edits[age][q.id];
    if (edit) {
      if (edit.question) q.question = edit.question;
      if (edit.options) {
        const right = q.options[q.correctOptionIndex];
        q.options = edit.options;
        q.correctOptionIndex = 0;
        if (!right.includes(edit.options[0]) && !edit.options[0].includes(right.split(' ')[0])) {
          throw new Error(`${age} ${q.id}: the right answer changed`);
        }
      }
      changed++;
    }
    // 2. Currencies: the coin only, and two other coins.
    // (Not the British pound: its other choices give nothing away, and the
    // shilling was a British coin.)
    if (/^ما عملة /.test(q.question) && q.id !== '496' && q.options.some((o) => coins.includes(base(o)) && base(o) !== o)) {
      const right = base(q.options[q.correctOptionIndex]);
      const others = coins.filter((c) => c !== right);
      const seed = Number(q.id);
      const wrong = [others[seed % others.length], others[(seed * 3 + 1) % others.length]];
      if (wrong[0] === wrong[1]) wrong[1] = others[(seed + 2) % others.length];
      q.options = [right, ...wrong];
      q.correctOptionIndex = 0;
      changed++;
    }
    // 3. "From which Arab region": one wording for every country.
    const region = /^من أي منطقة عربية (.+)؟$/.exec(q.question);
    if (region) {
      q.question = `ما المنطقة التي تضم ${region[1]}؟`;
      changed++;
    }
  }
  // Each question keeps three different options.
  for (const q of kept) if (new Set(q.options).size !== 3) throw new Error(`${age} ${q.id}: options`);
  console.log(age, {before, removed: before - kept.length, changed, after: kept.length});
  if (write) fs.writeFileSync(path, JSON.stringify(kept, null, 2) + '\n');
}
if (!write) console.log('dry run');
