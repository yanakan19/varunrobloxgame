// Draws the picture sheets for Cup Pong, 8 Ball and Mini Golf: play-pool.png,
// play-cup.png, play-golf.png, play-sea.png (boats from ../sea.js) and play-goal.png (Penalty Shootout), 1024 x 1024,
// transparent. Run: node play.js, or with sheet names: node play.js sea
// The rectangles must match src/client/Games/Pictures.luau.
const fs = require('fs');
const { chromium } = require('playwright');
const { boat, scorch, miss, smokeMark, HULL } = require('../sea.js');

const n2 = (v) => Math.round(v * 100) / 100;
const P = (pts) => 'M' + pts.map((p) => p.map(n2).join(' ')).join(' L');
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') =>
  `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;
const noise = (id, f, rgb, k, off, seed = 3) =>
  `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="${f}" numOctaves="3" seed="${seed}"/><feColorMatrix values="0 0 0 0 ${rgb[0]} 0 0 0 0 ${rgb[1]} 0 0 0 0 ${rgb[2]} ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;
const blur = (id, s) => `<filter id="${id}" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="${s}"/></filter>`;
const font = fs.readFileSync(__dirname + '/../../../tests/harness/fonts/nunito-latin-700-normal.woff2').toString('base64');

// A nested picture with its own coordinates, so nothing bleeds into a neighbour.
const cell = (x, y, w, h, body, vb = `0 0 ${w} ${h}`) =>
  `<svg x="${x}" y="${y}" width="${w}" height="${h}" viewBox="${vb}" preserveAspectRatio="none" overflow="hidden">${body}</svg>`;
const soft = (x, y, s) => cell(x, y, s, s, `<circle cx="${s / 2}" cy="${s / 2}" r="${s / 2}" fill="url(#shade)"/>`);
const shade = grad('shade', [[0, '#000', 1], [0.45, '#000', 0.85], [1, '#000', 0]], 'cx=".5" cy=".5" r=".5"', 'radial');

// ---------- 8 Ball ----------
const BC = ['#FFC400', '#1656C9', '#E12B1F', '#5E2DA3', '#FF7600', '#0D8B47', '#8C1D30'];
function pool() {
  const W = 100, L = 200, RAIL = 9;
  let defs = shade + blur('b1', 0.9) + noise('felt', '1.6', [0, 0.12, 0.05], 1.3, -0.45) + noise('felt2', '1.9', [0.7, 1, 0.85], 1.1, -0.55, 9)
    + noise('grain', '.55 .02', [0.16, 0.06, 0], 2.2, -0.8, 4)
    + grad('cloth', [[0, '#1FA36B'], [0.55, '#148757'], [1, '#0A5C3B']], 'cx=".5" cy=".5" r=".7"', 'radial')
    + grad('wood', [[0, '#8C4A23'], [0.5, '#6B3114'], [1, '#83431E']], 'x1="0" y1="0" x2="1" y2="1"')
    + grad('hole', [[0, '#000'], [0.75, '#050302'], [1, '#2A1A10']], 'cx=".5" cy=".5" r=".5"', 'radial')
    + grad('sphere', [[0, '#fff', 0.55], [0.22, '#fff', 0.08], [0.62, '#000', 0], [1, '#000', 0.55]], 'cx=".38" cy=".32" r=".68"', 'radial')
    + grad('shaft', [[0, '#FFF0CE'], [0.5, '#E3B878'], [1, '#9C6E3A']]);
  const rect = (x0, y0, x1, y1, r, extra) => `<rect x="${x0}" y="${y0}" width="${x1 - x0}" height="${y1 - y0}" rx="${r}" ${extra}/>`;
  const all = [-RAIL, -RAIL, W + RAIL, L + RAIL];
  let t = rect(...all, 7, 'fill="url(#wood)"') + rect(...all, 7, 'filter="url(#grain)" fill="#000"');
  t += rect(-8.5, -8.5, W + 8.5, L + 8.5, 6.6, 'fill="none" stroke="#C98652" stroke-width=".7" opacity=".75"');
  t += rect(-4.6, -4.6, W + 4.6, L + 4.6, 2, 'fill="#3A1B0A"');
  const cloth = [-4, -4, W + 4, L + 4];
  t += rect(...cloth, 1.6, 'fill="url(#cloth)"') + rect(...cloth, 1.6, 'fill="#000" filter="url(#felt)" opacity=".55"') + rect(...cloth, 1.6, 'fill="#000" filter="url(#felt2)" opacity=".22"');
  // cushions where Physics has them: from the corner to the side pocket
  const C = 11, S = 7.6, H = L / 2, D = 4;
  const cush = [
    [[C, 0], [W - C, 0], [W - C + 3, -D], [C - 3, -D]], [[C, L], [W - C, L], [W - C + 3, L + D], [C - 3, L + D]],
    [[0, C], [0, H - S], [-D, H - S + 2], [-D, C - 3]], [[0, H + S], [0, L - C], [-D, L - C + 3], [-D, H + S - 2]],
    [[W, C], [W, H - S], [W + D, H - S + 2], [W + D, C - 3]], [[W, H + S], [W, L - C], [W + D, L - C + 3], [W + D, H + S - 2]],
  ];
  cush.forEach((c) => { t += `<path d="${P(c)}Z" fill="#107348"/><path d="${P([c[0], c[1]])}" stroke="#3FC48A" stroke-width=".8" stroke-linecap="round"/>`; });
  t += `<path d="M1 150 H99" stroke="#BFF0D6" stroke-width=".4" opacity=".45"/><circle cx="50" cy="55" r=".9" fill="#BFF0D6" opacity=".55"/>`;
  [[-1, -1, 7.4], [W + 1, -1, 7.4], [-2.9, H, 5.6], [W + 2.9, H, 5.6], [-1, L + 1, 7.4], [W + 1, L + 1, 7.4]].forEach(([x, y, r]) => {
    t += `<circle cx="${x}" cy="${y}" r="${r + 0.9}" fill="#B9BEC9"/><circle cx="${x}" cy="${y}" r="${r + 0.35}" fill="#2B2320"/><circle cx="${x}" cy="${y}" r="${r - 0.2}" fill="url(#hole)"/>`;
  });
  const sight = (x, y) => `<circle cx="${x}" cy="${y}" r="1" fill="#F4E9CE" stroke="#3A1B0A" stroke-width=".3"/>`;
  [25, 50, 75].forEach((x) => { t += sight(x, -6.8) + sight(x, L + 6.8); });
  [25, 50, 75, 125, 150, 175].forEach((y) => { t += sight(-6.8, y) + sight(W + 6.8, y); });
  let s = cell(0, 0, 540, 998, t, `${-RAIL} ${-RAIL} ${W + 2 * RAIL} ${L + 2 * RAIL}`);
  for (let n = 0; n < 16; n++) {
    const R = 52, a = 52, col = n === 0 ? '#F7F3EA' : n === 8 ? '#17141C' : BC[(n - 1) % 8], stripe = n > 8;
    let o = `<circle cx="${a}" cy="${a}" r="${R}" fill="${stripe ? '#F7F3EA' : col}"/>`;
    if (stripe) o += `<clipPath id="s${n}"><circle cx="${a}" cy="${a}" r="${R}"/></clipPath><rect x="0" y="${a - R * 0.66}" width="104" height="${R * 1.32}" fill="${col}" clip-path="url(#s${n})"/>`;
    if (n) o += `<circle cx="${a}" cy="${a}" r="${R * 0.62}" fill="#FBF8F0"/><text x="${a}" y="${a + R * (n > 9 ? 0.29 : 0.33)}" font-size="${R * (n > 9 ? 0.82 : 0.96)}" text-anchor="middle" fill="#14101C" style="font-family:N;font-weight:700;letter-spacing:-1px">${n}</text>`;
    o += `<circle cx="${a}" cy="${a}" r="${R}" fill="url(#sphere)"/>`;
    if (n === 8) o += `<circle cx="${a}" cy="${a}" r="${R - 1.5}" fill="none" stroke="#8A8F99" stroke-width="3"/>`;
    o += `<ellipse cx="${a - R * 0.4}" cy="${a - R * 0.58}" rx="${R * 0.2}" ry="${R * 0.11}" fill="#fff" opacity=".9" transform="rotate(-35 ${a - R * 0.4} ${a - R * 0.58})"/>`;
    s += cell(564 + (n % 4) * 112, 4 + Math.floor(n / 4) * 112, 104, 104, o);
  }
  // the cue, tip to the left
  const seg = (x0, h0, x1, h1, fill) => `<path d="${P([[x0, 9 - h0], [x1, 9 - h1], [x1, 9 + h1], [x0, 9 + h0]])}Z" fill="${fill}"/>`;
  s += cell(560, 470, 460, 18, seg(0, 4, 9, 4.4, '#3B82C4') + seg(9, 4.4, 21, 4.8, '#F5F1E6') + seg(21, 4.8, 280, 7.4, 'url(#shaft)') + seg(280, 7.4, 460, 9, '#3A1E12') + seg(306, 7.8, 320, 8, '#E8C46A') + seg(450, 9, 460, 9, '#161010'));
  s += soft(560, 500, 128);
  return { defs, s };
}

// ---------- Cup Pong ----------
function cups() {
  const COL = { b: ['#0E3C8C', '#1E63CE', '#4F97F5', '#C4DEFF', '#0A2A66'], r: ['#A32A20', '#E2483C', '#FF8074', '#FFD3CD', '#741B14'] };
  let defs = shade + blur('soft', 7) + noise('speck', '.5', [0, 0, 0], 0.5, -0.2) + grad('wood', [[0, '#A8713F'], [1, '#D29A5E']]) + grad('edge', [[0, '#8A5A30'], [1, '#4E2F17']])
    + grad('gloss', [[0, '#fff', 0.2], [0.45, '#fff', 0.04], [1, '#000', 0.1]])
    + grad('pong', [[0, '#FFFFFF'], [0.6, '#EDEBF2'], [1, '#9C97AE']], 'cx=".36" cy=".3" r=".75"', 'radial');
  for (const [k, [dk, md, lt, rim, deep]] of Object.entries(COL)) {
    defs += grad('body' + k, [[0, dk], [0.12, md], [0.3, lt], [0.5, md], [0.85, dk], [1, md]], 'x1="0" y1="0" x2="1" y2="0"')
      + grad('in' + k, [[0, deep], [0.55, dk], [1, md]]) + grad('rim' + k, [[0, rim], [0.6, lt], [1, md]], 'x1="0" y1="0" x2="1" y2="1"');
  }
  // The table: a trapezium whose far end is 70/98 as wide as its near end, as the
  // view's perspective has it. Surface: y 20 (far) to 900 (near), x 20..580.
  const cx = 300, top = 20, low = 900, near = 280, far = near * 70 / 98;
  const at = (u, v) => { const half = far + (near - far) * v; return [cx + u * half, top + (low - top) * v]; };
  // depth along the table to screen height, in the same perspective
  const depth = (d) => (1 - 70 / (70 + d)) / (1 - 70 / 98);
  const vOf = (y) => 1 - depth(y + 2);
  const quad = (u0, u1, v0, v1) => P([at(u0, v0), at(u1, v0), at(u1, v1), at(u0, v1)]) + 'Z';
  let t = `<path d="${P([[cx - far - 4, top + 6], [cx + far + 20, top + 6], [cx + near + 20, low + 46], [cx - near - 6, low + 46]])}Z" fill="#000" opacity=".45" filter="url(#soft)"/>`;
  t += `<path d="${P([[cx - near, low], [cx + near, low], [cx + near - 6, low + 38], [cx - near + 6, low + 38]])}Z" fill="url(#edge)"/>`;
  t += `<path d="${quad(-1, 1, 0, 1)}" fill="url(#wood)"/><clipPath id="top"><path d="${quad(-1, 1, 0, 1)}"/></clipPath><g clip-path="url(#top)">`;
  let seed = 5; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let i = 0; i < 6; i++) {
    const u = -1 + i / 3;
    t += `<path d="${quad(u, u + 1 / 3, 0, 1)}" fill="${['#000', '#fff', '#5a2c08', '#fff', '#000', '#7a3d10'][i]}" opacity="${[0.07, 0.06, 0.1, 0.03, 0.04, 0.12][i]}"/>`;
    for (let j = 0; j < 9; j++) {
      const g = u + rnd() / 3, ph = rnd() * 9, amp = 0.006 + rnd() * 0.022, a = rnd() * 0.6 - 0.05, b = a + 0.25 + rnd() * 0.6;
      t += `<path d="${P(Array.from({ length: 30 }, (_, q) => { const v = a + (b - a) * q / 29; return at(g + Math.sin(v * 14 + ph) * amp, v); }))}" fill="none" stroke="#5C3312" stroke-width="${n2(0.8 + rnd() * 1.8)}" opacity="${n2(0.18 + rnd() * 0.22)}"/>`;
    }
    t += `<path d="${P([at(u, 0), at(u, 1)])}" stroke="#4A2708" stroke-width="2.5" opacity=".55"/>`;
  }
  t += `<rect width="600" height="960" filter="url(#speck)" opacity=".25"/></g>`;
  t += `<path d="${quad(-0.94, 0.94, 0.014, 0.985)}" fill="none" stroke="#F6E7C8" stroke-width="4" opacity=".8"/>`;
  const mid = vOf(14.25);
  t += `<path d="${quad(-0.94, 0.94, mid - 0.003, mid + 0.003)}" fill="#F6E7C8" opacity=".85"/><path d="${quad(-1, 1, 0, 1)}" fill="url(#gloss)"/><path d="${P([at(-1, 1), at(1, 1)])}" stroke="#F2C48C" stroke-width="4"/>`;
  let s = cell(0, 0, 600, 960, t);
  // Cups: rim radius 100, rim centre (110, 66), foot centre (110, 198).
  const cup = (k, front) => {
    const [dk, md, lt, rim, deep] = COL[k], x = 110, R = 100, ry = 56, B = 72, rimY = 66, base = 198;
    const el = (cy, r, a0, a1) => Array.from({ length: 41 }, (_, i) => { const a = (a0 + (a1 - a0) * i / 40) * Math.PI / 180; return [x + r * Math.cos(a), cy + r * 0.56 * Math.sin(a)]; });
    const rad = (y) => B + (R - B) * (base - y) / (base - rimY);
    const body = [...el(rimY, R, 180, 360), ...el(base, B, 0, 180)];
    const arc = (y, col, w, op) => `<path d="${P(el(y, rad(y), 0, 180))}" fill="none" stroke="${col}" stroke-width="${w}" opacity="${op}"/>`;
    let o = `<path d="${P(body)}Z" fill="url(#body${k})"/>`;
    o += arc(93, dk, 9, 0.8) + arc(97, lt, 4, 0.75) + arc(176, dk, 7, 0.7) + arc(180, lt, 4, 0.6) + arc(196, deep, 6, 0.9);
    o += `<path d="${P([[x - 63, 108], [x - 46, 116], [x - 34, 190], [x - 46, 185]])}Z" fill="#fff" opacity=".35"/>`;
    o += `<ellipse cx="${x}" cy="${rimY}" rx="${R + 3}" ry="${ry + 2}" fill="url(#rim${k})" stroke="${dk}" stroke-width="3"/>`;
    o += `<ellipse cx="${x}" cy="${rimY}" rx="87" ry="48.5" fill="url(#in${k})"/><clipPath id="o${k}${front ? 1 : 0}"><ellipse cx="${x}" cy="${rimY}" rx="87" ry="48.5"/></clipPath><g clip-path="url(#o${k}${front ? 1 : 0})">`;
    o += `<ellipse cx="${x}" cy="${rimY + 45}" rx="72" ry="40" fill="${dk}"/><path d="${P(el(rimY + 45, 72, 20, 160))}" fill="none" stroke="${lt}" stroke-width="4" opacity=".6"/><path d="${P(el(rimY + 40, 80, 0, 180))}" fill="none" stroke="${lt}" stroke-width="4" opacity=".45"/></g>`;
    o += `<path d="${P(el(rimY, 95, 190, 300))}" fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round" opacity=".85"/><path d="${P(el(rimY, 87, 10, 170))}" fill="none" stroke="${deep}" stroke-width="3"/>`;
    if (!front) return o;
    // only what is in front of a ball lying inside
    const id = 'front' + k;
    return `<mask id="${id}" maskUnits="userSpaceOnUse" x="0" y="0" width="220" height="250"><rect y="${rimY}" width="220" height="${250 - rimY}" fill="#fff"/><ellipse cx="${x}" cy="${rimY}" rx="86" ry="47.5" fill="#000"/></mask><g mask="url(#${id})">${o}</g>`;
  };
  s += cell(612, 0, 220, 244, cup('b')) + cell(804, 260, 220, 244, cup('r')) + cell(612, 520, 220, 244, cup('b', true)) + cell(804, 780, 220, 244, cup('r', true));
  s += cell(848, 4, 128, 128, `<circle cx="64" cy="64" r="63" fill="url(#pong)"/>`);
  s += soft(848, 140, 110);
  s += cell(610, 780, 180, 104, `<ellipse cx="90" cy="52" rx="84" ry="46" fill="none" stroke="#FFF3D8" stroke-width="7" stroke-dasharray="18 16" opacity=".85"/>`);
  return { defs, s };
}

// ---------- Mini Golf ----------
function golf() {
  let defs = shade + blur('b1', 1.1) + noise('blade', '1.5 .9', [0.02, 0.2, 0.02], 2, -0.75) + noise('tip', '1.9', [0.85, 1, 0.5], 1.8, -0.85, 8) + noise('rough', '.7', [0, 0.1, 0], 2.2, -0.8, 2)
    + noise('sand', '1.7', [0.45, 0.28, 0.08], 1.8, -0.7, 5) + noise('grainH', '.012 .2', [0.25, 0.1, 0], 2.4, -0.9, 6) + noise('grainV', '.2 .012', [0.25, 0.1, 0], 2.4, -0.9, 6)
    + grad('turf', [[0, '#5FBE48'], [1, '#3E9A33']]) + grad('sandg', [[0, '#D9B46E'], [0.5, '#F0D597'], [1, '#F7E3AE']]) + grad('cupg', [[0, '#000'], [0.6, '#16110C'], [1, '#6E6152']])
    + grad('sph', [[0, '#fff'], [0.55, '#EEF0F4'], [1, '#8D93A3']], 'cx=".36" cy=".3" r=".75"', 'radial')
    + grad('sphr', [[0, '#FFF1EE'], [0.55, '#FFB3A8'], [1, '#B8473C']], 'cx=".36" cy=".3" r=".75"', 'radial')
    + grad('woodH', [[0, '#EDBB7A'], [0.45, '#C2854A'], [1, '#8E5A2C']]) + grad('woodV', [[0, '#EDBB7A'], [0.45, '#C2854A'], [1, '#8E5A2C']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('redH', [[0, '#FFD06A'], [0.45, '#EE9A2E'], [1, '#A65A12']]) + grad('redV', [[0, '#FFD06A'], [0.45, '#EE9A2E'], [1, '#A65A12']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('water', [[0, '#2F86C4'], [1, '#5CB3E4']]) + grad('flag', [[0, '#FFE26A'], [0.5, '#FFB81F'], [1, '#FFD447']], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('post', [[0, '#F0C184'], [0.6, '#C2854A'], [1, '#7A4A22']], 'cx=".4" cy=".35" r=".7"', 'radial');
  const full = (w, h, extra) => `<rect width="${w}" height="${h}" ${extra}/>`;
  // turf of one whole course, 100 x 140
  let t = full(100, 140, 'fill="url(#turf)"');
  for (let i = 0; i < 10; i++) t += `<rect y="${i * 14}" width="100" height="7" fill="#C9FF9A" opacity=".16"/>`;
  t += full(100, 140, 'filter="url(#blade)" fill="#000" opacity=".55"') + full(100, 140, 'filter="url(#tip)" fill="#000" opacity=".3"');
  t += full(100, 140, 'fill="none" stroke="#000" stroke-width="7" opacity=".34" filter="url(#b1)"');
  let s = cell(0, 0, 420, 588, t, '0 0 100 140');
  s += cell(428, 0, 300, 420, full(100, 140, 'fill="#2E6B2C"') + full(100, 140, 'filter="url(#rough)" fill="#000"') + full(100, 140, 'filter="url(#tip)" fill="#000" opacity=".22"'), '0 0 100 140');
  const plank = (x, y, w, h, fill, grain) => cell(x, y, w, h, full(w, h, `fill="url(#${fill})"`) + full(w, h, `filter="url(#${grain})" fill="#000"`)
    + full(w, h, 'fill="none" stroke="#5C3413" stroke-width="4"'));
  s += plank(0, 600, 1024, 40, 'woodH', 'grainH') + plank(0, 648, 1024, 40, 'redH', 'grainH');
  s += plank(736, 0, 40, 590, 'woodV', 'grainV') + plank(784, 0, 40, 590, 'redV', 'grainV');
  const bunker = (d, fill, more) => `<path d="${d}" fill="#2F6B27" stroke="#2F6B27" stroke-width="10" stroke-linejoin="round"/><path d="${d}" fill="${fill}"/>${more}`;
  const sand = 'M40 8 C90 0 140 22 200 10 C265 0 294 20 290 70 C284 120 298 160 290 200 C282 236 240 234 190 228 C130 222 90 240 40 230 C4 222 8 190 12 150 C18 100 0 80 8 45 C12 20 20 12 40 8Z';
  s += cell(0, 700, 300, 240, bunker(sand, 'url(#sandg)', `<path d="${sand}" fill="#000" filter="url(#sand)" opacity=".8"/><clipPath id="ks"><path d="${sand}"/></clipPath><g clip-path="url(#ks)"><path d="${sand}" fill="none" stroke="#6E4A18" stroke-width="16" opacity=".4" filter="url(#b1)" transform="translate(4 7)"/></g>`));
  let waves = '';
  for (let j = 0; j < 4; j++) for (let i = 0; i < 3; i++) waves += `<path d="M${40 + i * 90 + (j % 2) * 30} ${50 + j * 48} q14 -12 28 0 t28 0" fill="none" stroke="#CDE8F6" stroke-width="6" stroke-linecap="round" opacity=".8"/>`;
  s += cell(310, 700, 300, 240, bunker(sand, 'url(#water)', `<clipPath id="kw"><path d="${sand}"/></clipPath><g clip-path="url(#kw)">${waves}</g>`));
  s += cell(620, 700, 64, 64, `<path d="M16 8 L44 32 L16 56" fill="none" stroke="#E4F1DF" stroke-width="11" stroke-linecap="round" stroke-linejoin="round" opacity=".8"/>`);
  s += cell(694, 700, 128, 128, `<circle cx="64" cy="64" r="63" fill="#5C3413"/><circle cx="64" cy="61" r="56" fill="url(#post)"/><circle cx="64" cy="61" r="40" fill="none" stroke="#7A4A22" stroke-width="3" opacity=".6"/><circle cx="64" cy="61" r="24" fill="#EE9A2E" stroke="#8A4A10" stroke-width="4"/>`);
  s += cell(832, 700, 128, 96, `<ellipse cx="64" cy="48" rx="62" ry="46" fill="#E9ECE4"/><ellipse cx="64" cy="51" rx="54" ry="39" fill="url(#cupg)"/><path d="M20 66 Q64 100 108 66" fill="none" stroke="#C9CCC0" stroke-width="6" opacity=".8"/>`);
  // flag: the foot of the pole is at (16, 236)
  s += cell(840, 4, 150, 240, `<rect x="11" y="14" width="10" height="224" rx="4" fill="#F4F4F8"/><rect x="17" y="14" width="4" height="224" fill="#9CA1AE"/><circle cx="16" cy="12" r="10" fill="#FFD84D"/><path d="M21 24 C54 8 80 46 144 40 C112 64 98 78 112 100 C74 102 52 78 21 94Z" fill="url(#flag)" stroke="#9A6A00" stroke-width="3"/>`);
  const ball = (x, y, fill, dim) => {
    let o = `<circle cx="48" cy="48" r="47" fill="url(#${fill})"/>`;
    for (let j = -4; j <= 4; j++) for (let i = -4; i <= 4; i++) {
      const dx = (i + (j & 1) * 0.5) * 12.5, dy = j * 11, q = Math.hypot(dx, dy) / 47;
      if (q < 0.84) o += `<circle cx="${n2(48 + dx)}" cy="${n2(48 + dy)}" r="${n2(4 * (1 - q * 0.4))}" fill="${dim}" opacity=".45"/>`;
    }
    return cell(x, y, 96, 96, o);
  };
  s += ball(620, 846, 'sph', '#7E8598') + ball(724, 840, 'sphr', '#A8493F');
  s += soft(832, 810, 128);
  s += cell(700, 946, 32, 32, `<circle cx="16" cy="16" r="14" fill="#9AA0AE" stroke="#4A3018" stroke-width="4"/><path d="M10 16 H22" stroke="#4A3018" stroke-width="3"/>`);
  return { defs, s };
}

// ---------- Sea Battle ----------
function sea() {
  let s = '';
  // 120 px a square, bow to the right. A little air round each boat so the sunk halves are not cut.
  const ship = (kind, side, state, x, y) => {
    const n = HULL[kind].len;
    s += cell(x, y, n * 120, 120, boat(kind, side, state), `-6 -2 ${n * 100 + 12} 104`);
  };
  [['b', 0], ['r', 384]].forEach(([side, y]) => {
    ship('carrier', side, 'whole', 0, y); ship('carrier', side, 'sunk', 488, y);
    ship('destroyer', side, 'whole', 0, y + 128); ship('destroyer', side, 'sunk', 368, y + 128); ship('patrol', side, 'whole', 736, y + 128);
    ship('submarine', side, 'whole', 0, y + 256); ship('submarine', side, 'sunk', 368, y + 256); ship('patrol', side, 'sunk', 736, y + 256);
  });
  [scorch(), miss(), smokeMark()].forEach((m, i) => { s += cell(i * 168, 776, 160, 160, m, '0 0 100 100'); });
  // faint wave strokes, laid once over a whole sea (the colour under them is the view's)
  let seed = 7, w = ''; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  for (let y = 12; y < 244; y += 20) for (let x = 6; x < 220; x += 40) {
    const X = x + rnd() * 18, Y = y + rnd() * 8, l = 8 + rnd() * 9;
    w += `<path d="M${n2(X)} ${n2(Y)} q${n2(l / 2)} ${n2(-l * 0.25)} ${n2(l)} 0" fill="none" stroke="#DDF3FF" stroke-width="1.2" stroke-linecap="round" opacity="${n2(0.16 + rnd() * 0.18)}"/>`;
  }
  s += cell(760, 768, 256, 256, w);
  return { defs: '', s };
}

// ---------- Penalty Shootout ----------
function goal() {
  let defs = shade + noise('grass', '.7', [0, 0.1, 0], 1.2, -0.45)
    + grad('post', [[0, '#FFFFFF'], [1, '#B9BEC9']], 'x1="0" y1="0" x2="1" y2="1"')
    + grad('pball', [[0, '#FFFFFF'], [0.65, '#E8E6EE'], [1, '#8F8AA3']], 'cx=".36" cy=".3" r=".75"', 'radial');
  // the goal: its mouth is 900 x 300 at (45, 30), the net running back to a smaller frame
  let net = '';
  const back = [110, 70, 880, 300];
  net += `<rect x="45" y="30" width="900" height="300" fill="#0B0720" opacity=".22"/>`;
  const line = (d, w = 1.6, a = 0.55) => `<path d="${d}" fill="none" stroke="#fff" stroke-width="${w}" opacity="${a}"/>`;
  for (let x = back[0]; x <= back[2] + 1; x += 22) net += line(`M${x} ${back[1]} V${back[3]}`);
  for (let y = back[1]; y <= back[3] + 1; y += 23) net += line(`M${back[0]} ${y} H${back[2]}`);
  for (let i = 0; i <= 30; i++) { const t = i / 30; net += line(`M${45 + 900 * t} 30 L${back[0] + (back[2] - back[0]) * t} ${back[1]}`, 1.2, 0.45) + line(`M${45 + 900 * t} 330 L${back[0] + (back[2] - back[0]) * t} ${back[3]}`, 1.2, 0.3); }
  for (let i = 1; i < 10; i++) { const t = i / 10; net += line(`M45 ${30 + 300 * t} L${back[0]} ${back[1] + (back[3] - back[1]) * t}`, 1.2, 0.45) + line(`M945 ${30 + 300 * t} L${back[2]} ${back[1] + (back[3] - back[1]) * t}`, 1.2, 0.45); }
  net += line(`M${back[0]} ${back[1]} H${back[2]} V${back[3]} H${back[0]} Z`, 2.5, 0.7);
  net += `<path d="M38 334 V23 H952 V334" fill="none" stroke="#3A3552" stroke-width="18" stroke-linejoin="round"/><path d="M38 332 V23 H952 V332" fill="none" stroke="url(#post)" stroke-width="12" stroke-linejoin="round"/>`;
  let s = cell(0, 0, 990, 340, net);
  // mown grass
  let turf = `<rect width="440" height="600" fill="#2E9B4F"/>`;
  for (let i = 0, y = 0; y < 600; i++) { const h = 30 + i * 9; if (i % 2 === 0) turf += `<rect y="${y}" width="440" height="${h}" fill="#37AC59"/>`; y += h; }
  turf += `<rect width="440" height="600" fill="#000" filter="url(#grass)" opacity=".45"/>`;
  s += cell(0, 350, 440, 600, turf);
  const patch = (x, y, r) => `<path d="${P([0, 1, 2, 3, 4].map((i) => { const a = (i * 72 - 90) * Math.PI / 180; return [x + r * Math.cos(a), y + r * Math.sin(a)]; }))}Z" fill="#2A2342"/>`;
  s += cell(460, 350, 128, 128, `<circle cx="64" cy="64" r="62" fill="url(#pball)" stroke="#2A2342" stroke-width="3"/>` + patch(64, 62, 20) + [0, 1, 2, 3, 4].map((i) => { const a = (i * 72 - 90) * Math.PI / 180; return `<path d="${P([[64 + 20 * Math.cos(a), 62 + 20 * Math.sin(a)], [64 + 44 * Math.cos(a), 62 + 44 * Math.sin(a)]])}" stroke="#8F8AA3" stroke-width="3"/>` + patch(64 + 53 * Math.cos(a), 62 + 53 * Math.sin(a), 11); }).join(''));
  s += soft(460, 500, 128);
  // the keeper: gloves (their middle at (90, 55)) over a plain shirt
  [['You', '#4F97F5', '#1E63CE', 600], ['Opp', '#FF8074', '#D8403A', 800]].forEach(([k, lt, dk, x]) => {
    defs += grad('shirt' + k, [[0, lt], [1, dk]]);
    const ink = 'stroke="#1C1233" stroke-width="5" stroke-linejoin="round"';
    const glove = `<path d="M-30 30 L-34 -6 Q-36 -16 -28 -17 Q-21 -18 -20 -8 L-19 -30 Q-18 -40 -10 -40 Q-2 -40 -2 -30 Q0 -43 9 -42 Q17 -41 17 -30 Q21 -39 28 -36 Q34 -33 32 -22 L28 30 Z" fill="#F7F5FC" ${ink}/><path d="M-22 6 Q0 -6 22 6 L18 26 L-20 26 Z" fill="${lt}"/><rect x="-29" y="28" width="56" height="17" rx="6" fill="${dk}" ${ink}/>`;
    s += cell(x, 350, 180, 250, `<path d="M48 92 L32 140 L62 160 M132 92 L148 140 L118 160" fill="none" stroke="#1C1233" stroke-width="36" stroke-linecap="round" stroke-linejoin="round"/><path d="M48 92 L32 140 L62 160 M132 92 L148 140 L118 160" fill="none" stroke="${dk}" stroke-width="27" stroke-linecap="round" stroke-linejoin="round"/>`
      + `<path d="M50 126 Q90 108 130 126 L126 244 Q90 252 54 244 Z" fill="url(#shirt${k})" ${ink}/><path d="M74 119 Q90 136 106 119" fill="none" stroke="#fff" stroke-width="6" stroke-linecap="round"/>`
      + `<g transform="translate(46 58) rotate(-12)">${glove}</g><g transform="translate(134 58) rotate(12) scale(-1 1)">${glove}</g>`);
  });
  return { defs, s };
}

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  const only = process.argv.slice(2);
  for (const [name, draw] of [['pool', pool], ['cup', cups], ['golf', golf], ['sea', sea], ['goal', goal]].filter(([n]) => !only.length || only.includes(n))) {
    const { defs, s } = draw();
    await page.setContent(`<style>@font-face{font-family:N;font-weight:700;src:url(data:font/woff2;base64,${font})}*{margin:0}svg{display:block}</style><svg width="1024" height="1024" viewBox="0 0 1024 1024"><defs>${defs}</defs>${s}</svg>`);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: `${__dirname}/play-${name}.png`, omitBackground: true });
  }
  await browser.close();
})();
