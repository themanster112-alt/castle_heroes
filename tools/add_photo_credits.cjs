// Appends the credits of newly merged question photos to lib/image_credits.dart
// and docs/IMAGE_CREDITS.md (skips files already listed).
// usage: node tools/add_photo_credits.cjs data/imports/photos_<date>_credits.json
const fs = require('node:fs');
const credits = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const readLf = (p) => { const s = fs.readFileSync(p, 'utf8'); return [s.replace(/\r\n/g, '\n'), s.includes('\r\n')]; };
const write = (p, s, crlf) => fs.writeFileSync(p, crlf ? s.replace(/\n/g, '\r\n') : s);
const dart = (s) => JSON.stringify(s).replace(/\$/g, '\\$');
let [code, c1] = readLf('lib/image_credits.dart');
let [md, c2] = readLf('docs/IMAGE_CREDITS.md');
let added = 0;
for (const [slug, c] of Object.entries(credits)) {
  if (code.includes(`'${slug}',`)) continue;
  code = code.replace(/\];\s*$/, `  (\n    '${slug}',\n    ${dart(c.author)},\n    ${dart(c.license)},\n    ${dart(c.source)},\n  ),\n];\n`);
  md = md.replace(/\n*$/, '\n') + `| ${slug}.jpg | ${c.author} | ${c.license} | [Commons](${c.source.replace(/\(/g, '%28').replace(/\)/g, '%29')}) |\n`;
  added++;
}
write('lib/image_credits.dart', code, c1);
write('docs/IMAGE_CREDITS.md', md, c2);
console.log('credits added:', added);
