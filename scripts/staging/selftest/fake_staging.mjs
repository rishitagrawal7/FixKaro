// Stand-in for a deployed FixKaro API + web host, to try scripts/staging/smoke.* without a server.
// Local self-test only. Plain HTTP, no real data.
//   node fake_staging.mjs --api-port 18791 --web-port 18792 [--admin-port N] [--break cors|admincors|appheaders|auth|mime|cache|ready|csp|pincode|headers]
import http from 'node:http';

const arg = (name, fallback) => { const i = process.argv.indexOf(name); return i > 0 ? process.argv[i + 1] : fallback; };
const apiPort = Number(arg('--api-port', 18791));
const webPort = Number(arg('--web-port', 18792));
const broken = arg('--break', '');
const webOrigin = `http://127.0.0.1:${webPort}`;
const adminPort = Number(arg('--admin-port', 0));
const adminOrigin = `http://127.0.0.1:${adminPort}`;
const appHeaders = broken === 'appheaders' ? 'Content-Type,Authorization' : 'Content-Type,Authorization,x-device-id,x-device-label,x-step-up-proof';

const json = (res, code, obj, extra = {}) => {
  res.writeHead(code, { 'content-type': 'application/json; charset=utf-8', 'x-content-type-options': broken === 'headers' ? 'x' : 'nosniff', ...extra });
  res.end(JSON.stringify(obj));
};

http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  const origin = req.headers.origin;
  if (req.method === 'OPTIONS') {
    const known = origin === webOrigin || (adminPort > 0 && origin === adminOrigin && broken !== 'admincors');
    const allowed = broken === 'cors' ? '*' : known ? origin : undefined;
    res.writeHead(204, allowed ? { 'access-control-allow-origin': allowed, 'access-control-allow-methods': 'GET,POST', 'access-control-allow-headers': appHeaders, 'access-control-allow-credentials': 'true' } : {});
    return res.end();
  }
  const p = url.pathname;
  if (p === '/health') return json(res, 200, { status: 'ok' });
  if (p === '/ready') return broken === 'ready' ? json(res, 503, { status: 'not_ready', database: 'error' }) : json(res, 200, { status: 'ready', database: 'connected' });
  if (p === '/api/v1/config/flags') return json(res, 200, { success: true, data: [] });
  if (p === '/api/v1/app-config/customer_app') return json(res, 200, { config: { maintenanceMode: false } });
  if (p === '/api/v1/service-areas/474001') return broken === 'pincode' ? json(res, 404, { success: false }) : json(res, 200, { success: true, data: { pincode: '474001' } });
  if (p.startsWith('/api/v1/service-areas/')) return json(res, 404, { success: false });
  if (p.startsWith('/api/v1/bookings/') || p === '/api/v1/customer/web-bookings' || p === '/api/v1/admin/customers') {
    return broken === 'auth' ? json(res, 200, { success: true, data: [] }) : json(res, 401, { success: false, error: { code: 'UNAUTHORIZED' } });
  }
  return json(res, 404, { success: false });
}).listen(apiPort, '127.0.0.1');

const csp = broken === 'csp' ? "default-src 'self'" : "default-src 'self'; script-src 'self' 'unsafe-inline' 'wasm-unsafe-eval'; frame-ancestors 'none'";
const base = { 'x-content-type-options': 'nosniff', 'x-frame-options': 'DENY', 'referrer-policy': 'strict-origin-when-cross-origin', 'content-security-policy': csp };
const html = '<!doctype html><html><body><script>_flutter.loader.load();</script></body></html>';

const web = (req, res) => {
  const p = new URL(req.url, 'http://x').pathname;
  const send = (type, cache, body) => { res.writeHead(200, { ...base, 'content-type': type, 'cache-control': cache }); res.end(body); };
  const wasm = broken === 'mime' ? 'application/octet-stream' : 'application/wasm';
  if (p === '/flutter_bootstrap.js') return send('text/javascript; charset=utf-8', 'no-cache', '_flutter.buildConfig = {"useLocalCanvasKit":true};');
  if (p === '/version.json') return send('application/json', 'no-cache', '{}');
  if (p === '/main.dart.wasm' || p === '/canvaskit/skwasm.wasm') return send(wasm, 'public, max-age=3600', '\0asm');
  if (p === '/main.dart.mjs') return send('text/javascript; charset=utf-8', 'public, max-age=3600', '//');
  return send('text/html; charset=utf-8', broken === 'cache' ? 'public, max-age=3600' : 'no-cache', html);
};
http.createServer(web).listen(webPort, '127.0.0.1');
if (adminPort > 0) http.createServer(web).listen(adminPort, '127.0.0.1');

console.log(`fake staging: api http://127.0.0.1:${apiPort}  web ${webOrigin}  break=${broken || 'none'}`);
