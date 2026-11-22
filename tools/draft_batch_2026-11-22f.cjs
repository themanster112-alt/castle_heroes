// Draft "guess the club from its shirt" questions, 2026-11-22 (batch f).
// The shirts are our own plain drawings (colours and stripes only: no badge,
// no sponsor, no writing) in assets/question_photos/kit_<club>.png.
// Writes data/imports/batch_2026-11-22f_{children,adults}.json.
const fs = require('node:fs');

// [slug, name, colour group, explanation, child level (0 = adults only), adult level]
const clubs = [
  ['barcelona', 'برشلونة', 'bluered', 'خطوط زرقاء وعنّابية، ومنها لقب برشلونة «البلوغرانا».', 1, 1],
  ['realmadrid', 'ريال مدريد', 'white', 'قميص ريال مدريد أبيض كامل، ومنه لقبه «الميرينغي».', 1, 1],
  ['juventus', 'يوفنتوس', 'blackwhite', 'خطوط سوداء وبيضاء، ومنها لقب يوفنتوس «السيدة العجوز» و«البيانكونيري».', 1, 1],
  ['liverpool', 'ليفربول', 'red', 'ليفربول يلعب بالأحمر الكامل، ولقبه «الريدز».', 1, 1],
  ['ahly', 'الأهلي المصري', 'red', 'الأهلي يلعب بالأحمر، ولُقّب «نادي القرن» في أفريقيا.', 1, 1],
  ['zamalek', 'الزمالك', 'white', 'قميص الزمالك أبيض بخطين أحمرين على الصدر، ولقبه «الفارس الأبيض».', 1, 1],
  ['mancity', 'مانشستر سيتي', 'skyblue', 'مانشستر سيتي يلعب بالأزرق السماوي.', 1, 1],
  ['milan', 'إيه سي ميلان', 'redblack', 'خطوط حمراء وسوداء، ولقب ميلان «الروسونيري» أي الأحمر والأسود.', 2, 1],
  ['dortmund', 'بوروسيا دورتموند', 'yellow', 'دورتموند يلعب بالأصفر والأسود، ومدرّجه الجنوبي يُسمّى «الجدار الأصفر».', 2, 2],
  ['hilal', 'الهلال السعودي', 'blue', 'الهلال يلعب بالأزرق، ولقبه «الزعيم».', 1, 1],
  ['alnassr', 'النصر السعودي', 'yellow', 'النصر يلعب بالأصفر مع الأزرق، ولقبه «العالمي».', 1, 1],
  ['bayern', 'بايرن ميونخ', 'red', 'بايرن ميونخ يلعب بالأحمر، وهو أكثر الأندية فوزًا بالدوري الألماني.', 2, 1],
  ['arsenal', 'أرسنال', 'red', 'قميص أرسنال أحمر بأكمام بيضاء، ولقبه «المدفعجية».', 0, 2],
  ['chelsea', 'تشيلسي', 'blue', 'تشيلسي يلعب بالأزرق، ولقبه «البلوز».', 0, 1],
  ['inter', 'إنتر ميلان', 'blueblack', 'خطوط زرقاء وسوداء، ولقب إنتر «النيراتزوري» أي الأسود والأزرق.', 0, 2],
  ['galatasaray', 'غلطة سراي', 'yellowred', 'نصف أصفر ونصف أحمر، وهو من أشهر أندية إسطنبول.', 0, 2],
  ['ajax', 'أياكس أمستردام', 'white', 'قميص أياكس أبيض بشريط أحمر عريض في الوسط.', 0, 2],
  ['boca', 'بوكا جونيورز', 'blue', 'أزرق بشريط أصفر، ويُقال إن ألوانه أُخذت من علم سفينة سويدية.', 0, 3],
  ['celtic', 'سلتيك', 'green', 'خطوط أفقية خضراء وبيضاء، ونادي سلتيك من مدينة غلاسكو في اسكتلندا.', 0, 3],
  ['psg', 'باريس سان جيرمان', 'blue', 'كحلي بشريط أحمر يحيط به الأبيض، مثل ألوان علم فرنسا.', 0, 2],
  ['riverplate', 'ريفر بليت', 'white', 'أبيض بشريط أحمر مائل، وريفر بليت من بوينس آيرس في الأرجنتين.', 0, 3],
  ['fenerbahce', 'فنربخشة', 'yellowblue', 'خطوط صفراء وكحلية، وفنربخشة من أشهر أندية إسطنبول.', 0, 3],
  ['esperance', 'الترجي التونسي', 'yellowred', 'خطوط حمراء وصفراء، ولقب الترجي «شيخ الأندية التونسية».', 0, 2],
  ['raja', 'الرجاء البيضاوي', 'green', 'الرجاء يلعب بالأخضر، وهو من الدار البيضاء في المغرب.', 0, 2],
  ['ittihad', 'الاتحاد السعودي', 'yellow', 'خطوط صفراء وسوداء، ولقب الاتحاد «العميد».', 0, 2],
  ['flamengo', 'فلامنغو', 'redblack', 'خطوط أفقية حمراء وسوداء، وفلامنغو من ريو دي جانيرو في البرازيل.', 0, 3],
];

// Colour groups that look alike: never choices in the same question.
const alike = {
  red: ['red', 'redblack'], redblack: ['redblack', 'red'], yellow: ['yellow', 'yellowred', 'yellowblue'],
  yellowred: ['yellowred', 'yellow', 'red'], yellowblue: ['yellowblue', 'yellow', 'blue'],
  blue: ['blue', 'blueblack', 'skyblue', 'yellowblue'], blueblack: ['blueblack', 'blue'], skyblue: ['skyblue', 'blue'],
  white: ['white'], blackwhite: ['blackwhite'], bluered: ['bluered'], green: ['green'],
};

function build(age, collection, prefix) {
  const pool = clubs.filter((c) => (age === 'child' ? c[4] : c[5]) > 0);
  const questions = pool.map(([slug, name, group, explanation, childLevel, adultLevel], i) => {
    const flagUrl = `assets/question_photos/kit_${slug}.png`;
    if (!fs.existsSync(flagUrl)) throw new Error(`missing ${flagUrl}`);
    const others = pool.filter((c) => !alike[group].includes(c[2]));
    // Two choices of other colours, a different pair for each question.
    const wrong = [others[(i * 3) % others.length][1]];
    let k = (i * 3 + 5) % others.length;
    while (others[k][1] === wrong[0] || alike[others[k][2]].includes(others.find((c) => c[1] === wrong[0])[2])) k = (k + 1) % others.length;
    wrong.push(others[k][1]);
    return {
      source: `${prefix}-${String(i + 1).padStart(3, '0')}`,
      category: 'الرياضة',
      level: age === 'child' ? childLevel : adultLevel,
      question: 'لأي نادٍ هذا القميص؟',
      options: [name, ...wrong],
      correctOptionIndex: 0,
      explanation,
      flagUrl,
    };
  });
  fs.writeFileSync(`data/imports/batch_2026-11-22f_${age === 'child' ? 'children' : 'adults'}.json`, JSON.stringify({
    collection,
    status: 'draft',
    purpose: 'Guess the club from its shirt colours (our own plain drawings, no badges), 2026-11-22.',
    difficultyMethod: 'The best-known clubs easy; foreign and similar-looking shirts harder.',
    questions,
    merged: false,
  }, null, 2) + '\n');
  return questions.length;
}
console.log('children', build('child', 'children_questions', 'b20261122f-c'));
console.log('adults', build('adult', 'adults_questions', 'b20261122f-a'));
