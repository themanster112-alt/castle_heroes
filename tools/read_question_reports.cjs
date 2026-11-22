// Read-only: lists the "في خطأ بالسؤال؟" reports players sent (question
// number, how many reports, the start of its text), most reported first.
// Usage: node tools/read_question_reports.cjs
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
(async () => {
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  const counts = new Map();
  let page;
  do {
    const url = new URL(`https://firestore.googleapis.com/v1/projects/${project}/databases/(default)/documents/question_reports`);
    url.searchParams.set('pageSize', '300');
    if (page) url.searchParams.set('pageToken', page);
    const response = await fetch(url, {signal: AbortSignal.timeout(30000), headers: {Authorization: `Bearer ${token}`}});
    const data = await response.json();
    if (!response.ok) throw new Error(`${response.status} ${data.error?.status}`);
    for (const doc of data.documents || []) {
      const id = doc.fields.id?.stringValue ?? '?';
      const text = doc.fields.text?.stringValue ?? '';
      const entry = counts.get(id) || {count: 0, text};
      entry.count++;
      counts.set(id, entry);
    }
    page = data.nextPageToken;
  } while (page);
  const rows = [...counts].sort((a, b) => b[1].count - a[1].count);
  if (!rows.length) console.log('No reports.');
  for (const [id, {count, text}] of rows) console.log(`${count}× #${id}: ${text}`);
})().catch(error => {console.error(error.message); process.exitCode = 1;});
