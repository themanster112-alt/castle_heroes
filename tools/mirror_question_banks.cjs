// Makes the public question banks (castle-heroes-20261014) match the local,
// owner-approved banks in data/: changed fields are rewritten, new questions
// created, removed ones deleted. Every write is guarded by the document's
// updateTime (or exists:false), so a concurrent edit aborts that batch.
// Usage: node tools/mirror_question_banks.cjs [--write]
const fs = require('node:fs');
const path = require('node:path');
const {isDeepStrictEqual: equal} = require('node:util');
const project = 'castle-heroes-20261014';
const root = `projects/${project}/databases/(default)/documents`;
const fields = ['question', 'options', 'correctOptionIndex', 'flagUrl', 'level', 'category', 'explanation'];
const encode = value => value === null ? {nullValue: null} : Array.isArray(value)
  ? {arrayValue: {values: value.map(encode)}} : typeof value === 'number'
  ? {integerValue: String(value)} : {stringValue: value};
const decode = value => !value ? undefined : 'nullValue' in value ? null : 'integerValue' in value
  ? Number(value.integerValue) : 'arrayValue' in value ? (value.arrayValue.values || []).map(decode) : value.stringValue;

function plan(collection, local, remote) {
  const writes = [], counts = {added: 0, updated: 0, deleted: 0, same: 0}, changedFields = {};
  const ids = new Set();
  for (const row of local) {
    if (!/^\d+$/.test(row.id) || ids.has(row.id)) throw Error(`Bad or duplicate id: ${collection}/${row.id}`);
    ids.add(row.id);
    if (![1, 2, 3].includes(row.level) || row.options?.length !== 3) throw Error(`Invalid row: ${collection}/${row.id}`);
    const name = `${root}/${collection}/${row.id}`;
    const doc = remote.get(row.id);
    const want = Object.fromEntries(fields.filter(f => row[f] !== undefined).map(f => [f, row[f]]));
    if (!doc) {
      writes.push({update: {name, fields: Object.fromEntries(Object.entries({...want, questionNumber: Number(row.id)})
        .map(([k, v]) => [k, encode(v)]))}, currentDocument: {exists: false}});
      counts.added++;
      continue;
    }
    const changed = fields.filter(f => !equal(decode(doc.fields[f]), want[f] ?? (f === 'flagUrl' ? null : undefined)));
    if (!changed.length) { counts.same++; continue; }
    for (const f of changed) changedFields[f] = (changedFields[f] || 0) + 1;
    const present = changed.filter(f => want[f] !== undefined || f === 'flagUrl');
    writes.push({update: {name, fields: Object.fromEntries(present.map(f => [f, encode(want[f] ?? null)]))},
      updateMask: {fieldPaths: changed}, currentDocument: {updateTime: doc.updateTime}});
    counts.updated++;
  }
  for (const [id, doc] of remote) {
    if (ids.has(id)) continue;
    writes.push({delete: `${root}/${collection}/${id}`, currentDocument: {updateTime: doc.updateTime}});
    counts.deleted++;
  }
  return {writes, counts, changedFields};
}

async function readRemote(collection) {
  const remote = new Map();
  let page;
  do {
    const query = new URLSearchParams({pageSize: '300'});
    if (page) query.set('pageToken', page);
    const response = await fetch(`https://firestore.googleapis.com/v1/${root}/${collection}?${query}`, {signal: AbortSignal.timeout(30000)});
    const result = await response.json();
    if (!response.ok) throw Error(`Public bank read failed: ${response.status}`);
    for (const doc of result.documents || []) remote.set(doc.name.split('/').pop(), doc);
    page = result.nextPageToken;
  } while (page);
  return remote;
}

async function main() {
  const write = process.argv.includes('--write');
  const all = [];
  for (const collection of ['children_questions', 'adults_questions']) {
    const local = JSON.parse(fs.readFileSync(path.join(__dirname, `../data/${collection}.json`), 'utf8'));
    const remote = await readRemote(collection);
    const {writes, counts, changedFields} = plan(collection, local, remote);
    console.log(JSON.stringify({collection, local: local.length, remote: remote.size, ...counts, changedFields}));
    all.push(...writes);
  }
  if (!write) { console.log(`Dry run: ${all.length} writes, no remote changes.`); return; }
  if (!all.length) { console.log('Already synchronized.'); return; }
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw Error('Firebase login required');
  const token = await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform']);
  for (let i = 0; i < all.length; i += 400) {
    const response = await fetch(`https://firestore.googleapis.com/v1/${root}:commit`, {
      method: 'POST', signal: AbortSignal.timeout(60000),
      headers: {Authorization: `Bearer ${token.access_token}`, 'Content-Type': 'application/json'},
      body: JSON.stringify({writes: all.slice(i, i + 400)}),
    });
    const result = await response.json();
    if (!response.ok) throw Error(`Mirror failed: ${response.status} ${result.error?.message}`);
  }
  console.log(`Mirrored ${all.length} changes; remote banks now match data/.`);
}

module.exports = {plan};
if (require.main === module) main().catch(error => { console.error(error.message); process.exitCode = 1; });
