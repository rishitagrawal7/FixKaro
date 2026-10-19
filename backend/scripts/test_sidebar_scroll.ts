/**
 * Sidebar scroll test - verify that CDP scroll events bring more sidebar items into view
 */

import puppeteer, { Page } from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const env = getEnv();

function sleep(ms: number) { return new Promise(r => setTimeout(r, ms)); }

async function main() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (!admin) throw new Error('No admin');
  const token = signJwt({ userId: admin.id, role: admin.role }, env.JWT_SECRET, 86400);
  const user = { id: admin.id, phone: admin.phone ?? '', name: admin.fullName ?? 'Admin', role: 'ADMIN', token };

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--window-size=1920,1080']
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });

  await page.goto('http://localhost:8081', { waitUntil: 'domcontentloaded' });
  await page.evaluate((tok, usr) => {
    localStorage.setItem('flutter.auth_access_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_refresh_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_user_data', JSON.stringify(JSON.stringify(usr)));
    localStorage.setItem('auth_access_token', tok);
    localStorage.setItem('auth_refresh_token', tok);
    localStorage.setItem('auth_user_data', JSON.stringify(usr));
  }, token, user);

  await page.goto('http://localhost:8081/#dashboard', { waitUntil: 'networkidle0', timeout: 45000 });
  await sleep(4000);

  // Enable semantics
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement | null;
    if (ph) { ph.click(); ph.dispatchEvent(new MouseEvent('click', { bubbles: true })); }
  });
  await sleep(2500);

  console.log('Before scroll - buttons in DOM:');
  const before = await page.evaluate(() => {
    return Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .map(n => (n as HTMLElement).innerText?.trim())
      .filter(t => t && t.length > 2);
  });
  console.log(`Count: ${before.length}`);
  console.log(before);

  // Try scrolling by dispatching wheel events at the sidebar's X position (center ~130px, y 500)
  const client = (page as any)._client();

  // Dispatch multiple scroll events on the sidebar area
  for (let step = 0; step < 8; step++) {
    await client.send('Input.dispatchMouseEvent', {
      type: 'mouseWheel',
      x: 130,
      y: 500,
      deltaX: 0,
      deltaY: 200,
      modifiers: 0
    });
    await sleep(300);
  }
  await sleep(1000);

  console.log('\nAfter scroll - buttons in DOM:');
  const after = await page.evaluate(() => {
    return Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .map(n => (n as HTMLElement).innerText?.trim())
      .filter(t => t && t.length > 2);
  });
  console.log(`Count: ${after.length}`);
  console.log(after);

  await browser.close();
  await prisma.$disconnect();
}

main().catch(e => { console.error('FATAL:', e); process.exit(1); });
