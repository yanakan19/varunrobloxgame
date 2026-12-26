// Draws the Tank Duel sheet, play-tanks.png (1024 x 1024, transparent): the night
// sky, moon and cloud, three obstacles, a toy tank for each side, the barrel, a
// shell and a puff of dust; and play-soil.png (128 x 128), the ground's tile. The rectangles
// must match src/client/Games/Pictures.luau (a tank is drawn 10 field units wide). A tank's barrel turns about (120, 86).
// Run: node play-tanks.js
const { chromium } = require('playwright');

const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;

const cloud = () => '<g fill="#3D4A8C">' + [[90, 82, 48], [150, 60, 58], [212, 86, 40]].map(([x, y, r]) => `<circle cx="${x}" cy="${y}" r="${r}"/>`).join('')
  + '<ellipse cx="150" cy="96" rx="140" ry="30"/></g>';
const sky = () => '<rect width="400" height="400" fill="url(#sky)"/>'
  + [[40, 60], [96, 24], [170, 90], [260, 40], [330, 120], [372, 36], [220, 160], [60, 190]].map(([x, y]) => `<circle cx="${x}" cy="${y}" r="1.4" fill="#fff" opacity=".7"/>`).join('')
  + '<path d="M0 312 Q60 268 130 300 T270 290 T400 282 V400 H0Z" fill="#111945"/>'
  + '<path d="M0 348 Q100 316 200 344 T400 336 V400 H0Z" fill="#0B1134"/>';
const moon = () => '<path d="M58 8 A40 40 0 1 0 82 62 A32 32 0 0 1 58 8Z" fill="#E9ECFF"/>';

// The obstacles, 200 x 680 (10 x 34 field units), our own drawings. The game cuts
// them off from the bottom to the height the match wants, so the tops matter.
const window_ = (x, y) => `<path d="M${x} ${y + 44} V${y + 16} a14 14 0 0 1 28 0 V${y + 44}Z" fill="#141A38"/><rect x="${x - 4}" y="${y + 44}" width="36" height="7" rx="3" fill="#8791B8"/>`;
function tower() {
  let s = '<rect x="6" y="48" width="188" height="632" fill="url(#stone)" stroke="#232A4D" stroke-width="6"/>';
  for (const x of [3, 79, 155]) s += `<rect x="${x}" y="3" width="42" height="46" fill="url(#stone)" stroke="#232A4D" stroke-width="6"/>`;
  s += '<rect x="3" y="44" width="194" height="30" fill="#7C86AD" stroke="#232A4D" stroke-width="6"/>';
  for (let y = 120, i = 0; y < 660; y += 58, i++) s += `<rect x="${24 + (i * 67) % 120}" y="${y}" width="34" height="11" rx="5" fill="#8791B8" opacity=".55"/>`;
  return s + window_(52, 116) + window_(122, 222) + window_(70, 360) + window_(116, 500);
}
function mill() {
  let s = '<path d="M20 110 H180 L197 680 H3Z" fill="url(#brick)" stroke="#2B1D33" stroke-width="6"/>';
  s += '<path d="M8 118 Q100 -34 192 118Z" fill="#8C3F52" stroke="#2B1D33" stroke-width="6"/>';
  for (const [x, y] of [[84, 250], [84, 420]]) s += window_(x, y);
  for (const a of [45, 135, 225, 315]) s += `<g transform="translate(100 112) rotate(${a})"><rect x="14" y="-5" width="104" height="10" fill="#C7B6A0"/><rect x="34" y="5" width="80" height="24" rx="3" fill="#E4D9C6" opacity=".9"/></g>`;
  return s + '<circle cx="100" cy="112" r="15" fill="#2B1D33"/>';
}
function rocks() {
  let s = '';
  for (let i = 0; i < 9; i++) {
    const y = i * 76, dx = i % 2 ? -5 : 5;
    s += `<path d="M${16 + dx} ${y + 8} Q${100} ${y - 6} ${184 + dx} ${y + 10} Q${204 + dx} ${y + 46} ${180 + dx} ${y + 84} Q100 ${y + 96} ${22 + dx} ${y + 82} Q${-4 + dx} ${y + 44} ${16 + dx} ${y + 8}Z" fill="url(#${i % 2 ? 'stone' : 'brown'})" stroke="#2A2236" stroke-width="6"/>`;
    s += `<path d="M${40 + dx} ${y + 24} q40 -10 74 0" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity=".25"/>`;
  }
  return s;
}
// The ground: a tile of blocks of earth that repeats without a seam.
function soil() {
  let s = '<rect width="128" height="128" fill="#3A2620"/>';
  const shades = ['#4A3128', '#432C24', '#533830', '#402A22'];
  for (let row = 0; row < 4; row++) for (let i = -1; i < 4; i++) {
    const x = i * 32 + (row % 2) * 16;
    s += `<rect x="${x + 2}" y="${row * 32 + 2}" width="28" height="28" rx="4" fill="${shades[(row * 3 + ((i + 4) % 4) * 5) % 4]}"/><rect x="${x + 7}" y="${row * 32 + 7}" width="8" height="6" rx="2" fill="#fff" opacity=".07"/>`;
  }
  return s;
}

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
  let defs = grad('sky', [[0, '#080C2B'], [0.6, '#16205A'], [1, '#263578']])
    + grad('steel', [[0, '#D8DCE6'], [1, '#6B6E7C']])
    + grad('stone', [[0, '#6E789F'], [1, '#3B4368']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('brick', [[0, '#8E7A86'], [1, '#4E3F55']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('brown', [[0, '#8A7069'], [1, '#4C3A42']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('ball', [[0, '#B9BEC9'], [1, '#353241']], 'cx=".36" cy=".32" r=".75"', 'radial')
    + grad('dust', [[0, '#E9D3AC', 0.95], [0.7, '#C9A978', 0.85], [1, '#B8955F', 0]], 'cx=".45" cy=".4" r=".6"', 'radial');
  for (const [side, [light, mid, deep]] of Object.entries(COLOURS)) {
    defs += grad(`hull${side}`, [[0, light], [1, mid]]) + grad(`turret${side}`, [[0, light], [0.55, mid], [1, deep]], 'cx=".38" cy=".3" r=".8"', 'radial');
  }
  const s = cell(0, 0, 200, 680, tower()) + cell(208, 0, 200, 680, mill()) + cell(416, 0, 200, 680, rocks())
    + cell(624, 0, 400, 400, sky()) + cell(930, 420, 90, 90, moon()) + cell(624, 510, 300, 130, cloud())
    + cell(0, 690, 240, 160, tank('b'))
    + cell(250, 690, 240, 160, `<g transform="translate(240 0) scale(-1 1)">${tank('r')}</g>`)
    + cell(500, 690, 224, 48, barrel()) + cell(740, 690, 64, 64, shell()) + cell(820, 690, 160, 160, puff());
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  const draw = async (name, size, body) => {
    await page.setViewportSize({ width: size, height: size });
    await page.setContent(`<style>*{margin:0}svg{display:block}</style><svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${size} ${size}"><defs>${defs}</defs>${body}</svg>`);
    await page.screenshot({ path: `${__dirname}/${name}.png`, omitBackground: true });
  };
  await draw('play-tanks', 1024, s);
  await draw('play-soil', 128, soil());
  await browser.close();
})();
