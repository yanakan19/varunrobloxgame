// Draws the Tank Duel sheet, play-tanks.png (1024 x 1024, transparent): the sky,
// a toy tank for each side, the barrel, a shell and a puff of dust. The rectangles
// must match src/client/Games/Pictures.luau (a tank is drawn 10 field units wide). A tank's barrel turns about (120, 86).
// Run: node play-tanks.js
const { chromium } = require('playwright');

const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;

const cloud = (x, y, s) => `<g transform="translate(${x} ${y}) scale(${s})"><g fill="#C9E2F7"><ellipse cx="0" cy="12" rx="90" ry="28"/></g><g fill="#fff"><circle cx="-42" cy="4" r="30"/><circle cx="4" cy="-14" r="44"/><circle cx="48" cy="6" r="28"/><ellipse cx="0" cy="10" rx="86" ry="24"/></g></g>`;
const sky = () => '<rect width="1000" height="800" fill="url(#sky)"/>'
  + '<circle cx="806" cy="150" r="96" fill="#FFF3C4" opacity=".45"/><circle cx="806" cy="150" r="54" fill="#FFE68A"/>'
  + cloud(190, 170, 1.1) + cloud(560, 110, 0.7) + cloud(880, 330, 0.8) + cloud(380, 320, 0.55)
  + '<path d="M0 560 Q140 440 300 540 T620 520 T1000 500 V800 H0Z" fill="#A9D3C8"/>'
  + '<path d="M0 640 Q200 540 420 630 T1000 610 V800 H0Z" fill="#8FC4A8"/>';

const COLOURS = { b: ['#7DB6FF', '#2F74D6', '#1A4A96'], r: ['#FF9C90', '#D9483A', '#8E2318'] };
// facing right; yours has a round turret and theirs a square one
function tank(side) {
  const [light, mid, deep] = COLOURS[side];
  let s = '<ellipse cx="120" cy="150" rx="112" ry="9" fill="#000" opacity=".22"/>';
  s += side === 'b'
    ? `<circle cx="116" cy="86" r="40" fill="url(#turret${side})" stroke="${deep}" stroke-width="5"/>`
    : `<rect x="80" y="50" width="72" height="66" rx="10" fill="url(#turret${side})" stroke="${deep}" stroke-width="5"/>`;
  s += `<circle cx="104" cy="${side === 'b' ? 46 : 50}" r="8" fill="${deep}"/>`;
  s += `<path d="M34 98 Q38 86 56 84 H176 Q200 86 214 104 L206 118 H32Z" fill="url(#hull${side})" stroke="${deep}" stroke-width="5" stroke-linejoin="round"/>`;
  s += '<rect x="16" y="110" width="208" height="40" rx="20" fill="#3A3442" stroke="#1C1824" stroke-width="5"/>';
  for (const x of [40, 80, 120, 160, 200]) s += `<circle cx="${x}" cy="130" r="13" fill="#8C8698"/><circle cx="${x}" cy="130" r="5" fill="${light}"/>`;
  s += `<path d="M48 93 H172" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity=".5"/>`;
  return s;
}
const barrel = () => '<rect x="112" y="13" width="96" height="22" rx="6" fill="url(#steel)" stroke="#2A2531" stroke-width="4"/>'
  + '<rect x="196" y="8" width="24" height="32" rx="6" fill="url(#steel)" stroke="#2A2531" stroke-width="4"/>';
const shell = () => '<circle cx="32" cy="32" r="26" fill="url(#ball)" stroke="#1C1824" stroke-width="4"/>';
const puff = () => [[80, 92, 46], [44, 100, 32], [118, 98, 34], [62, 58, 30], [104, 56, 34], [30, 66, 16], [136, 62, 14]]
  .map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}" fill="url(#dust)"/>`).join('');

(async () => {
  let defs = grad('sky', [[0, '#5FA8EE'], [0.55, '#A9D8FA'], [1, '#E4F4FF']])
    + grad('steel', [[0, '#D8DCE6'], [1, '#6B6E7C']])
    + grad('ball', [[0, '#B9BEC9'], [1, '#353241']], 'cx=".36" cy=".32" r=".75"', 'radial')
    + grad('dust', [[0, '#E9D3AC', 0.95], [0.7, '#C9A978', 0.85], [1, '#B8955F', 0]], 'cx=".45" cy=".4" r=".6"', 'radial');
  for (const [side, [light, mid, deep]] of Object.entries(COLOURS)) {
    defs += grad(`hull${side}`, [[0, light], [1, mid]]) + grad(`turret${side}`, [[0, light], [0.55, mid], [1, deep]], 'cx=".38" cy=".3" r=".8"', 'radial');
  }
  const s = cell(0, 0, 1000, 800, sky()) + cell(0, 820, 240, 160, tank('b'))
    + cell(250, 820, 240, 160, `<g transform="translate(240 0) scale(-1 1)">${tank('r')}</g>`)
    + cell(500, 820, 224, 48, barrel()) + cell(740, 820, 64, 64, shell()) + cell(820, 820, 160, 160, puff());
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<style>*{margin:0}</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
  await page.screenshot({ path: `${__dirname}/play-tanks.png`, omitBackground: true });
  await browser.close();
})();
