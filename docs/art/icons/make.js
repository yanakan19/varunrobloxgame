// Draws the icon sheets (4 x 4 cells of 256 px, transparent) from ../store-art.js.
// The order must match src/client/Ui/Images.luau. Needs docs/art/node_modules.
const { chromium } = require('playwright');
const { tile } = require('../store-art.js');
const names = ['chess', 'cup', 'pool', 'four', 'stack', 'golf', 'hunt', 'ttt', 'sea', 'math', 'five', 'race', 'dots', 'flags', 'filler', 'guess', 'anag'];
const lilita = require('fs').readFileSync(require.resolve(__dirname + '/../node_modules/@fontsource/lilita-one/files/lilita-one-latin-400-normal.woff2')).toString('base64');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  for (let n = 0; n * 16 < names.length; n++) {
    const cells = names.slice(n * 16, n * 16 + 16).map((id) => `<div style="width:256px;height:256px;display:flex;align-items:center;justify-content:center">${tile(id, 240)}</div>`);
    await page.setContent(`<style>@font-face{font-family:L;src:url(data:font/woff2;base64,${lilita})}*{margin:0}body{width:1024px;display:flex;flex-wrap:wrap}svg text{font-family:L}</style>${cells.join('')}`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: `${__dirname}/games-${n + 1}.png`, omitBackground: true });
  }
  await browser.close();
})();
