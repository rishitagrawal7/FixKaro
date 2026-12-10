import puppeteer from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import fs from 'fs';

const prisma = new PrismaClient();
const env = getEnv();

async function main() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  const token = signJwt({ userId: admin!.id, role: admin!.role }, env.JWT_SECRET, 86400);
  const user = { id: admin!.id, phone: admin!.phone ?? '', name: admin!.fullName ?? 'Admin', role: 'ADMIN', token };

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--window-size=1920,3200']
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 3200 });

  await page.goto('http://localhost:8081', { waitUntil: 'domcontentloaded' });
  await page.evaluate((tok, usr) => {
    localStorage.setItem('flutter.auth_access_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_refresh_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_user_data', JSON.stringify(JSON.stringify(usr)));
  }, token, user);

  await page.goto('http://localhost:8081/#dashboard', { waitUntil: 'networkidle0' });
  await new Promise(r => setTimeout(r, 3500));

  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) ph.click();
  });
  await new Promise(r => setTimeout(r, 2500));

  const routes = JSON.parse(fs.readFileSync('admin_routes_list.json', 'utf-8')) as { section: string; title: string }[];

  const foundTitles = await page.evaluate((routesList) => {
    const buttons = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .map(n => (n as HTMLElement).innerText?.trim() || '');
    return routesList.map(r => ({
      title: r.title,
      found: buttons.some(b => b.includes(r.title) || r.title.includes(b))
    }));
  }, routes);

  const matched = foundTitles.filter(f => f.found).length;
  console.log(`With 3200px viewport, found ${matched} of ${routes.length} sidebar routes in DOM!`);

  const missing = foundTitles.filter(f => !f.found);
  if (missing.length > 0) {
    console.log('Missing routes:', missing.map(m => m.title));
  }

  await browser.close();
  await prisma.$disconnect();
}

main().catch(console.error);
