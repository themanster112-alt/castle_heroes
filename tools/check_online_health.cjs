// Public availability check only: no player data, login, or remote writes.
const fs = require('node:fs');
const path = require('node:path');
const origin = 'https://castle-heroes-online-20261021.web.app';
const output = path.join(__dirname, '../.dart_tool/maintenance/health.json');
async function main() {
  const checks = [];
  for (const pathname of ['/', '/flutter_bootstrap.js', '/main.dart.js', '/assets/data/children_questions.json', '/assets/data/adults_questions.json']) {
    const start = performance.now();
    const response = await fetch(`${origin}${pathname}`, {signal: AbortSignal.timeout(30000), headers: {'Cache-Control': 'no-cache'}});
    if (!response.ok) throw new Error(`${pathname}: HTTP ${response.status}`);
    // Read small documents to verify that SPA fallback didn't conceal a missing asset.
    if (pathname.endsWith('.json')) {
      const rows = await response.json();
      if (!Array.isArray(rows) || !rows.length || rows.some(row => typeof row.question !== 'string')) throw new Error(`${pathname}: invalid question bank`);
    } else if (pathname === '/') {
      if (!(await response.text()).includes('flutter_bootstrap.js')) throw new Error('Missing Flutter entry point');
    } else {
      if (!(response.headers.get('content-type') || '').includes('javascript')) throw new Error(`${pathname}: unexpected content type`);
      await response.body.cancel();
    }
    checks.push({path: pathname, status: response.status, milliseconds: Math.round(performance.now() - start)});
  }
  return checks;
}
main().then(checks => {
  fs.mkdirSync(path.dirname(output), {recursive: true});
  fs.writeFileSync(output, JSON.stringify({ok: true, checkedAt: new Date().toISOString(), checks}, null, 2));
  console.log(`PASS: ${checks.length} hosted resources available.`);
}).catch(error => {
  fs.mkdirSync(path.dirname(output), {recursive: true});
  fs.writeFileSync(output, JSON.stringify({ok: false, checkedAt: new Date().toISOString(), error: error.message}, null, 2));
  console.error(error.message); process.exitCode = 1;
});
