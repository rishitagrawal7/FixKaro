import puppeteer from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';

const prisma = new PrismaClient();
const env = getEnv();

async function getAdminSession() {
  const admin = await prisma.user.findFirst({
    where: { role: 'ADMIN' }
  });
  if (!admin) throw new Error('No ADMIN user found in database');

  const token = signJwt(
    { userId: admin.id, role: admin.role },
    env.JWT_SECRET,
    86400
  );

  return {
    token,
    user: {
      id: admin.id,
      phone: admin.phone,
      name: admin.fullName || 'System Administrator',
      role: 'ADMIN',
      token
    }
  };
}

async function main() {
  const { token, user } = await getAdminSession();

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1600,1000']
  });

  const page = await browser.newPage();
  await page.setViewport({ width: 1600, height: 1000 });

  // Pre-seed localStorage
  await page.goto('http://localhost:8081', { waitUntil: 'domcontentloaded' });
  await page.evaluate((tok, usr) => {
    localStorage.setItem('flutter.auth_access_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_refresh_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_user_data', JSON.stringify(JSON.stringify(usr)));
    localStorage.setItem('auth_access_token', tok);
    localStorage.setItem('auth_refresh_token', tok);
    localStorage.setItem('auth_user_data', JSON.stringify(usr));
  }, token, user);

  console.log('Navigating directly to #payouts...');
  await page.goto('http://localhost:8081/#payouts', { waitUntil: 'networkidle0', timeout: 30000 });
  await new Promise(r => setTimeout(r, 3000));

  // Enable semantics
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) {
      ph.click();
      ph.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  });
  await new Promise(r => setTimeout(r, 3000));

  const items = await page.evaluate(() => {
    const nodes = Array.from(document.querySelectorAll('flt-semantics, [role="button"], button, input, select'));
    return nodes.map(n => ({
      text: (n as HTMLElement).innerText?.trim()?.slice(0, 60),
      role: n.getAttribute('role'),
      ariaLabel: n.getAttribute('aria-label'),
      tagName: n.tagName
    })).filter(n => (n.text && !n.text.includes('\n')) || n.ariaLabel || n.role === 'button');
  });

  console.log(`Found ${items.length} semantic items in #payouts:`);
  console.log(items.slice(0, 30));

  await browser.close();
  await prisma.$disconnect();
}

main().catch(console.error);
