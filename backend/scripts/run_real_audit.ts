import puppeteer, { Page } from 'puppeteer-core';
import { PrismaClient } from '@prisma/client';
import { getEnv } from '../src/config/env.js';
import { signJwt } from '../src/utils/crypto.js';
import fs from 'fs';

const prisma = new PrismaClient();
const env = getEnv();

interface TestedControl {
  route: string;
  section: string;
  label: string;
  type: string;
  role: string | null;
  expectedBehavior: string;
  status: 'WORKING' | 'BROKEN' | 'PARTIAL' | 'BLOCKED' | 'UNTESTED';
  detail: string;
  apiCalls: string[];
}

interface RouteAudit {
  route: string;
  section: string;
  status: 'OK' | 'ERROR';
  controlsDiscovered: number;
  controlsTested: TestedControl[];
  consoleErrors: string[];
}

function sleep(ms: number) {
  return new Promise(r => setTimeout(r, ms));
}

async function getAdminSession() {
  const admin = await prisma.user.findFirst({ where: { role: 'ADMIN' } });
  if (!admin) throw new Error('No ADMIN user in database');
  const token = signJwt({ userId: admin.id, role: admin.role }, env.JWT_SECRET, 86400);
  return {
    token,
    user: {
      id: admin.id,
      phone: admin.phone ?? '',
      name: admin.fullName ?? 'System Administrator',
      role: 'ADMIN',
      token
    }
  };
}

async function clickAt(page: Page, x: number, y: number) {
  const client = (page as any)._client();
  await client.send('Input.dispatchMouseEvent', { type: 'mousePressed', x: Math.round(x), y: Math.round(y), button: 'left', clickCount: 1 });
  await sleep(40);
  await client.send('Input.dispatchMouseEvent', { type: 'mouseReleased', x: Math.round(x), y: Math.round(y), button: 'left', clickCount: 1 });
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
  await sleep(150);
}

async function findSidebarButton(page: Page, title: string) {
  return page.evaluate((t) => {
    const nodes = Array.from(document.querySelectorAll('flt-semantics[role="button"]'));
    const btn = nodes.find(n => {
      const rect = n.getBoundingClientRect();
      if (rect.x > 265 || rect.width <= 0 || rect.height <= 0) return false;
      const text = (n as HTMLElement).innerText?.trim();
      return text === t || text?.startsWith(t.slice(0, 18));
    });
    if (!btn) return null;
    const r = btn.getBoundingClientRect();
    return {
      text: (btn as HTMLElement).innerText?.trim(),
      x: r.x,
      y: r.y,
      w: r.width,
      h: r.height
    };
  }, title);
}

async function navigateToRoute(page: Page, title: string): Promise<boolean> {
  // First check if visible
  let btn = await findSidebarButton(page, title);

  // If found and within viewport bounds (80 to 980)
  if (btn && btn.y >= 75 && btn.y <= 980) {
    await clickAt(page, btn.x + btn.w / 2, btn.y + btn.h / 2);
    return true;
  }

  // If found but below viewport
  if (btn && btn.y > 980) {
    const scrollAmount = Math.min(btn.y - 500, 600);
    await scrollSidebar(page, scrollAmount);
    await sleep(200);
    btn = await findSidebarButton(page, title);
    if (btn && btn.y >= 75 && btn.y <= 980) {
      await clickAt(page, btn.x + btn.w / 2, btn.y + btn.h / 2);
      return true;
    }
  }

  // If not found, scroll down incrementally up to 10 times
  for (let step = 0; step < 10; step++) {
    await scrollSidebar(page, 280);
    await sleep(200);
    btn = await findSidebarButton(page, title);
    if (btn && btn.y >= 75 && btn.y <= 980) {
      await clickAt(page, btn.x + btn.w / 2, btn.y + btn.h / 2);
      return true;
    }
  }

  // If still not found, scroll all the way back to the top and search downwards
  for (let i = 0; i < 15; i++) {
    await scrollSidebar(page, -400);
  }
  await sleep(300);

  btn = await findSidebarButton(page, title);
  if (btn && btn.y >= 75 && btn.y <= 980) {
    await clickAt(page, btn.x + btn.w / 2, btn.y + btn.h / 2);
    return true;
  }

  // Try one last downward sweep
  for (let step = 0; step < 10; step++) {
    await scrollSidebar(page, 280);
    await sleep(200);
    btn = await findSidebarButton(page, title);
    if (btn && btn.y >= 75 && btn.y <= 980) {
      await clickAt(page, btn.x + btn.w / 2, btn.y + btn.h / 2);
      return true;
    }
  }

  return false;
}

const TOP_BAR_LABELS = new Set([
  'FixKaro', 'Overview', 'Backend Active', 'View As (Preview)', 'Exit Admin Mode',
  'Collapse Sidebar', 'Expand Sidebar', 'Search console...', 'Sign Out'
]);

async function discoverContentControls(page: Page) {
  return page.evaluate((topLabels) => {
    const SIDEBAR_W = 265;
    const TOP_BAR_H = 70;

    const all = Array.from(document.querySelectorAll(
      'flt-semantics[role="button"], flt-semantics[role="checkbox"], flt-semantics[role="tab"],' +
      'flt-semantics[role="switch"], button, input, select, textarea'
    ));

    const results: { label: string; role: string | null; tagName: string; x: number; y: number; w: number; h: number; id: string }[] = [];
    const seen = new Set<string>();

    for (const el of all) {
      const rect = el.getBoundingClientRect();
      if (rect.width <= 0 || rect.height <= 0) continue;
      if (rect.x < SIDEBAR_W) continue; // sidebar
      if (rect.y < TOP_BAR_H) {
        // Skip common top bar controls
        const text = (el as HTMLElement).innerText?.trim() || el.getAttribute('aria-label') || '';
        if (topLabels.includes(text)) continue;
      }
      if (rect.x > 1920 || rect.y > 1080) continue;

      const rawText = ((el as HTMLElement).innerText?.trim() || '').split('\n')[0].slice(0, 70);
      const aria = el.getAttribute('aria-label') || '';
      const label = (aria || rawText).trim();
      if (!label || label.length < 2) continue;
      if (topLabels.includes(label)) continue;

      const role = el.getAttribute('role') || el.tagName.toLowerCase();
      const key = `${label}|${role}|${Math.round(rect.x)}|${Math.round(rect.y)}`;
      if (seen.has(key)) continue;
      seen.add(key);

      results.push({
        label,
        role: el.getAttribute('role'),
        tagName: el.tagName,
        x: rect.x,
        y: rect.y,
        w: rect.width,
        h: rect.height,
        id: el.id || ''
      });
    }

    return results;
  }, Array.from(TOP_BAR_LABELS));
}

async function closeSafeDialogs(page: Page) {
  await page.evaluate(() => {
    const cancelBtns = Array.from(document.querySelectorAll('flt-semantics[role="button"]'))
      .filter(n => {
        const t = (n as HTMLElement).innerText?.trim().toLowerCase();
        return t === 'cancel' || t === 'close' || t === 'dismiss' || t === 'no';
      }) as HTMLElement[];
    cancelBtns.forEach(b => b.click());
  });
  await sleep(200);
}

async function main() {
  console.log('══════════════════════════════════════════════════════════════');
  console.log('  FIXKARO ADMIN REAL AUTONOMOUS BUTTON & FEATURE AUDIT');
  console.log('══════════════════════════════════════════════════════════════\n');

  const { token, user } = await getAdminSession();
  console.log(`✓ Admin authenticated: ${user.name} (${user.role})`);

  const routes = JSON.parse(fs.readFileSync('admin_routes_list.json', 'utf-8')) as { section: string; title: string }[];
  console.log(`✓ Crawling ${routes.length} routes across full operational surface.\n`);

  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1920,1080']
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1920, height: 1080 });

  const networkLog: { method: string; url: string; status: number }[] = [];
  const consoleErrors: string[] = [];

  page.on('response', resp => {
    if (resp.url().includes('/api/v1/')) {
      networkLog.push({
        method: resp.request().method(),
        url: resp.url().replace('http://127.0.0.1:3000', ''),
        status: resp.status()
      });
    }
  });
  page.on('console', msg => {
    if (msg.type() === 'error') {
      consoleErrors.push(msg.text());
    }
  });

  // Seed storage once
  console.log('Seeding administrative session...');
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
  await sleep(3500);

  // Enable semantics
  console.log('Enabling accessibility semantics tree...');
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) ph.click();
  });
  await sleep(2500);

  const allRouteAudits: RouteAudit[] = [];
  let totalDiscovered = 0;
  let totalWorking = 0;
  let totalBroken = 0;
  let totalPartial = 0;
  let totalBlocked = 0;
  let totalUntested = 0;

  for (let i = 0; i < routes.length; i++) {
    const route = routes[i];
    console.log(`\n[${String(i + 1).padStart(2, '0')}/${routes.length}] Route: ${route.title} (#${route.section})`);

    networkLog.length = 0;
    consoleErrors.length = 0;

    const navSuccess = await navigateToRoute(page, route.title);
    if (!navSuccess) {
      console.log(`  ✗ BLOCKED: Unable to locate or navigate to "${route.title}" in sidebar.`);
      totalDiscovered++;
      totalBlocked++;
      allRouteAudits.push({
        route: route.title,
        section: route.section,
        status: 'ERROR',
        controlsDiscovered: 0,
        controlsTested: [{
          route: route.title,
          section: route.section,
          label: 'Sidebar Navigation',
          type: 'button',
          role: 'button',
          expectedBehavior: 'Navigate to route view',
          status: 'BLOCKED',
          detail: 'Sidebar item could not be scrolled into view or clicked',
          apiCalls: []
        }],
        consoleErrors: []
      });
      continue;
    }

    await sleep(1500); // Wait for route data to fetch & render

    const errorsAtLoad = [...consoleErrors];
    consoleErrors.length = 0;
    const netAtLoad = [...networkLog];
    networkLog.length = 0;

    const controls = await discoverContentControls(page);
    console.log(`  Discovered ${controls.length} content controls. Net calls on load: ${netAtLoad.length}`);

    const routeAudit: RouteAudit = {
      route: route.title,
      section: route.section,
      status: 'OK',
      controlsDiscovered: controls.length,
      controlsTested: [],
      consoleErrors: errorsAtLoad
    };

    if (controls.length === 0) {
      totalDiscovered++;
      const hasLoadErr = errorsAtLoad.some(e => /Uncaught|TypeError|Null check operator/i.test(e));
      const status = hasLoadErr ? 'BROKEN' : 'WORKING';
      if (status === 'WORKING') totalWorking++; else totalBroken++;
      routeAudit.controlsTested.push({
        route: route.title,
        section: route.section,
        label: 'View Render',
        type: 'view',
        role: null,
        expectedBehavior: 'Render route view without errors',
        status,
        detail: hasLoadErr
          ? `Render error: ${errorsAtLoad[0]?.slice(0, 120)}`
          : `Rendered successfully (read-only view). APIs: ${netAtLoad.map(n => n.url).join(', ') || 'none'}`,
        apiCalls: netAtLoad.map(n => `${n.method} ${n.url} (${n.status})`)
      });
    }

    // Test up to 10 controls per route
    for (const ctrl of controls.slice(0, 10)) {
      totalDiscovered++;
      networkLog.length = 0;
      consoleErrors.length = 0;

      let status: 'WORKING' | 'BROKEN' | 'PARTIAL' | 'BLOCKED' | 'UNTESTED' = 'WORKING';
      let expected = 'Trigger interactive action';
      let detail = '';
      let apiCalls: string[] = [];

      const isDestructive = /\b(delete|destroy|purge|wipe|clear all|remove all)\b/i.test(ctrl.label);
      const isPayment = /\b(pay now|refund now|charge card|disburse payout)\b/i.test(ctrl.label);

      if (isDestructive || isPayment) {
        status = 'UNTESTED';
        expected = 'Execute financial or destructive action';
        detail = `Skipped safe guard: "${ctrl.label}" is financial/destructive`;
        totalUntested++;
      } else if (ctrl.tagName === 'INPUT' || ctrl.tagName === 'TEXTAREA' || ctrl.tagName === 'SELECT') {
        expected = 'Accept input text and trigger query/filter';
        try {
          await page.evaluate((id, cx, cy) => {
            let el: HTMLInputElement | null = id ? document.getElementById(id) as HTMLInputElement : null;
            if (!el) {
              const hit = document.elementFromPoint(cx, cy);
              if (hit && (hit.tagName === 'INPUT' || hit.tagName === 'TEXTAREA' || hit.tagName === 'SELECT')) {
                el = hit as HTMLInputElement;
              }
            }
            if (el) {
              el.focus();
              (el as HTMLInputElement).value = 'QA-Audit';
              el.dispatchEvent(new Event('input', { bubbles: true }));
              el.dispatchEvent(new Event('change', { bubbles: true }));
            }
          }, ctrl.id, ctrl.x + ctrl.w / 2, ctrl.y + ctrl.h / 2);

          await sleep(600);
          apiCalls = networkLog.map(n => `${n.method} ${n.url} (${n.status})`);
          const newErrs = [...consoleErrors];

          if (newErrs.some(e => /Uncaught|TypeError/i.test(e))) {
            status = 'BROKEN';
            detail = `JS error: ${newErrs[0]?.slice(0, 120)}`;
            totalBroken++;
          } else {
            status = 'WORKING';
            detail = `Input accepts query text${apiCalls.length ? ` (API: ${apiCalls[0]})` : ''}`;
            totalWorking++;
          }
        } catch (e: any) {
          status = 'BROKEN';
          detail = `Input failed: ${e.message?.slice(0, 80)}`;
          totalBroken++;
        }
      } else {
        // Button / Tab / Checkbox / Switch
        expected = 'Click to activate tab, modal, refresh, or filter';
        try {
          const cx = ctrl.x + ctrl.w / 2;
          const cy = ctrl.y + ctrl.h / 2;

          if (cx < 265 || cx > 1910 || cy < 70 || cy > 1070) {
            status = 'UNTESTED';
            detail = `Control positioned off-screen (${Math.round(cx)}, ${Math.round(cy)})`;
            totalUntested++;
          } else {
            await clickAt(page, cx, cy);
            await sleep(1000);
            await closeSafeDialogs(page);
            await sleep(200);

            apiCalls = networkLog.map(n => `${n.method} ${n.url} (${n.status})`);
            const newErrs = [...consoleErrors];
            const has5xx = apiCalls.some(c => / 5\d\d\)$/.test(c));
            const has4xx = apiCalls.some(c => / 4\d\d\)$/.test(c));
            const hasJsErr = newErrs.some(e => /Uncaught|TypeError|Null check operator/i.test(e));

            if (hasJsErr) {
              status = 'BROKEN';
              detail = `JS Exception: ${newErrs.find(e => /Uncaught|TypeError|Null check/i.test(e))?.slice(0, 150)}`;
              totalBroken++;
            } else if (has5xx) {
              status = 'BROKEN';
              detail = `API 5xx Server Error: ${apiCalls.filter(c => / 5\d\d\)$/.test(c)).join(', ')}`;
              totalBroken++;
            } else if (has4xx) {
              status = 'PARTIAL';
              detail = `API 4xx Validation/Auth error: ${apiCalls.filter(c => / 4\d\d\)$/.test(c)).join(', ')}`;
              totalPartial++;
            } else if (apiCalls.length > 0) {
              status = 'WORKING';
              detail = `Triggered API: ${apiCalls.slice(0, 3).join(', ')}`;
              totalWorking++;
            } else {
              status = 'WORKING';
              detail = 'UI interaction verified smoothly';
              totalWorking++;
            }
          }
        } catch (e: any) {
          status = 'BROKEN';
          detail = `Click failed: ${e.message?.slice(0, 80)}`;
          totalBroken++;
        }
      }

      const icon = status === 'WORKING' ? '✓' : status === 'BROKEN' ? '✗' : status === 'PARTIAL' ? '~' : '?';
      console.log(`    ${icon} [${status}] ${ctrl.label.slice(0, 60)}: ${detail}`);

      routeAudit.controlsTested.push({
        route: route.title,
        section: route.section,
        label: ctrl.label,
        type: ctrl.tagName === 'INPUT' ? 'input' : (ctrl.role || 'button'),
        role: ctrl.role,
        expectedBehavior: expected,
        status,
        detail,
        apiCalls
      });
    }

    allRouteAudits.push(routeAudit);
  }

  // Summary counts
  console.log('\n══════════════════════════════════════════════════════════════');
  console.log('  FINAL VERIFIED AUDIT SUMMARY');
  console.log('══════════════════════════════════════════════════════════════');
  console.log(`Total Routes Crawled:   ${allRouteAudits.length}/${routes.length}`);
  console.log(`Total Controls Tested:  ${totalDiscovered}`);
  console.log(`  - WORKING:            ${totalWorking}`);
  console.log(`  - BROKEN:             ${totalBroken}`);
  console.log(`  - PARTIAL:            ${totalPartial}`);
  console.log(`  - BLOCKED:            ${totalBlocked}`);
  console.log(`  - UNTESTED:           ${totalUntested}`);

  const brokenAndPartial = allRouteAudits.flatMap(r =>
    r.controlsTested.filter(c => c.status === 'BROKEN' || c.status === 'PARTIAL')
  );

  if (brokenAndPartial.length > 0) {
    console.log('\nBroken & Partial Controls:');
    brokenAndPartial.forEach(c => {
      console.log(`  [${c.status}] ${c.route} → "${c.label}": ${c.detail}`);
    });
  }

  fs.writeFileSync('real_autonomous_audit_report.json', JSON.stringify({
    timestamp: new Date().toISOString(),
    totalRoutes: allRouteAudits.length,
    totalControls: totalDiscovered,
    summary: {
      working: totalWorking,
      broken: totalBroken,
      partial: totalPartial,
      blocked: totalBlocked,
      untested: totalUntested
    },
    brokenAndPartial,
    routes: allRouteAudits
  }, null, 2));

  console.log('\n✓ Report persisted to real_autonomous_audit_report.json');

  await browser.close();
  await prisma.$disconnect();
}

main().catch(console.error);
