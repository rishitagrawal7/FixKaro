import puppeteer from 'puppeteer-core';

async function main() {
  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--disable-setuid-sandbox', '--window-size=1600,1000']
  });

  const page = await browser.newPage();
  await page.setViewport({ width: 1600, height: 1000 });

  console.log('Navigating to http://localhost:8081/#workers ...');
  await page.goto('http://localhost:8081/#workers', { waitUntil: 'networkidle0', timeout: 30000 });
  await new Promise(r => setTimeout(r, 3000));

  // Enable accessibility
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) {
      ph.click();
      ph.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  });
  await new Promise(r => setTimeout(r, 2000));

  console.log('Finding and clicking "Workers & Partners"...');
  await page.evaluate(() => {
    const nodes = Array.from(document.querySelectorAll('flt-semantics'));
    const btn = nodes.find(n => n.innerText?.includes('Workers & Partners'));
    if (btn) {
      console.log('Found Workers & Partners button, clicking...');
      (btn as HTMLElement).click();
      btn.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    }
  });

  await new Promise(r => setTimeout(r, 4000));

  // Extract all interactive controls in the page
  const controls = await page.evaluate(() => {
    const nodes = document.querySelectorAll('flt-semantics, [role="button"], [role="checkbox"], [role="switch"], [role="tab"], button, input, select');
    return Array.from(nodes).map(el => ({
      tagName: el.tagName,
      role: el.getAttribute('role'),
      ariaLabel: el.getAttribute('aria-label'),
      innerText: (el as HTMLElement).innerText?.trim()?.slice(0, 50),
      id: el.id
    })).filter(b => b.role === 'button' || b.role === 'checkbox' || b.role === 'tab' || b.tagName === 'INPUT' || (b.ariaLabel && b.ariaLabel.length > 0));
  });

  console.log('Discovered controls after clicking Workers & Partners:', controls.length);
  const nonSidebarControls = controls.filter(c => !c.innerText?.includes('FixKaro Admin') && !c.innerText?.includes('Operations Console'));
  console.log('Controls:', JSON.stringify(nonSidebarControls, null, 2));

  await page.screenshot({ path: 'workers_view_screenshot.png' });
  console.log('Screenshot saved to workers_view_screenshot.png');

  await browser.close();
}

main().catch(console.error);
