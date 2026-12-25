// Sea Battle with realistic boats, a picture for approval. Run: node sea.js [out folder]
// Every boat is one self-contained SVG on a transparent ground, bow to the right, 100 units a square,
// lit and shadowed evenly so it can be exported as a sheet and turned for upright ships.
const { chromium } = require('playwright'), fs = require('fs'), assert = require('assert');
const { th, css } = require('./kit.js');
const { frame, svg, mark, ico, YOU, OPP } = require('./match-frame.js');
const OUT = process.argv[2] || `${__dirname}/renders`;

let uid = 0;
const f = v => Math.round(v * 10) / 10;
const grad = (id, stops, x2 = 0, y2 = 1) => `<linearGradient id="${id}" x1="0" y1="0" x2="${x2}" y2="${y2}">${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</linearGradient>`;
const soft = (id, s) => `<filter id="${id}" x="-50%" y="-80%" width="200%" height="260%"><feGaussianBlur stdDeviation="${s}"/></filter>`;
const rr = (x, y, w, h, r, fill, extra = '') => `<rect x="${f(x)}" y="${f(y)}" width="${f(w)}" height="${f(h)}" rx="${r}" fill="${fill}" ${extra}/>`;
const circ = (x, y, r, fill, extra = '') => `<circle cx="${f(x)}" cy="${f(y)}" r="${f(r)}" fill="${fill}" ${extra}/>`;
const line = (d, col, w, extra = '') => `<path d="${d}" fill="none" stroke="${col}" stroke-width="${w}" stroke-linecap="round" ${extra}/>`;
const EDGE = { b: '#4FA8FF', r: '#FF7263' };

// ---- marks, each drawn in one 100 x 100 square ----
const puff = (x, y, k, op = 1) => {
  const id = `p${++uid}`;
  return `<defs><radialGradient id="${id}" cx=".38" cy=".32" r=".7"><stop offset="0" stop-color="#F4F6FA"/><stop offset=".65" stop-color="#B9C0CF" stop-opacity=".92"/><stop offset="1" stop-color="#8E96AA" stop-opacity="0"/></radialGradient></defs><g opacity="${op}">${[[-14, 6, 19], [13, 9, 17], [1, -9, 22], [18, -8, 12], [-19, -10, 11]].map(([a, b, r]) => circ(x + a * k, y + b * k, r * k, `url(#${id})`)).join('')}</g>`;
};
const scorch = (x = 50, y = 50, smoke = true) => {
  const id = `s${++uid}`;
  const star = (R, r, n, a0) => 'M' + Array.from({ length: n * 2 }, (_, i) => { const a = a0 + i * Math.PI / n, d = (i % 2 ? r : R) * (1 + .18 * Math.sin(i * 2.7)); return `${f(x + d * Math.cos(a))} ${f(y + d * Math.sin(a))}`; }).join(' L') + 'Z';
  return `<defs><radialGradient id="${id}"><stop offset="0" stop-color="#FFF3A8"/><stop offset=".35" stop-color="#FFB020"/><stop offset=".75" stop-color="#E8420F"/><stop offset="1" stop-color="#8A1F08"/></radialGradient>${soft(id + 'b', 4)}</defs>`
    + circ(x, y, 36, '#0B0A10', `opacity=".55" filter="url(#${id}b)"`) + `<path d="${star(37, 22, 9, .2)}" fill="#1C1714" stroke="#FF9A3D" stroke-width="3" stroke-linejoin="round"/>`
    + `<path d="${star(22, 11, 7, .6)}" fill="url(#${id})"/>` + (smoke ? puff(x + 15, y - 19, .66, .85) : '');
};
const miss = () => circ(50, 50, 33, 'none', 'stroke="#DDF3FF" stroke-width="3.5" opacity=".45"') + circ(50, 50, 21, 'none', 'stroke="#EAF8FF" stroke-width="5.5" opacity=".9"') + circ(50, 50, 7, '#fff')
  + line('M9 55 A42 42 0 0 0 22 80', '#DDF3FF', 3, 'opacity=".4"') + line('M91 45 A42 42 0 0 0 78 20', '#DDF3FF', 3, 'opacity=".4"');
const smokeMark = () => puff(50, 52, 1.12, .88);

// ---- hulls ----
const HULL = {
  carrier: { len: 4, d: 'M22 18 Q22 14 30 14 L316 11 L352 17 Q382 30 392 44 Q396 50 392 56 Q382 70 352 83 L316 89 L30 86 Q22 86 22 82 Z' },
  destroyer: { len: 3, d: 'M20 28 Q20 23 28 23 L90 19 Q170 16 215 21 Q262 28 294 50 Q262 72 215 79 Q170 84 90 81 L28 77 Q20 77 20 72 Z' },
  submarine: { len: 3, d: 'M20 50 Q36 37 78 29 Q120 23 170 23 L222 23 Q292 25 293 50 Q292 75 222 77 L170 77 Q120 77 78 71 Q36 63 20 50 Z' },
  patrol: { len: 2, d: 'M20 29 Q20 24 27 24 L96 20 Q128 21 154 32 Q180 42 194 50 Q180 58 154 68 Q128 79 96 80 L27 76 Q20 76 20 71 Z' },
};
const gun = (x, y, dir, g) => line(`M${x} ${y - 4.5} H${x + 30 * dir} M${x} ${y + 4.5} H${x + 30 * dir}`, '#3E4858', 4) + circ(x + 1.5, y + 2, 14, '#000', 'opacity=".28"') + circ(x, y, 14, g, 'stroke="#465163" stroke-width="2"') + circ(x - 3 * dir, y, 4, '#778396');
const jet = (x, y, a) => `<g transform="translate(${x} ${y}) rotate(${a})"><path d="M19 0 L6 -3 L-3 -15 L-9 -15 L-6 -3 L-13 -3 L-18 -8 L-20 -8 L-18 0 L-20 8 L-18 8 L-13 3 L-6 3 L-9 15 L-3 15 L6 3 Z" fill="#D5DCE6" stroke="#4A5567" stroke-width="1.6" stroke-linejoin="round"/>${line('M5 0 H11', '#3A4658', 3.5)}</g>`;
const DECK = {
  carrier: (g) => `<path d="M32 21 L314 18 L350 23 Q376 36 385 50 Q376 64 350 77 L314 82 L32 79 Z" fill="${g.flight}" stroke="#39424F" stroke-width="1.5"/>`
    + line('M46 54 H368', '#F2F5F8', 3.5, 'stroke-dasharray="17 12" stroke-linecap="butt"') + line('M40 40 L260 27 M40 70 H356', '#E4E9EF', 2, 'opacity=".75"') + line('M62 36 V73 M76 35 V73 M90 34 V73', '#1F252E', 1.8, 'opacity=".75"')
    + line('M300 40 H372', '#FFD84D', 2) + rr(132, 58, 30, 20, 2, 'none', 'stroke="#C9D1DC" stroke-width="1.6" opacity=".7"') + jet(108, 36, -24) + jet(326, 66, 202)
    + rr(190, 12, 66, 26, 7, '#000', 'opacity=".3" transform="translate(3 4)"') + rr(190, 11, 66, 26, 7, g.house, 'stroke="#465163" stroke-width="2"') + rr(204, 15, 30, 17, 4, g.roof) + line('M229 18 V29', '#8FE0FF', 4) + circ(212, 23.5, 5, '#5B6678') + circ(247, 23, 4, '#EDF1F6') + line('M212 23.5 L219 17', '#3E4858', 2),
  destroyer: (g) => line('M34 31 Q150 23 212 27 Q252 33 278 50 Q252 67 212 73 Q150 77 34 69 Z', '#5F6B7D', 1.8, 'opacity=".8"')
    + gun(232, 50, 1, g.house) + gun(58, 50, -1, g.house)
    + rr(150, 33, 54, 34, 9, '#000', 'opacity=".28" transform="translate(3 4)"') + rr(150, 33, 54, 34, 9, g.house, 'stroke="#465163" stroke-width="2"') + rr(176, 39, 22, 22, 6, g.roof) + line('M194 43 V57', '#8FE0FF', 4) + line('M164 26 V74', '#4A5567', 2.5) + circ(164, 50, 5.5, '#EDF1F6', 'stroke="#465163" stroke-width="1.5"')
    + rr(96, 37, 38, 26, 12, g.roof, 'stroke="#3A4455" stroke-width="2"') + rr(104, 43, 22, 14, 7, '#232A35') + [86, 142].map(x => circ(x, 36, 3.5, '#5B6678') + circ(x, 64, 3.5, '#5B6678')).join('') + line('M268 50 H283', '#4A5567', 2),
  submarine: (g) => line('M44 50 H278', '#AAB6C6', 2, 'opacity=".55"') + line('M62 39 Q150 29 262 34 M62 61 Q150 71 262 66', '#222A36', 1.6, 'opacity=".7"')
    + [78, 104, 236, 258].map(x => circ(x, 50, 6.5, '#3A4454', 'stroke="#93A0B2" stroke-width="2"')).join('')
    + `<path d="M164 36 L174 14 Q181 11 188 16 L190 36 Z M164 64 L174 86 Q181 89 188 84 L190 64 Z M42 41 L36 24 L47 24 L62 36 Z M42 59 L36 76 L47 76 L62 64 Z" fill="#5E6A7C" stroke="#2B3340" stroke-width="2" stroke-linejoin="round"/>`
    + rr(128, 33, 76, 34, 17, '#000', 'opacity=".32" transform="translate(3 4)"') + rr(128, 33, 76, 34, 17, g.house, 'stroke="#2B3340" stroke-width="2.5"') + rr(141, 39, 46, 22, 11, g.roof) + circ(178, 50, 5, '#232A35') + circ(160, 50, 3.5, '#232A35') + line('M150 50 H134', '#1F2630', 3),
  patrol: (g) => line('M31 32 L94 28 Q130 29 176 50 Q130 71 94 72 L31 68 Z', '#5F6B7D', 1.8, 'opacity=".8"')
    + gun(142, 50, 1, g.house)
    + rr(64, 32, 52, 36, 11, '#000', 'opacity=".28" transform="translate(3 4)"') + rr(64, 32, 52, 36, 11, g.house, 'stroke="#465163" stroke-width="2"') + rr(72, 38, 30, 24, 7, g.roof) + line('M107 39 Q111 50 107 61', '#8FE0FF', 5.5) + circ(84, 50, 4.5, '#EDF1F6')
    + rr(33, 40, 21, 20, 4, '#566274', 'stroke="#B7C2D0" stroke-width="2"') + line('M38 50 H49', '#B7C2D0', 2),
};
// state: 'whole' or 'sunk'. A hit boat is the whole one with scorch() on the hit squares.
function boat(kind, side, state = 'whole') {
  const { len, d } = HULL[kind], W = len * 100, id = `h${++uid}`, sunk = state === 'sunk';
  const sub = kind === 'submarine';
  const steel = sunk ? ['#2E333E', '#5D6472', '#2E333E'] : sub ? ['#46505F', '#98A5B8', '#46505F'] : ['#77859A', '#E6ECF3', '#77859A'];
  const g = { flight: sunk ? '#343943' : `url(#${id}f)`, house: sunk ? '#575E6C' : `url(#${id}u)`, roof: sunk ? '#434A57' : `url(#${id}t)` };
  const defs = `<defs>${grad(id + 'k', [[0, steel[0]], [.5, steel[1]], [1, steel[2]]])}${grad(id + 'f', [[0, '#545E6D'], [.5, '#737E8F'], [1, '#545E6D']])}${grad(id + 'u', [[0, '#F4F7FA'], [1, '#97A4B7']], 1, 1)}${grad(id + 't', [[0, '#AEBACB'], [1, '#6F7C90']], 1, 1)}${soft(id + 's', 4)}<clipPath id="${id}c"><path d="${d}"/></clipPath></defs>`;
  const body = `<path d="${d}" fill="url(#${id}k)" stroke="#161C28" stroke-width="10" stroke-linejoin="round"/><path d="${d}" fill="url(#${id}k)" stroke="${EDGE[side]}" stroke-width="6" stroke-linejoin="round"/>`
    + (sunk ? '' : `<g clip-path="url(#${id}c)"><path d="${d}" fill="none" stroke="#fff" stroke-width="12" opacity=".22"/></g>`) + DECK[kind](g);
  if (!sunk) {
    const wake = line(`M19 36 Q10 33 4 26 M19 64 Q10 67 4 74`, '#E9F8FF', 3.5, 'opacity=".7"') + line('M16 46 H5 M16 55 H8', '#E9F8FF', 3, 'opacity=".5"')
      + line(`M${W - 30} 16 Q${W - 8} 30 ${W - 3} 46 M${W - 30} 84 Q${W - 8} 70 ${W - 3} 54`, '#E9F8FF', 2.5, 'opacity=".45"');
    const prop = sub ? line('M15 38 L22 62 M22 38 L15 62', '#8C98AA', 4) : '';
    return defs + `<path d="${d}" fill="#021022" opacity=".55" filter="url(#${id}s)" transform="translate(${W / 2} 50) scale(1.02 1.1) translate(${-W / 2} -50)"/>` + wake + prop + body;
  }
  // broken in two: one jagged cut, the halves knocked apart
  const x = len === 4 ? 172 : len === 3 ? 122 : 96;
  const cut = `L${x + 10} 24 L${x - 8} 41 L${x + 11} 58 L${x - 6} 76 L${x + 6} 101`;
  const left = `M-9 -1 H${x - 5} ${cut} H-9 Z`, right = `M${x - 5} -1 H${W + 9} V101 H${x + 6} L${x - 6} 76 L${x + 11} 58 L${x - 8} 41 L${x + 10} 24 Z`;
  const half = (clip, tf, n) => `<g transform="${tf}"><clipPath id="${id}${n}"><path d="${clip}"/></clipPath><g clip-path="url(#${id}${n})">${body}<path d="${d}" fill="#0A0D16" opacity=".22"/></g></g>`;
  return defs + `<path d="${d}" fill="#010814" opacity=".5" filter="url(#${id}s)"/>`
    + half(left, `rotate(-2.6 ${x} 50) translate(-6 0)`, 'l') + half(right, `rotate(2.6 ${x} 50) translate(5 1)`, 'r')
    + circ(x, 50, 19, '#07080C', `opacity=".75" filter="url(#${id}s)"`) + [[x - 30, 14, 4], [x + 28, 88, 5], [x + 40, 9, 3], [x - 22, 90, 3]].map(([a, b, r]) => circ(a, b, r, '#3B414E', 'stroke="#C7E6F7" stroke-width="1.5"')).join('')
    + line(`M${x - 40} 93 q10 -5 20 0 M${x + 14} 7 q10 -5 20 0`, '#D6F0FF', 2.5, 'opacity=".6"');
}
// a boat placed with its top left corner at x, y
const place = (kind, side, state, x, y, cell, v) => {
  const k = cell / 100, len = HULL[kind].len;
  return `<g transform="translate(${f(v ? x + cell : x)} ${f(y)}) ${v ? 'rotate(90)' : ''} scale(${k})">${boat(kind, side, state)}</g>`;
};

// ---- sea ----
const SEA = { Dark: ['#1B6290', '#0F3F66', '#8FD4F5', '#CDEBFF', .2], Light: ['#4FB4E0', '#2A86BE', '#E6FAFF', '#FFFFFF', .45] };
function water(w, h, n, rx = 14, step = 62) {
  const [a, b, wave] = SEA[n], id = `w${++uid}`;
  let seed = 7; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  let s = `<defs>${grad(id, [[0, a], [1, b]], .5, 1)}<clipPath id="${id}c"><rect width="${w}" height="${h}" rx="${rx}"/></clipPath></defs><g clip-path="url(#${id}c)"><rect width="${w}" height="${h}" fill="url(#${id})"/>`;
  for (let y = step / 3; y < h; y += step * .5) for (let x = 0; x < w; x += step) {
    const X = x + rnd() * step, Y = y + rnd() * step * .35, l = step * (.18 + rnd() * .2);
    s += line(`M${f(X)} ${f(Y)} q${f(l / 2)} ${f(-l * .22)} ${f(l)} 0`, wave, 1.3, `opacity="${f(.12 + rnd() * .14)}"`);
  }
  return s + '</g>';
}

// ---- boards ----
const KINDS = ['carrier', 'destroyer', 'submarine', 'patrol', 'patrol'];
const cells = ([x, y, v], i) => Array.from({ length: HULL[KINDS[i]].len }, (_, k) => [x + (v ? 0 : k), y + (v ? k : 0)]);
const key = p => p.join(',');
const around = list => { const own = new Set(list.map(key)), out = new Set(); list.forEach(([x, y]) => { for (let a = -1; a <= 1; a++) for (let b = -1; b <= 1; b++) { const p = [x + a, y + b]; if (p[0] >= 0 && p[0] < 8 && p[1] >= 0 && p[1] < 8 && !own.has(key(p))) out.add(key(p)); } }); return out; };
const legal = fleet => fleet.forEach((s, i) => { cells(s, i).forEach(([x, y]) => assert(x < 8 && y < 8, 'off the sea')); const near = around(cells(s, i)); fleet.forEach((t, j) => j !== i && cells(t, j).forEach(p => assert(!near.has(key(p)) && !cells(s, i).some(q => key(q) === key(p)), `ships ${i} and ${j} touch`))); });

const MINE = [[1, 1, false], [6, 0, true], [0, 3, true], [3, 4, false], [6, 5, true]];
const THEIRS = [[2, 6, false], [1, 1, false], [7, 1, true], [5, 3, true], [0, 3, true]];
legal(MINE); legal(THEIRS);
// shown: which ships can be seen; sunk: which are down; hits and misses in [x, y]
const MYSEA = { fleet: MINE, side: 'b', shown: [0, 1, 2, 3, 4], sunk: [2], hits: [[2, 1], [3, 1], [6, 6]], miss: [[4, 2], [4, 3], [7, 7], [2, 6], [0, 0], [3, 7]], last: [6, 6] };
const THEIRSEA = { fleet: THEIRS, side: 'r', shown: [1, 3], sunk: [1, 3], hits: [[2, 6], [3, 6]], miss: [[5, 0], [3, 3], [6, 6], [1, 4], [7, 0], [5, 7], [0, 7]], last: [3, 6] };

function board(c, n, size, o, placing) {
  const pad = size < 200 ? 2 : 3, s = (size - 2 * pad) / 8, at = p => [pad + p[0] * s, pad + p[1] * s];
  const inSq = (p, b) => { const [X, Y] = at(p); return `<g transform="translate(${f(X)} ${f(Y)}) scale(${s / 100})">${b}</g>`; };
  let g = `<g transform="translate(${pad} ${pad})">${water(size - 2 * pad, size - 2 * pad, n, 10, s * 1.3)}</g>`;
  for (let i = 1; i < 8; i++) g += line(`M${f(pad + i * s)} ${pad} V${size - pad} M${pad} ${f(pad + i * s)} H${size - pad}`, SEA[n][3], 1, `opacity="${SEA[n][4]}"`);
  if (placing) {
    const blocked = new Set(o.fleet.flatMap((sh, i) => [...around(cells(sh, i))]));
    blocked.forEach(k => { const p = k.split(',').map(Number); g += inSq(p, rr(5, 5, 90, 90, 14, '#05182E', 'opacity=".42"') + line('M38 62 L62 38', '#CDE8FA', 7, 'opacity=".55"')); });
  }
  const smoke = new Set(o.sunk.flatMap(i => [...around(cells(o.fleet[i], i))]));
  o.miss.forEach(p => assert(!o.fleet.some((sh, i) => cells(sh, i).some(q => key(q) === key(p))), 'miss on a ship ' + p));
  o.miss.filter(p => !smoke.has(key(p))).forEach(p => g += inSq(p, miss()));
  o.shown.forEach(i => { const [x, y, v] = o.fleet[i], [X, Y] = at([x, y]); g += place(KINDS[i], o.side, o.sunk.includes(i) ? 'sunk' : 'whole', X, Y, s, v); });
  o.hits.forEach(p => g += inSq(p, scorch()));
  smoke.forEach(k => g += inSq(k.split(',').map(Number), smokeMark()));
  if (o.last) g += inSq(o.last, rr(3, 3, 94, 94, 16, 'none', 'stroke="#FFD84D" stroke-width="7"'));
  const col = o.side === 'b' ? c.you : c.opp;
  return svg(size, size, g + rr(1.5, 1.5, size - 3, size - 3, 12, 'none', `stroke="${col}" stroke-width="${pad}"`));
}

// ---- screen parts, as the game has them now ----
const badge = (c, side) => svg(16, 16, circ(8, 8, 8, side === 'b' ? c.you : c.opp) + mark(8, 8, 9, side));
const head = (c, side, title, note, noteCol) => `<div class="row" style="height:24px;gap:8px;padding-bottom:4px">${badge(c, side)}<span class="t16">${title}</span><span class="t14" style="margin-left:auto;color:${noteCol || c.quiet}">${note}</span></div>`;
const strip = (c, side, sea, title) => {
  const col = side === 'b' ? c.you : c.opp;
  return `<div class="col" style="gap:6px"><div class="t12 quiet">${title}</div><div class="row" style="gap:5px">${KINDS.map((k, i) => { const w = HULL[k].len * 11, down = sea.sunk.includes(i); return svg(w, 14, rr(1, 2, w - 2, 10, 5, down ? 'none' : col, `stroke="${col}" stroke-width="1.5"`) + (down ? line(`M1 7 H${w - 1}`, c.text, 2) : '')); }).join('')}</div></div>`;
};
const player = (p, o) => Object.assign({}, p, { of: 0, sub: 'Ships sunk' }, o);
function battle(n, c, wide, mineBig) {
  const big = mineBig ? MYSEA : THEIRSEA, small = mineBig ? THEIRSEA : MYSEA;
  const size = wide ? 720 : 358;
  const title = s => s.side === 'b' ? 'Your waters' : 'Their waters';
  const note = mineBig ? ['Incoming...', c.opp] : ['You sank their 3-square ship', c.you];
  const strips = `${strip(c, 'r', THEIRSEA, 'Their ships')}${strip(c, 'b', MYSEA, 'Your ships')}`;
  const b = () => wide ? { w: size, h: size + 28, html: head(c, big.side, title(big), ...note) + board(c, n, size, big) }
    : { w: size, h: size + 28 + 144, html: head(c, big.side, title(big), ...note) + board(c, n, size, big) + `<div class="row" style="gap:16px;padding-top:8px">${board(c, n, 136, small)}<div class="col" style="gap:16px">${strips}</div></div>` };
  const controls = wide ? { pcW: 280, pcH: 420, pcHtml: `<div class="col" style="gap:16px"><div class="col">${head(c, small.side, title(small), '')}${board(c, n, 280, small)}</div>${strips}</div>`, w: 0, h: 0 } : null;
  return frame(c, wide, { board: b, controls, status: { text: mineBig ? "Sam's turn" : 'Your turn', who: mineBig ? 'r' : 'b', time: '0:18', frac: .7 },
    opp: player(OPP, { score: MYSEA.sunk.length, turn: mineBig }), you: player(YOU, { score: THEIRSEA.sunk.length, turn: !mineBig }) });
}
const placing = (n, c) => frame(c, false, { status: null, opp: player(OPP, { score: 0 }), you: player(YOU, { score: 0 }), board: () => ({ w: 358, h: 28 + 358 + 90,
  html: head(c, 'b', 'Your fleet', 'Sam is ready · 0:32') + board(c, n, 358, { fleet: MINE, side: 'b', shown: [0, 1, 2, 3, 4], sunk: [], hits: [], miss: [] }, true)
    + `<div class="t14 quiet" style="text-align:center;height:28px;padding-top:6px">Drag to move, tap to turn. No touching.</div><div class="row" style="gap:10px;padding-top:6px"><div class="btn" style="flex:2">Shuffle</div><div class="btn main" style="flex:3">Ready</div></div>` }) });

// ---- the boats, large ----
function sheet() {
  const s = 116, W = 1600, names = ['Aircraft carrier · 4 squares', 'Destroyer · 3 squares', 'Submarine · 3 squares', 'Patrol boat · 2 squares'], kinds = KINDS.slice(0, 4);
  const colX = [40, 560, 1080], text = (x, y, t, size = 22, col = '#fff', a = 'start') => `<text x="${x}" y="${y}" font-size="${size}" fill="${col}" text-anchor="${a}">${t}</text>`;
  let g = '', y = 0;
  for (const [side, label] of [['b', 'Yours · blue edge'], ['r', 'Theirs · coral edge']]) {
    y += 56; g += text(40, y, label, 34, EDGE[side]) + ['Whole', 'Hit', 'Sunk'].map((t, i) => text(colX[i] + 240, y + 40, t, 26, '#fff', 'middle')).join('');
    y += 46;
    kinds.forEach((k, r) => {
      const w = HULL[k].len * s;
      g += text(40, y + 20, names[r], 18, '#BFE2F7'); y += 26;
      ['whole', 'hit', 'sunk'].forEach((st, i) => {
        const x = colX[i] + (480 - w) / 2;
        g += place(k, side, st === 'sunk' ? 'sunk' : 'whole', x, y, s, false);
        if (st === 'hit') g += `<g transform="translate(${x + s * (HULL[k].len > 2 ? 1 : 0)} ${y}) scale(${s / 100})">${scorch()}</g>`;
      });
      y += s;
    });
  }
  y += 40;
  [['Hit', scorch()], ['Miss', miss()], ['Smoke (water cleared)', smokeMark()], ['Smoke around a sunk boat', null]].forEach(([t, m], i) => {
    const x = 130 + i * 330;
    g += text(x + s / 2, y, t, 24, '#fff', 'middle');
    if (m) g += rr(x, y + 16, s, s, 4, 'none', 'stroke="#CDEBFF" opacity=".3"') + `<g transform="translate(${x} ${y + 16}) scale(${s / 100})">${m}</g>`;
  });
  const sx = 130 + 3 * 330 - 30, sy = y + 16, q = 58;
  for (let a = 0; a < 4; a++) for (let b = 0; b < 3; b++) g += rr(sx + a * q, sy + b * q, q, q, 0, 'none', 'stroke="#CDEBFF" opacity=".25"') + (b === 1 && (a === 1 || a === 2) ? '' : `<g transform="translate(${sx + a * q} ${sy + b * q}) scale(${q / 100})">${smokeMark()}</g>`);
  g += place('patrol', 'r', 'sunk', sx + q, sy + q, q, false);
  const H = y + 16 + 3 * q + 30;
  return { W, H, html: svg(W, H, water(W, H, 'Dark', 0, 150) + g) };
}

module.exports = { boat, scorch, miss, smokeMark, HULL };
if (require.main === module) (async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const b = await chromium.launch();
  // body is built at vw x vh and saved at that size times scale
  const shot = async (name, n, vw, vh, scale, body) => {
    const p = await b.newPage({ viewport: { width: vw, height: vh }, deviceScaleFactor: scale });
    await p.setContent(`<style>${css(th[n])}html,body{width:${vw}px;height:${vh}px}</style>${body}`);
    await p.evaluate(() => document.fonts.ready); await p.screenshot({ path: `${OUT}/${name}.png` }); await p.close();
  };
  const sh = sheet();
  await shot('sea-boats', 'Dark', sh.W, sh.H, 1, sh.html);
  await shot('sea-place-phone', 'Dark', 390, 844, 2, placing('Dark', th.Dark));
  await shot('sea-battle-phone', 'Dark', 390, 844, 2, battle('Dark', th.Dark, false, false));
  await shot('sea-battle-phone-light', 'Light', 390, 844, 2, battle('Light', th.Light, false, true));
  // the shared PC frame is laid out at 1920 x 1080; three quarters of that is 1440 x 810
  await shot('sea-battle-pc', 'Dark', 1920, 1080, .75, battle('Dark', th.Dark, true, true));
  await b.close(); console.log('ok');
})();
