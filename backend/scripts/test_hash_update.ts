import puppeteer from 'puppeteer-core';

async function test() {
  const browser = await puppeteer.launch({
    executablePath: 'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
    headless: true,
    args: ['--no-sandbox', '--window-size=1600,1000']
  });
  const page = await browser.newPage();
  await page.goto('http://localhost:8081/#dashboard', { waitUntil: 'networkidle0' });
  await new Promise(r => setTimeout(r, 3000));
  await page.evaluate(() => {
    const ph = document.querySelector('flt-semantics-placeholder') as HTMLElement;
    if (ph) ph.click();
  });
  await new Promise(r => setTimeout(r, 2000));

  console.log('--- Initial page text (first 200 chars) ---');
  let text = await page.evaluate(() => document.body.innerText);
  console.log(text.slice(0, 200));

  console.log('--- Setting window.location.hash = "#queue" ---');
  await page.evaluate(() => { window.location.hash = '#queue'; });
  await new Promise(r => setTimeout(r, 2000));

  text = await page.evaluate(() => document.body.innerText);
  console.log('--- After hash change to #queue (first 200 chars) ---');
  console.log(text.slice(0, 200));
  console.log('Includes "Unassigned Bookings"?:', text.includes('Unassigned Bookings'));
  console.log('Includes "Pending KYC"?:', text.includes('Pending KYC'));

  await browser.close();
}

test().catch(console.error);
