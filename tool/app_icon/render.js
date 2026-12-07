// Renders the app icon SVG to PNGs for tool/app_icon/generate.py, which
// sends {svg, jobs: [{out, size, shape}]} on stdin. Needs Playwright.
const { chromium } = require('playwright');

const views = {
  circle: { box: '18 18 72 72', radius: '50%' },
  rounded: { box: '18 18 72 72', radius: '22%' },
  maskable: { box: '13 13 82 82', radius: '0' },
  // iOS draws its own rounded corners, and wants a square with no
  // transparency.
  square: { box: '18 18 72 72', radius: '0' },
  // macOS icons sit inside their canvas with a margin, on Apple's icon grid:
  // an 824/1024 rounded square with a soft shadow.
  macos: { box: '18 18 72 72', radius: '22.5%', inset: 100 / 1024 },
};

(async () => {
  let input = '';
  for await (const chunk of process.stdin) input += chunk;
  const { svg, jobs } = JSON.parse(input);
  const browser = await chromium.launch();
  const page = await browser.newPage();
  for (const { out, size, shape } of jobs) {
    const view = views[shape];
    const margin = Math.round(size * (view.inset ?? 0));
    const inner = size - 2 * margin;
    const shadow = view.inset
      ? `box-shadow:0 ${size * 0.01}px ${size * 0.02}px rgba(0,0,0,0.3);`
      : '';
    const icon = svg
      .replace('viewBox="0 0 108 108"', `viewBox="${view.box}" width="${inner}" height="${inner}"`);
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(
      `<body style="margin:0;padding:${margin}px;background:transparent">` +
      `<div style="width:${inner}px;height:${inner}px;border-radius:${view.radius};overflow:hidden;${shadow}">` +
      `${icon.replace('<svg ', '<svg style="display:block" ')}</div></body>`);
    await page.screenshot({ path: out, omitBackground: true });
    console.log(`${out} (${size} px)`);
  }
  await browser.close();
})();
