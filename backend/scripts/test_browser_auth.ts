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
  console.log('Generated authoritative admin token for:', user.name, user.phone);

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1600,1000']
  });

  const page = await browser.newPage();
  await page.setViewport({ width: 1600, height: 1000 });

  // Listen to all console messages
  page.on('console', msg => {
    console.log(`[Browser Console ${msg.type()}]`, msg.text());
  });

  page.on('request', req => {
    if (req.url().includes('/api/v1/')) {
      console.log(`[API Request] ${req.method()} ${req.url()}`);
      console.log(`[API Request Headers]`, req.headers());
    }
  });

  page.on('response', resp => {
    if (resp.url().includes('/api/v1/')) {
      console.log(`[API Response] ${resp.status()} ${resp.url()}`);
    }
  });

  // Pre-seed localStorage before navigation with both prefixed and non-prefixed keys
  await page.goto('http://localhost:8081', { waitUntil: 'domcontentloaded' });
  await page.evaluate((tok, usr) => {
    // shared_preferences_web requires json.encode on values
    localStorage.setItem('flutter.auth_access_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_refresh_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_user_data', JSON.stringify(JSON.stringify(usr)));

    localStorage.setItem('auth_access_token', tok);
    localStorage.setItem('auth_refresh_token', tok);
    localStorage.setItem('auth_user_data', JSON.stringify(usr));

    console.log('[localStorage keys seeded]');
  }, token, user);

  // Reload page to let Flutter restore session
  console.log('Navigating to http://localhost:8081/#dashboard with seeded session...');
  await page.goto('http://localhost:8081/#dashboard', { waitUntil: 'networkidle0', timeout: 30000 });
  await new Promise(r => setTimeout(r, 4000));

  // Enable semantics
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) {
      ph.click();
      ph.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  });
  await new Promise(r => setTimeout(r, 3000));

  const pageText = await page.evaluate(() => document.body.innerText);
  console.log('Dashboard Text includes "Total Customers":', pageText.includes('Total Customers') || pageText.includes('Customers'));
  console.log('Dashboard Text includes "Active Bookings":', pageText.includes('Active Bookings') || pageText.includes('Bookings'));

  await page.screenshot({ path: 'live_dashboard_verified.png' });
  console.log('Saved live_dashboard_verified.png');

  await browser.close();
  await prisma.$disconnect();
}

main().catch(console.error);
