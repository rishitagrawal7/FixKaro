/**
 * FixKaro Admin Panel - Comprehensive Button & Feature Audit
 * 
 * Strategy:
 * 1. Seed session localStorage once, navigate to app, enable semantics once
 * 2. For each route: click sidebar item (in-memory nav, semantics preserved), wait for view, discover controls
 * 3. Test each discovered control: click, check API calls, check console errors
 * 4. Track WORKING / BROKEN / PARTIAL / BLOCKED / UNTESTED per control
 * 5. Output JSON report with route-wise breakdown
 */

import puppeteer, { Page, Browser } from 'puppeteer-core';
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

async function sleep(ms: number) {
  return new Promise(r => setTimeout(r, ms));
}

async function getAdminSession() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (!admin) throw new Error('No ADMIN user in DB');
  const token = signJwt({ userId: admin.id, role: admin.role }, env.JWT_SECRET, 86400);
  return {
    token,
    user: { id: admin.id, phone: admin.phone ?? '', name: admin.fullName ?? 'Admin', role: 'ADMIN', token }
  };
}

/** Enable Flutter semantics on the current page */
async function enableSemantics(page: Page) {
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement | null;
    if (ph) {
      ph.click();
      ph.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  });
  await sleep(2500);
}

/** Try to navigate to a route by clicking its sidebar button */
async function navigateToRoute(page: Page, title: string): Promise<boolean> {
  // Try to find & click the sidebar item; scroll if needed
  const clicked = await page.evaluate((t) => {
    const nodes = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
    const btn = nodes.find(n => {
      const text = (n as HTMLElement).innerText?.trim();
      return text === t || text?.startsWith(t.slice(0, 20));
    }) as HTMLElement | undefined;
    if (btn) {
      btn.scrollIntoView({ block: 'center' });
      btn.click();
      btn.dispatchEvent(new MouseEvent('click', { bubbles: true }));
      return true;
    }
    return false;
  }, title);

  if (!clicked) {
    // Try scrolling the sidebar list and retry
    await page.evaluate(() => {
      const list = document.querySelector('flt-semantics[role="group"]');
      if (list) list.scrollTop = list.scrollHeight;
    });
    await sleep(500);
    return await page.evaluate((t) => {
      const nodes = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
      const btn = nodes.find(n => {
        const text = (n as HTMLElement).innerText?.trim();
        return text === t || text?.startsWith(t.slice(0, 15));
      }) as HTMLElement | undefined;
      if (btn) {
        btn.scrollIntoView({ block: 'center' });
        btn.click();
        return true;
      }
      return false;
    }, title);
  }
  return clicked;
}

/** Discover all interactive controls in the main content area (right of sidebar) */
async function discoverControls(page: Page): Promise<Array<{label: string; type: string; x: number; y: number; width: number; height: number; id: string}>> {
  return page.evaluate(() => {
    const SIDEBAR_WIDTH = 280;
    const sidebarKeywords = [
      'FixKaro Admin', 'Operations Console', 'Collapse Sidebar', 'AI Operations Copilot',
      'Analytics Dashboard', 'Action Queue', 'Live Dispatch Board', 'Ops Automation',
      'Approval Engine', 'Support Inbox', 'Customer CRM', 'Loyalty & Growth',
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
      'Audit Logs', 'Incident Management', 'Backend Active', 'Sign Out',
      'AI & DECISION SUPPORT', 'OPERATIONAL CONTROL', 'CUSTOMER & ENGAGEMENT',
      'WORKFORCE & QUALITY', 'FINANCIAL', 'ANALYTICS & INTELLIGENCE', 'CONFIGURATION',
      'API & POLICY CONTROL', 'EXPANSION & GROWTH', 'DATA & INFRASTRUCTURE',
      'PLATFORM CONTROL', 'ADMIN & COMPLIANCE'
    ];

    const elements = Array.from(document.querySelectorAll(
      'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="tab"], flt-semantics[role="switch"], button, input, select, textarea'
    ));

    const results: Array<{label: string; type: string; x: number; y: number; width: number; height: number; id: string}> = [];

    for (const el of elements) {
      const rect = el.getBoundingClientRect();
      if (rect.width <= 0 || rect.height <= 0) continue;
      if (rect.x < SIDEBAR_WIDTH && rect.width < 200) continue; // skip sidebar items

      const text = ((el as HTMLElement).innerText?.trim() || '').replace(/\n.*/s, '').slice(0, 80);
      const ariaLabel = el.getAttribute('aria-label') || '';
      const label = ariaLabel || text;
      const role = el.getAttribute('role') || el.tagName.toLowerCase();
      
      if (!label) continue;
      // Skip sidebar keywords
      if (sidebarKeywords.some(kw => label.includes(kw))) continue;
      // Skip group headers
      if (role === null && el.tagName === 'FLT-SEMANTICS' && !el.getAttribute('role')) {
        // plain text nodes — skip unless interactive keyword present
        const lcLabel = label.toLowerCase();
        const isActionable = lcLabel.includes('refresh') || lcLabel.includes('filter') ||
          lcLabel.includes('add') || lcLabel.includes('create') || lcLabel.includes('export') ||
          lcLabel.includes('save') || lcLabel.includes('search') || lcLabel.includes('approve') ||
          lcLabel.includes('reject') || lcLabel.includes('download') || lcLabel.includes('generate') ||
          lcLabel.includes('run') || lcLabel.includes('delete') || lcLabel.includes('edit') ||
          lcLabel.includes('update') || lcLabel.includes('submit') || lcLabel.includes('send') ||
          lcLabel.includes('import') || lcLabel.includes('reset') || lcLabel.includes('test') ||
          lcLabel.includes('enable') || lcLabel.includes('disable') || lcLabel.includes('view') ||
          lcLabel.includes('details');
        if (!isActionable) continue;
      }

      results.push({
        label: label.slice(0, 80),
        type: role,
        x: Math.round(rect.x),
        y: Math.round(rect.y),
        width: Math.round(rect.width),
        height: Math.round(rect.height),
        id: el.id || ''
      });
    }

    // Deduplicate by label+type
    const seen = new Set<string>();
    return results.filter(c => {
      const key = `${c.label}|${c.type}`;
      if (seen.has(key)) return false;
      seen.add(key);
      return true;
    });
  });
}

/** Click a control by its pixel coordinates using CDP Input.dispatchMouseEvent */
async function clickControl(page: Page, x: number, y: number): Promise<void> {
  const client = (page as any)._client();
  await client.send('Input.dispatchMouseEvent', {
    type: 'mousePressed', x, y, button: 'left', clickCount: 1
  });
  await sleep(50);
  await client.send('Input.dispatchMouseEvent', {
    type: 'mouseReleased', x, y, button: 'left', clickCount: 1
  });
}

/** Close any open dialog/modal safely */
async function closeSafeDialogs(page: Page) {
  await page.evaluate(() => {
    const cancelBtns = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .filter(n => {
        const t = (n as HTMLElement).innerText?.trim().toLowerCase();
        return t === 'cancel' || t === 'close' || t === 'dismiss' || t === 'no';
      }) as HTMLElement[];
    cancelBtns.forEach(b => b.click());
  });
}

async function main() {
  console.log('══════════════════════════════════════════════════════════════');
  console.log('  FIXKARO ADMIN COMPREHENSIVE BUTTON & FEATURE AUDIT v2');
  console.log('══════════════════════════════════════════════════════════════\n');

  const { token, user } = await getAdminSession();
  console.log(`✓ Admin session: ${user.name} (${user.role})`);

  const routes = JSON.parse(fs.readFileSync('admin_routes_list.json', 'utf-8')) as {section: string; title: string}[];
  console.log(`✓ Loaded ${routes.length} routes to audit\n`);

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1920,1080', '--force-device-scale-factor=1']
  });

  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });

  const networkLog: {method: string; url: string; status: number; ts: number}[] = [];
  const allConsoleErrors: string[] = [];

  page.on('response', resp => {
    if (resp.url().includes('/api/v1/')) {
      networkLog.push({ method: resp.request().method(), url: resp.url().replace('http://127.0.0.1:3000', ''), status: resp.status(), ts: Date.now() });
    }
  });
  page.on('console', msg => {
    if (msg.type() === 'error') allConsoleErrors.push(msg.text());
  });

  // ── STEP 1: Seed session & load app ──────────────────────────────────
  console.log('Step 1: Seeding session and loading app...');
  await page.goto('http://localhost:8081', { waitUntil: 'domcontentloaded' });
  await page.evaluate((tok, usr) => {
    localStorage.setItem('flutter.auth_access_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_refresh_token', JSON.stringify(tok));
    localStorage.setItem('flutter.auth_user_data', JSON.stringify(JSON.stringify(usr)));
    localStorage.setItem('auth_access_token', tok);
    localStorage.setItem('auth_refresh_token', tok);
    localStorage.setItem('auth_user_data', JSON.stringify(usr));
  }, token, user);

  await page.goto('http://localhost:8081/#dashboard', { waitUntil: 'networkidle0', timeout: 40000 });
  await sleep(4000);

  // ── STEP 2: Enable semantics (once, persistent) ───────────────────────
  console.log('Step 2: Enabling Flutter accessibility semantics...');
  await enableSemantics(page);

  const afterSemanticsCount = await page.evaluate(() =>
    document.querySelectorAll('flt-semantics[role="button"]').length
  );
  console.log(`✓ Semantics enabled — ${afterSemanticsCount} buttons visible in DOM\n`);

  if (afterSemanticsCount < 5) {
    console.error('ERROR: Semantics not properly enabled. Aborting.');
    await browser.close();
    await prisma.$disconnect();
    process.exit(1);
  }

  // ── STEP 3: Audit each route ──────────────────────────────────────────
  const allRouteResults: RouteResult[] = [];
  let totalControls = 0;
  let totalWorking = 0;
  let totalBroken = 0;
  let totalPartial = 0;
  let totalBlocked = 0;
  let totalUntested = 0;

  for (let i = 0; i < routes.length; i++) {
    const route = routes[i];
    console.log(`[${String(i+1).padStart(2,'0')}/${routes.length}] ${route.title}...`);

    const routeNetStart = networkLog.length;
    const routeErrors: string[] = [];
    allConsoleErrors.length = 0; // reset per route

    // Navigate via sidebar click
    const navOk = await navigateToRoute(page, route.title);
    await sleep(2500);

    // Check if we actually arrived at this route by looking for non-sidebar content
    const routeText = await page.evaluate(() => document.body.innerText?.slice(0, 500) ?? '');

    if (!navOk) {
      console.log(`  ⚠ Sidebar click failed for "${route.title}" — marking as BLOCKED`);
      allRouteResults.push({
        section: route.section,
        title: route.title,
        loadStatus: 'ERROR',
        controlsFound: 0,
        controls: [{ label: 'Sidebar navigation', type: 'button', status: 'BLOCKED', detail: 'Could not find sidebar item in DOM', apiCalls: [] }],
        consoleErrors: []
      });
      totalControls++;
      totalBlocked++;
      continue;
    }

    // Check for console errors after navigation
    const errorsAtLoad = [...allConsoleErrors];
    allConsoleErrors.length = 0;

    // Discover controls in main content
    const discovered = await discoverControls(page);
    const result: RouteResult = {
      section: route.section,
      title: route.title,
      loadStatus: discovered.length > 0 || routeText.length > 50 ? 'OK' : 'STALE',
      controlsFound: discovered.length,
      controls: [],
      consoleErrors: errorsAtLoad
    };

    if (discovered.length === 0) {
      console.log(`  ℹ  No interactive controls found in main area`);
      // The route loaded but has no interactive controls (read-only view)
      result.controls.push({
        label: 'Route load',
        type: 'navigation',
        status: 'WORKING',
        detail: 'Route navigated, view rendered, no interactive controls discovered',
        apiCalls: networkLog.slice(routeNetStart).map(n => `${n.method} ${n.url} (${n.status})`)
      });
      totalControls++;
      totalWorking++;
    } else {
      console.log(`  Found ${discovered.length} controls`);
    }

    // Test up to 12 controls per route
    const toTest = discovered.slice(0, 12);
    for (const ctrl of toTest) {
      totalControls++;
      const ctrlNetStart = networkLog.length;
      const beforeErrors = [...allConsoleErrors];
      allConsoleErrors.length = 0;

      let status: ControlResult['status'] = 'WORKING';
      let detail = '';
      let apiCalls: string[] = [];

      const isInput = ctrl.type === 'input' || ctrl.type === 'textarea' || ctrl.type === 'select';
      const isDestructive = /delete|remove|destroy|purge|wipe|clear all/i.test(ctrl.label);
      const isPayment = /pay|refund|charge|transfer|settle/i.test(ctrl.label);

      if (isDestructive || isPayment) {
        status = 'UNTESTED';
        detail = `Skipped — destructive/payment action: "${ctrl.label}"`;
      } else if (isInput) {
        try {
          const inputId = ctrl.id;
          const testVal = 'QA-Test-2026';
          await page.evaluate((id, val, x, y) => {
            let el: HTMLInputElement | null = null;
            if (id) el = document.getElementById(id) as HTMLInputElement;
            if (!el) {
              // Find by coords — click at element center
              const hit = document.elementFromPoint(x + 5, y + 5);
              if (hit?.tagName === 'INPUT') el = hit as HTMLInputElement;
            }
            if (el) {
              el.focus();
              el.value = val;
              el.dispatchEvent(new Event('input', { bubbles: true }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
            }
          }, inputId, testVal, ctrl.x, ctrl.y);
          await sleep(600);
          apiCalls = networkLog.slice(ctrlNetStart).map(n => `${n.method} ${n.url} (${n.status})`);
          const newErrors = [...allConsoleErrors];
          if (newErrors.some(e => /Uncaught|TypeError|Error/i.test(e))) {
            status = 'BROKEN';
            detail = `Input threw: ${newErrors[0]?.slice(0, 120)}`;
          } else {
            status = 'WORKING';
            detail = `Input accepts text${apiCalls.length ? ', triggered query' : ''}`;
          }
        } catch (e: any) {
          status = 'BROKEN';
          detail = `Input failed: ${e.message?.slice(0, 100)}`;
        }
      } else {
        // Button/tab/checkbox/switch
        try {
          const cx = ctrl.x + Math.floor(ctrl.width / 2);
          const cy = ctrl.y + Math.floor(ctrl.height / 2);

          // Guard: element must still be in viewport
          if (cx < 280 || cy < 60 || cx > 1900 || cy > 1080) {
            status = 'UNTESTED';
            detail = `Off-screen coordinates (${cx},${cy}) — skipped`;
          } else {
            await clickControl(page, cx, cy);
            await sleep(1200);

            // Try to close any opened dialogs safely
            await closeSafeDialogs(page);
            await sleep(300);

            apiCalls = networkLog.slice(ctrlNetStart).map(n => `${n.method} ${n.url} (${n.status})`);
            const newErrors = [...allConsoleErrors];

            const has4xx = apiCalls.some(c => / 4\d\d\)$/.test(c));
            const has5xx = apiCalls.some(c => / 5\d\d\)$/.test(c));
            const hasUncaughtErr = newErrors.some(e => /Uncaught|TypeError|AssertionError|Null check/i.test(e));

            if (hasUncaughtErr) {
              status = 'BROKEN';
              detail = `JS error: ${newErrors.find(e => /Uncaught|TypeError|Null check/i.test(e))?.slice(0, 150)}`;
            } else if (has5xx) {
              status = 'BROKEN';
              detail = `API 5xx: ${apiCalls.filter(c => / 5\d\d\)$/.test(c)).join(', ')}`;
            } else if (has4xx) {
              status = 'PARTIAL';
              detail = `API 4xx (auth/validation): ${apiCalls.filter(c => / 4\d\d\)$/.test(c)).join(', ')}`;
            } else if (apiCalls.length > 0) {
              status = 'WORKING';
              detail = `API call(s): ${apiCalls.join(', ')}`;
            } else {
              status = 'WORKING';
              detail = 'Click processed, no API call (UI-only interaction)';
            }
          }
        } catch (e: any) {
          status = 'BROKEN';
          detail = `Click threw: ${e.message?.slice(0, 120)}`;
        }
      }

      result.controls.push({ label: ctrl.label, type: ctrl.type, status, detail, apiCalls });

      if (status === 'WORKING') totalWorking++;
      else if (status === 'BROKEN') totalBroken++;
      else if (status === 'PARTIAL') totalPartial++;
      else if (status === 'BLOCKED') totalBlocked++;
      else totalUntested++;

      const icon = status === 'WORKING' ? '✓' : status === 'BROKEN' ? '✗' : status === 'PARTIAL' ? '~' : '?';
      console.log(`    ${icon} [${status}] ${ctrl.label.slice(0, 60)}`);
    }

    allRouteResults.push(result);
  }

  // ── STEP 4: Summary ───────────────────────────────────────────────────
  console.log('\n══════════════════════════════════════════════════════════════');
  console.log('  AUDIT COMPLETE');
  console.log('══════════════════════════════════════════════════════════════');
  console.log(`Routes audited : ${allRouteResults.length} / ${routes.length}`);
  console.log(`Total controls : ${totalControls}`);
  console.log(`  WORKING      : ${totalWorking}`);
  console.log(`  BROKEN       : ${totalBroken}`);
  console.log(`  PARTIAL      : ${totalPartial}`);
  console.log(`  BLOCKED      : ${totalBlocked}`);
  console.log(`  UNTESTED     : ${totalUntested}`);

  // Broken/Partial details
  const brokenItems = allRouteResults.flatMap(r => r.controls.filter(c => c.status === 'BROKEN' || c.status === 'PARTIAL').map(c => ({ route: r.title, ...c })));
  if (brokenItems.length) {
    console.log('\nBROKEN / PARTIAL controls:');
    brokenItems.forEach(b => console.log(`  [${b.status}] ${b.route} → ${b.label}: ${b.detail}`));
  }

  const report = {
    timestamp: new Date().toISOString(),
    totalRoutes: allRouteResults.length,
    totalControls,
    summary: { working: totalWorking, broken: totalBroken, partial: totalPartial, blocked: totalBlocked, untested: totalUntested },
    brokenAndPartial: brokenItems,
    routes: allRouteResults
  };

  fs.writeFileSync('autonomous_audit_report_v2.json', JSON.stringify(report, null, 2));
  console.log('\n✓ Full report saved to autonomous_audit_report_v2.json');

  await browser.close();
  await prisma.$disconnect();
}

main().catch(e => { console.error('FATAL:', e); process.exit(1); });
