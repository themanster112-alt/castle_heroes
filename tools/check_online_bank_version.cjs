// Read-only: computes the online version of the PUBLIC question banks the way
// the app does after loading them from the internet (OnlineService.versionOf),
// and compares it with the local data/ (what publish_online_catalog.cjs
// published). They must match, or apps fall back to their bundled banks.
// Usage: node tools/check_online_bank_version.cjs
const fs = require('node:fs');
const path = require('node:path');
const project = 'castle-heroes-20261014';
const root = `projects/${project}/databases/(default)/documents`;
const decode = value => !value ? undefined : 'nullValue' in value ? null : 'integerValue' in value
  ? Number(value.integerValue) : 'arrayValue' in value ? (value.arrayValue.values || []).map(decode) : value.stringValue;

function version(banks) {
  let hash = 0x811c9dc5;
  for (const bank of banks) {
    const sorted = [...bank].sort((a, b) => Number(a.questionNumber ?? a.id) - Number(b.questionNumber ?? b.id));
    for (const q of sorted) {
      const line = [String(q.id), q.question, q.options.join('\u0002'), q.correctOptionIndex, q.level ?? 0, q.flagUrl ?? '', q.explanation ?? ''].join('\u0001') + '\n';
      for (const byte of Buffer.from(line)) hash = (hash * 31 + byte) % 2147483647;
    }
  }
  return `5-${hash.toString(16)}`;
}

async function remote(collection) {
  const rows = [];
  let page;
  do {
    const query = new URLSearchParams({pageSize: '300'});
    if (page) query.set('pageToken', page);
    const response = await fetch(`https://firestore.googleapis.com/v1/${root}/${collection}?${query}`, {signal: AbortSignal.timeout(30000)});
    const result = await response.json();
    if (!response.ok) throw Error(`Public bank read failed: ${response.status}`);
    for (const doc of result.documents || []) {
      rows.push({id: doc.name.split('/').pop(), ...Object.fromEntries(Object.entries(doc.fields).map(([k, v]) => [k, decode(v)]))});
    }
    page = result.nextPageToken;
  } while (page);
  return rows;
}

(async () => {
  const names = ['children_questions', 'adults_questions'];
  const local = version(names.map(name => JSON.parse(fs.readFileSync(path.join(__dirname, `../data/${name}.json`), 'utf8'))));
  const online = version(await Promise.all(names.map(remote)));
  console.log(`local data: ${local}\npublic banks: ${online}`);
  if (local !== online) { console.error('MISMATCH: mirror the banks and publish the catalog.'); process.exitCode = 1; }
  else console.log('Match.');
})().catch(error => { console.error(error.message); process.exitCode = 1; });
