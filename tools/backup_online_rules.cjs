// Read-only snapshot for review/rollback before a separately approved deployment.
const fs = require('node:fs');
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
(async () => {
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  async function get(resource) {
    const response = await fetch(`https://firebaserules.googleapis.com/v1/${resource}`, {signal: AbortSignal.timeout(30000), headers: {Authorization: `Bearer ${token}`}});
    const data = await response.json();
    if (!response.ok) throw new Error(`${response.status}: ${data.error?.message}`);
    return data;
  }
  const release = await get(`projects/${project}/releases/cloud.firestore`);
  const ruleset = await get(release.rulesetName);
  const directory = `.dart_tool/rules-backups/${new Date().toISOString().replaceAll(':', '-')}`;
  fs.mkdirSync(directory, {recursive: true});
  fs.writeFileSync(`${directory}/release.json`, JSON.stringify(release, null, 2));
  const file = ruleset.source.files.find(file => file.content.includes('service cloud.firestore'));
  if (!file) throw new Error('No Firestore source in release');
  fs.writeFileSync(`${directory}/firestore.rules`, file.content);
  console.log(`Saved ${release.rulesetName} to ${directory}`);
})().catch(error => {console.error(error.message); process.exitCode = 1;});
