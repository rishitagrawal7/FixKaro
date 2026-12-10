// Stand-in SMS gateway for staging. The backend's production SMS provider posts
// { to, message } with "Authorization: Bearer <SMS_API_KEY>" to POST /send.
// GET /last?to=+91XXXXXXXXXX returns the latest message for that phone; the port is bound to
// 127.0.0.1 on the server, so only someone logged in to the server (or an SSH tunnel) can read it.
import http from 'node:http';

const KEY = process.env.SMS_STUB_API_KEY ?? '';
if (KEY.length < 16) {
  console.error('SMS_STUB_API_KEY must be at least 16 characters');
  process.exit(1);
}
const last = new Map(); // phone -> { message, at }
const MAX_PHONES = 1000;

const json = (res, status, body) => {
  res.writeHead(status, { 'content-type': 'application/json' });
  res.end(JSON.stringify(body));
};

http.createServer((req, res) => {
  const url = new URL(req.url, 'http://stub');
  if (req.method === 'POST' && url.pathname === '/send') {
    if (req.headers.authorization !== `Bearer ${KEY}`) return json(res, 401, { error: 'bad key' });
    let raw = '';
    req.on('data', (c) => { raw += c; if (raw.length > 10000) req.destroy(); });
    req.on('end', () => {
      try {
        const { to, message } = JSON.parse(raw || '{}');
        if (!to || !message) return json(res, 400, { error: 'to and message required' });
        if (last.size >= MAX_PHONES) last.delete(last.keys().next().value);
        last.set(String(to), { message: String(message), at: new Date().toISOString() });
        console.log(`sms to ${String(to).slice(0, 6)}****`); // never log the code
        return json(res, 200, { success: true, id: `stub-${Date.now()}` });
      } catch {
        return json(res, 400, { error: 'bad json' });
      }
    });
    return;
  }
  if (req.method === 'GET' && url.pathname === '/last') {
    const entry = last.get(url.searchParams.get('to') ?? '');
    return entry ? json(res, 200, entry) : json(res, 404, { error: 'no message' });
  }
  if (req.method === 'GET' && url.pathname === '/health') return json(res, 200, { ok: true });
  json(res, 404, { error: 'not found' });
}).listen(8025, '0.0.0.0', () => console.log('sms stub on 8025'));
