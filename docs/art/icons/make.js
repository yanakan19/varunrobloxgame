// Draws the icon sheets (4 x 4 cells of 256 px, transparent) from ../store-art.js.
// The order must match src/client/Ui/Images.luau. Needs docs/art/node_modules.
const { chromium } = require('playwright');
const { tile, games } = require('../store-art.js');
const names = ['chess', 'cup', 'pool', 'four', 'stack', 'golf', 'hunt', 'ttt', 'sea', 'math', 'five', 'race', 'dots', 'flags', 'filler', 'guess', 'anag', 't2048', 'uttt', 'link'];
// The third sheet: games added after the first two filled up.
const more = ['penalty', 'mappin', 'darts', 'shapes', 'higher', 'tanks', 'capitals', 'names', 'bowling', 'sudoku', 'backwords', 'oddone', 'elements', 'shuffle', 'coloursort', 'memory'];
const fourth = ['checkers', 'reversi', 'archery', 'emoji', 'animal', 'bits', 'wordcross', 'rescue', 'mines', 'knockout', 'airhockey', 'reaction', 'mancala', 'blocktower'];
const lilita = require('fs').readFileSync(require.resolve(__dirname + '/../node_modules/@fontsource/lilita-one/files/lilita-one-latin-400-normal.woff2')).toString('base64');
// Plain white interface icons, drawn on a 24 grid and tinted in the game. They take
// cells 5 to 16 of the second sheet, in this order (Images.luau, "ui:<name>").
const line = (d) => `<path d="${d}" fill="none" stroke="#fff" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>`;
const star = 'M12 2.5 L15 8.8 L21.8 9.6 L16.8 14.3 L18.1 21 L12 17.6 L5.9 21 L7.2 14.3 L2.2 9.6 L9 8.8 Z';
const ui = [
  '<path d="M6 4.5 Q6 2 8.200 3.300 L20 10.500 Q22.300 12 20 13.500 L8.200 20.700 Q6 22 6 19.500 Z"/>', // play
  '<circle cx="8" cy="8" r="4"/><circle cx="17" cy="9" r="3"/><path d="M1 21 q0-8 7-8 t7 8 z M16 21 q0-5-2-7 q9-3 9 7 z"/>', // social
  '<circle cx="12" cy="7" r="5"/><path d="M3 22 q0-9 9-9 t9 9 z"/>', // profile
  '<path fill-rule="evenodd" d="M10 2h4l.6 3 1.900.8 2.600-1.700 2.800 2.800-1.700 2.600.8 1.900 3 .6v4l-3 .6-.8 1.900 1.700 2.600-2.800 2.800-2.600-1.700-1.900.8-.6 3h-4l-.6-3-1.900-.8-2.600 1.700-2.800-2.800 1.700-2.600-.8-1.900-3-.6v-4l3-.6.8-1.900-1.700-2.600 2.800-2.800 2.600 1.700 1.900-.8z M12 8.500a3.500 3.500 0 1 0 0 7a3.500 3.500 0 1 0 0-7z"/>', // settings
  line('M15 4 L7 12 L15 20'), // back
  line('M5 5 L19 19 M19 5 L5 19'), // close
  `<path d="${star}" stroke="#fff" stroke-width="2" stroke-linejoin="round"/>`, // star
  `<path d="${star}" fill="none" stroke="#fff" stroke-width="2.2" stroke-linejoin="round"/>`, // starOutline
  line('M15 5 L8 12 L15 19'), // arrowLeft
  line('M9 5 L16 12 L9 19'), // arrowRight
  line('M4 12 L10 18 L20 6'), // check
  line('M10 4 a6 6 0 1 0 .1 0 M14.500 14.500 L20 20'), // search
];
const cell = (body) => `<div style="width:256px;height:256px;display:flex;align-items:center;justify-content:center">${body}</div>`;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  for (let n = 0; n * 16 < names.length; n++) {
    const cells = names.slice(n * 16, n * 16 + 16).map((id) => cell(tile(id, 240)));
    if (n === 1) {
      while (cells.length < 4) cells.push(cell(''));
      cells.push(...ui.map((body) => cell(`<svg width="224" height="224" viewBox="0 0 24 24" fill="#fff">${body}</svg>`)));
    }
    await page.setContent(`<style>@font-face{font-family:L;src:url(data:font/woff2;base64,${lilita})}*{margin:0}body{width:1024px;display:flex;flex-wrap:wrap}svg text{font-family:L}</style>${cells.join('')}`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: `${__dirname}/games-${n + 1}.png`, omitBackground: true });
  }
  for (const [n, ids] of [[3, more], [4, fourth]]) {
    await page.setContent(`<style>@font-face{font-family:L;src:url(data:font/woff2;base64,${lilita})}*{margin:0}body{width:1024px;display:flex;flex-wrap:wrap}svg text{font-family:L}</style>${ids.map((id) => cell(games[id] ? tile(id, 240) : '')).join('')}`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: `${__dirname}/games-${n}.png`, omitBackground: true });
  }
  await browser.close();
})();
