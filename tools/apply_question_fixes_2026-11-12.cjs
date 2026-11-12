// Owner's fixes after playing on 2026-11-12: proverbs are all easy, answers
// keep one name (no "(...)"), an answer that stood out by its "ال" was
// evened, and the train sum is easy. Writes an audit, so the historical bank
// tests can undo it like the other audits.
// Usage: node tools/apply_question_fixes_2026-11-12.cjs [--write]
const fs = require('node:fs');
const crypto = require('node:crypto');
const write = process.argv.includes('--write');
const auditFile = 'data/imports/question_fixes_2026-11-12.json';

const answers = {
  adults: {
    425: 'بنو نصر',
    431: 'الخنفساء',
    435: 'الفئة G',
    456: 'إثيوبيا',
    477: 'الصينية',
    310: 'الإسكندرية وأسوان',
  },
  children: {
    245: 'شُرغوف',
    247: 'آكل النمل الحرشفي',
    249: 'خُلد الماء',
    251: 'السرقاط',
    254: 'المدرّع',
    269: 'الكلوروفيل',
  },
};
// The other name now lives in the 💡 explanation.
const explanations = {
  adults: {
    425: 'بنى بنو نصر، ويُعرفون أيضًا ببني الأحمر، قصر الحمراء في غرناطة، آخر ممالك الأندلس.',
  },
  children: {
    245: 'الشرغوف، ويُسمّى أبو ذُنيبة، يتنفس بالخياشيم ثم يتحول إلى ضفدع.',
    249: 'خلد الماء (البلاتيبوس) الأسترالي من الثدييات القليلة التي تبيض.',
    251: 'السرقاط هو الميركات: يقف أحد أفراد مجموعته حارسًا لينبّه الباقين.',
    269: 'الكلوروفيل، واسمه بالعربية اليخضور، يلتقط ضوء الشمس ليصنع النبات غذاءه.',
  },
};
const options = {
  adults: { 346: ['موجات الضوء', 'موجات الصوت', 'موجات الراديو'] },
};
const levels = { adults: { 137: 1 } };

const audit = {
  reviewedAt: '2026-11-12',
  reason: 'Owner fixes after play: proverbs easy, one name per answer, even options, train sum easy.',
  updated: [], removed: [], afterHashes: {},
};
for (const bank of ['children', 'adults']) {
  const file = `data/${bank}_questions.json`;
  const raw = fs.readFileSync(file, 'utf8');
  const rows = JSON.parse(raw);
  for (const row of rows) {
    const before = JSON.parse(JSON.stringify(row));
    const answer = answers[bank]?.[row.id];
    if (answer) {
      const old = row.options[row.correctOptionIndex];
      if (!old.startsWith(answer.slice(0, 3)) && row.id !== '310') {
        throw Error(`${bank}/${row.id}: ${old} → ${answer}?`);
      }
      row.options[row.correctOptionIndex] = answer;
    }
    if (explanations[bank]?.[row.id]) row.explanation = explanations[bank][row.id];
    if (options[bank]?.[row.id]) row.options = options[bank][row.id];
    if (levels[bank]?.[row.id]) row.level = levels[bank][row.id];
    if (row.category === 'الأمثال والحكم') row.level = 1;
    if (JSON.stringify(before) !== JSON.stringify(row)) {
      audit.updated.push({ bank, id: row.id, before, after: JSON.parse(JSON.stringify(row)) });
    }
  }
  const left = rows.filter(row => row.options.some(o => /[()]/.test(o)));
  if (left.length) throw Error(`${bank}: brackets left in ${left.map(r => r.id)}`);
  const content = JSON.stringify(rows, null, 2) + (raw.endsWith('\n') ? '\n' : '');
  audit.afterHashes[bank] = crypto.createHash('sha256').update(content).digest('hex');
  console.log(`${bank}: ${audit.updated.filter(u => u.bank === bank).length} changed`);
  if (write) fs.writeFileSync(file, content);
}
if (write) fs.writeFileSync(auditFile, JSON.stringify(audit, null, 2) + '\n');
