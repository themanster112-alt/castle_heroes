// Writes a readable review page for draft batches (the owner edits or deletes
// questions directly in it before the merge).
// Usage: node tools/batch_to_markdown.cjs out.md "title" batch1.json [batch2.json ...]
const fs = require('node:fs');
const [out, title, ...files] = process.argv.slice(2);
const levels = {1: 'سهل', 2: 'متوسط', 3: 'صعب'};
const names = {children_questions: 'الأطفال', adults_questions: 'الكبار'};
let md = `# ${title}\n\n**الحالة: مسودة بانتظار مراجعة المالك.** احذف أي سؤال لا يعجبك، أو عدّل نصه أو خياراته أو مستواه هنا مباشرة.\n\nالإجابة الصحيحة أولًا وعليها ✔ (اللعبة تخلط الخيارات عند العرض). الشرح بالخط المائل هو 💡 الذي يظهر بعد الإجابة.\n`;
for (const file of files) {
  const batch = JSON.parse(fs.readFileSync(file, 'utf8'));
  const byCategory = new Map();
  for (const q of batch.questions) {
    if (!byCategory.has(q.category)) byCategory.set(q.category, []);
    byCategory.get(q.category).push(q);
  }
  const count = l => batch.questions.filter(q => q.level === l).length;
  md += `\n## ${names[batch.collection]} (${batch.questions.length} سؤالًا: ${count(1)} سهل، ${count(2)} متوسط، ${count(3)} صعب)\n`;
  let n = 0;
  for (const [category, questions] of byCategory) {
    md += `\n### ${category}\n\n`;
    for (const q of questions) {
      n++;
      const options = q.options.map((o, i) => i === q.correctOptionIndex ? `**${o} ✔**` : o);
      md += `${n}. **[${levels[q.level]}]** ${q.question}\n`;
      if (q.flagUrl) md += `   - 📷 صورة: ${q.flagUrl.split('/').pop()}<br>\n     <img src="../${q.flagUrl}" width="220">\n`;
      md += `   - ${options.join(' · ')}\n   - _${q.explanation}_\n`;
    }
  }
}
fs.writeFileSync(out, md);
console.log('wrote', out);
