import puppeteer, { Page } from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const env = getEnv();

function sleep(ms: number) { return new Promise(r => setTimeout(r, ms)); }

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
  await sleep(3500);

  // Enable semantics
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) ph.click();
  });
  await sleep(2500);

  const client = (page as any)._client();

  async function clickAt(x: number, y: number) {
    await client.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: Math.round(x), y: Math.round(y), button: 'left', clickCount: 1 });
    await sleep(40);
    await client.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: Math.round(x), y: Math.round(y), button: 'left', clickCount: 1 });
  }

  const testRoutes = ['AI Operations Copilot', 'Analytics Dashboard', 'Action Queue', 'Live Dispatch Board', 'Ops Automation', 'Approval Engine', 'Support Inbox', 'Customer CRM'];

  for (const title of testRoutes) {
    console.log(`\nNavigating to: "${title}"...`);
    const btn = await page.evaluate((t) => {
      const nodes = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
      const found = nodes.find(n => {
        const r = n.getBoundingClientRect();
        if (r.x > 265 || r.width <= 0 || r.height <= 0) return false;
        const text = (n as HTMLElement).innerText?.trim() || '';
        return text.includes(t) || t.includes(text);
      });
      if (!found) return null;
      const r = found.getBoundingClientRect();
      return { text: (found as HTMLElement).innerText?.trim(), x: r.x, y: r.y, w: r.width, h: r.height };
    }, title);

    console.log('Sidebar button result:', btn);

    if (btn) {
      await clickAt(btn.x + btn.w / 2, btn.y + btn.h / 2);
      await sleep(1500);
      const headerText = await page.evaluate(() => {
        const topHeader = Array.from(document.querySelectorAll('flt-semantics'))
          .map(n => (n as HTMLElement).innerText?.trim())
          .filter(t => t && t.length > 2 && t.length < 40);
        return topHeader.slice(0, 10);
      });
      console.log('Top header texts after click:', headerText);
    }
  }

  await browser.close();
  await prisma.$disconnect();
}

main().catch(console.error);
