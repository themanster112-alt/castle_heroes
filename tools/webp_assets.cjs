// Re-encodes the bundled pictures as WebP (much smaller), KEEPING their file
// names (.png/.jpg): Flutter decodes a picture by its bytes, not its name,
// so no code, no bank question and no older app changes. Transparency is
// kept. A picture is only replaced when the WebP is clearly smaller.
// Needs sharp (npm install sharp in a scratch folder; pass its node_modules
// folder). Usage: node tools/webp_assets.cjs <sharp-folder> [--write]
// Note for other tools: these files are WebP inside; System.Drawing cannot
// read them (use sharp).
const fs = require('node:fs');
const path = require('node:path');
const sharp = require(path.join(process.argv[2], 'sharp'));
const write = process.argv.includes('--write');
const root = path.join(__dirname, '../assets');
const dirs = ['characters', 'characters/cards', 'badges', 'helpers', 'frames', 'journey', 'question', 'question_photos', 'backgrounds', 'flags'];

(async () => {
  let before = 0, after = 0, changed = 0;
  for (const dir of dirs) {
    for (const name of fs.readdirSync(path.join(root, dir))) {
      if (!/\.(png|jpg)$/i.test(name)) continue;
      const file = path.join(root, dir, name);
      const input = fs.readFileSync(file);
      // Already WebP inside: leave it.
      if (input.subarray(8, 12).toString() === 'WEBP') { before += input.length; after += input.length; continue; }
      const photo = /\.jpg$/i.test(name);
      const output = await sharp(input)
        .webp(photo ? {quality: 80} : {quality: 85, alphaQuality: 90})
        .toBuffer();
      before += input.length;
      if (output.length < input.length * .9) {
        after += output.length;
        changed++;
        if (write) fs.writeFileSync(file, output);
      } else {
        after += input.length;
      }
    }
  }
  console.log(`${changed} pictures, ${(before / 1048576).toFixed(1)} MB -> ${(after / 1048576).toFixed(1)} MB${write ? '' : ' (dry run)'}`);
})();
