// Idempotent availability monitoring on the existing Google Cloud project.
// No billing account is linked and no synthetic outage/test email is sent.
const fs = require('node:fs');
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
const email = 'themanster112@gmail.com';
const host = 'castleheroes.web.app';
const displayName = 'Castle Heros public website';
async function main() {
  const apply = process.argv.includes('--apply');
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  async function request(url, method = 'GET', body) {
    const response = await fetch(url, {method, signal: AbortSignal.timeout(30000), headers: {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json'}, body: body ? JSON.stringify(body) : undefined});
    const result = await response.json();
    if (!response.ok) throw new Error(`${response.status}: ${result.error?.message}`);
    return result;
  }
  const billing = await request(`https://cloudbilling.googleapis.com/v1/projects/${project}/billingInfo`);
  if (billing.billingEnabled) throw new Error('Billing changed: review costs before running this configuration');
  const base = `https://monitoring.googleapis.com/v3/projects/${project}`;
  const checks = await request(`${base}/uptimeCheckConfigs?pageSize=100`);
  let check = checks.uptimeCheckConfigs?.find(check => check.displayName === displayName && check.monitoredResource?.labels?.host === host);
  const channels = await request(`${base}/notificationChannels?pageSize=100`);
  let channel = channels.notificationChannels?.find(channel => channel.type === 'email' && channel.labels?.email_address === email);
  const policies = await request(`${base}/alertPolicies?pageSize=100`);
  let policy = policies.alertPolicies?.find(policy => policy.displayName === `${displayName} unavailable`);
  if (!apply) {
    console.log(JSON.stringify({email, host, period: '900s', billingEnabled: false, existing: {check: !!check, channel: !!channel, policy: !!policy}}, null, 2));
    return;
  }
  check ??= await request(`${base}/uptimeCheckConfigs`, 'POST', {
    displayName, monitoredResource: {type: 'uptime_url', labels: {project_id: project, host}},
    httpCheck: {path: '/', port: 443, useSsl: true, validateSsl: true, requestMethod: 'GET'},
    timeout: '10s', period: '900s', selectedRegions: ['USA', 'EUROPE', 'ASIA_PACIFIC'],
    contentMatchers: [{content: 'flutter_bootstrap.js', matcher: 'CONTAINS_STRING'}],
  });
  channel ??= await request(`${base}/notificationChannels`, 'POST', {
    type: 'email', displayName: 'Castle Heros owner alerts', labels: {email_address: email}, enabled: true,
  });
  const checkId = check.name.split('/').at(-1);
  policy ??= await request(`${base}/alertPolicies`, 'POST', {
    displayName: `${displayName} unavailable`, combiner: 'OR', enabled: true,
    documentation: {mimeType: 'text/markdown', content: `Castle Heros public website is failing in at least two checkers. Check https://${host}/ and Firebase Hosting. This checks page availability, not gameplay or player errors.`},
    conditions: [{displayName: 'At least two regional checkers report failure', conditionThreshold: {
      filter: `metric.type="monitoring.googleapis.com/uptime_check/check_passed" AND metric.label.check_id="${checkId}" AND resource.type="uptime_url"`,
      duration: '60s', comparison: 'COMPARISON_GT', thresholdValue: 1,
      aggregations: [{alignmentPeriod: '1200s', perSeriesAligner: 'ALIGN_NEXT_OLDER', crossSeriesReducer: 'REDUCE_COUNT_FALSE', groupByFields: ['resource.label.host']}],
      trigger: {count: 1},
    }}], notificationChannels: [channel.name], alertStrategy: {autoClose: '3600s'},
  });
  const evidence = {configuredAt: new Date().toISOString(), email, check: check.name, channel: channel.name, verificationStatus: channel.verificationStatus, policy: policy.name, billingEnabled: false};
  fs.writeFileSync('.dart_tool/online-monitoring.json', JSON.stringify(evidence, null, 2));
  console.log(JSON.stringify(evidence, null, 2));
}
main().catch(error => {console.error(error.message); process.exitCode = 1;});
