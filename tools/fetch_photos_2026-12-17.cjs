// Finds one free-licence Commons photo for each topic (the lead image of its
// English Wikipedia article), checks the licence, and downloads an 800 px
// JPEG into a work folder (not into the game yet).
// usage: node tools/fetch_photos_2026-12-17.cjs <list.json> <outDir>
const fs = require('node:fs');
const path = require('node:path');
const { execFileSync } = require('node:child_process');

const [listFile, outDir] = process.argv.slice(2);
const topics = JSON.parse(fs.readFileSync(listFile, 'utf8')); // [[slug, enTitle]]
fs.mkdirSync(outDir, { recursive: true });
const UA = 'photo-check/1.0 (educational game assets)';
const api = async (host, params) => {
  const url = `https://${host}/w/api.php?format=json&origin=*&` + new URLSearchParams(params);
  for (let i = 0; i < 5; i++) {
    const r = await fetch(url, { headers: { 'User-Agent': UA } });
    if (r.ok) return r.json();
    await new Promise((x) => setTimeout(x, (r.status === 429 ? 30000 : 1500) * (i + 1)));
  }
  throw new Error('api failed');
};
const okLicense = (m) => {
  const name = (m.LicenseShortName?.value || '').toLowerCase();
  const nc = /nc|nd\b|fair|gfdl/.test(name);
  const free = /cc0|public domain|pd|cc by|cc-by|cc by-sa/.test(name);
  return free && !nc;
};
const strip = (s) => String(s || '').replace(/<[^>]+>/g, '').replace(/\s+/g, ' ').trim();

(async () => {
  const result = [];
  for (let i = 0; i < topics.length; i += 40) {
    const chunk = topics.slice(i, i + 40);
    const pages = await api('en.wikipedia.org', {
      action: 'query', prop: 'pageimages', piprop: 'name', redirects: 1,
      titles: chunk.map((t) => t[1]).join('|'),
    });
    const map = {};
    for (const p of Object.values(pages.query.pages)) map[p.title] = p.pageimage;
    const redirect = {};
    for (const r of pages.query.redirects || []) redirect[r.from] = r.to;
    const norm = {};
    for (const n of pages.query.normalized || []) norm[n.from] = n.to;
    for (const [slug, title] of chunk) {
      const t1 = norm[title] || title;
      const t2 = redirect[t1] || t1;
      const file = map[t2];
      if (!file) { result.push({ slug, title, error: 'no lead image' }); continue; }
      const info = await api('commons.wikimedia.org', {
        action: 'query', prop: 'imageinfo', titles: 'File:' + file,
        iiprop: 'url|mime|size|extmetadata', iiurlwidth: 800,
      });
      const page = Object.values(info.query.pages)[0];
      const ii = page.imageinfo?.[0];
      if (!ii) { result.push({ slug, title, file, error: 'not on commons' }); continue; }
      const m = ii.extmetadata || {};
      const license = m.LicenseShortName?.value || '?';
      const row = {
        slug, title, file, license,
        author: strip(m.Artist?.value).slice(0, 80),
        page: ii.descriptionurl, mime: ii.mime, w: ii.width, h: ii.height,
      };
      if (ii.mime !== 'image/jpeg') row.error = 'not jpeg: ' + ii.mime;
      else if (!okLicense(m)) row.error = 'licence: ' + license;
      else if (ii.width < 600) row.error = 'small';
      else {
        const dest = path.join(outDir, slug + '.jpg');
        execFileSync('curl', ['-sL', '-m', '60', '-A', UA, '-o', dest, ii.thumburl]);
        row.size = fs.statSync(dest).size;
        if (row.size < 8000) row.error = 'download failed';
      }
      result.push(row);
      await new Promise((x) => setTimeout(x, 1200));
    }
  }
  fs.writeFileSync(path.join(outDir, 'result.json'), JSON.stringify(result, null, 1));
  const good = result.filter((r) => !r.error);
  console.log(`${good.length} ok, ${result.length - good.length} failed`);
  result.filter((r) => r.error).forEach((r) => console.log('  ✗', r.slug, r.error));
})();
