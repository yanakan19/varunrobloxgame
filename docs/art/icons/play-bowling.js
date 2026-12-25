// Draws the Bowling sheet, play-bowling.png (1024 x 1024, transparent): the lane seen
// from behind, a pin standing and lying, and the ball. The rectangles must match
// src/client/Games/Pictures.luau and the lane's shape BowlingView.luau.
// Run: node play-bowling.js
const { chromium } = require('playwright');

const n2 = (v) => Math.round(v * 100) / 100;
const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;
const noise = (id, f, rgb, k, off, seed) =>
  `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="${f}" numOctaves="3" seed="${seed}"/><feColorMatrix values="0 0 0 0 ${rgb[0]} 0 0 0 0 ${rgb[1]} 0 0 0 0 ${rgb[2]} ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;

// the lane, 600 x 960; the same projection as the view
const W = 600, H = 960, HALF = 30, DECK = 330, NEAR = -30, FAR = 418, LANE = 21;
const down = (y) => (y < DECK ? 0.98 - ((y - NEAR) / (DECK - NEAR)) * 0.62 : 0.36 - ((y - DECK) / (FAR - DECK)) * 0.28);
const narrow = (y) => 0.64 + (0.36 * (down(y) - 0.08)) / 0.9;
const at = (x, y) => [n2(W * (0.5 + (x * narrow(y)) / (2 * HALF))), n2(H * down(y))];
// a strip along the lane between two x, from y0 to y1
const strip = (x0, x1, y0 = NEAR, y1 = FAR) => `M${at(x0, y0)} L${at(x0, DECK)} L${at(x0, y1)} L${at(x1, y1)} L${at(x1, DECK)} L${at(x1, y0)}Z`;
const poly = (d, fill, extra = '') => `<path d="${d}" fill="${fill}" ${extra}/>`;

function lane() {
  const [L, T] = at(-28.5, FAR), [R] = at(28.5, FAR);
  // the pit and the hood above it
  let s = `<rect x="${L}" y="6" width="${R - L}" height="${T + 20}" rx="18" fill="#17121F"/><rect x="${L + 14}" y="14" width="${R - L - 28}" height="${T * 0.42}" rx="10" fill="#3A2B6B"/>`
    + `<rect x="${L + 14}" y="${14 + T * 0.42 - 6}" width="${R - L - 28}" height="6" fill="#FFD84D"/>`;
  // side boards, gutters, lane
  s += poly(strip(-28.5, 28.5), '#3B2A55') + poly(strip(-28.5, -27), '#6B53A8') + poly(strip(27, 28.5), '#6B53A8');
  [-1, 1].forEach((side) => {
    s += poly(strip(side * 21.3, side * 26.6), '#211A2C') + poly(strip(side * 23, side * 24.8), '#3D3450');
  });
  s += poly(strip(-LANE - 0.4, LANE + 0.4), 'url(#maple)');
  // boards
  for (let i = 0; i < 21; i++) {
    const x = -LANE + i * 2;
    if (i % 3 !== 1) s += poly(strip(x, x + 2), i % 2 ? '#8A4A16' : '#FFF3D0', `opacity="${[0.1, 0.16, 0.07, 0.2][i % 4]}"`);
    s += `<path d="M${at(x, NEAR)} L${at(x, DECK)} L${at(x, FAR)}" fill="none" stroke="#6E3B12" stroke-width="1" opacity=".35"/>`;
  }
  s += poly(strip(-LANE, LANE), '#000', 'filter="url(#grain)" opacity=".5"');
  // the approach, the foul line, the oil's shine
  s += poly(strip(-LANE, LANE, NEAR, 0), '#7A4318', 'opacity=".3"');
  s += poly(strip(-LANE, LANE, -1.6, 1.6), '#C8322B');
  s += poly(strip(-9, -2, 4, 300), '#fff', 'opacity=".09"') + poly(strip(3, 6, 4, 300), '#fff', 'opacity=".07"');
  // spots and arrows
  [-15, -9, -3, 3, 9, 15].forEach((x) => { const [a, b] = at(x, 55); s += `<circle cx="${a}" cy="${b}" r="4" fill="#5A2E0C"/>`; });
  [-15, -10, -5, 0, 5, 10, 15].forEach((x) => {
    const y = 165 - Math.abs(x) * 2;
    s += poly(`M${at(x - 1.1, y - 9)} L${at(x, y + 9)} L${at(x + 1.1, y - 9)}Z`, x === 0 ? '#8C2A1E' : '#5A2E0C');
  });
  // where the pins stand
  [[0, 0], [-6, 1], [6, 1], [-12, 2], [0, 2], [12, 2], [-18, 3], [-6, 3], [6, 3], [18, 3]].forEach(([x, row]) => {
    const [a, b] = at(x, 360 + row * 10.392);
    s += `<ellipse cx="${a}" cy="${b}" rx="11" ry="6" fill="#5A2E0C" opacity=".35"/>`;
  });
  return s;
}

// a pin standing, 120 x 270, its foot in the lower 120 x 120
const PIN = 'M60 6 C40 6 33 22 35 40 C37 56 43 68 42 84 C41 108 10 140 8 180 C6 218 22 250 32 262 Q60 272 88 262 C98 250 114 218 112 180 C110 140 79 108 78 84 C77 68 83 56 85 40 C87 22 80 6 60 6Z';
const pin = () => `<path d="${PIN}" fill="url(#ivory)" stroke="#3A2E2A" stroke-width="4"/>`
  + `<clipPath id="pc"><path d="${PIN}"/></clipPath><g clip-path="url(#pc)"><rect x="0" y="72" width="120" height="9" fill="#C8322B"/><rect x="0" y="89" width="120" height="9" fill="#C8322B"/><path d="${PIN}" fill="url(#side)"/></g>`
  + `<ellipse cx="47" cy="30" rx="8" ry="13" fill="#fff" opacity=".9"/><ellipse cx="34" cy="178" rx="9" ry="36" fill="#fff" opacity=".75" transform="rotate(8 34 178)"/>`;

const ball = () => `<circle cx="100" cy="100" r="96" fill="url(#ball)" stroke="#0E2A5C" stroke-width="5"/>`
  + `<circle cx="100" cy="100" r="92" fill="#000" filter="url(#swirl)" opacity=".35"/>`
  + [[84, 58], [122, 62], [104, 104]].map(([x, y]) => `<ellipse cx="${x}" cy="${y}" rx="13" ry="12" fill="#081430"/><path d="M${x - 11} ${y + 5} Q${x} ${y + 17} ${x + 11} ${y + 5}" fill="none" stroke="#9CC4FF" stroke-width="2.5" opacity=".7"/>`).join('')
  + `<ellipse cx="58" cy="58" rx="26" ry="17" fill="#fff" opacity=".55" transform="rotate(-42 58 58)"/>`;

(async () => {
  const defs = grad('maple', [[0, '#B9792F'], [0.3, '#D89A4B'], [1, '#EDBA6B']])
    + noise('grain', '.35 .006', [0.3, 0.14, 0], 2.4, -0.95, 4) + noise('swirl', '.025', [0.75, 0.9, 1], 3, -1.3, 7)
    + grad('ivory', [[0, '#FFFFFF'], [1, '#EDE6D6']])
    + grad('side', [[0, '#000', 0.16], [0.3, '#000', 0], [0.6, '#000', 0], [1, '#000', 0.3]], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('ball', [[0, '#7FB4FF'], [0.45, '#2F7BEF'], [1, '#123F8C']], 'cx=".38" cy=".32" r=".75"', 'radial');
  let s = cell(0, 0, W, H, lane());
  s += cell(620, 0, 120, 270, pin());
  // lying, head to the right
  s += cell(620, 290, 264, 120, `<g transform="translate(2 120) rotate(-90) scale(1 .96)">${pin().replace(/pc/g, 'pd')}</g>`);
  s += cell(620, 430, 200, 200, ball());
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<style>*{margin:0}</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
  await page.screenshot({ path: `${__dirname}/play-bowling.png`, omitBackground: true });
  await browser.close();
})();
