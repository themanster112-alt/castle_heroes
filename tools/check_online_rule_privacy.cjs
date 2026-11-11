// Tests inline source with fully mocked lookups. Does not create/release rules.
const fs = require('node:fs');
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
(async () => {
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  const cases = [
    ['playing', 'host', 'ALLOW'], ['playing', 'guest', 'ALLOW'], ['playing', 'outsider', 'DENY'],
    ['closed', 'host', 'ALLOW'], ['closed', 'outsider', 'DENY'], ['finished', 'outsider', 'DENY'],
  ];
  const body = {source: {files: [{name: 'firestore.online.v3.rules', content: fs.readFileSync('firestore.online.v3.rules', 'utf8')}]}, testSuite: {testCases: cases.map(([status, uid, expectation]) => ({
    expectation,
    request: {method: 'get', path: '/databases/(default)/documents/rooms/12345', auth: {uid}},
    resource: {data: {status, players: [{uid: 'host'}, {uid: 'guest'}]}},
    functionMocks: [{function: 'exists', args: [{anyValue: {}}], result: {value: true}}],
  }))}};
  const additional = [
    ['unauthenticated read', {expectation: 'DENY', request: {method: 'get', path: '/databases/(default)/documents/rooms/12345', auth: null}}],
    ['room listing', {expectation: 'DENY', request: {method: 'list', path: '/databases/(default)/documents/rooms', auth: {uid: 'outsider'}}}],
    ['public lobby listing', {expectation: 'ALLOW', request: {method: 'list', path: '/databases/(default)/documents/rooms/12345', auth: {uid: 'outsider'}, query: {limit: 30}}, resource: {data: {visibility: 'public', status: 'waiting', players: [{uid: 'host'}]}}}],
    ['private room listing', {expectation: 'DENY', request: {method: 'list', path: '/databases/(default)/documents/rooms/12345', auth: {uid: 'outsider'}, query: {limit: 30}}, resource: {data: {visibility: 'private', status: 'waiting', players: [{uid: 'host'}]}}}],
    ['started public room listing', {expectation: 'DENY', request: {method: 'list', path: '/databases/(default)/documents/rooms/12345', auth: {uid: 'outsider'}, query: {limit: 30}}, resource: {data: {visibility: 'public', status: 'playing', players: [{uid: 'host'}]}}}],
    ['oversized lobby listing', {expectation: 'DENY', request: {method: 'list', path: '/databases/(default)/documents/rooms/12345', auth: {uid: 'outsider'}, query: {limit: 500}}, resource: {data: {visibility: 'public', status: 'waiting', players: [{uid: 'host'}]}}}],
    ['unused code lookup', {expectation: 'ALLOW', request: {method: 'get', path: '/databases/(default)/documents/rooms/12345', auth: {uid: 'host'}}, functionMocks: [{function: 'exists', args: [{anyValue: {}}], result: {value: false}}]}],
  ];
  for (const [label, test] of additional) {
    cases.push([label, test.expectation]);
    body.testSuite.testCases.push(test);
  }
  const response = await fetch(`https://firebaserules.googleapis.com/v1/projects/${project}:test`, {method: 'POST', signal: AbortSignal.timeout(30000), headers: {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json'}, body: JSON.stringify(body)});
  const data = await response.json();
  if (!response.ok) throw new Error(`${response.status}: ${data.error?.message}`);
  fs.writeFileSync('.dart_tool/privacy-rule-check.json', JSON.stringify(data, null, 2));
  if (data.issues?.some(issue => issue.severity === 'ERROR')) throw new Error(JSON.stringify(data.issues));
  for (const [index, result] of (data.testResults || []).entries()) {
    if (result.state !== 'SUCCESS') throw new Error(`Case ${cases[index]}: ${JSON.stringify(result)}`);
    console.log(`PASS ${cases[index].join(' / ')}`);
  }
  if (data.testResults?.length !== cases.length) throw new Error('Missing test results');
})().catch(error => {console.error(error.message); process.exitCode = 1;});
