// Questions whose wording or options gave the answer away (owner's note of
// 2026-11-20): the answer was much longer, repeated a word of the question,
// or had a different shape (brackets, digits). Wrong options are rebalanced
// and a few questions reworded; answers stay right.
// Usage: node tools/giveaway_fixes_2026-11-20.cjs --md docs/page.md   (review page)
//        node tools/giveaway_fixes_2026-11-20.cjs --write              (apply + audit)
const fs = require('node:fs');
const path = require('node:path');

// [bank, id, {question?, answer?, others: [wrong, wrong], explanation?, level?}]
const fixes = [
  ['adults', '202', {answer: 'ثاني أكسيد الكربون', others: ['أول أكسيد الكربون', 'ثاني أكسيد الكبريت']}],
  ['adults', '207', {answer: 'عظمة الركاب', others: ['عظمة الفخذ', 'عظمة الترقوة']}],
  ['adults', '268', {others: ['ثاني أكسيد الكبريت', 'غاز النيتروجين']}],
  ['adults', '305', {answer: 'أتاح مقارنة نص معروف القراءة بالنصوص الأخرى', others: ['احتوى قاموسًا كاملًا لرموز الهيروغليفية', 'كُتب بالأرقام فقط فسهُلت قراءته']}],
  ['adults', '432', {others: ['فيات 600', 'فيات باندا']}],
  ['adults', '434', {others: ['944', 'كايين']}],
  ['adults', '452', {others: ['بوينس آيرس', 'لوس أنجلوس']}],
  ['adults', '469', {others: ['طائر الرفراف', 'طائر السنونو']}],
  ['adults', '496', {others: ['الدولار الأسترالي', 'الفرنك السويسري']}],
  ['adults', '529', {others: ['وحدة المعالجة المركزية', 'الذاكرة العشوائية']}],
  ['adults', '594', {others: ['ستيف بالمر', 'بيل غيتس']}],
  ['adults', '639', {others: ['الذي لا ينام ولا يغفل', 'الكثير الرحمة بعباده']}],
  ['adults', '642', {others: ['وقت الغروب واصفرار الشمس', 'منتصف الليل حين يشتد الظلام']}],
  ['adults', '645', {others: ['كالرماد الذي تذروه الرياح', 'كالصخر الذي تفتت وتكسّر']}],
  ['adults', '646', {others: ['الريح إذا اشتدت', 'البحر إذا هاج']}],
  ['adults', '647', {others: ['الحرب والقتال', 'الهجرة والرحيل']}],
  ['adults', '649', {others: ['البخيل الذي يمنع ماله', 'الذي يكثر النوم والكسل']}],
  ['adults', '651', {others: ['أعطِ الفقير قبل أن يسأل', 'لا تُعطِ سلاحك لغيرك']}],
  ['adults', '658', {others: ['خسارة صفقة تجارية كبيرة', 'وصول المطر في وقته المناسب']}],
  ['adults', '668', {others: ['استوديو بيكسار', 'استوديو توي أنيميشن']}],
  ['adults', '704', {others: ['رودريغو غوس', 'غابرييل جيسوس']}],
  ['adults', '728', {others: ['مانشستر سيتي', 'توتنهام هوتسبير']}],
  ['adults', '750', {others: ['متحمس جدًا للعمل', 'متأخر عن موعده']}],
  ['adults', '752', {others: ['ضعيف ينكسر بسهولة', 'عنيد لا يسمع النصيحة']}],
  ['adults', '755', {others: ['ضروري لا غنى عنه', 'جديد لم يُستعمل']}],
  ['adults', '772', {answer: 'المكابح', others: ['المقود', 'ناقل الحركة'], explanation: 'المكابح (الفرامل) توقف العجلات، والمقود يوجّه السيارة.'}],
  ['adults', '774', {others: ['سباق 24 ساعة لومان', 'رالي داكار']}],
  ['adults', '791', {question: 'من أي فاكهة يُصنع الدبس الحامض الذي يوضع على الفتوش والمحمّرة؟'}],
  ['adults', '799', {answer: 'الخيزران', others: ['الصبّار', 'النخيل'], explanation: 'تنمو بعض أنواع الخيزران (البامبو) قرابة 90 سم في يوم واحد.'}],
  ['adults', '803', {others: ['وهو يطير فوق الماء', 'يلتقطه بقدميه من القاع']}],
  ['adults', '805', {others: ['الدلفين قاروري الأنف', 'فرس البحر القزم']}],
  ['adults', '815', {others: ['الجورجية (الكرجية)', 'الروسية (السيريلية)']}],
  ['children', '14', {question: 'صلاة الجمعة تُصلّى بدل أي صلاة يوم الجمعة؟', answer: 'الظهر', others: ['العصر', 'الفجر'], level: 2, explanation: 'صلاة الجمعة ركعتان تسبقهما خطبة، وتُصلّى في وقت الظهر بدلًا منها.'}],
  ['children', '99', {answer: 'ثاني أكسيد الكربون', others: ['أول أكسيد الكربون', 'غاز الأكسجين']}],
  ['children', '161', {others: ['كرسي خشبي', 'مكتب صغير']}],
  ['children', '185', {answer: 'عظمة الركاب', others: ['عظمة الفخذ', 'عظمة الكتف']}],
  ['children', '220', {question: 'ما اسم الخط الوهمي الذي يمر بمرصد غرينتش في لندن؟', answer: 'خط الطول الرئيسي', others: ['خط الاستواء', 'مدار الجدي']}],
  ['children', '223', {others: ['الرومان القدماء', 'الإغريق القدماء']}],
  ['children', '238', {others: ['على ظهره بين كتفيه', 'في عش بين الأشجار']}],
  ['children', '247', {others: ['القنفذ الصحراوي', 'التمساح النيلي']}],
  ['children', '267', {others: ['غاز الأكسجين', 'غاز النيتروجين']}],
  ['children', '320', {others: ['البوصلة المغناطيسية', 'المنظار الفلكي']}],
  ['children', '343', {others: ['أمريكا الشمالية', 'آسيا']}],
  ['children', '383', {answer: 'أربع سنوات', others: ['سنتين', 'ثلاث سنوات']}],
  ['children', '384', {question: 'في أي رياضة نضرب بالمضرب قطعة خفيفة لها ريش فوق شبكة عالية؟', others: ['التنس', 'كرة الطاولة']}],
  ['children', '424', {question: 'ماذا نسمي الشخص الذي يركب الصاروخ ويعمل في محطة خارج الأرض؟', others: ['الطيّار', 'الغوّاص']}],
  ['children', '433', {question: 'ما الأداة التي يضعها الطبيب تحت لسان المريض أو في أذنه ليعرف إن كانت عنده سخونة؟', others: ['السمّاعة', 'المسطرة']}],
  ['children', '439', {others: ['النجّار الماهر', 'الرسّام الفنان']}],
  ['children', '440', {others: ['بابلو بيكاسو', 'فنسنت فان غوخ']}],
  ['children', '445', {others: ['الذرة السكرية', 'نخيل التمر']}],
  ['children', '450', {question: 'ماذا كان اسم المدينة المنورة قبل هجرة النبي ﷺ إليها؟', answer: 'يثرب', others: ['الطائف', 'تبوك']}],
  ['children', '498', {question: 'ما اسم منظمة الإسعاف والإغاثة المعروفة في الدول العربية؟'}],
  ['children', '506', {question: 'من أي حبوب تُصنع أكلة «الفلافل» في بلاد الشام غالبًا؟', others: ['الأرز', 'العدس'], explanation: 'في بلاد الشام تُصنع الفلافل من الحمص، وفي مصر تُسمّى الطعمية وتُصنع من الفول.'}],
  ['children', '510', {question: 'ما اسم البطولة التي يلعب فيها ريال مدريد وبرشلونة وبايرن ميونخ ضد أقوى الأندية كل سنة؟'}],
  ['children', '518', {question: 'أين نملأ خزان السيارة بالبنزين؟'}],
  ['children', '521', {question: 'ماذا يخرج من الشرنقة التي تصنعها اليرقة الملوّنة؟'}],
  ['children', '526', {answer: 'الخيزران', others: ['النخلة', 'الوردة'], explanation: 'قد يطول الخيزران (البامبو) قرابة متر في يوم واحد.'}],
  ['children', '532', {others: ['خديجة بنت خويلد', 'فاطمة الزهراء']}],
];

const banks = {};
const load = bank => (banks[bank] ??= JSON.parse(fs.readFileSync(path.join(__dirname, `../data/${bank}_questions.json`), 'utf8')));
const levels = {1: 'سهل', 2: 'متوسط', 3: 'صعب'};
const plans = fixes.map(([bank, id, change]) => {
  const row = load(bank).find(r => r.id === id);
  if (!row) throw new Error(`${bank}/${id} missing`);
  const answerIndex = row.correctOptionIndex;
  const answer = change.answer ?? row.options[answerIndex];
  const others = change.others ?? row.options.filter((_, i) => i !== answerIndex);
  const options = [...others];
  options.splice(answerIndex, 0, answer);
  if (new Set(options).size !== 3) throw new Error(`${bank}/${id} repeated option`);
  const after = {...row, options, question: change.question ?? row.question,
    explanation: change.explanation ?? row.explanation, level: change.level ?? row.level};
  return {bank, id, before: row, after};
});

const arg = process.argv[2];
if (arg === '--md') {
  let md = '# أسئلة تكشف جوابها: تعديلات مقترحة (20 نوفمبر 2026)\n\n**الحالة: بانتظار مراجعة المالك.**\n\nالإجابة الصحيحة عليها ✔. الخيارات الجديدة متقاربة الطول والشكل، وبعض الأسئلة أعيدت صياغتها لأن نصها كان يحتوي الجواب.\n';
  for (const name of ['adults', 'children']) {
    md += `\n## ${name === 'adults' ? 'الكبار' : 'الأطفال'}\n\n`;
    let n = 0;
    for (const p of plans.filter(p => p.bank === name)) {
      const show = r => r.options.map((o, i) => i === r.correctOptionIndex ? `**${o} ✔**` : o).join(' · ');
      md += `${++n}. (#${p.id}، ${levels[p.after.level]}) ${p.after.question}\n`;
      if (p.after.question !== p.before.question) md += `   - كان السؤال: ${p.before.question}\n`;
      md += `   - قبل: ${show(p.before)}\n   - بعد: ${show(p.after)}\n`;
    }
  }
  fs.writeFileSync(process.argv[3], md);
  console.log('wrote', process.argv[3], plans.length);
} else if (arg === '--write') {
  for (const p of plans) {
    const rows = load(p.bank);
    rows[rows.findIndex(r => r.id === p.id)] = p.after;
  }
  for (const [bank, rows] of Object.entries(banks)) {
    fs.writeFileSync(path.join(__dirname, `../data/${bank}_questions.json`), JSON.stringify(rows, null, 2) + '\n');
  }
  const audit = {
    date: '2026-11-20',
    reason: 'Owner: some options gave the answer away. Rebalanced options, reworded questions that contained the answer.',
    updated: plans.map(p => ({bank: p.bank, id: p.id, before: p.before, after: p.after})),
    removed: [],
  };
  fs.writeFileSync(path.join(__dirname, '../data/imports/giveaway_fixes_2026-11-20.json'), JSON.stringify(audit, null, 1) + '\n');
  console.log('applied', plans.length);
} else {
  console.log(plans.length, 'fixes (dry run). Use --md <page> or --write.');
}
