// Runs on the machine that hosts the YouPI observer, about once a minute (cron / Task Scheduler).
// Tells FixKaro the observer is alive only while YOUPI_OBSERVER_HEALTH_URL answers OK.
// Needs: FIXKARO_API_URL, YOUPI_WEBHOOK_SECRET, YOUPI_OBSERVER_HEALTH_URL (environment only).
import crypto from 'node:crypto';

const { FIXKARO_API_URL, YOUPI_WEBHOOK_SECRET, YOUPI_OBSERVER_HEALTH_URL } = process.env;
if (!FIXKARO_API_URL || !YOUPI_WEBHOOK_SECRET || !YOUPI_OBSERVER_HEALTH_URL) {
  console.error('Set FIXKARO_API_URL, YOUPI_WEBHOOK_SECRET and YOUPI_OBSERVER_HEALTH_URL.');
  process.exit(2);
}

const health = await fetch(YOUPI_OBSERVER_HEALTH_URL, { signal: AbortSignal.timeout(10000) }).catch(() => null);
if (!health?.ok) {
  console.error('Observer is not healthy; no heartbeat sent.');
  process.exit(1);
}
const body = JSON.stringify({ type: 'HEARTBEAT' });
const timestamp = String(Date.now());
const signature = 'sha256=' + crypto.createHmac('sha256', YOUPI_WEBHOOK_SECRET).update(`${timestamp}.${body}`).digest('hex');
const sent = await fetch(`${FIXKARO_API_URL.replace(/\/$/, '')}/api/v1/payments/youpi/heartbeat`, {
  method: 'POST',
  headers: { 'content-type': 'application/json', 'x-gateway-timestamp': timestamp, 'x-gateway-signature-v2': signature },
  body,
  signal: AbortSignal.timeout(10000)
});
console.log(sent.ok ? 'Heartbeat sent.' : `FixKaro refused the heartbeat (${sent.status}).`);
process.exit(sent.ok ? 0 : 1);
