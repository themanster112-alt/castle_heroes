// Draft bank questions, 2026-11-22 (batch b): numeric questions for the vault,
// English word meanings, and letter puzzles in Arabic and English ("رتّب
// الحروف"). Drops any question whose text already exists in the bank or in the
// pending batches. Writes data/imports/batch_2026-11-22b_*.json.
const fs = require('node:fs');

// [category, level, question, [right, wrong, wrong], explanation]
const children = [
  // The vault: every choice is a whole number.
  ['ثقافة عامة', 1, 'كم عجلة للسيارة العادية؟', ['4', '3', '6'], 'للسيارة أربع عجلات، وغالبًا عجلة خامسة احتياطية في صندوقها.'],
  ['ثقافة عامة', 1, 'كم يومًا في الأسبوع؟', ['7', '5', '6'], 'الأسبوع سبعة أيام من السبت إلى الجمعة.'],
  ['الحساب والمنطق', 1, 'كم ناتج 8 + 5؟', ['13', '12', '14'], '8 + 5 = 13.'],
  ['عالم الحيوان', 1, 'كم رِجلًا للبطة؟', ['2', '4', '3'], 'البطة طائر، وللطيور رجلان.'],
  ['الحساب والمنطق', 1, 'كم ناتج 20 − 7؟', ['13', '17', '12'], '20 − 7 = 13.'],
  ['الحساب والمنطق', 2, 'كم ضلعًا للشكل الثماني (مثل إشارة «قف»)؟', ['8', '6', '10'], 'الشكل الثماني له ثمانية أضلاع، ومنه اسمه.'],
  ['الحساب والمنطق', 2, 'كم ناتج 9 × 3؟', ['27', '24', '21'], '9 × 3 = 27.'],
  ['الدين والقرآن', 2, 'كم شهرًا في السنة الهجرية؟', ['12', '10', '13'], 'السنة الهجرية اثنا عشر شهرًا، أولها محرم وآخرها ذو الحجة.'],
  ['الحساب والمنطق', 2, 'كم دقيقة في نصف ساعة؟', ['30', '15', '50'], 'الساعة 60 دقيقة، ونصفها 30 دقيقة.'],
  ['الحساب والمنطق', 2, 'مع سارة 20 حلوى، أعطت صديقتها نصفها. كم بقي معها؟', ['10', '5', '15'], 'نصف العشرين عشرة.'],
  ['الدين والقرآن', 2, 'كم ركعة في صلاة الظهر؟', ['4', '2', '3'], 'الظهر والعصر والعشاء أربع ركعات، والمغرب ثلاث، والفجر ركعتان.'],
  ['الحساب والمنطق', 2, 'كم رِجلًا لثلاث قطط معًا؟', ['12', '9', '16'], 'لكل قطة 4 أرجل، و3 × 4 = 12.'],
  ['الدين والقرآن', 3, 'كم جزءًا في القرآن الكريم؟', ['30', '60', '114'], 'القرآن ثلاثون جزءًا، وستون حزبًا، و114 سورة.'],
  ['الحساب والمنطق', 3, 'ما العدد التالي: 1، 3، 6، 10، ...؟', ['15', '14', '13'], 'نزيد 2 ثم 3 ثم 4 ثم 5: 10 + 5 = 15.'],
  ['الدين والقرآن', 3, 'كم يومًا يكون شهر رمضان على الأكثر؟', ['30', '29', '31'], 'الشهر الهجري 29 أو 30 يومًا، ولا يزيد على 30.'],
];

const adults = [
  ['الحساب والمنطق', 1, 'كم سنتيمترًا في المتر الواحد؟', ['100', '10', '1000'], 'المتر 100 سنتيمتر، والسنتيمتر 10 مليمترات.'],
  ['الحساب والمنطق', 1, 'كم ضلعًا للشكل الخماسي؟', ['5', '6', '4'], 'الخماسي خمسة أضلاع، ومنه مبنى البنتاغون.'],
  ['التاريخ والأدب', 2, 'كم سنة بين الهجرة النبوية (622 م) وفتح الأندلس (711 م)؟', ['89', '79', '99'], '711 − 622 = 89 سنة.'],
  ['الدين والقرآن', 2, 'كم آية في سورة الفاتحة؟', ['7', '6', '5'], 'الفاتحة سبع آيات، وهي «السبع المثاني».'],
  ['الجغرافيا', 2, 'كم دولة في مجلس التعاون الخليجي؟', ['6', '5', '7'], 'السعودية والإمارات والكويت وقطر والبحرين وعُمان.'],
  ['الحساب والمنطق', 2, 'ما ناتج 25 × 4 + 25؟', ['125', '100', '150'], 'نبدأ بالضرب: 25 × 4 = 100، ثم 100 + 25 = 125.'],
  ['الحساب والمنطق', 2, 'كم حرفًا (ضلعًا) للمكعب؟', ['12', '8', '6'], 'للمكعب 6 أوجه و8 رؤوس و12 حرفًا.'],
  ['الحساب والمنطق', 2, 'كم درجة مجموع زوايا المثلث؟', ['180', '360', '90'], 'مجموع زوايا أي مثلث 180 درجة.'],
  ['التاريخ والأدب', 2, 'في أي عام فتح محمد الفاتح القسطنطينية؟', ['1453', '1492', '1517'], 'فُتحت سنة 1453 م وصارت إسطنبول عاصمة العثمانيين.'],
  ['التاريخ والأدب', 3, 'في أي عام سقطت غرناطة، آخر معاقل المسلمين في الأندلس؟', ['1492', '1453', '1258'], 'سقطت سنة 1492 م، وهو العام الذي وصل فيه كولومبوس إلى أمريكا.'],
  ['الجغرافيا', 3, 'كم كيلومترًا تقريبًا طول قناة السويس؟', ['193', '120', '250'], 'طولها نحو 193 كم، وتصل البحر المتوسط بالبحر الأحمر.'],
  ['التاريخ والأدب', 3, 'كم سنة تقريبًا حكمت الدولة الأموية من دمشق؟', ['90', '50', '150'], 'من 661 م إلى 750 م، أي نحو 90 سنة.'],
  ['الحساب والمنطق', 3, 'ما العدد التالي: 2، 6، 12، 20، 30، ...؟', ['42', '40', '36'], 'نزيد 4 ثم 6 ثم 8 ثم 10 ثم 12: 30 + 12 = 42.'],
  ['العلوم', 3, 'كم كروموسومًا في الخلية البشرية العادية؟', ['46', '23', '48'], '46 كروموسومًا في 23 زوجًا، نصفها من الأم ونصفها من الأب.'],
  ['العلوم', 3, 'في أي عام هبط الإنسان على سطح القمر أول مرة؟', ['1969', '1957', '1975'], 'هبطت مركبة أبولو 11 سنة 1969 م.'],
];

// English words: [level, word, meaning, [wrong, wrong]]; reverse ones ask for the word.
const meaning = (level, word, right, wrong) => [
  'اللغة', level, `ما معنى كلمة '${word}'؟`, [right, ...wrong], `${word} تعني «${right}».`,
];
const english = (level, arabic, right, wrong) => [
  'اللغة', level, `ما الكلمة الإنجليزية التي تعني «${arabic}»؟`, [right, ...wrong], `«${arabic}» بالإنجليزية ${right}.`,
];
children.push(
  meaning(1, 'book', 'كتاب', ['قلم', 'دفتر']),
  meaning(1, 'moon', 'قمر', ['شمس', 'نجمة']),
  meaning(1, 'banana', 'موز', ['تفاح', 'عنب']),
  meaning(1, 'lion', 'أسد', ['نمر', 'ذئب']),
  meaning(1, 'cow', 'بقرة', ['خروف', 'حصان']),
  meaning(1, 'father', 'أب', ['أم', 'أخ']),
  meaning(1, 'big', 'كبير', ['صغير', 'طويل']),
  meaning(1, 'blue', 'أزرق', ['أخضر', 'أحمر']),
  meaning(1, 'nose', 'أنف', ['أذن', 'فم']),
  meaning(1, 'bed', 'سرير', ['كرسي', 'طاولة']),
  meaning(2, 'horse', 'حصان', ['حمار', 'جمل']),
  meaning(2, 'sister', 'أخت', ['أخ', 'جدة']),
  english(2, 'مطر', 'rain', ['snow', 'wind']),
  meaning(2, 'flower', 'زهرة', ['شجرة', 'عشب']),
  meaning(2, 'shoe', 'حذاء', ['قميص', 'قبعة']),
  meaning(2, 'ten', 'عشرة', ['ثمانية', 'عشرون']),
  english(2, 'أصفر', 'yellow', ['orange', 'brown']),
  meaning(2, 'hot', 'حار', ['بارد', 'جاف']),
  meaning(3, 'Thursday', 'الخميس', ['الثلاثاء', 'السبت']),
  meaning(3, 'tomorrow', 'غدًا', ['أمس', 'اليوم']),
);
adults.push(
  meaning(1, 'breakfast', 'الفطور', ['الغداء', 'العشاء']),
  meaning(1, 'manager', 'مدير', ['موظف', 'زبون']),
  meaning(1, 'cheap', 'رخيص', ['غالٍ', 'جديد']),
  meaning(2, 'agreement', 'اتفاق', ['خلاف', 'نقاش']),
  meaning(2, 'improve', 'يُحسّن', ['يُغيّر', 'يُكرّر']),
  meaning(2, 'healthy', 'صحّي', ['مريض', 'نظيف']),
  meaning(2, 'decision', 'قرار', ['سؤال', 'رأي']),
  meaning(2, 'borrow', 'يستعير', ['يُقرض', 'يشتري']),
  meaning(2, 'available', 'متاح', ['مشغول', 'مفقود']),
  english(2, 'مؤتمر', 'conference', ['concert', 'contest']),
  meaning(2, 'deadline', 'الموعد النهائي', ['خط النهاية', 'وقت الراحة']),
  meaning(3, 'diligent', 'مجتهد', ['كسول', 'ذكي']),
  meaning(3, 'inevitable', 'لا مفرّ منه', ['مستحيل', 'محتمل']),
  meaning(3, 'thorough', 'شامل ودقيق', ['سريع', 'سطحي']),
  meaning(3, 'feasible', 'ممكن التنفيذ', ['مستحيل', 'مكلف']),
);

// Letter puzzles: [level, what the word is, word, [wrong, wrong], English meaning]
const arabicLetters = {
  children: [
    [1, 'شيئًا نكتب به', 'قلم', ['قمر', 'علم']],
    [1, 'اسم حيوان', 'قطة', ['قطن', 'بطة']],
    [1, 'اسم فاكهة', 'موز', ['لوز', 'موج']],
    [1, 'شيئًا في السماء', 'شمس', ['شمع', 'همس']],
    [1, 'اسم حيوان', 'فيل', ['ليل', 'فول']],
    [2, 'اسم فاكهة', 'تفاح', ['مفتاح', 'تمساح']],
    [2, 'مكانًا نتعلم فيه', 'مدرسة', ['دراسة', 'مسرح']],
    [2, 'اسم حيوان', 'زرافة', ['زراعة', 'طائرة']],
    [2, 'شيئًا في البيت', 'نافذة', ['ناقة', 'فائدة']],
    [2, 'اسم طائر', 'عصفور', ['عصور', 'فرصة']],
    [3, 'حيوانًا يعيش في الماء', 'دلفين', ['سلحفاة', 'أخطبوط']],
    [3, 'نوعًا من الخضار', 'باذنجان', ['بندورة', 'بطاطا']],
  ],
  adults: [
    [2, 'اسم دولة', 'موريتانيا', ['رومانيا', 'ماليزيا']],
    [2, 'اسم عالم مسلم', 'الخوارزمي', ['الرازي', 'الزهراوي']],
    [2, 'اسم مدينة', 'إسطنبول', ['إسلام آباد', 'بنغازي']],
    [2, 'صفة حميدة', 'شجاعة', ['جماعة', 'شاعر']],
    [3, 'اسم علم من العلوم', 'جغرافيا', ['فيزياء', 'كيمياء']],
    [3, 'اسم حيوان', 'أخطبوط', ['عنكبوت', 'سلحفاة']],
    [3, 'اسم اختراع', 'تلسكوب', ['تلفاز', 'مكبس']],
    [3, 'اسم شاعر عربي', 'المتنبي', ['البحتري', 'المعري']],
  ],
};
const englishLetters = {
  children: [
    [1, 'حيوان', 'CAT', ['DOG', 'COW'], 'قطة'],
    [1, 'حيوان', 'DOG', ['PIG', 'COW'], 'كلب'],
    [1, 'لون', 'RED', ['PINK', 'GREY'], 'أحمر'],
    [1, 'في السماء', 'SUN', ['STAR', 'MOON'], 'شمس'],
    [2, 'فاكهة', 'APPLE', ['GRAPE', 'PEACH'], 'تفاحة'],
    [2, 'في البيت', 'TABLE', ['CHAIR', 'SHELF'], 'طاولة'],
    [2, 'حيوان', 'HORSE', ['MOUSE', 'GOOSE'], 'حصان'],
    [2, 'عدد', 'SEVEN', ['ELEVEN', 'NINE'], 'سبعة'],
    [3, 'حيوان', 'RABBIT', ['PARROT', 'TURTLE'], 'أرنب'],
    [3, 'مكان', 'SCHOOL', ['HOSPITAL', 'STORE'], 'مدرسة'],
  ],
  adults: [
    [2, 'مهنة', 'DOCTOR', ['DIRECTOR', 'DRIVER'], 'طبيب'],
    [2, 'دولة', 'FRANCE', ['FINLAND', 'GREECE'], 'فرنسا'],
    [2, 'في المطبخ', 'KNIFE', ['FORK', 'SPOON'], 'سكين'],
    [2, 'شهر', 'AUGUST', ['APRIL', 'JANUARY'], 'أغسطس'],
    [3, 'صفة', 'HONEST', ['MODEST', 'GENTLE'], 'صادق'],
    [3, 'مادة دراسية', 'SCIENCE', ['SILENCE', 'SEQUENCE'], 'العلوم'],
    [3, 'رياضة', 'TENNIS', ['HOCKEY', 'BOXING'], 'التنس'],
    [3, 'كوكب', 'JUPITER', ['MERCURY', 'NEPTUNE'], 'المشتري'],
  ],
};

// A fixed shuffle (the same every run) that never leaves the word as it is.
let seed = 7;
const random = () => ((seed = (seed * 16807) % 2147483647) / 2147483647);
const sorted = (s) => [...s.replace(/\s/g, '')].sort().join('');
function scramble(word) {
  const letters = [...word.replace(/\s/g, '')];
  for (;;) {
    for (let i = letters.length - 1; i > 0; i--) {
      const j = Math.floor(random() * (i + 1));
      [letters[i], letters[j]] = [letters[j], letters[i]];
    }
    if (letters.join('') !== word.replace(/\s/g, '')) return letters.join(' • ');
  }
}
for (const [list, key] of [[children, 'children'], [adults, 'adults']]) {
  for (const [level, what, word, wrong] of arabicLetters[key]) {
    for (const w of wrong) if (sorted(w) === sorted(word)) throw new Error(`${w} uses the letters of ${word}`);
    list.push(['اللغة', level, `رتّب الحروف لتكوّن ${what}: ${scramble(word)}`, [word, ...wrong], `الحروف مرتّبة تكوّن كلمة «${word}».`]);
  }
  for (const [level, what, word, wrong, arabic] of englishLetters[key]) {
    for (const w of wrong) if (sorted(w) === sorted(word)) throw new Error(`${w} uses the letters of ${word}`);
    list.push(['اللغة', level, `رتّب الحروف لتكوّن كلمة إنجليزية (${what}): ${scramble(word)}`, [word, ...wrong], `${word} تعني «${arabic}».`]);
  }
}

const norm = (s) =>
  s.replace(/[ً-ْ«»؟?،,.:!']/g, '').replace(/[إأآ]/g, 'ا').replace(/ى/g, 'ي').replace(/ة/g, 'ه').replace(/\s+/g, ' ').trim().toLowerCase();

function build(rows, collection, file, prefix, out) {
  const raw = JSON.parse(fs.readFileSync(`data/${file}`, 'utf8'));
  const pending = ['2026-11-20', '2026-11-21', '2026-11-22'].flatMap((d) => {
    try {
      return JSON.parse(fs.readFileSync(`data/imports/batch_${d}_${out}.json`, 'utf8')).questions;
    } catch {
      return [];
    }
  });
  const bank = [...(Array.isArray(raw) ? raw : raw.questions), ...pending].map((q) => norm(q.question));
  const kept = [];
  for (const [category, level, question, options, explanation] of rows) {
    if (bank.includes(norm(question))) {
      console.log('already in the bank:', question);
      continue;
    }
    if (new Set(options).size !== 3) throw new Error(`options: ${question}`);
    kept.push({
      source: `${prefix}-${String(kept.length + 1).padStart(3, '0')}`,
      category,
      level,
      question,
      options,
      correctOptionIndex: 0,
      explanation,
    });
  }
  fs.writeFileSync(
    `data/imports/batch_2026-11-22b_${out}.json`,
    JSON.stringify({
      collection,
      status: 'draft',
      purpose: 'Vault numbers, English word meanings and letter puzzles, 2026-11-22.',
      difficultyMethod: 'Everyday words and small numbers easy; longer words, dates and measurements harder.',
      questions: kept,
      merged: false,
    }, null, 2) + '\n',
  );
  return kept.length;
}
console.log('children', build(children, 'children_questions', 'children_questions.json', 'b20261122b-c', 'children'));
console.log('adults', build(adults, 'adults_questions', 'adults_questions.json', 'b20261122b-a', 'adults'));
