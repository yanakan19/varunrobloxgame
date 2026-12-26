// Draws the Knockout sheet, play-knockout.png (1024 x 1024, transparent): the ice
// platform seen from above with its near side showing, the water under it and the
// two pucks. The rectangles must match src/client/Games/Pictures.luau.
// Run: node play-knockout.js
const { chromium } = require('playwright');

const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;
const noise = (id, f, rgb, k, off, seed) =>
  `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="${f}" numOctaves="3" seed="${seed}"/><feColorMatrix values="0 0 0 0 ${rgb[0]} 0 0 0 0 ${rgb[1]} 0 0 0 0 ${rgb[2]} ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;

// top face 640 square, its side 50 deep
const ice = () => {
  let s = `<rect x="0" y="20" width="640" height="670" rx="20" fill="url(#side)"/>`;
  // icicle shading down the side
  for (let i = 0; i < 19; i++) s += `<path d="M${16 + i * 33} 640 l10 ${18 + ((i * 7) % 26)} l10 -${18 + ((i * 7) % 26)}z" fill="#fff" opacity=".35"/>`;
  s += `<rect x="0" y="0" width="640" height="640" rx="14" fill="url(#top)"/>`;
  s += `<rect x="0" y="0" width="640" height="640" rx="14" fill="#000" filter="url(#frost)" opacity=".35"/>`;
  // skate marks and a few cracks
  s += `<g fill="none" stroke="#fff" stroke-width="3" opacity=".7" stroke-linecap="round"><path d="M70 150 Q200 90 330 140"/><path d="M90 165 Q210 115 300 150"/><path d="M420 520 Q520 470 560 360"/><path d="M150 480 Q190 540 280 560"/></g>`;
  s += `<g fill="none" stroke="#6FAFD6" stroke-width="2" opacity=".55"><path d="M520 60 l-30 44 l12 30 l-34 40"/><path d="M490 104 l-36 8"/><path d="M60 560 l40 -24 l10 -38"/></g>`;
  // the middle line and ring
  s += `<circle cx="320" cy="320" r="78" fill="none" stroke="#7DBBE0" stroke-width="7" opacity=".7"/><path d="M26 320 H242 M398 320 H614" stroke="#7DBBE0" stroke-width="7" opacity=".7" stroke-dasharray="26 18"/>`;
  s += `<rect x="4" y="4" width="632" height="632" rx="12" fill="none" stroke="#fff" stroke-width="8"/>`;
  return s;
};

const water = () => {
  let s = `<rect width="320" height="320" fill="url(#sea)"/>`;
  for (let row = 0; row < 8; row++)
    for (let i = 0; i < 4; i++) {
      const x = i * 90 + (row % 2) * 45 - 20 + ((row * 17 + i * 29) % 23), y = 22 + row * 40;
      s += `<path d="M${x} ${y} q12 -9 24 0 t24 0" fill="none" stroke="#BDE8FF" stroke-width="3.5" stroke-linecap="round" opacity="${0.25 + ((row + i) % 3) * 0.1}"/>`;
    }
  return s;
};

// yours carries a ring, theirs a diamond, so colour is not the only sign
const puck = (id, rim, mark) => `<circle cx="100" cy="100" r="97" fill="#0E1F3D"/><circle cx="100" cy="100" r="89" fill="url(#${id})"/>`
  + `<circle cx="100" cy="100" r="66" fill="none" stroke="${rim}" stroke-width="7"/>`
  + mark + `<ellipse cx="66" cy="54" rx="30" ry="15" fill="#fff" opacity=".55" transform="rotate(-38 66 54)"/>`;

(async () => {
  const defs = grad('top', [[0, '#F2FBFF'], [0.55, '#D2EDFB'], [1, '#B4DDF5']], 'x1="0" y1="0" x2="1" y2="1"')
    + grad('side', [[0, '#8CC6E8'], [0.93, '#6FB0DA'], [1, '#3F7FAE']])
    + grad('sea', [[0, '#2A78B8'], [1, '#175087']])
    + noise('frost', '.02 .03', [1, 1, 1], 3, -1.2, 5)
    + grad('blue', [[0, '#8EC2FF'], [0.5, '#2F7BEF'], [1, '#14489E']], 'cx=".4" cy=".35" r=".7"', 'radial')
    + grad('coral', [[0, '#FFB0A6'], [0.5, '#EF5547'], [1, '#9E2118']], 'cx=".4" cy=".35" r=".7"', 'radial');
  let s = cell(0, 0, 640, 690, ice());
  s += cell(0, 700, 320, 320, water());
  s += cell(660, 0, 200, 200, puck('blue', '#BBD9FF', '<circle cx="100" cy="100" r="27" fill="none" stroke="#fff" stroke-width="17"/>'));
  s += cell(660, 210, 200, 200, puck('coral', '#FFD3CD', '<path d="M100 58 L142 100 L100 142 L58 100Z" fill="#fff"/>'));
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<style>*{margin:0}</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
  await page.screenshot({ path: `${__dirname}/play-knockout.png`, omitBackground: true });
  await browser.close();
})();
