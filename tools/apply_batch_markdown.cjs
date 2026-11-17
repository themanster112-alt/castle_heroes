// Reads the owner's edited review page back into the batch files: levels,
// question text, options (✔ marks the answer) and explanations. A question
// missing from the page is dropped from the batch.
// Usage: node tools/apply_batch_markdown.cjs page.md adults.json children.json [--write]
const fs = require('node:fs');
const [page, ...rest] = process.argv.slice(2);
const files = rest.filter(a => !a.startsWith('--'));
const levels = {'سهل': 1, 'متوسط': 2, 'صعب': 3};
const sections = fs.readFileSync(page, 'utf8').replace(/\r/g, '').split(/^## /m).slice(1);
if (sections.length !== files.length) throw Error('Sections and files differ');
const clean = text => text.replace(/\*\*/g, '').replace('✔', '').trim();
files.forEach((file, s) => {
  const batch = JSON.parse(fs.readFileSync(file, 'utf8'));
  const items = sections[s].split(/^\d+\. /m).slice(1).map(block => {
    const lines = block.split('\n');
    const head = lines[0].match(/^\*\*\[(.+?)\]\*\*\s*(.+)$/);
    const options = lines.find(l => l.includes('·')).replace(/^\s*-\s*/, '').split('·');
    const explanation = lines.find(l => /^\s*-\s*_.*_\s*$/.test(l));
    return {level: levels[head[1]], question: head[2].trim(), options: options.map(clean),
      correctOptionIndex: options.findIndex(o => o.includes('✔')),
      explanation: explanation?.replace(/^\s*-\s*_/, '').replace(/_\s*$/, '').trim()};
  });
  const kept = [], changes = [];
  let i = 0;
  for (const q of batch.questions) {
    const item = items[i];
    if (!item || clean(item.question) !== clean(q.question) && items.slice(i + 1).some(x => x.question === q.question)) {
      changes.push(`removed ${q.source}`); continue;
    }
    i++;
    for (const key of ['level', 'question', 'options', 'correctOptionIndex', 'explanation'])
      if (JSON.stringify(q[key]) !== JSON.stringify(item[key])) changes.push(`${q.source} ${key}: ${JSON.stringify(q[key])} -> ${JSON.stringify(item[key])}`);
    if (!item.level || item.correctOptionIndex < 0) throw Error('Unreadable item ' + q.source);
    kept.push({...q, ...item});
  }
  if (i !== items.length) throw Error(`Unmatched items in ${file}`);
  console.log(file, kept.length, '\n ' + changes.join('\n '));
  if (process.argv.includes('--write')) fs.writeFileSync(file, JSON.stringify({...batch, questions: kept}, null, 1) + '\n');
});
