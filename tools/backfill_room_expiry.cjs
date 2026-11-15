// Gives rooms made before app 1.0.14 an "expireAt" (createdAt + 15 days), so
// the Firestore TTL policy deletes them too. Preview by default; --apply writes.
// Only the expireAt field is written, with an update-time precondition.
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
const root = `projects/${project}/databases/(default)/documents`;
const lifetime = 15 * 24 * 60 * 60 * 1000;

async function main() {
  const apply = process.argv.includes('--apply');
  if (process.argv.slice(2).some(arg => !['--apply', '--dry-run'].includes(arg))) {
    throw new Error('Usage: node tools/backfill_room_expiry.cjs [--dry-run | --apply]');
  }
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  async function request(url, body) {
    const response = await fetch(url, {
      signal: AbortSignal.timeout(30000),
      method: body ? 'POST' : 'GET',
      headers: {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json'},
      body: body ? JSON.stringify(body) : undefined,
    });
    const data = await response.json();
    if (!response.ok) throw new Error(`${response.status}: ${data.error?.message}`);
    return data;
  }
  let page;
  let count = 0;
  let skipped = 0;
  do {
    const query = new URLSearchParams({pageSize: '100'});
    if (page) query.set('pageToken', page);
    const data = await request(`https://firestore.googleapis.com/v1/${root}/rooms?${query}`);
    for (const doc of data.documents ?? []) {
      const fields = doc.fields ?? {};
      if (fields.expireAt) continue;
      const created = Date.parse(fields.createdAt?.timestampValue ?? doc.createTime);
      if (!Number.isFinite(created)) { skipped++; continue; }
      if (apply) {
        await request(`https://firestore.googleapis.com/v1/${root}:commit`, {
          writes: [{
            update: {name: doc.name, fields: {expireAt: {timestampValue: new Date(created + lifetime).toISOString()}}},
            updateMask: {fieldPaths: ['expireAt']},
            currentDocument: {updateTime: doc.updateTime},
          }],
        });
      }
      count++;
    }
    page = data.nextPageToken;
  } while (page);
  console.log(`${apply ? 'Set' : 'Would set'} expireAt on ${count} rooms (${skipped} without a creation time) in ${project}.`);
}

if (require.main === module) main().catch(error => {console.error(error.message); process.exitCode = 1;});
