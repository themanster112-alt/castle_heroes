// The question banks as two static files on the website (Firebase Hosting),
// so the app downloads a bank once per change instead of reading every
// question from Firestore at every start (Firestore's free daily reads ran
// out at about 30 starts a day).
//
// Writes web/banks/children-<hash>.json, web/banks/adults-<hash>.json and
// web/banks/manifest.json ({version, children, adults}); older bank files
// are removed. `flutter build web` copies web/ into build/web, so the next
// hosting deploy publishes them. The app (QuestionRepository) reads the
// manifest, and downloads a bank only when its file name changed.
// Usage: node tools/publish_bank_files.cjs
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

const dir = path.join(__dirname, '../web/banks');
fs.mkdirSync(dir, {recursive: true});
const fields = ['id', 'question', 'options', 'correctOptionIndex', 'flagUrl', 'level', 'category', 'explanation'];
const files = {};
for (const [key, collection] of [['children', 'children_questions'], ['adults', 'adults_questions']]) {
  const bank = JSON.parse(fs.readFileSync(path.join(__dirname, `../data/${collection}.json`), 'utf8'));
  const rows = bank.map((q) => Object.fromEntries(fields.filter((f) => q[f] !== undefined).map((f) => [f, q[f]])));
  if (rows.length < 100) throw new Error(`${collection}: only ${rows.length} questions`);
  const text = JSON.stringify(rows);
  const hash = crypto.createHash('sha256').update(text).digest('hex').slice(0, 12);
  files[key] = `${key}-${hash}.json`;
  fs.writeFileSync(path.join(dir, files[key]), text);
  console.log(files[key], rows.length, 'questions', Math.round(text.length / 1024), 'KB');
}
for (const name of fs.readdirSync(dir)) {
  if (name !== 'manifest.json' && !Object.values(files).includes(name)) fs.unlinkSync(path.join(dir, name));
}
const manifest = {version: `${files.children.slice(9, 21)}-${files.adults.slice(7, 19)}`, ...files};
fs.writeFileSync(path.join(dir, 'manifest.json'), JSON.stringify(manifest, null, 1) + '\n');
console.log('manifest', manifest);
