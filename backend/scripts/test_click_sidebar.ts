import puppeteer from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const env = getEnv();

async function main() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  const token = signJwt({ userId: admin!.id, role: admin!.role }, env.JWT_SECRET, 86400);
  const user = { id: admin!.id, phone: admin!.phone ?? '', name: admin!.fullName ?? 'Admin', role: 'ADMIN', token };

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
  }, token, user);

  await page.goto('http://localhost:8081/#dashboard', { waitUntil: 'networkidle0' });
  await new Promise(r => setTimeout(r, 3500));

  // Enable semantics
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) ph.click();
  });
  await new Promise(r => setTimeout(r, 2500));

  // Find Action Queue in semantics
  const info = await page.evaluate(() => {
    const nodes = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
    const btn = nodes.find(n => (n as HTMLElement).innerText?.includes('Action Queue'));
    if (!btn) return null;
    const rect = btn.getBoundingClientRect();
    return {
      text: (btn as HTMLElement).innerText,
      x: rect.x, y: rect.y, w: rect.width, h: rect.height,
      id: btn.id
    };
  });

  console.log('Action Queue info:', info);

  if (info) {
    const client = (page as any)._client();
    const cx = Math.round(info.x + info.w / 2);
    const cy = Math.round(info.y + info.h / 2);
    console.log(`Clicking Action Queue at (${cx}, ${cy})...`);
    await client.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: cx, y: cy, button: 'left', clickCount: 1 });
    await new Promise(r => setTimeout(r, 50));
    await client.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: cx, y: cy, button: 'left', clickCount: 1 });
    await new Promise(r => setTimeout(r, 2500));

    const contentNodes = await page.evaluate(() => {
      const all = Array.from(document.querySelectorAll('flt-semantics'));
      return all.map(n => ({
        text: (n as HTMLElement).innerText?.trim()?.slice(0, 50),
        role: n.getAttribute('role'),
        x: n.getBoundingClientRect().x,
        y: n.getBoundingClientRect().y
      })).filter(n => n.x > 265 && n.text && !n.text.includes('\n'));
    });

    console.log('Content area semantic nodes after click:', contentNodes.slice(0, 15));
  }

  await browser.close();
  await prisma.$disconnect();
}

main().catch(console.error);
