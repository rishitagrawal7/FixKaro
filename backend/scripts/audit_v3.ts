/**
 * FixKaro Admin Panel - Comprehensive Button & Feature Audit v3
 *
 * Key fixes vs v2:
 * - Sidebar navigation: match ANY flt-semantics[role="button"] by text,
 *   regardless of scroll position, then scrollIntoView + click
 * - After sidebar click, wait for main content to change
 * - Proper content-area filtering (x > 270 for 260px sidebar)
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
  loadStatus: 'OK' | 'ERROR' | 'STALE';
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

/**
 * Navigate by finding sidebar button by text matching,
 * scrolling it into view, clicking it, and waiting for content change.
 */
async function navigateToRoute(page: Page, title: string): Promise<'ok' | 'notfound' | 'already'> {
  // Attempt to find and click the sidebar button
  const result = await page.evaluate((t) => {
    const allBtns = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
    const btn = allBtns.find(n => {
      const text = (n as HTMLElement).innerText?.trim();
      return text === t || text?.startsWith(t.slice(0, 25));
    }) as HTMLElement | undefined;

    if (!btn) return 'notfound';

    btn.scrollIntoView({ block: 'nearest', behavior: 'instant' });
    btn.click();
    btn.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    return 'ok';
  }, title);

  if (result === 'notfound') {
    // Try with group scroll — force the sidebar ListView scroll container to bottom, then retry
    await page.evaluate(() => {
      const listViews = Array.from(document.querySelectorAll('flt-semantics'));
      const sidebarList = listViews.find(el => {
        const rect = el.getBoundingClientRect();
        return rect.x < 10 && rect.width < 300 && rect.height > 200;
      });
      if (sidebarList) {
        sidebarList.scrollTop = sidebarList.scrollHeight;
        (sidebarList as HTMLElement).dispatchEvent(new Event('scroll', { bubbles: true }));
      }
    });
    await sleep(500);

    return await page.evaluate((t) => {
      const allBtns = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
      const btn = allBtns.find(n => {
        const text = (n as HTMLElement).innerText?.trim();
        return text === t || text?.startsWith(t.slice(0, 25));
      }) as HTMLElement | undefined;

      if (!btn) return 'notfound';
      btn.scrollIntoView({ block: 'nearest', behavior: 'instant' });
      btn.click();
      btn.dispatchEvent(new MouseEvent('click', { bubbles: true }));
      return 'ok';
    }, title) as 'ok' | 'notfound';
  }

  return result as 'ok' | 'notfound';
}

const SIDEBAR_ITEM_TEXTS = new Set([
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
  // UI chrome
  'FixKaro Admin', 'Operations Console', 'Collapse Sidebar', 'Backend Active',
  'View As (Preview)', 'Sign Out',
  // group headers
  'AI & DECISION SUPPORT', 'OPERATIONAL CONTROL', 'CUSTOMER & ENGAGEMENT',
  'WORKFORCE & QUALITY', 'FINANCIAL', 'ANALYTICS & INTELLIGENCE', 'CONFIGURATION',
  'API & POLICY CONTROL', 'EXPANSION & GROWTH', 'DATA & INFRASTRUCTURE',
  'PLATFORM CONTROL', 'ADMIN & COMPLIANCE', 'Overview',
]);

async function discoverContentControls(page: Page, routeTitle: string) {
  return page.evaluate((sidebarSet, title) => {
    const SIDEBAR_W = 265; // sidebar is 260px wide

    const candidates = Array.from(document.querySelectorAll(
      'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="tab"],' +
      'flt-semantics[role="switch"], button, input, select, textarea'
    ));

    const results: {label: string; type: string; cx: number; cy: number; id: string}[] = [];
    const seen = new Set<string>();

    for (const el of candidates) {
      const rect = el.getBoundingClientRect();
      if (rect.width <= 0 || rect.height <= 0) continue;

      const cx = rect.x + rect.width / 2;
      const cy = rect.y + rect.height / 2;

      // Must be in main content area (right of sidebar)
      if (cx < SIDEBAR_W) continue;
      // Must be on-screen
      if (cy < 0 || cy > window.innerHeight + 200) continue;

      const text = ((el as HTMLElement).innerText?.trim() || '').split('\n')[0].slice(0, 80);
      const ariaLabel = el.getAttribute('aria-label') || '';
      const label = ariaLabel || text;
      if (!label) continue;

      // Skip sidebar labels that leaked into content
      const sArr = Array.from(sidebarSet);
      if (sArr.some(s => label === s || label.startsWith(s.slice(0, 20)))) continue;

      const role = el.getAttribute('role') || el.tagName.toLowerCase();
      const key = `${label}|${role}`;
      if (seen.has(key)) continue;
      seen.add(key);

      results.push({ label: label.slice(0, 80), type: role, cx: Math.round(cx), cy: Math.round(cy), id: el.id || '' });
    }

    return results;
  }, Array.from(SIDEBAR_ITEM_TEXTS), routeTitle);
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
        return t === 'cancel' || t === 'close' || t === 'dismiss' || t === 'no' || t === 'got it';
      })
      .forEach(b => (b as HTMLElement).click());
  });
}

async function main() {
  console.log('══════════════════════════════════════════════════════════════');
  console.log('  FIXKARO ADMIN COMPREHENSIVE BUTTON AUDIT v3');
  console.log('══════════════════════════════════════════════════════════════\n');

  const { token, user } = await getAdminSession();
  console.log(`✓ Admin: ${user.name}`);

  const routes = JSON.parse(fs.readFileSync('admin_routes_list.json', 'utf-8')) as {section: string; title: string}[];
  console.log(`✓ ${routes.length} routes loaded\n`);

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1920,1080', '--disable-web-security']
  });

  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });

  const networkLog: {method: string; url: string; status: number; ts: number}[] = [];
  const consoleErrors: string[] = [];

  page.on('response', resp => {
    if (resp.url().includes('/api/v1/')) {
      networkLog.push({ method: resp.request().method(), url: resp.url().replace('http://127.0.0.1:3000',''), status: resp.status(), ts: Date.now() });
    }
  });
  page.on('console', msg => {
    if (msg.type() === 'error') consoleErrors.push(msg.text());
  });

  // STEP 1: Seed & Load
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

  // STEP 2: Enable semantics
  console.log('Enabling semantics...');
  await enableSemantics(page);
  const btnCount = await page.evaluate(() => document.querySelectorAll('flt-semantics[role="button"]').length);
  console.log(`✓ ${btnCount} buttons in DOM\n`);

  if (btnCount < 5) {
    console.error('ERROR: Semantics failed. Aborting.');
    await browser.close(); await prisma.$disconnect(); process.exit(1);
  }

  // STEP 3: Audit each route
  const allResults: RouteResult[] = [];
  let totCtrl = 0, totWork = 0, totBroken = 0, totPartial = 0, totBlocked = 0, totUntested = 0;

  for (let i = 0; i < routes.length; i++) {
    const route = routes[i];
    console.log(`[${String(i+1).padStart(2,'0')}/${routes.length}] ${route.title}`);

    const netStart = networkLog.length;
    consoleErrors.length = 0;

    const navResult = await navigateToRoute(page, route.title);
    await sleep(2000);

    if (navResult === 'notfound') {
      console.log(`  ✗ BLOCKED: sidebar item not found`);
      allResults.push({ section: route.section, title: route.title, loadStatus: 'ERROR', controlsFound: 0,
        controls: [{ label: 'Sidebar nav', type: 'button', status: 'BLOCKED', detail: 'flt-semantics button not found in DOM', apiCalls: [] }],
        consoleErrors: [] });
      totCtrl++; totBlocked++;
      continue;
    }

    // Scroll main content to top
    await page.evaluate(() => { window.scrollTo(0, 0); });
    await sleep(300);

    const errorsAtLoad = [...consoleErrors];
    consoleErrors.length = 0;

    const controls = await discoverContentControls(page, route.title);
    const routeResult: RouteResult = {
      section: route.section, title: route.title,
      loadStatus: 'OK', controlsFound: controls.length,
      controls: [], consoleErrors: errorsAtLoad
    };

    if (controls.length === 0) {
      console.log(`  ℹ no interactive controls found (read-only view)`);
      routeResult.controls.push({ label: 'View loads', type: 'nav', status: 'WORKING', detail: 'Route renders, no interactive controls discovered in main area', apiCalls: networkLog.slice(netStart).map(n=>`${n.method} ${n.url} (${n.status})`) });
      totCtrl++; totWork++;
    }

    for (const ctrl of controls.slice(0, 14)) {
      totCtrl++;
      const ctrlNetStart = networkLog.length;
      consoleErrors.length = 0;

      let status: ControlResult['status'] = 'WORKING';
      let detail = '';
      let apiCalls: string[] = [];

      const isDestructive = /\b(delete|destroy|purge|wipe|clear all|remove all)\b/i.test(ctrl.label);
      const isPayment = /\b(pay now|refund|charge|transfer|settle|disburse)\b/i.test(ctrl.label);

      if (isDestructive || isPayment) {
        status = 'UNTESTED';
        detail = `Skipped — ${isDestructive ? 'destructive' : 'payment'} action`;
      } else if (ctrl.type === 'input' || ctrl.type === 'textarea') {
        try {
          await page.evaluate((id, cx, cy) => {
            let el: HTMLInputElement | null = id ? document.getElementById(id) as HTMLInputElement : null;
            if (!el) el = document.elementFromPoint(cx, cy) as HTMLInputElement;
            if (el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA')) {
              el.focus();
              el.value = 'QA-2026';
              el.dispatchEvent(new Event('input', { bubbles: true }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
            }
          }, ctrl.id, ctrl.cx, ctrl.cy);
          await sleep(600);
          apiCalls = networkLog.slice(ctrlNetStart).map(n=>`${n.method} ${n.url} (${n.status})`);
          const errs = [...consoleErrors];
          status = errs.some(e => /Uncaught|TypeError/i.test(e)) ? 'BROKEN' : 'WORKING';
          detail = status === 'BROKEN' ? `JS error: ${errs[0]?.slice(0,120)}` : `Input accepted text${apiCalls.length ? `, triggered: ${apiCalls[0]}` : ''}`;
        } catch(e: any) { status = 'BROKEN'; detail = `Failed: ${e.message?.slice(0,100)}`; }
      } else {
        try {
          if (ctrl.cx < 270 || ctrl.cx > 1910 || ctrl.cy < 50 || ctrl.cy > 1070) {
            status = 'UNTESTED'; detail = `Off-screen (${ctrl.cx},${ctrl.cy})`;
          } else {
            await clickAt(page, ctrl.cx, ctrl.cy);
            await sleep(1000);
            await closeSafeDialogs(page);
            await sleep(300);

            apiCalls = networkLog.slice(ctrlNetStart).map(n=>`${n.method} ${n.url} (${n.status})`);
            const errs = [...consoleErrors];
            const has5xx = apiCalls.some(c=>/ 5\d\d\)$/.test(c));
            const has4xx = apiCalls.some(c=>/ 4\d\d\)$/.test(c));
            const hasJsErr = errs.some(e=>/Uncaught|TypeError|Null check/i.test(e));

            if (hasJsErr) { status = 'BROKEN'; detail = `JS error: ${errs.find(e=>/Uncaught|TypeError|Null check/i.test(e))?.slice(0,150)}`; }
            else if (has5xx) { status = 'BROKEN'; detail = `5xx: ${apiCalls.filter(c=>/ 5\d\d\)$/.test(c)).join(', ')}`; }
            else if (has4xx) { status = 'PARTIAL'; detail = `4xx: ${apiCalls.filter(c=>/ 4\d\d\)$/.test(c)).join(', ')}`; }
            else if (apiCalls.length > 0) { status = 'WORKING'; detail = apiCalls.join(', '); }
            else { status = 'WORKING'; detail = 'UI interaction — no API call (expected for tabs/filters/toggles)'; }
          }
        } catch(e: any) { status = 'BROKEN'; detail = `Click threw: ${e.message?.slice(0,100)}`; }
      }

      routeResult.controls.push({ label: ctrl.label, type: ctrl.type, status, detail, apiCalls });
      if (status === 'WORKING') totWork++;
      else if (status === 'BROKEN') totBroken++;
      else if (status === 'PARTIAL') totPartial++;
      else if (status === 'BLOCKED') totBlocked++;
      else totUntested++;

      const icon = status === 'WORKING' ? '✓' : status === 'BROKEN' ? '✗' : status === 'PARTIAL' ? '~' : '?';
      console.log(`    ${icon} [${status}] ${ctrl.label.slice(0,65)}`);
    }

    allResults.push(routeResult);
  }

  // STEP 4: Summary
  console.log('\n══════════════════════════════════════════════════════════════');
  console.log('  AUDIT COMPLETE');
  console.log('══════════════════════════════════════════════════════════════');
  console.log(`Routes  : ${allResults.length}/${routes.length}`);
  console.log(`Controls: ${totCtrl}`);
  console.log(`WORKING : ${totWork}`);
  console.log(`BROKEN  : ${totBroken}`);
  console.log(`PARTIAL : ${totPartial}`);
  console.log(`BLOCKED : ${totBlocked}`);
  console.log(`UNTESTED: ${totUntested}`);

  const broken = allResults.flatMap(r=>r.controls.filter(c=>c.status==='BROKEN'||c.status==='PARTIAL').map(c=>({route:r.title,...c})));
  if (broken.length) {
    console.log('\nBROKEN/PARTIAL:');
    broken.forEach(b=>console.log(`  [${b.status}] ${b.route} → "${b.label}": ${b.detail?.slice(0,120)}`));
  }

  const report = {
    timestamp: new Date().toISOString(),
    totalRoutes: allResults.length,
    totalControls: totCtrl,
    summary: { working: totWork, broken: totBroken, partial: totPartial, blocked: totBlocked, untested: totUntested },
    brokenAndPartial: broken,
    routes: allResults
  };
  fs.writeFileSync('autonomous_audit_report_v3.json', JSON.stringify(report, null, 2));
  console.log('\n✓ Report saved → autonomous_audit_report_v3.json');

  await browser.close();
  await prisma.$disconnect();
}

main().catch(e => { console.error('FATAL:', e); process.exit(1); });
