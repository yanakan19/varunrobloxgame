// The profile picture for TikTok and Instagram: node docs/art/social-avatar.js
// Both apps crop to a circle, so everything sits well inside it.
const fs = require('fs');
const { chromium } = require('playwright');
const { buddy } = require('./store-art.js');

const K = '#241640';
const S = 1080;
const font = fs.readFileSync(__dirname + '/node_modules/@fontsource/lilita-one/files/lilita-one-latin-400-normal.woff2').toString('base64');
const rays = Array.from({ length: 16 }, (_, i) => {
  const a = (i * Math.PI) / 8;
  const b = a + Math.PI / 16;
  const at = (t) => `${540 + Math.cos(t) * 900} ${540 + Math.sin(t) * 900}`;
  return `<path d="M540 540 L${at(a)} L${at(b)} Z" fill="#6a3cd8"/>`;
}).join('');
const face = (x, colour, side) => `<div style="position:absolute;left:${x}px;top:${430}px;transform:translate(-50%,-50%);line-height:0">${buddy(215, colour, side)}</div>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: S, height: S } });
  await page.setContent(`<style>@font-face{font-family:L;src:url(data:font/woff2;base64,${font})}*{margin:0}body{width:${S}px;height:${S}px;overflow:hidden;background:#5a2fc2;font-family:L}</style>
<svg style="position:absolute;inset:0" width="${S}" height="${S}">${rays}</svg>
${face(318, '#4b93ff', 'l')}${face(762, '#ff6b5e', 'r')}
<div style="position:absolute;top:700px;width:100%;text-align:center;font-size:150px;line-height:1;color:#ffd84d;-webkit-text-stroke:24px ${K};paint-order:stroke fill;text-shadow:0 10px 0 #150a2c">QUICK PLAY</div>`);
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: __dirname + '/social-avatar.png' });
  await browser.close();
})();
