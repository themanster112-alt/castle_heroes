// Keep production room rules intact while exercising the candidate in a separate
// collection. Promotion requires successful live staging tests of identical source.
const fs = require('node:fs');
const path = require('node:path');
const {spawnSync} = require('node:child_process');
const project = 'castle-heroes-online-20261021';
const stateFile = '.dart_tool/privacy-release-state.json';
const candidateFile = 'firestore.online.v3.rules';
async function main() {
  const mode = process.argv[2];
  if (!['stage', 'test', 'promote', 'rollback'].includes(mode)) throw new Error('Use stage | test | promote | rollback');
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  async function request(resource, method = 'GET', body) {
    const response = await fetch(`https://firebaserules.googleapis.com/v1/${resource}`, {method, signal: AbortSignal.timeout(30000), headers: {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json'}, body: body ? JSON.stringify(body) : undefined});
    const result = await response.json();
    if (!response.ok) throw new Error(`${response.status}: ${result.error?.message}`);
    return result;
  }
  const releasePath = `projects/${project}/releases/cloud.firestore`;
  const current = await request(releasePath);
  const candidate = fs.readFileSync(candidateFile, 'utf8');
  let state;
  if (mode === 'stage') {
    if (fs.existsSync(stateFile)) {
      const previous = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
      if (previous.stagedRuleset || previous.originalRuleset !== current.rulesetName) throw new Error('Resolve the existing release state first');
    }
    const ruleset = await request(current.rulesetName);
    const original = ruleset.source.files.find(file => file.content.includes('service cloud.firestore')).content;
    const close = /\r?\n  }\r?\n}\s*$/;
    const start = candidate.indexOf('    match /rooms/{code} {');
    if (start < 0 || !close.test(candidate) || !close.test(original) || original.includes('room_security_tests')) throw new Error('Unexpected source structure');
    const roomBlock = candidate.slice(start).replace(close, '').replaceAll('/rooms/', '/room_security_tests/');
    const stagedSource = original.replace(close, () => `\n${roomBlock}\n  }\n}\n`);
    // Verify that removing only the added match restores every original byte
    // except its closing whitespace; production room permissions stay identical.
    if (!stagedSource.startsWith(original.replace(close, ''))) throw new Error('Production prefix changed');
    state = {project, originalRuleset: current.rulesetName, originalSource: original, candidate, stagedSource, testsPassed: false};
    fs.writeFileSync(stateFile, JSON.stringify(state, null, 2));
    const staged = await request(`projects/${project}/rulesets`, 'POST', {source: {files: [{name: candidateFile, content: stagedSource}]}});
    state.stagedRuleset = staged.name;
  } else {
    state = JSON.parse(fs.readFileSync(stateFile, 'utf8'));
    if (state.project !== project || state.candidate !== candidate) throw new Error('Project or candidate changed');
    if (mode !== 'rollback' && current.rulesetName !== state.stagedRuleset) throw new Error('Active release changed since staging');
    if (mode === 'test') {
      const result = spawnSync(process.execPath, ['tools/test_online_security.cjs', '--staging'], {stdio: 'inherit', timeout: 240000});
      if (result.status !== 0) throw new Error('Staging security tests failed; promotion blocked');
      state.testsPassed = true;
      state.testedAt = new Date().toISOString();
      fs.writeFileSync(stateFile, JSON.stringify(state, null, 2));
      return;
    }
    if (mode === 'promote') {
      if (!state.testsPassed) throw new Error('Staging tests must pass before promotion');
      const final = await request(`projects/${project}/rulesets`, 'POST', {source: {files: [{name: candidateFile, content: candidate}]}});
      state.promotedRuleset = final.name;
    } else if (![state.stagedRuleset, state.promotedRuleset].includes(current.rulesetName)) {
      throw new Error('Refusing to roll back an unrelated release');
    }
  }
  const rulesetName = mode === 'stage' ? state.stagedRuleset : mode === 'promote' ? state.promotedRuleset : state.originalRuleset;
  fs.writeFileSync(stateFile, JSON.stringify(state, null, 2));
  await request(releasePath, 'PATCH', {release: {name: releasePath, rulesetName}, updateMask: 'ruleset_name'});
  state.lastAction = mode;
  state.releasedAt = new Date().toISOString();
  fs.writeFileSync(stateFile, JSON.stringify(state, null, 2));
  console.log(`${mode}: ${rulesetName}`);
}
main().catch(error => {console.error(error.message); process.exitCode = 1;});
