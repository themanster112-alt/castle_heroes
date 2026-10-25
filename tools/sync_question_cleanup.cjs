// Synchronize only the explicitly reviewed cleanup. Preview is the default.
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const {isDeepStrictEqual: equal} = require('node:util');
const project = 'castle-heroes-20261014';
const root = `projects/${project}/databases/(default)/documents`;
const auditFile = path.join(__dirname, '../data/imports/question_cleanup_2026-10-25.json');
const encode = value => value === null ? {nullValue: null} : Array.isArray(value)
  ? {arrayValue: {values: value.map(encode)}} : typeof value === 'number'
  ? {integerValue: String(value)} : {stringValue: value};
const decode = value => !value ? null : 'nullValue' in value ? null : 'integerValue' in value
  ? Number(value.integerValue) : 'arrayValue' in value ? (value.arrayValue.values || []).map(decode) : value.stringValue;

function prepare(audit, remote) {
  const writes = [];
  const counts = {deleted: 0, updated: 0, added: 0, alreadyApplied: 0};
  const candidates = [
    ...audit.removed.map(row => ({...row, before: row.record, remove: true})),
    ...audit.updated,
    ...(audit.added || []).map(row => ({...row, add: true})),
  ];
  const seen = new Set();
  for (const row of candidates) {
    if (!['children', 'adults'].includes(row.bank) || !/^\d+$/.test(row.id)) throw Error('Invalid cleanup target');
    const key = `${row.bank}_questions/${row.id}`;
    if (seen.has(key)) throw Error(`Duplicate cleanup target: ${key}`);
    seen.add(key);
    const name = `${root}/${key}`;
    const doc = remote.get(key);
    if (row.add) {
      const record = row.record;
      const allowed = ['id', 'question', 'options', 'correctOptionIndex', 'flagUrl', 'level', 'category'];
      if (record.id !== row.id || Object.keys(record).some(field => !allowed.includes(field)) ||
          typeof record.question !== 'string' || !record.question.trim() ||
          !Array.isArray(record.options) || record.options.length !== 3 ||
          record.options.some(option => typeof option !== 'string' || !option.trim()) ||
          new Set(record.options).size !== 3 || ![0, 1, 2].includes(record.correctOptionIndex) ||
          ![2, 3].includes(record.level) || typeof record.category !== 'string' ||
          record.flagUrl !== null && (typeof record.flagUrl !== 'string' || !record.flagUrl.startsWith('https://'))) {
        throw Error(`Invalid reviewed addition: ${key}`);
      }
      const fields = Object.entries(record).filter(([field]) => field !== 'id');
      if (doc) {
        if (doc.name !== name || !doc.updateTime) throw Error(`Invalid remote identity: ${key}`);
        if (fields.some(([field, value]) => !equal(decode(doc.fields[field]), value))) {
          throw Error(`Unreviewed remote addition conflict: ${key}`);
        }
        counts.alreadyApplied++;
      } else {
        writes.push({update: {name, fields: Object.fromEntries([
          ...fields.map(([field, value]) => [field, encode(value)]),
          ['questionNumber', encode(Number(row.id))],
        ])}, currentDocument: {exists: false}});
        counts.added++;
      }
      continue;
    }
    if (!doc) {
      if (row.remove) { counts.alreadyApplied++; continue; }
      // A missing revised record is not silently recreated by a cleanup.
      throw Error(`Reviewed question missing remotely: ${key}`);
    }
    if (doc.name !== name || !doc.updateTime) throw Error(`Invalid remote identity: ${key}`);
    const fields = Object.keys(row.before).filter(key => key !== 'id');
    for (const field of fields) {
      const value = decode(doc.fields[field]);
      const before = row.before[field];
      const after = row.after?.[field];
      // Legacy collections may lack category. Cleanup must not add or edit it.
      if (field === 'category' && !doc.fields[field]) continue;
      if (!equal(value, before) && (row.remove || !equal(value, after))) {
        throw Error(`Unreviewed remote content: ${key}/${field}`);
      }
    }
    const currentDocument = {updateTime: doc.updateTime};
    if (row.remove) {
      writes.push({delete: name, currentDocument});
      counts.deleted++;
      continue;
    }
    const changed = fields.filter(field => field !== 'category' && !equal(row.before[field], row.after[field]) && !equal(decode(doc.fields[field]), row.after[field]));
    if (!changed.length) { counts.alreadyApplied++; continue; }
    writes.push({update: {name, fields: Object.fromEntries(changed.map(field => [field, encode(row.after[field])]))},
      updateMask: {fieldPaths: changed}, currentDocument});
    counts.updated++;
  }
  return {writes, counts};
}

async function main() {
  const args = process.argv.slice(2);
  const auditArgs = args.filter(arg => arg.startsWith('--audit='));
  if (args.some(arg => !['--dry-run', '--write'].includes(arg) && !arg.startsWith('--audit=')) ||
      auditArgs.length > 1 || args.includes('--dry-run') && args.includes('--write')) {
    throw Error('Usage: node tools/sync_question_cleanup.cjs [--dry-run | --write] [--audit=data/imports/review.json]');
  }
  const selectedAudit = auditArgs.length ? path.resolve(__dirname, '..', auditArgs[0].slice('--audit='.length)) : auditFile;
  if (path.dirname(selectedAudit) !== path.resolve(__dirname, '../data/imports') || !selectedAudit.endsWith('.json')) {
    throw Error('Review must be a JSON file directly inside data/imports');
  }
  const audit = JSON.parse(fs.readFileSync(selectedAudit, 'utf8'));
  for (const bank of ['children', 'adults']) {
    const content = fs.readFileSync(path.join(__dirname, `../data/${bank}_questions.json`));
    if (crypto.createHash('sha256').update(content).digest('hex') !== audit.afterHashes[bank]) throw Error(`Local bank changed since cleanup: ${bank}`);
  }
  const remote = new Map();
  for (const bank of ['children', 'adults']) {
    let page;
    do {
      const query = new URLSearchParams({pageSize: '300'});
      if (page) query.set('pageToken', page);
      const response = await fetch(`https://firestore.googleapis.com/v1/${root}/${bank}_questions?${query}`, {signal: AbortSignal.timeout(30000)});
      const result = await response.json();
      if (!response.ok) throw Error(`Public bank read failed: ${response.status}`);
      for (const doc of result.documents || []) remote.set(doc.name.slice(root.length + 1), doc);
      page = result.nextPageToken;
    } while (page);
  }
  const {writes, counts} = prepare(audit, remote);
  console.log(JSON.stringify({mode: args.includes('--write') ? 'write' : 'dry-run', project, ...counts}));
  if (!args.includes('--write') || !writes.length) return;
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw Error('Firebase login required');
  const token = await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform']);
  // The reviewed cleanup fits one atomic commit, preventing partially applied banks.
  if (writes.length > 200) throw Error('Cleanup exceeds reviewed atomic batch limit');
  const response = await fetch(`https://firestore.googleapis.com/v1/${root}:commit`, {
    method: 'POST', signal: AbortSignal.timeout(30000),
    headers: {Authorization: `Bearer ${token.access_token}`, 'Content-Type': 'application/json'},
    body: JSON.stringify({writes}),
  });
  const result = await response.json();
  if (!response.ok) throw Error(`Cleanup failed: ${response.status} ${result.error?.message}`);
  console.log(`Applied ${writes.length} reviewed changes atomically; topics and unrelated documents preserved.`);
}

module.exports = {prepare, encode};
if (require.main === module) main().catch(error => {console.error(error.message); process.exitCode = 1;});
