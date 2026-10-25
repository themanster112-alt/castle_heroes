// Read-only: report operational prerequisites without exposing account details.
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
(async () => {
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  for (const [label, url] of [
    ['billing', `https://cloudbilling.googleapis.com/v1/projects/${project}/billingInfo`],
    ['monitoring', `https://serviceusage.googleapis.com/v1/projects/${project}/services/monitoring.googleapis.com`],
    ['scheduler', `https://serviceusage.googleapis.com/v1/projects/${project}/services/cloudscheduler.googleapis.com`],
  ]) {
    const response = await fetch(url, {signal: AbortSignal.timeout(30000), headers: {Authorization: `Bearer ${token}`}});
    const data = await response.json();
    console.log(`${label}: ${response.ok ? JSON.stringify(label === 'billing' ? {billingEnabled: data.billingEnabled} : {state: data.state}) : `${response.status} ${data.error?.status}`}`);
  }
})().catch(error => {console.error(error.message); process.exitCode = 1;});
