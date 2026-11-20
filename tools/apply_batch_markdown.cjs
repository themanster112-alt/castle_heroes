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
  // Items keep their page number (N is question N of this batch), so a
  // deleted question never shifts the others; many photo questions share
  // the same text, so text alone cannot tell them apart.
  const items = sections[s].split(/^(?=\d+\. )/m).filter(b => /^\d+\. /.test(b)).map(raw => {
    const number = Number(raw.match(/^(\d+)\. /)[1]);
    const lines = raw.replace(/^\d+\. /, '').split('\n');
    const head = lines[0].match(/^\*\*\[(.+?)\]\*\*\s*(.+)$/);
    const photo = lines.find(l => l.includes('📷'))?.match(/صورة:\s*([^\s<]+)/)?.[1] ?? null;
    const options = lines.find(l => l.includes('·')).replace(/^\s*-\s*/, '').split('·');
    const explanation = lines.find(l => /^\s*-\s*_.*_\s*$/.test(l));
    return {number, photo, level: levels[head[1]], question: head[2].trim(), options: options.map(clean),
      correctOptionIndex: options.findIndex(o => o.includes('✔')),
      explanation: explanation?.replace(/^\s*-\s*_/, '').replace(/_\s*$/, '').trim()};
  });
  const byNumber = new Map(items.map(x => [x.number, x]));
  if (byNumber.size !== items.length) throw Error(`Repeated item numbers in ${file}`);
  const kept = [], changes = [];
  let i = 0;
  batch.questions.forEach((q, index) => {
    const found = byNumber.get(index + 1);
    if (!found) { changes.push(`removed ${q.source}`); return; }
    i++;
    const {number, photo, ...item} = found;
    const ownPhoto = q.flagUrl?.includes('question_photos') ? q.flagUrl.split('/').pop() : null;
    if (ownPhoto && photo !== ownPhoto) throw Error(`Item ${number}: photo ${photo} is not ${ownPhoto}`);
    for (const key of ['level', 'question', 'options', 'correctOptionIndex', 'explanation'])
      if (JSON.stringify(q[key]) !== JSON.stringify(item[key])) changes.push(`${q.source} ${key}: ${JSON.stringify(q[key])} -> ${JSON.stringify(item[key])}`);
    if (!item.level || item.correctOptionIndex < 0) throw Error('Unreadable item ' + q.source);
    kept.push({...q, ...item});
  });
  if (i !== items.length) throw Error(`Unmatched items in ${file}`);
  console.log(file, kept.length, '\n ' + changes.join('\n '));
  if (process.argv.includes('--write')) fs.writeFileSync(file, JSON.stringify({...batch, questions: kept}, null, 1) + '\n');
});
