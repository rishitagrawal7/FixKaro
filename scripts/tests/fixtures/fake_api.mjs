import http from 'node:http';
const TOKEN = 'tok-test-zzSECRETzz';
const flags = { new_bookings_enabled: true, maintenance_mode: false, emergency_disable_bookings: false, emergency_disable_payments: false, emergency_disable_coupons: false, online_payments_enabled: false, admin_module_x: false, login_truecaller_enabled: false };
const pilot404 = process.argv.includes('--no-pilot');
// --fault empty-flags | empty-triggers | drop-after-patch | ready-body | waiting | waiting-new | waiting-unknown | no-board-list
// Dispatch data: FK-OLD waits 40 min (on page 2 of the bookings list), FK-NEW 2 min, FK-P2 (page 2) 5 min; names/phones must never be printed
const ago = (min) => new Date(Date.now() - min * 60_000).toISOString();
const card = (ref) => ({ bookingReference: ref, status: 'CONFIRMED', customerName: 'Zed Secretname', customerPhone: '9000000001' });
const fault = process.argv.includes('--fault') ? process.argv[process.argv.indexOf('--fault') + 1] : '';
let patched = false;
const send = (res, code, obj) => { res.writeHead(code, { 'content-type': 'application/json' }); res.end(JSON.stringify(obj)); };
http.createServer((req, res) => {
  let body = ''; req.on('data', (c) => body += c); req.on('end', () => {
    const url = new URL(req.url, 'http://x');
    const p = url.pathname; const auth = req.headers.authorization === `Bearer ${TOKEN}`;
    console.log(req.method, p, 'auth=' + auth);
    if (p === '/health') return send(res, 200, { status: 'ok' });
    if (p === '/ready') return send(res, 200, fault === 'ready-body' ? { status: 'ready' } : { status: 'ready', database: 'connected' });
    if (p === '/api/v1/config/flags' && fault === 'empty-flags') return send(res, 200, { success: true, data: [{ key: 'new_bookings_enabled', enabled: true }] });
    if (p === '/api/v1/config/flags') return send(res, 200, { success: true, data: Object.entries(flags).map(([key, enabled]) => ({ key, enabled })) });
    if (p === '/api/v1/admin/auth/login') { const b = JSON.parse(body); return b.password === 'pw-zzSECRETzz' ? send(res, 200, { success: true, data: { tokens: { accessToken: TOKEN } } }) : send(res, 401, { success: false, error: { code: 'INVALID_CREDENTIALS' } }); }
    if (!auth) return send(res, 401, { success: false, error: { code: 'UNAUTHORIZED' } });
    if (p === '/api/v1/admin/dispatch/board') {
      if (fault === 'no-board-list') return send(res, 200, { success: true, data: {} });
      const refs = { waiting: ['FK-OLD', 'FK-NEW'], 'waiting-new': ['FK-NEW', 'FK-P2'], 'waiting-unknown': ['FK-GONE'] }[fault] || [];
      return send(res, 200, { success: true, data: { unassignedBookings: refs.map(card) } });
    }
    if (p === '/api/v1/admin/bookings') {
      const first = [{ bookingReference: 'FK-NEW', createdAt: ago(2) }, ...Array.from({ length: 49 }, (_, i) => ({ bookingReference: `FK-X${i}`, createdAt: ago(3) }))];
      return send(res, 200, { success: true, data: url.searchParams.get('page') === '2' ? [{ bookingReference: 'FK-P2', createdAt: ago(5) }, { bookingReference: 'FK-OLD', createdAt: ago(40) }] : first });
    }
    const m = p.match(/^\/api\/v1\/admin\/feature-flags\/(\w+)$/);
    if (req.method === 'PATCH' && m) { flags[m[1]] = JSON.parse(body).enabled; patched = true; return send(res, 200, { success: true }); }
    if (p === '/api/v1/admin/feature-flags' && fault === 'drop-after-patch' && patched) return send(res, 200, { success: true, data: [] });
    if (p === '/api/v1/admin/diagnostics/pilot-health' && fault === 'empty-triggers') return send(res, 200, { success: true, data: { triggers: [], anyBreached: false } });
    if (p === '/api/v1/admin/feature-flags') return send(res, 200, { success: true, data: Object.entries(flags).map(([key, enabled]) => ({ key, enabled })) });
    if (p === '/api/v1/admin/diagnostics/pilot-health') return pilot404 ? send(res, 404, { success: false, error: { code: 'NOT_FOUND' } }) : send(res, 200, { success: true, data: { anyBreached: true, breachedKeys: ['cash_mismatch'], triggers: [
      { key: 'cancel_rate', label: 'First 20 bookings cancelled', value: 10, unit: 'percent', threshold: 30, breached: false, window: 'first 20' },
      { key: 'cash_mismatch', label: 'Cash mismatch (rupees)', value: 650, unit: 'count', threshold: 500, breached: true, window: 'today' } ],
      info: { bookings: { last24h: { created: 12, completed: 9, cancelled: 1, failed: 0 } }, support: { openTickets: 2, openSos: 0 } } } });
    send(res, 404, {});
  });
}).listen(Number(process.argv[2] || 18795), '127.0.0.1');
