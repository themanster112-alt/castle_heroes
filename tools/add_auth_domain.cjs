// Adds a domain to Firebase Auth's authorized domains (Google sign-in on the
// web works only there). Usage: node tools/add_auth_domain.cjs castleheroes.web.app
const path = require('node:path');
const project = 'castle-heroes-online-20261021';
async function main() {
  const domain = process.argv[2];
  if (!domain || !/^[a-z0-9.-]+$/.test(domain)) throw new Error('Usage: node tools/add_auth_domain.cjs <domain>');
  const auth = require(path.join(process.env.APPDATA, 'npm/node_modules/firebase-tools/lib/auth.js'));
  const account = auth.getGlobalDefaultAccount();
  if (!account) throw new Error('Run firebase login first');
  const token = (await auth.getAccessToken(account.tokens.refresh_token, ['https://www.googleapis.com/auth/cloud-platform'])).access_token;
  const url = `https://identitytoolkit.googleapis.com/admin/v2/projects/${project}/config`;
  const headers = {Authorization: `Bearer ${token}`, 'Content-Type': 'application/json', 'x-goog-user-project': project};
  const config = await (await fetch(url, {headers})).json();
  if (config.error) throw new Error(config.error.message);
  const domains = config.authorizedDomains ?? [];
  if (domains.includes(domain)) return console.log(`${domain} is already authorized: ${domains.join(', ')}`);
  const response = await fetch(`${url}?updateMask=authorizedDomains`, {
    method: 'PATCH', headers, body: JSON.stringify({authorizedDomains: [...domains, domain]}),
  });
  const data = await response.json();
  if (!response.ok) throw new Error(data.error?.message);
  console.log(`Authorized domains: ${data.authorizedDomains.join(', ')}`);
}
main().catch(error => {console.error(error.message); process.exitCode = 1;});
