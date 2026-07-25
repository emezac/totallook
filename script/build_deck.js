const puppeteer = require('/Users/admin/.npm/_npx/e0d73ab2e0dfa94b/node_modules/puppeteer-core');
const path = require('path');

(async () => {
  const browser = await puppeteer.launch({
    executablePath: '/Users/admin/.cache/puppeteer/chrome/mac_arm-127.0.6533.88/chrome-mac-arm64/Google Chrome for Testing.app/Contents/MacOS/Google Chrome for Testing',
    headless: true
  });
  const page = await browser.newPage();
  await page.setViewport({ width: 1280, height: 720, deviceScaleFactor: 2 });
  await page.goto('file://' + path.join(__dirname, '../PITCH_DECK.html'), { waitUntil: 'networkidle0' });
  
  // Render PDF
  await page.pdf({
    path: path.join(__dirname, '../PITCH_DECK.pdf'),
    printBackground: true,
    width: '1280px',
    height: '720px',
    margin: { top: 0, right: 0, bottom: 0, left: 0 }
  });

  // Render PNGs for each slide
  const slides = await page.$$('.slide');
  for (let i = 0; i < slides.length; i++) {
    const num = String(i + 1).padStart(3, '0');
    await slides[i].screenshot({ path: path.join(__dirname, `../PITCH_DECK.${num}.png`) });
  }

  await browser.close();
  console.log('SUCCESS: Pure HTML PITCH_DECK.pdf and PNG previews generated!');
})();
