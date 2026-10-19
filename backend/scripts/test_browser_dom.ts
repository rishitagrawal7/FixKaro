import puppeteer from 'puppeteer-core';

async function main() {
  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1600,1000']
  });

  const page = await browser.newPage();
  await page.setViewport({ width: 1600, height: 1000 });

  console.log('Navigating to http://localhost:8081 ...');
  await page.goto('http://localhost:8081', { waitUntil: 'networkidle0', timeout: 30000 });

  // Wait a few seconds for Flutter to bootstrap and paint
  await new Promise(r => setTimeout(r, 4000));

  const title = await page.title();
  console.log('Page title:', title);

  console.log('Clicking enable accessibility placeholder via evaluate...');
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) {
      ph.click();
      ph.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  });
  await new Promise(r => setTimeout(r, 3000));

  // Check DOM structure after enabling semantics
  const domSummary = await page.evaluate(() => {
    const fltSemantics = document.querySelectorAll('flt-semantics, [role="button"], button, input, select');
    const buttons = Array.from(fltSemantics).map(el => ({
      tagName: el.tagName,
      role: el.getAttribute('role'),
      ariaLabel: el.getAttribute('aria-label'),
      innerText: (el as HTMLElement).innerText?.trim()?.slice(0, 50),
      id: el.id
    })).filter(b => b.ariaLabel || b.innerText || b.role === 'button');
    return {
      buttonCount: buttons.length,
      sampleButtons: buttons.slice(0, 30)
    };
  });

  console.log('DOM summary after enabling semantics:', JSON.stringify(domSummary, null, 2));

  await page.screenshot({ path: 'admin_audit_screenshot.png' });
  console.log('Screenshot saved to admin_audit_screenshot.png');

  await browser.close();
}

main().catch(console.error);
