// Draws the Air Hockey sheet, play-airhockey.png (1024 x 1024, transparent): the
// table from above, a mallet for each side and the puck. The rectangles must
// match src/client/Games/Pictures.luau. On the table the playing surface is the
// whole 600 x 960 piece, the rail drawn just inside its edge; yours is the bottom.
// Run: node play-airhockey.js
const { chromium } = require('playwright');

const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;

const BLUE = ['#8CC2FF', '#2F74D6', '#163F82'], CORAL = ['#FFAA9F', '#D9483A', '#7F1F15'];

function table() {
  let s = '<rect width="600" height="960" rx="44" fill="url(#ice)"/>';
  for (let y = 30; y < 920; y += 40) for (let x = 30; x < 570; x += 40) s += `<circle cx="${x}" cy="${y}" r="3" fill="#8FB7D9" opacity=".55"/>`;
  s += '<path d="M0 480H600" stroke="#D9483A" stroke-width="7" opacity=".75"/>'
    + '<circle cx="300" cy="480" r="102" fill="none" stroke="#2F74D6" stroke-width="7" opacity=".7"/>'
    + '<circle cx="300" cy="480" r="12" fill="#2F74D6" opacity=".7"/>'
    + '<path d="M144 0 A156 156 0 0 0 456 0 M144 960 A156 156 0 0 1 456 960" fill="none" stroke="#2F74D6" stroke-width="6" opacity=".45"/>';
  // the rail, open at each goal (0.52 of the width)
  s += '<rect x="7" y="7" width="586" height="946" rx="40" fill="none" stroke="url(#rail)" stroke-width="14"/>';
  s += '<rect x="144" y="0" width="312" height="16" rx="6" fill="#D9483A"/><rect x="144" y="944" width="312" height="16" rx="6" fill="#2F74D6"/>';
  return s;
}

function mallet([light, mid, deep], square) {
  const knob = square
    ? `<rect x="64" y="56" width="72" height="72" rx="14" fill="url(#knob${square})" stroke="${deep}" stroke-width="6"/>`
    : `<circle cx="100" cy="92" r="42" fill="url(#knob${square})" stroke="${deep}" stroke-width="6"/>`;
  return `<circle cx="100" cy="100" r="96" fill="${mid}" stroke="${deep}" stroke-width="8"/>`
    + `<circle cx="100" cy="100" r="68" fill="${deep}" opacity=".45"/>` + knob
    + `<path d="M40 62 Q62 28 104 24" fill="none" stroke="${light}" stroke-width="10" stroke-linecap="round"/>`;
}

const puck = () => '<circle cx="64" cy="64" r="61" fill="#1E1A28" stroke="#0C0914" stroke-width="5"/>'
  + '<circle cx="64" cy="64" r="44" fill="url(#disc)" stroke="#FFD84D" stroke-width="7"/>';

(async () => {
  const defs = grad('ice', [[0, '#F4FBFF'], [1, '#DCEEFA']])
    + grad('rail', [[0, '#8C8AA6'], [0.5, '#4B4868'], [1, '#8C8AA6']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('knob0', [[0, BLUE[0]], [1, BLUE[1]]], 'cx=".38" cy=".3" r=".8"', 'radial')
    + grad('knob1', [[0, CORAL[0]], [1, CORAL[1]]], 'cx=".38" cy=".3" r=".8"', 'radial')
    + grad('disc', [[0, '#5A5470'], [1, '#27222F']], 'cx=".38" cy=".3" r=".8"', 'radial');
  const s = cell(0, 0, 600, 960, table()) + cell(620, 0, 200, 200, mallet(BLUE, 0))
    + cell(620, 220, 200, 200, mallet(CORAL, 1)) + cell(620, 440, 128, 128, puck());
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<style>*{margin:0}</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
  await page.screenshot({ path: `${__dirname}/play-airhockey.png`, omitBackground: true });
  await browser.close();
})();
