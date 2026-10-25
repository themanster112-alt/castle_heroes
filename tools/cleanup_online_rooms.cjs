// Preview by default. --apply deletes only expired rooms after a 24-hour grace
// period, using update-time preconditions so a changed room is never removed.
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
const root = `projects/${project}/databases/(default)/documents`;
const day = 24 * 60 * 60 * 1000;

function eligible(doc, now) {
  const prefix = `${root}/rooms/`;
  if (!doc.name?.startsWith(prefix) || !/^[0-9]{5}$/.test(doc.name.slice(prefix.length))) return false;
  if (!Number.isFinite(Date.parse(doc.updateTime))) return false;
  const fields = doc.fields ?? {};
  if (!['waiting', 'playing', 'finished', 'closed'].includes(fields.status?.stringValue)) return false;
  const created = Date.parse(fields.createdAt?.timestampValue);
  const started = fields.startedAt?.timestampValue;
  const expires = started == null ? created + 30 * 60 * 1000 : Date.parse(started) + 3 * 60 * 60 * 1000;
  const updated = Date.parse(fields.updatedAt?.timestampValue);
  return Number.isFinite(created) && Number.isFinite(expires) && Number.isFinite(updated) &&
    now >= Math.max(expires, updated, Date.parse(doc.updateTime)) + day;
}

async function main() {
  const apply = process.argv.includes('--apply');
  if (process.argv.slice(2).some(arg => !['--apply', '--dry-run'].includes(arg))) {
    throw new Error('Usage: node tools/cleanup_online_rooms.cjs [--dry-run | --apply]');
  }
  if (apply && process.argv.includes('--dry-run')) throw new Error('Choose one mode');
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
  const now = Date.now();
  let page;
  let count = 0;
  do {
    const query = new URLSearchParams({pageSize: '100'});
    if (page) query.set('pageToken', page);
    const data = await request(`https://firestore.googleapis.com/v1/${root}/rooms?${query}`);
    for (const doc of data.documents ?? []) {
      if (!eligible(doc, now)) continue;
      if (apply) {
        await request(`https://firestore.googleapis.com/v1/${root}:commit`, {
          writes: [{delete: doc.name, currentDocument: {updateTime: doc.updateTime}}],
        });
      }
      count++;
    }
    page = data.nextPageToken;
  } while (page);
  console.log(`${apply ? 'Deleted' : 'Would delete'} ${count} expired rooms in ${project}.`);
}

module.exports = {eligible};
if (require.main === module) main().catch(error => {console.error(error.message); process.exitCode = 1;});
