// Renders the app icon SVG to PNGs for tool/app_icon/generate.py, which
// sends {svg, jobs: [{out, size, shape}]} on stdin. Needs Playwright.
const { chromium } = require('playwright');

const views = {
  circle: { box: '18 18 72 72', radius: '50%' },
  rounded: { box: '18 18 72 72', radius: '22%' },
  maskable: { box: '13 13 82 82', radius: '0' },
};

(async () => {
  let input = '';
  for await (const chunk of process.stdin) input += chunk;
  const { svg, jobs } = JSON.parse(input);
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const { out, size, shape } of jobs) {
    const view = views[shape];
    const icon = svg
      .replace('viewBox="0 0 108 108"', `viewBox="${view.box}" width="${size}" height="${size}"`);
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(
      `<body style="margin:0;background:transparent">` +
      `<div style="width:${size}px;height:${size}px;border-radius:${view.radius};overflow:hidden">` +
      `${icon}</div></body>`);
    await page.screenshot({ path: out, omitBackground: true });
    console.log(`${out} (${size} px)`);
  }
  await browser.close();
})();
