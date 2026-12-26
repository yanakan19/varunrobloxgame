// Draws the Archery sheet, play-archery.png (1024 x 1024, transparent): the field,
// the target on its stand, the bow from behind (its string is drawn by the game),
// an arrow on the string, and each side's arrow seen end on in the target. The
// rectangles must match src/client/Games/Pictures.luau and ArcheryView.
// Run: node play-archery.js
const { chromium } = require('playwright');

const n2 = (v) => Math.round(v * 100) / 100;
const cell = (x, y, w, h, body) => `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}" overflow="hidden">${body}</svg>`;
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;
const noise = (id, f, rgb, k, off, seed) =>
  `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="${f}" numOctaves="3" seed="${seed}"/><feColorMatrix values="0 0 0 0 ${rgb[0]} 0 0 0 0 ${rgb[1]} 0 0 0 0 ${rgb[2]} ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;
// a small seeded generator, so the sheet is the same every run
let seed = 7;
const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;

// the field, 560 x 700: sky, a far tree line and a mown range running away
function field() {
  let s = '<rect width="560" height="300" fill="url(#sky)"/>';
  for (let i = 0; i < 9; i++) {
    const x = rnd() * 560, y = 40 + rnd() * 140, r = 16 + rnd() * 18;
    s += `<g fill="#fff" opacity=".5"><ellipse cx="${n2(x)}" cy="${n2(y)}" rx="${n2(r * 2)}" ry="${n2(r * 0.55)}"/><ellipse cx="${n2(x + r * 0.5)}" cy="${n2(y - r * 0.35)}" rx="${n2(r)}" ry="${n2(r * 0.6)}"/></g>`;
  }
  s += '<path d="M0 270 Q120 225 260 262 T560 240 V330 H0Z" fill="#6FA39A"/>';
  for (let x = -10; x < 575; x += 17) s += `<circle cx="${n2(x)}" cy="${n2(292 - rnd() * 14)}" r="${n2(14 + rnd() * 11)}" fill="${rnd() > 0.5 ? '#3E7D4A' : '#356F42'}"/>`;
  s += '<rect y="300" width="560" height="400" fill="url(#grass)"/>';
  for (let i = -5; i <= 5; i += 2) s += `<path d="M${280 + i * 14} 300 H${280 + (i + 1) * 14} L${280 + (i + 1) * 105} 700 H${280 + i * 105}Z" fill="#fff" opacity=".09"/>`;
  return s + '<rect y="300" width="560" height="400" fill="#000" filter="url(#blades)" opacity=".4"/>';
}

// the target, 440 x 520: a straw boss with the face, on a wooden stand
function target() {
  const C = 220, R = 200;
  const colours = ['#F4F1E8', '#2B2833', '#2F8FD8', '#DF3F36', '#FFD23F'];
  let s = '';
  for (const side of [-1, 1]) s += `<path d="M${C + side * 90} 330 L${C + side * 150} 514" stroke="#5B3718" stroke-width="30" stroke-linecap="round"/><path d="M${C + side * 90} 330 L${C + side * 150} 514" stroke="#A8672F" stroke-width="20" stroke-linecap="round"/>`;
  s += `<circle cx="${C}" cy="${C}" r="219" fill="#B98A35"/><circle cx="${C}" cy="${C}" r="216" fill="#E2B658"/><circle cx="${C}" cy="${C}" r="216" fill="#000" filter="url(#straw)" opacity=".6"/>`;
  for (let ring = 1; ring <= 10; ring++) {
    const band = Math.floor((ring - 1) / 2);
    s += `<circle cx="${C}" cy="${C}" r="${(R * (11 - ring)) / 10}" fill="${colours[band]}" stroke="${band === 1 ? '#fff' : '#1B1620'}" stroke-opacity=".55" stroke-width="2"/>`;
  }
  s += `<path d="M${C - 6} ${C}H${C + 6}M${C} ${C - 6}V${C + 6}" stroke="#7A5A00" stroke-width="2"/>`;
  return s + `<circle cx="${C}" cy="${C}" r="${R}" fill="#000" filter="url(#paper)" opacity=".18"/><circle cx="${C}" cy="${C}" r="219" fill="url(#dome)"/>`;
}

// the bow, 700 x 200, held flat in front: limbs curving back, a wrapped grip
function bow() {
  const limb = 'M22 164 C70 74 150 80 250 76 C300 62 400 62 450 76 C550 80 630 74 678 164';
  const stroke = (w, c, d = limb) => `<path d="${d}" fill="none" stroke="${c}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/>`;
  let s = stroke(26, '#3A1F0E') + stroke(19, 'url(#wood)') + stroke(4, '#F0B978', 'M40 139 C85 74 160 78 250 73 C300 60 400 60 450 73 C540 78 615 74 660 139');
  s += stroke(40, '#1E1A26', 'M296 68 C330 64 370 64 404 68');
  for (let x = 306; x < 400; x += 13) s += `<path d="M${x} 50 l-7 34" stroke="#5A536B" stroke-width="3"/>`;
  return s + `<circle cx="22" cy="164" r="10" fill="#E8E2D0" stroke="#3A1F0E" stroke-width="4"/><circle cx="678" cy="164" r="10" fill="#E8E2D0" stroke="#3A1F0E" stroke-width="4"/>`;
}

// an arrow on the string, 48 x 400, point up
function arrow() {
  const vane = (side) => `<path d="M${24 + side * 4} 310 L${24 + side * 22} 345 V388 L${24 + side * 4} 372Z" fill="#2F7BEF" stroke="#12448F" stroke-width="2.5" stroke-linejoin="round"/>`;
  return '<rect x="19" y="30" width="10" height="362" rx="4" fill="url(#shaft)" stroke="#4A3015" stroke-width="1.5"/>'
    + '<path d="M24 2 L37 44 L24 36 L11 44Z" fill="#C9CFDA" stroke="#3E4350" stroke-width="3" stroke-linejoin="round"/>'
    + vane(-1) + vane(1) + '<rect x="18" y="386" width="12" height="12" rx="3" fill="#FFD84D" stroke="#4A3015" stroke-width="2"/>';
}

// an arrow seen end on, 100 x 100: yours a round blue fletch, theirs a square coral one
function end(you) {
  const [c, edge] = you ? ['#2F7BEF', '#12448F'] : ['#FF6B5E', '#A92F25'];
  const shape = (x, y) => (you ? `<circle cx="${x}" cy="${y}" r="38"/>` : `<rect x="${x - 35}" y="${y - 35}" width="70" height="70" rx="9"/>`);
  let s = `<g fill="#000" opacity=".3">${shape(56, 58)}</g><g fill="${c}" stroke="#fff" stroke-width="10">${shape(50, 50)}</g>`;
  for (const a of [-90, 30, 150]) s += `<path d="M50 50 L${n2(50 + 30 * Math.cos((a * Math.PI) / 180))} ${n2(50 + 30 * Math.sin((a * Math.PI) / 180))}" stroke="${edge}" stroke-width="9" stroke-linecap="round"/>`;
  return s + '<circle cx="50" cy="50" r="12" fill="#FFD84D" stroke="#241640" stroke-width="5"/>';
}

(async () => {
  const defs = grad('sky', [[0, '#6FC0F2'], [1, '#D8F1FB']]) + grad('grass', [[0, '#5DA848'], [1, '#3F8A35']])
    + grad('wood', [[0, '#C9813F'], [1, '#7A4520']]) + grad('shaft', [[0, '#8A5A2B'], [0.5, '#F0CB8C'], [1, '#8A5A2B']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('dome', [[0, '#fff', 0.1], [0.6, '#fff', 0], [1, '#000', 0.2]], 'cx=".42" cy=".36" r=".68"', 'radial')
    + noise('blades', '.5 .12', [0, 0.15, 0], 2, -0.8, 4) + noise('straw', '.04 .5', [0.45, 0.3, 0], 2.4, -0.9, 5) + noise('paper', '.8', [0, 0, 0], 1.5, -0.55, 3);
  const s = cell(0, 0, 560, 700, field()) + cell(572, 0, 440, 520, target()) + cell(0, 712, 700, 200, bow())
    + cell(720, 540, 48, 400, arrow()) + cell(800, 540, 100, 100, end(true)) + cell(912, 540, 100, 100, end(false));
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  await page.setContent(`<style>*{margin:0}</style><svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
  await page.screenshot({ path: `${__dirname}/play-archery.png`, omitBackground: true });
  await browser.close();
})();
