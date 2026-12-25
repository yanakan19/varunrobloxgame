// Draws flairs-1.png (4 x 4 cells of 256 px, transparent) from ../flairs.js. The
// order must match src/client/Ui/Images.luau. A light edge keeps the dark outline
// visible on the dark theme. Needs docs/art/node_modules.
const { chromium } = require('playwright');
const { flair, ids } = require('../flairs.js');
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  const r = 7, edge = Array.from({ length: 16 }, (_, i) => { const a = i * Math.PI / 8; return `${(r * Math.cos(a)).toFixed(1)}px ${(r * Math.sin(a)).toFixed(1)}px`; });
  const layer = (id, at, white) => `<div style="position:absolute;left:0;top:0;transform:translate(${at});${white ? 'filter:brightness(0) invert(1)' : ''}">${flair(id, 216)}</div>`;
  await page.setContent(`<style>*{margin:0}svg{display:block;overflow:visible}body{width:1024px;display:flex;flex-wrap:wrap}</style>` + ids.map(id =>
    `<div style="width:256px;height:256px;padding:20px;box-sizing:border-box"><div style="position:relative">${edge.map(e => layer(id, e.replace(' ', ','), true)).join('')}${layer(id, '0,0')}</div></div>`).join(''));
  await page.screenshot({ path: `${__dirname}/flairs-1.png`, omitBackground: true });
  await browser.close();
})();
