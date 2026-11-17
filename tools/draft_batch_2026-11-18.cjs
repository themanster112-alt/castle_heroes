// DONE: approved batch files in data/imports are the source now (do not re-run).
// Draft of 18 November 2026: English word meanings at three levels for
// children and adults (owner request), avoiding words already asked or used
// in the bank's explanations.
const fs = require('node:fs');
const path = require('node:path');

const L = 'اللغة';
const mean = (level, word, answer, a, b, explanation) =>
  [L, level, `ما معنى كلمة '${word}'؟`, answer, a, b, explanation];
const toEnglish = (level, arabic, answer, a, b, explanation) =>
  [L, level, `ما الكلمة الإنجليزية التي تعني «${arabic}»؟`, answer, a, b, explanation];

const children = [
  mean(1, 'bird', 'طائر', 'قطة', 'سمكة', 'bird تعني طائر، وbirds تعني طيور.'),
  mean(1, 'star', 'نجمة', 'شمس', 'سحابة', 'star تعني نجمة، ونرى النجوم في الليل.'),
  mean(1, 'red', 'أحمر', 'أزرق', 'أخضر', 'red تعني أحمر، وblue تعني أزرق.'),
  mean(1, 'hand', 'يد', 'رجل', 'رأس', 'hand تعني يد، وfoot تعني قدم.'),
  mean(1, 'eye', 'عين', 'أذن', 'فم', 'eye تعني عين، وear تعني أذن.'),
  mean(1, 'bread', 'خبز', 'أرز', 'جبنة', 'bread تعني خبز.'),
  mean(1, 'egg', 'بيضة', 'تفاحة', 'حليب', 'egg تعني بيضة، وchicken تعني دجاجة.'),
  mean(1, 'mother', 'أم', 'أب', 'أخت', 'mother تعني أم، وfather تعني أب.'),
  toEnglish(1, 'أخضر', 'green', 'yellow', 'black', 'green تعني أخضر، وyellow أصفر، وblack أسود.'),
  mean(2, 'butterfly', 'فراشة', 'نحلة', 'نملة', 'butterfly تعني فراشة، وbee تعني نحلة.'),
  mean(2, 'elephant', 'فيل', 'زرافة', 'أسد', 'elephant تعني فيل، وlion تعني أسد.'),
  mean(2, 'rabbit', 'أرنب', 'سلحفاة', 'فأر', 'rabbit تعني أرنب.'),
  mean(2, 'friend', 'صديق', 'جار', 'أخ', 'friend تعني صديق، وbrother تعني أخ.'),
  mean(2, 'garden', 'حديقة', 'شارع', 'مطبخ', 'garden تعني حديقة.'),
  mean(2, 'happy', 'سعيد', 'حزين', 'غاضب', 'happy تعني سعيد، وsad تعني حزين.'),
  mean(2, 'cold', 'بارد', 'حار', 'جاف', 'cold تعني بارد، وhot تعني حار.'),
  toEnglish(2, 'يوم الجمعة', 'Friday', 'Sunday', 'Monday', 'Friday الجمعة، وSunday الأحد، وMonday الاثنين.'),
  toEnglish(2, 'ثلاثة', 'three', 'two', 'ten', 'three تعني ثلاثة، وtwo اثنان، وten عشرة.'),
  mean(3, 'turtle', 'سلحفاة', 'ضفدع', 'تمساح', 'turtle تعني سلحفاة، وfrog تعني ضفدع.'),
  mean(3, 'umbrella', 'مظلة', 'معطف', 'حذاء', 'umbrella تعني مظلة نحملها في المطر.'),
  mean(3, 'scissors', 'مقص', 'مسطرة', 'ممحاة', 'scissors تعني مقص، وruler تعني مسطرة.'),
  mean(3, 'thirsty', 'عطشان', 'جائع', 'نعسان', 'thirsty تعني عطشان، وhungry تعني جائع.'),
  mean(3, 'grandmother', 'جدة', 'خالة', 'أم', 'grandmother تعني جدة، وgrandfather تعني جد.'),
  toEnglish(3, 'يوم الأربعاء', 'Wednesday', 'Thursday', 'Tuesday', 'Wednesday الأربعاء، وThursday الخميس، وTuesday الثلاثاء.'),
];

const adults = [
  mean(1, 'beautiful', 'جميل', 'سريع', 'قوي', 'beautiful تعني جميل، وbeauty تعني جمال.'),
  mean(1, 'weather', 'الطقس', 'الوقت', 'الطريق', 'weather تعني الطقس، وweather forecast تعني النشرة الجوية.'),
  mean(1, 'answer', 'جواب', 'سؤال', 'درس', 'answer تعني جواب، وquestion تعني سؤال.'),
  mean(1, 'expensive', 'غالٍ', 'رخيص', 'جديد', 'expensive تعني غالٍ، وcheap تعني رخيص.'),
  toEnglish(1, 'مطار', 'airport', 'harbor', 'station', 'airport مطار، وharbor ميناء، وstation محطة.'),
  mean(2, 'knowledge', 'معرفة', 'قوة', 'ذاكرة', 'knowledge تعني معرفة، ومنها المثل Knowledge is power.'),
  mean(2, 'journey', 'رحلة', 'جريدة', 'يوميات', 'journey تعني رحلة، وتختلف عن journal أي مجلة أو يوميات.'),
  mean(2, 'neighbor', 'جار', 'قريب', 'زميل', 'neighbor تعني جار، وneighborhood تعني حي.'),
  mean(2, 'achievement', 'إنجاز', 'تجربة', 'مسابقة', 'achievement تعني إنجاز، من الفعل achieve أي يُنجز.'),
  mean(2, 'environment', 'البيئة', 'الحكومة', 'الاقتصاد', 'environment تعني البيئة.'),
  mean(2, 'honest', 'صادق', 'ذكي', 'كريم', 'honest تعني صادق، وhonesty تعني الصدق.'),
  mean(2, 'opportunity', 'فرصة', 'مشكلة', 'عادة', 'opportunity تعني فرصة.'),
  toEnglish(2, 'صبر', 'patience', 'passion', 'pattern', 'patience صبر، وpassion شغف، وpattern نمط.'),
  toEnglish(2, 'مستقبل', 'future', 'feature', 'failure', 'future مستقبل، وfeature ميزة، وfailure فشل.'),
  mean(3, 'ambiguous', 'غامض', 'طموح', 'غاضب', 'ambiguous تعني غامض يحتمل أكثر من معنى، وambitious تعني طموح.'),
  mean(3, 'reluctant', 'متردد غير راغب', 'متحمس', 'متأخر', 'reluctant تعني متردد ويفعل الشيء دون رغبة.'),
  mean(3, 'meticulous', 'دقيق جدًا', 'مهمل', 'سريع', 'meticulous تعني شديد الدقة في التفاصيل.'),
  mean(3, 'resilient', 'صامد يتعافى بسرعة', 'ضعيف', 'عنيد', 'resilient تعني قادر على التعافي والصمود بعد الصعاب.'),
  mean(3, 'eloquent', 'فصيح', 'خجول', 'أنيق', 'eloquent تعني فصيح بليغ في الكلام، أما elegant فتعني أنيق.'),
  mean(3, 'scarce', 'نادر', 'خائف', 'كثير', 'scarce تعني نادر قليل الوجود، أما scared فتعني خائف.'),
  mean(3, 'obsolete', 'لم يعد مستخدمًا', 'ضروري', 'جديد', 'obsolete تعني قديم بطل استعماله، مثل شرائط الكاسيت.'),
  mean(3, 'sibling', 'أخ أو أخت', 'ابن العم', 'صديق مقرّب', 'sibling تعني الأخ أو الأخت، دون تحديد.'),
  mean(3, 'cautious', 'حذر', 'شجاع', 'فضولي', 'cautious تعني حذر، وcaution تعني الحذر.'),
  toEnglish(3, 'كريم (يعطي بسخاء)', 'generous', 'genuine', 'gentle', 'generous كريم، وgenuine حقيقي أصيل، وgentle لطيف.'),
];

function batch(collection, rows, prefix) {
  return {
    collection,
    status: 'draft-for-owner-review',
    purpose: 'English word meanings at three levels (owner request, 2026-11-18): Arabic meaning of an English word, and the English word for an Arabic meaning.',
    difficultyMethod: 'Easy: first school words. Medium: common everyday words. Hard: less common words or near-lookalikes.',
    questions: rows.map(([category, level, question, answer, a, b, explanation], i) => ({
      source: `b20261118-${prefix}-${String(i + 1).padStart(2, '0')}`,
      category, level, question, options: [answer, a, b], correctOptionIndex: 0, explanation,
    })),
  };
}
const out = path.join(__dirname, '../data/imports');
fs.writeFileSync(path.join(out, 'batch_2026-11-18_adults.json'), JSON.stringify(batch('adults_questions', adults, 'a'), null, 1) + '\n');
fs.writeFileSync(path.join(out, 'batch_2026-11-18_children.json'), JSON.stringify(batch('children_questions', children, 'c'), null, 1) + '\n');
console.log('adults', adults.length, 'children', children.length);
