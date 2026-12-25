// Draws the Darts sheet, play-darts.png (1024 x 1024, transparent): the board,
// a dart stuck in it for each side, and yours in the hand. The rectangles must
// match src/client/Games/Pictures.luau and the ring sizes shared/Games/Darts.
// Run: node play-darts.js
const fs = require('fs');
const { chromium } = require('playwright');

const n2 = (v) => Math.round(v * 100) / 100;
const font = fs.readFileSync(__dirname + '/../../../tests/harness/fonts/nunito-latin-700-normal.woff2').toString('base64');
const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;
const noise = (id, f, rgb, k, off, seed) =>
  `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="${f}" numOctaves="3" seed="${seed}"/><feColorMatrix values="0 0 0 0 ${rgb[0]} 0 0 0 0 ${rgb[1]} 0 0 0 0 ${rgb[2]} ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;

// the board, 800 across; 320 is the outside of the doubles
const NUMBERS = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5];
const R = 320, C = 400;
const BULL = 0.05 * R, OUTER = 0.118 * R, T0 = 0.575 * R, T1 = 0.645 * R, D0 = 0.93 * R;
const at = (deg, r) => [n2(C + r * Math.sin((deg * Math.PI) / 180)), n2(C - r * Math.cos((deg * Math.PI) / 180))];
const bed = (i, a, b, fill) => `<path d="M${at(i * 18 - 9, b)} A${b} ${b} 0 0 1 ${at(i * 18 + 9, b)} L${at(i * 18 + 9, a)} A${a} ${a} 0 0 0 ${at(i * 18 - 9, a)}Z" fill="${fill}"/>`;
function board() {
  const circle = (r, extra) => `<circle cx="${C}" cy="${C}" r="${r}" ${extra}/>`;
  let s = circle(399, 'fill="#15131A"') + circle(394, 'fill="none" stroke="#3B3843" stroke-width="6"');
  NUMBERS.forEach((n, i) => {
    const even = i % 2 === 0;
    const single = even ? '#1C191D' : '#E9D9B2', hot = even ? '#C8322B' : '#1F8A52';
    s += bed(i, OUTER, T0, single) + bed(i, T1, D0, single) + bed(i, T0, T1, hot) + bed(i, D0, R, hot);
  });
  s += circle(OUTER, 'fill="#1F8A52"') + circle(BULL, 'fill="#C8322B"');
  // sisal: fine grain over the beds
  s += circle(R, 'fill="#000" filter="url(#sisal)" opacity=".55"') + circle(R, 'fill="#000" filter="url(#fleck)" opacity=".28"');
  // wires, with a dark edge under each so they stand up
  const wire = (shape) => shape('stroke="#000" stroke-width="3.2" opacity=".45"') + shape('stroke="#D9DDE4" stroke-width="1.6"');
  [BULL, OUTER, T0, T1, D0, R].forEach((r) => { s += wire((a) => circle(r, `fill="none" ${a}`)); });
  for (let i = 0; i < 20; i++) {
    const [x, y] = at(i * 18 + 9, OUTER), [X, Y] = at(i * 18 + 9, R);
    s += wire((a) => `<path d="M${x} ${y} L${X} ${Y}" ${a}/>`);
  }
  NUMBERS.forEach((n, i) => {
    const [x, y] = at(i * 18, 1.125 * R);
    s += `<text x="${x}" y="${y + 1}" font-size="40" text-anchor="middle" dominant-baseline="central" fill="#F2F3F7" style="font-family:N;font-weight:700">${n}</text>`;
  });
  return s + circle(R, 'fill="url(#dome)"');
}

// A dart lying along x with its tip at 0; about 232 long.
function dart(side) {
  const col = side === 'b' ? ['#2F7BEF', '#8DBBFF', '#12448F'] : ['#FF6B5E', '#FFB0A8', '#A92F25'];
  // yours has a round flight, theirs a pointed one
  const wing = side === 'b'
    ? 'M164 -3 C180 -38 220 -40 232 -24 C236 -10 232 -4 224 0 C232 4 236 10 232 24 C220 40 180 38 164 3Z'
    : 'M164 -3 L214 -36 L236 -34 L220 0 L236 34 L214 36 L164 3Z';
  let knurl = '';
  for (let x = 58; x < 108; x += 7) knurl += `<path d="M${x} -10 V10" stroke="#4A4E59" stroke-width="2.4"/>`;
  return `<path d="M0 0 L40 -3.5 V3.5Z" fill="url(#steel)"/>`
    + `<path d="M38 -5 L52 -11 H112 L122 -5 V5 L112 11 H52 L38 5Z" fill="url(#brass)" stroke="#3B3320" stroke-width="1.5"/>${knurl}`
    + `<rect x="120" y="-4.5" width="48" height="9" rx="3" fill="#25222C"/>`
    + `<path d="${wing}" fill="${col[0]}" stroke="${col[2]}" stroke-width="3" stroke-linejoin="round"/>`
    + `<path d="M166 0 L228 0" stroke="${col[1]}" stroke-width="4" stroke-linecap="round"/>`;
}

(async () => {
  const defs = noise('sisal', '.9', [0, 0, 0], 1.6, -0.62, 3) + noise('fleck', '.45', [1, 0.92, 0.7], 1.5, -0.75, 8)
    + grad('dome', [[0, '#fff', 0.1], [0.6, '#fff', 0], [1, '#000', 0.22]], 'cx=".42" cy=".36" r=".68"', 'radial')
    + grad('steel', [[0, '#F4F6FA'], [1, '#777E8C']]) + grad('brass', [[0, '#FFF0B8'], [0.45, '#C9A24A'], [1, '#6E5417']]);
  let s = cell(0, 0, 800, 800, board());
  // stuck in the board: the tip at (30, 30), a soft shadow below it
  const stuck = (side) => `<circle cx="30" cy="30" r="6" fill="#000" opacity=".45"/><g transform="translate(38 52) rotate(45) scale(.92)" opacity=".28"><path d="M0 0 H150" stroke="#000" stroke-width="12" stroke-linecap="round"/></g>`
    + `<g transform="translate(30 30) rotate(45) scale(.87)">${dart(side)}</g>`;
  s += cell(812, 0, 200, 200, stuck('b')) + cell(812, 204, 200, 200, stuck('r'));
  s += cell(812, 408, 100, 300, `<g transform="translate(50 6) rotate(90) scale(1.22 1.25)">${dart('b')}</g>`);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<style>@font-face{font-family:N;src:url(data:font/woff2;base64,${font})}*{margin:0}</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
  await page.evaluate(() => document.fonts.ready);
  await page.screenshot({ path: `${__dirname}/play-darts.png`, omitBackground: true });
  await browser.close();
})();
