/**
 * FixKaro Admin Panel — Comprehensive Button Audit v4
 *
 * Sidebar scrolling strategy:
 * - Flutter ListView virtualizes items → scroll with CDP mouseWheel events to reveal each item
 * - Before navigating to each route, scroll sidebar until the target button appears in DOM
 * - Scroll sidebar back to top between routes that need upper items
 */

import puppeteer, { Page } from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import fs from 'fs';

const prisma = new PrismaClient();
const env = getEnv();

interface ControlResult {
  label: string;
  type: string;
  status: 'WORKING' | 'BROKEN' | 'PARTIAL' | 'BLOCKED' | 'UNTESTED';
  detail: string;
  apiCalls: string[];
}

interface RouteResult {
  section: string;
  title: string;
  loadStatus: 'OK' | 'ERROR';
  controlsFound: number;
  controls: ControlResult[];
  consoleErrors: string[];
}

function sleep(ms: number) { return new Promise(r => setTimeout(r, ms)); }

async function getAdminSession() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (!admin) throw new Error('No ADMIN user in DB');
  const token = signJwt({ userId: admin.id, role: admin.role }, env.JWT_SECRET, 86400);
  return {
    token,
    user: { id: admin.id, phone: admin.phone ?? '', name: admin.fullName ?? 'Admin', role: 'ADMIN', token }
  };
}

async function enableSemantics(page: Page) {
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement | null;
    if (ph) { ph.click(); ph.dispatchEvent(new MouseEvent('click', { bubbles: true })); }
  });
  await sleep(2500);
}

async function scrollSidebar(page: Page, deltaY: number) {
  const client = (page as any)._client();
  await client.send('Input.dispatchMouseEvent', {
    type: 'mouseWheel',
    x: 130,
    y: 400,
    deltaX: 0,
    deltaY,
    modifiers: 0
  });
  await sleep(200);
}

async function getSidebarButtons(page: Page): Promise<string[]> {
  return page.evaluate(() =>
    Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .map(n => (n as HTMLElement).innerText?.trim())
      .filter(t => t && t.length > 2 && t.length < 50)
  );
}

/**
 * Navigate to a route by scrolling the sidebar until the button appears, then clicking it.
 */
async function navigateToRoute(page: Page, title: string): Promise<boolean> {
  // First check current DOM
  let buttons = await getSidebarButtons(page);
  let btn = buttons.find(b => b === title || b.startsWith(title.slice(0, 20)));

  if (btn) {
    const clicked = await page.evaluate((t) => {
      const el = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
        .find(n => {
          const text = (n as HTMLElement).innerText?.trim();
          return text === t || text?.startsWith(t.slice(0, 20));
        }) as HTMLElement | undefined;
      if (el) { el.scrollIntoView({ block: 'nearest' }); el.click(); return true; }
      return false;
    }, title);
    return clicked;
  }

  // Scroll down gradually to find it
  for (let attempts = 0; attempts < 12; attempts++) {
    await scrollSidebar(page, 300);
    await sleep(200);
    buttons = await getSidebarButtons(page);
    btn = buttons.find(b => b === title || b.startsWith(title.slice(0, 20)));
    if (btn) {
      const clicked = await page.evaluate((t) => {
        const el = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
          .find(n => {
            const text = (n as HTMLElement).innerText?.trim();
            return text === t || text?.startsWith(t.slice(0, 20));
          }) as HTMLElement | undefined;
        if (el) { el.scrollIntoView({ block: 'nearest' }); el.click(); return true; }
        return false;
      }, title);
      return clicked;
    }
  }

  // Scroll back to top and try once more (in case it was above)
  for (let i = 0; i < 20; i++) {
    await scrollSidebar(page, -400);
  }
  await sleep(300);
  buttons = await getSidebarButtons(page);
  btn = buttons.find(b => b === title || b.startsWith(title.slice(0, 20)));
  if (btn) {
    const clicked = await page.evaluate((t) => {
      const el = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
        .find(n => {
          const text = (n as HTMLElement).innerText?.trim();
          return text === t || text?.startsWith(t.slice(0, 20));
        }) as HTMLElement | undefined;
      if (el) { el.scrollIntoView({ block: 'nearest' }); el.click(); return true; }
      return false;
    }, title);
    return clicked;
  }

  return false;
}

const SIDEBAR_TEXTS = new Set([
  'Collapse Sidebar', 'View As (Preview)', 'Sign Out', 'Backend Active',
  'FixKaro Admin', 'Operations Console',
  'AI & DECISION SUPPORT', 'OPERATIONAL CONTROL', 'CUSTOMER & ENGAGEMENT',
  'WORKFORCE & QUALITY', 'FINANCIAL', 'ANALYTICS & INTELLIGENCE', 'CONFIGURATION',
  'API & POLICY CONTROL', 'EXPANSION & GROWTH', 'DATA & INFRASTRUCTURE',
  'PLATFORM CONTROL', 'ADMIN & COMPLIANCE', 'Overview', 'FixKaro',
]);

const ROUTE_TITLES = new Set([
  'AI Operations Copilot', 'Analytics Dashboard', 'Action Queue', 'Live Dispatch Board',
  'Ops Automation', 'Approval Engine', 'Support Inbox', 'Customer CRM', 'Loyalty & Growth',
  'Announcements', 'Data Export Center', 'System Health', 'Suppliers & Vendors',
  'Quality Intelligence', 'Workers & Partners', 'KYC Approvals', 'Live Bookings',
  'Worker Payouts', 'Payments & Ledger', 'Customers Directory', 'Service Catalog',
  'Service Areas', 'Business Intelligence', 'Workforce Capacity', 'Pricing & Economics',
  'Data Governance', 'Feature Flags', 'SLA & Escalations', 'Revenue Leakage',
  'Admin Tasks', 'API Integrations', 'Webhooks & Events', 'Campaigns', 'Refund Policies',
  'Document Vault', 'Ops Command Center', 'Forecasting & Planning', 'B2B Partner Accounts',
  'Disaster Recovery', 'Subscriptions', 'Worker Recruitment', 'Worker Training',
  'Procurement & Cost', 'Multi-City & Branches', 'Service Recovery', 'Worker Incentives',
  'External Partners', 'Data Import & Migration', 'Change Management', 'Cost & Resource Planning',
  'Knowledge & SOPs', 'Data Pipeline Control', 'Security & Risk', 'Inventory Stock',
  'Platform Settings', 'Worker Shifts', 'Service Warranty', 'Staff & Roles',
  'Audit Logs', 'Incident Management',
]);

async function discoverContentControls(page: Page) {
  return page.evaluate((sidebarTexts, routeTitles) => {
    const SIDEBAR_W = 265;
    const allInteractive = Array.from(document.querySelectorAll(
      'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="tab"],' +
      'flt-semantics[role="switch"], button, input, select, textarea'
    ));

    const seen = new Set<string>();
    const results: {label: string; type: string; cx: number; cy: number; id: string}[] = [];

    for (const el of allInteractive) {
      const rect = el.getBoundingClientRect();
      if (rect.width <= 0 || rect.height <= 0) continue;

      const cx = Math.round(rect.x + rect.width / 2);
      const cy = Math.round(rect.y + rect.height / 2);
      if (cx < SIDEBAR_W) continue; // sidebar
      if (cy < 0 || cy > 1100) continue; // offscreen

      const rawText = (el as HTMLElement).innerText?.trim() || '';
      const firstLine = rawText.split('\n')[0].slice(0, 80);
      const ariaLabel = el.getAttribute('aria-label') || '';
      const label = (ariaLabel || firstLine).trim();
      if (!label || label.length < 2) continue;

      const sArr = Array.from(sidebarTexts);
      const rArr = Array.from(routeTitles);
      if (sArr.includes(label) || rArr.includes(label)) continue;
      if (sArr.some(s => label === s)) continue;

      const role = el.getAttribute('role') || el.tagName.toLowerCase();
      const key = `${label}|${role}`;
      if (seen.has(key)) continue;
      seen.add(key);

      results.push({ label: label.slice(0, 80), type: role, cx, cy, id: el.id || '' });
    }

    return results;
  }, Array.from(SIDEBAR_TEXTS), Array.from(ROUTE_TITLES));
}

async function clickAt(page: Page, x: number, y: number) {
  const client = (page as any)._client();
  await client.send('Input.dispatchMouseEvent', { type: 'mousePressed', x, y, button: 'left', clickCount: 1 });
  await sleep(40);
  await client.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y, button: 'left', clickCount: 1 });
}

async function closeSafeDialogs(page: Page) {
  await page.evaluate(() => {
    Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .filter(n => {
        const t = (n as HTMLElement).innerText?.trim().toLowerCase();
        return t === 'cancel' || t === 'close' || t === 'dismiss' || t === 'no' || t === 'got it' || t === 'ok';
      })
      .forEach(b => (b as HTMLElement).click());
  });
  await sleep(200);
}

async function main() {
  console.log('══════════════════════════════════════════════════════════════');
  console.log('  FIXKARO ADMIN COMPREHENSIVE BUTTON AUDIT v4');
  console.log('  (with sidebar scroll virtualization support)');
  console.log('══════════════════════════════════════════════════════════════\n');

  const { token, user } = await getAdminSession();
  console.log(`✓ Admin: ${user.name}`);
  const routes = JSON.parse(fs.readFileSync('admin_routes_list.json', 'utf-8')) as {section: string; title: string}[];
  console.log(`✓ ${routes.length} routes\n`);

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1920,1080']
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });

  const networkLog: {method: string; url: string; status: number}[] = [];
  const consoleErrors: string[] = [];

  page.on('response', resp => {
    if (resp.url().includes('/api/v1/')) {
      networkLog.push({ method: resp.request().method(), url: resp.url().replace('http://127.0.0.1:3000',''), status: resp.status() });
    }
  });
  page.on('console', msg => {
    if (msg.type() === 'error') consoleErrors.push(msg.text());
  });

  // STEP 1: Seed & load
  console.log('Seeding session...');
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

  // STEP 2: Enable semantics once
  console.log('Enabling semantics...');
  await enableSemantics(page);
  const btnCount = await page.evaluate(() => document.querySelectorAll('flt-semantics[role="button"]').length);
  console.log(`✓ ${btnCount} buttons in DOM\n`);
  if (btnCount < 5) { console.error('Semantics failed!'); await browser.close(); process.exit(1); }

  // STEP 3: Audit
  const allResults: RouteResult[] = [];
  let totCtrl = 0, totWork = 0, totBroken = 0, totPartial = 0, totBlocked = 0, totUntested = 0;

  for (let i = 0; i < routes.length; i++) {
    const route = routes[i];
    console.log(`[${String(i+1).padStart(2,'0')}/${routes.length}] ${route.title}`);

    const netStart = networkLog.length;
    consoleErrors.length = 0;

    // Navigate to this route
    const navOk = await navigateToRoute(page, route.title);
    await sleep(2000);

    if (!navOk) {
      console.log(`  ✗ BLOCKED — sidebar item not found even after scrolling`);
      allResults.push({
        section: route.section, title: route.title, loadStatus: 'ERROR', controlsFound: 0,
        controls: [{ label: 'Sidebar navigation', type: 'button', status: 'BLOCKED', detail: 'Could not find sidebar button even after sidebar scrolling', apiCalls: [] }],
        consoleErrors: []
      });
      totCtrl++; totBlocked++;
      continue;
    }

    const errorsAtLoad = [...consoleErrors];
    consoleErrors.length = 0;

    const controls = await discoverContentControls(page);
    const routeResult: RouteResult = {
      section: route.section, title: route.title, loadStatus: 'OK',
      controlsFound: controls.length, controls: [], consoleErrors: errorsAtLoad
    };

    if (controls.length === 0) {
      console.log(`  ℹ no interactive controls in content area`);
      const netCalls = networkLog.slice(netStart).map(n=>`${n.method} ${n.url} (${n.status})`);
      routeResult.controls.push({ label: 'View renders', type: 'nav', status: 'WORKING', detail: `Route loads; no content-area controls discovered. API: ${netCalls.join(', ') || 'none'}`, apiCalls: netCalls });
      totCtrl++; totWork++;
    }

    for (const ctrl of controls.slice(0, 14)) {
      totCtrl++;
      const ctrlNetStart = networkLog.length;
      consoleErrors.length = 0;

      let status: ControlResult['status'] = 'WORKING';
      let detail = '';
      let apiCalls: string[] = [];

      const isDestructive = /\b(delete|destroy|purge|wipe all|clear all|remove all)\b/i.test(ctrl.label);
      const isFinancial = /\b(pay now|disburse|refund now|charge card)\b/i.test(ctrl.label);

      if (isDestructive || isFinancial) {
        status = 'UNTESTED'; detail = `Skipped — ${isDestructive ? 'destructive' : 'financial'} action`;
        totUntested++;
      } else if (ctrl.type === 'input' || ctrl.type === 'textarea' || ctrl.type === 'select') {
        try {
          await page.evaluate((id, cx, cy) => {
            let el: HTMLInputElement | null = id ? document.getElementById(id) as HTMLInputElement : null;
            if (!el) {
              const hit = document.elementFromPoint(cx, cy);
              if (hit && (hit.tagName === 'INPUT' || hit.tagName === 'TEXTAREA' || hit.tagName === 'SELECT'))
                el = hit as HTMLInputElement;
            }
            if (el) {
              el.focus();
              (el as HTMLInputElement).value = 'QA-2026';
              el.dispatchEvent(new Event('input', { bubbles: true }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
            }
          }, ctrl.id, ctrl.cx, ctrl.cy);
          await sleep(600);
          apiCalls = networkLog.slice(ctrlNetStart).map(n=>`${n.method} ${n.url} (${n.status})`);
          const newErrs = [...consoleErrors];
          if (newErrs.some(e => /Uncaught|TypeError/i.test(e))) {
            status = 'BROKEN'; detail = `JS error: ${newErrs[0]?.slice(0,120)}`;
            totBroken++;
          } else {
            status = 'WORKING'; detail = `Input accepted text${apiCalls.length ? `, triggered: ${apiCalls[0]}` : ''}`;
            totWork++;
          }
        } catch(e: any) { status = 'BROKEN'; detail = `Input failed: ${e.message?.slice(0,80)}`; totBroken++; }
      } else {
        try {
          if (ctrl.cx < 270 || ctrl.cx > 1910 || ctrl.cy < 50 || ctrl.cy > 1070) {
            status = 'UNTESTED'; detail = `Off-screen (${ctrl.cx},${ctrl.cy})`; totUntested++;
          } else {
            await clickAt(page, ctrl.cx, ctrl.cy);
            await sleep(1200);
            await closeSafeDialogs(page);
            await sleep(200);

            apiCalls = networkLog.slice(ctrlNetStart).map(n=>`${n.method} ${n.url} (${n.status})`);
            const newErrs = [...consoleErrors];
            const has5xx = apiCalls.some(c=>/ 5\d\d\)$/.test(c));
            const has4xx = apiCalls.some(c=>/ 4\d\d\)$/.test(c));
            const hasJsErr = newErrs.some(e=>/Uncaught|TypeError|Null check operator/i.test(e));

            if (hasJsErr) {
              status = 'BROKEN';
              detail = `JS error: ${newErrs.find(e=>/Uncaught|TypeError|Null check/i.test(e))?.slice(0,150)}`;
              totBroken++;
            } else if (has5xx) {
              status = 'BROKEN'; detail = `5xx: ${apiCalls.filter(c=>/ 5\d\d\)$/.test(c)).join(', ')}`; totBroken++;
            } else if (has4xx) {
              status = 'PARTIAL'; detail = `4xx auth/validation: ${apiCalls.filter(c=>/ 4\d\d\)$/.test(c)).join(', ')}`; totPartial++;
            } else if (apiCalls.length > 0) {
              status = 'WORKING'; detail = `API: ${apiCalls.slice(0,3).join(', ')}`; totWork++;
            } else {
              status = 'WORKING'; detail = 'Click processed (UI-only, no API call — expected for tabs/filters/toggles)'; totWork++;
            }
          }
        } catch(e: any) { status = 'BROKEN'; detail = `Click threw: ${e.message?.slice(0,80)}`; totBroken++; }
      }

      routeResult.controls.push({ label: ctrl.label, type: ctrl.type, status, detail, apiCalls });
      const icon = status === 'WORKING' ? '✓' : status === 'BROKEN' ? '✗' : status === 'PARTIAL' ? '~' : '?';
      console.log(`    ${icon} [${status}] ${ctrl.label.slice(0,65)}`);
    }

    allResults.push(routeResult);
  }

  // STEP 4: Report
  console.log('\n══════════════════════════════════════════════════════════════');
  console.log('  AUDIT COMPLETE');
  console.log('══════════════════════════════════════════════════════════════');
  console.log(`Routes   : ${allResults.length}/${routes.length}`);
  console.log(`Controls : ${totCtrl}`);
  console.log(`WORKING  : ${totWork}`);
  console.log(`BROKEN   : ${totBroken}`);
  console.log(`PARTIAL  : ${totPartial}`);
  console.log(`BLOCKED  : ${totBlocked}`);
  console.log(`UNTESTED : ${totUntested}`);

  const broken = allResults.flatMap(r=>r.controls.filter(c=>c.status==='BROKEN'||c.status==='PARTIAL').map(c=>({route:r.title,...c})));
  if (broken.length) {
    console.log('\nBROKEN/PARTIAL:');
    broken.forEach(b=>console.log(`  [${b.status}] ${b.route} → "${b.label}": ${b.detail?.slice(0,110)}`));
  }

  const report = {
    timestamp: new Date().toISOString(),
    totalRoutes: allResults.length,
    totalControls: totCtrl,
    summary: { working: totWork, broken: totBroken, partial: totPartial, blocked: totBlocked, untested: totUntested },
    brokenAndPartial: broken,
    routes: allResults
  };
  fs.writeFileSync('autonomous_audit_report_v4.json', JSON.stringify(report, null, 2));
  console.log('\n✓ Report → autonomous_audit_report_v4.json');

  await browser.close();
  await prisma.$disconnect();
}

main().catch(e => { console.error('FATAL:', e); process.exit(1); });
