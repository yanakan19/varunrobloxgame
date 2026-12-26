// Draws the Block Tower sheet, play-blocktower.png (1024 x 1024, transparent):
// three wooden block fronts (384 x 144) and the table the tower stands on
// (1024 x 96). The rectangles must match src/client/Games/Pictures.luau.
// Run: node play-blocktower.js
const { chromium } = require('playwright');

const grad = (id, stops) =>
  `<linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1">${stops.map(([o, c]) => `<stop offset="${o}" stop-color="${c}"/>`).join('')}</linearGradient>`;
// long stretched noise reads as wood grain
const grain = (id, seed, k, off) =>
  `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="0.006 0.11" numOctaves="4" seed="${seed}"/><feColorMatrix values="0 0 0 0 0.45 0 0 0 0 0.22 0 0 0 0 0.05 ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;

const WOODS = [
  ['#F4CF92', '#E2AD66', '#C98E4C'],
  ['#EBBE7C', '#D69A52', '#B97C3C'],
  ['#E0AC68', '#C68842', '#A86C31'],
];
function block(i, y) {
  const [a, b, c] = WOODS[i];
  const shape = 'x="3" y="3" width="378" height="138" rx="16"';
  let s = grad('w' + i, [[0, a], [0.55, b], [1, c]]) + grain('g' + i, 11 + i * 7, 2.6, -1.05);
  s += `<rect ${shape} fill="url(#w${i})"/><rect ${shape} filter="url(#g${i})"/>`;
  // a knot, the lit top edge and the shaded foot
  const kx = [262, 118, 205][i], ky = [86, 62, 96][i];
  s += [22, 14, 6].map((r) => `<ellipse cx="${kx}" cy="${ky}" rx="${r * 1.7}" ry="${r * 0.6}" fill="none" stroke="#8A5522" stroke-width="3" opacity=".45"/>`).join('');
  s += `<rect x="12" y="8" width="360" height="18" rx="9" fill="#FFF0CC" opacity=".6"/>`;
  s += `<rect x="12" y="120" width="360" height="17" rx="8" fill="#6E3F17" opacity=".35"/>`;
  s += `<rect ${shape} fill="none" stroke="#5B3312" stroke-width="5"/>`;
  return `<svg x="0" y="${y}" width="384" height="144">${s}</svg>`;
}
const table = `<svg x="0" y="480" width="1024" height="96">${grad('t', [[0, '#9A6434'], [1, '#5E3818']])}${grain('tg', 31, 2.2, -0.9)}
<rect x="4" y="4" width="1016" height="88" rx="24" fill="url(#t)"/><rect x="4" y="4" width="1016" height="88" rx="24" filter="url(#tg)"/>
<rect x="24" y="10" width="976" height="14" rx="7" fill="#D9A66C" opacity=".7"/><rect x="4" y="4" width="1016" height="88" rx="24" fill="none" stroke="#3D220C" stroke-width="6"/></svg>`;

(async () => {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">${[0, 1, 2].map((i) => block(i, i * 160)).join('')}${table}</svg>`;
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<body style="margin:0">${svg}</body>`);
  await page.screenshot({ path: `${__dirname}/play-blocktower.png`, omitBackground: true });
  await browser.close();
})();
