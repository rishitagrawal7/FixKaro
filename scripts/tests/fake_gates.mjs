// Fake API for the launch-gate tests (127.0.0.1 only). `--break <name>` makes exactly one gate wrong.
// Any method other than GET/OPTIONS is printed as WRITE, so a test can prove the checks only read.
import http from 'node:http';
import fs from 'node:fs';

const arg = (n) => process.argv[process.argv.indexOf(n) + 1];
const bad = arg('--break');
const log = arg('--log');
const need = 'authorization,content-type,x-device-id,x-device-label,x-step-up-proof,x-request-id';

http.createServer((req, res) => {
  fs.appendFileSync(log, `${req.method} ${req.url}\n`);
  const send = (code, body, headers = {}) => { res.writeHead(code, { 'content-type': 'application/json', ...headers }); res.end(body ? JSON.stringify(body) : ''); };
  const url = new URL(req.url, 'http://x');
  if (req.method === 'OPTIONS') {
    return send(204, null, {
      'access-control-allow-origin': bad === 'origin' ? 'https://other.example' : req.headers.origin,
      'access-control-allow-headers': bad === 'headers' ? 'authorization,content-type' : need,
    });
  }
  if (req.method !== 'GET') return send(405, {});
  if (url.pathname.startsWith('/api/v1/app-config/')) {
    const force = bad === 'force' || bad === 'httplink' || bad === 'goodlink';
    const storeUrl = bad === 'goodlink' ? 'https://play.google.com/x' : bad === 'httplink' ? 'http://x.example/a' : '';
    return send(200, { data: bad === 'noconfig' ? {} : { config: { forceUpdate: force, storeUrl } } });
  }
  if (url.pathname === '/api/v1/config/flags') {
    return send(200, { data: bad === 'noflag' ? [] : [{ key: 'login_truecaller_enabled', enabled: bad === 'truecaller' }] });
  }
  if (req.headers.authorization !== 'Bearer faketoken123') return send(401, { error: { code: 'UNAUTHORIZED' } });
  if (url.pathname === '/api/v1/admin/governance/totp/status') {
    if (bad === 'redirect') return send(302, null, { location: '/elsewhere' });
    return send(200, { data: { isEnabled: bad !== 'totp' } });
  }
  if (url.pathname === '/api/v1/admin/staff') {
    const page = Number(url.searchParams.get('page'));
    const admin = { role: 'SUPER_ADMIN', roles: ['SUPER_ADMIN'], isActive: true };
    const second = bad === 'staff' ? { role: 'ADMIN', roles: ['ADMIN', 'OPS'], isActive: true }
      : bad === 'customrole' ? { role: 'DISPATCHER', roles: ['DISPATCHER'], isActive: true }
      : { role: 'STAFF', roles: [], isActive: false }; // a disabled account is fine
    const data = bad === 'empty' ? [] : page === 1 ? [admin] : [second];
    return send(200, { data, meta: bad === 'nopages' ? {} : { totalPages: 2 } });
  }
  send(404, { error: { code: 'NOT_FOUND' } });
}).listen(Number(arg('--port')), '127.0.0.1');
