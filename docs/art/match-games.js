// The seven games inside the shared frame. Run: node match-games.js [screen names...]
const { tile, render } = require('./kit.js');
const F = require('./match-frame.js');
const { frame, svg, at, disc, dot, lastRing, winLine, slab, fourBoard, card, YOU, OPP } = F;
const n2 = v => Math.round(v * 100) / 100;
const P = pts => 'M' + pts.map(p => p.map(n2).join(' ')).join(' L');
const grad = (id, stops, extra = 'x1="0" y1="0" x2="0" y2="1"', type = 'linear') => `<${type}Gradient id="${id}" ${extra}>${stops.map(([o, c, a = 1]) => `<stop offset="${o}" stop-color="${c}" stop-opacity="${a}"/>`).join('')}</${type}Gradient>`;
const noise = (id, f, rgb, k, off, seed = 3) => `<filter id="${id}" x="0" y="0" width="100%" height="100%"><feTurbulence type="fractalNoise" baseFrequency="${f}" numOctaves="3" seed="${seed}"/><feColorMatrix values="0 0 0 0 ${rgb[0]} 0 0 0 0 ${rgb[1]} 0 0 0 0 ${rgb[2]} ${k} 0 0 0 ${off}"/><feComposite in2="SourceGraphic" operator="in"/></filter>`;
const blur = (id, s) => `<filter id="${id}" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="${s}"/></filter>`;
const you = o => Object.assign({}, YOU, o), opp = o => Object.assign({}, OPP, o);
const fit = (w, h, mw, mh) => { const k = Math.min(mw / w, mh / h); return [Math.floor(w * k), Math.floor(h * k)]; };

// ---------- Five in a Row ----------
function fiveBoard(mw, mh) {
  const s = Math.floor(Math.min(mw - 16, mh - 16) / 13), w = s * 13 + 16, r = s * .44, p = i => 8 + s * (i + .5);
  let g = '';
  for (let i = 0; i < 13; i++) g += `<path d="M${p(i)} ${p(0)} V${p(12)} M${p(0)} ${p(i)} H${p(12)}" stroke="#9C8BE6" stroke-width="${Math.max(1.5, s * .05)}" stroke-linecap="round"/>`;
  [[3, 3], [9, 3], [6, 6], [3, 9], [9, 9]].forEach(([x, y]) => g += `<circle cx="${p(x)}" cy="${p(y)}" r="${s * .12}" fill="#C9BEF7"/>`);
  const b = [[3, 9], [4, 8], [5, 7], [6, 6], [7, 5], [7, 7], [5, 5], [8, 8], [4, 6]], red = [[2, 10], [4, 7], [5, 6], [6, 7], [6, 5], [7, 6], [8, 6], [3, 8]];
  b.forEach(([x, y]) => g += disc(p(x), p(y), r, 'b')); red.forEach(([x, y]) => g += disc(p(x), p(y), r, 'r'));
  g += lastRing(p(7), p(5), r) + winLine(p(3), p(9), p(7), p(5), r);
  return { w, h: w, html: slab(w, w, g) };
}

// ---------- Filler ----------
const TC = ['#FF2D46', '#FF8A00', '#FFE000', '#1FCB3C', '#1FC4FF', '#A23BFF'];
const filler = (() => {
  let seed = 11; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const g = Array.from({ length: 7 }, () => Array.from({ length: 8 }, () => rnd() * 6 | 0));
  const mine = [[0, 6], [1, 6], [2, 6], [0, 5], [1, 5], [0, 4], [1, 4], [2, 5], [3, 5], [0, 3]], theirs = [[7, 0], [6, 0], [5, 0], [4, 0], [7, 1], [6, 1], [7, 2], [5, 1], [5, 2]];
  const key = (x, y) => x + ',' + y, sets = [[mine, 4], [theirs, 0]].map(([l, c]) => { l.forEach(([x, y]) => g[y][x] = c); return new Set(l.map(([x, y]) => key(x, y))); });
  // no neighbour may share an area's colour, or it would already belong to the area
  sets.forEach((set, i) => { const c = i ? 0 : 4; for (let y = 0; y < 7; y++) for (let x = 0; x < 8; x++) if (!set.has(key(x, y)) && g[y][x] === c && [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([a, b]) => set.has(key(x + a, y + b)))) g[y][x] = [1, 2, 3, 5][(x + y) % 4]; });
  return { g, sets, mine, theirs };
})();
function fillerBoard(c) {
  return (mw, mh) => {
    const s = Math.floor(Math.min((mw - 12) / 8, (mh - 12) / 7)), w = s * 8 + 12, h = s * 7 + 12;
    let out = `<defs>${TC.map((col, i) => grad('t' + i, [[0, col], [1, col]])).join('')}</defs><rect width="${w}" height="${h}" rx="20" fill="#160E36"/>`;
    filler.g.forEach((row, y) => row.forEach((v, x) => out += `<rect x="${6 + x * s + 2}" y="${6 + y * s + 2}" width="${s - 4}" height="${s - 4}" rx="${s * .18}" fill="${TC[v]}"/>`));
    [[filler.sets[0], '#1F6FFF'], [filler.sets[1], '#FF6A5C']].forEach(([set, col]) => {
      let d = '';
      set.forEach(k => { const [x, y] = k.split(',').map(Number), X = 6 + x * s, Y = 6 + y * s;
        // the tiles of one area are drawn as one solid shape
        out += `<rect x="${X - .5}" y="${Y - .5}" width="${s + 1}" height="${s + 1}" fill="${TC[filler.g[y][x]]}"/>`;
        if (!set.has((x - 1) + ',' + y)) d += `M${X} ${Y} v${s}`; if (!set.has((x + 1) + ',' + y)) d += `M${X + s} ${Y} v${s}`;
        if (!set.has(x + ',' + (y - 1))) d += `M${X} ${Y} h${s}`; if (!set.has(x + ',' + (y + 1))) d += `M${X} ${Y + s} h${s}`; });
      out += `<path d="${d}" fill="none" stroke="#fff" stroke-width="10" stroke-linecap="round"/><path d="${d}" fill="none" stroke="${col}" stroke-width="5" stroke-linecap="round"/>`;
    });
    return { w, h, html: svg(w, h, out) };
  };
}
const fillBtns = (c, s, gap, cols) => `<div style="display:grid;grid-template-columns:repeat(${cols},${s}px);gap:${gap}px">${TC.map((col, i) => { const used = i === 4 || i === 0; return `<div style="width:${s}px;height:${s}px;border-radius:16px;border:3px solid ${c.edge};box-shadow:0 5px 0 ${c.edge};background:${col};opacity:${used ? .25 : 1}"></div>`; }).join('')}</div>`;

// ---------- 21 Race ----------
const shape = (k, x, y, r) => [`<circle cx="${x}" cy="${y}" r="${r}" fill="#2F7BEA"/>`, `<path d="M${x} ${y - r * 1.15} L${x + r * 1.1} ${y + r * .85} H${x - r * 1.1} Z" fill="#F0574A"/>`, `<rect x="${x - r * .9}" y="${y - r * .9}" width="${r * 1.8}" height="${r * 1.8}" rx="${r * .3}" fill="#2F7BEA"/>`, `<path d="${P([0, 1, 2, 3, 4, 5].map(i => [x + r * 1.1 * Math.cos(i * Math.PI / 3), y + r * 1.1 * Math.sin(i * Math.PI / 3)]))}Z" fill="#F0574A"/>`][k];
const playing = (w, rank, k) => {
  const h = w * 1.44;
  if (rank == null) return svg(w, h + 4, `<rect y="4" width="${w}" height="${h}" rx="${w * .14}" fill="#0C0618"/><rect x="1.5" y="1.5" width="${w - 3}" height="${h - 3}" rx="${w * .13}" fill="#6D45D8" stroke="#241640" stroke-width="3"/><rect x="${w * .12}" y="${w * .12}" width="${w * .76}" height="${h - w * .24}" rx="${w * .08}" fill="none" stroke="#CDBBFF" stroke-width="3"/>${shape(0, w * .38, h * .5, w * .13)}${shape(1, w * .65, h * .51, w * .13)}`);
  const col = k % 2 ? '#C9382C' : '#1D5CC0', face = 'JQK'.includes(rank), big = w * .5, txt = (x, y, s, a) => `<text x="${x}" y="${y}" font-size="${s}" text-anchor="${a}" style="font-family:FO" fill="${col}">${rank}</text>`;
  const corner = `${txt(w * .18, w * .32, w * .26, 'middle')}${shape(k, w * .18, w * .46, w * .08)}`;
  return svg(w, h + 4, `<rect y="4" width="${w}" height="${h}" rx="${w * .14}" fill="#0C0618"/><rect x="1.5" y="1.5" width="${w - 3}" height="${h - 3}" rx="${w * .13}" fill="#FFFDF6" stroke="#241640" stroke-width="3"/>${corner}<g transform="rotate(180 ${w / 2} ${h / 2})">${corner}</g>${face
    ? `<path d="M${w * .34} ${h * .42} V${h * .28} L${w * .42} ${h * .35} L${w * .5} ${h * .25} L${w * .58} ${h * .35} L${w * .66} ${h * .28} V${h * .42} Z" fill="#FFC928" stroke="#241640" stroke-width="2" stroke-linejoin="round"/>${txt(w / 2, h * .73, big, 'middle')}`
    : txt(w / 2, h / 2 + big * .34, big, 'middle')}`);
};
const raceBoard = (c, o) => (mw, mh, wide) => {
  const w = wide ? 720 : 358, h = wide ? 720 : 440, cw = wide ? 128 : 76;
  const side = (name, cls, total, cards) => `<div class="col" style="gap:${wide ? 16 : 12}px;align-items:center"><div class="row" style="gap:12px"><span class="t20 ${cls}">${name}</span><span class="t28">${total}</span></div><div class="row" style="gap:12px">${cards.map(([r, k]) => playing(cw, r, k)).join('')}</div></div>`;
  const mid = o.perfect
    ? `<div class="card col" style="align-items:center;gap:4px;padding:8px 24px;background:${c.accent};color:${c.onAccent}"><div class="t28">Perfect 21, +2</div><div class="t14">CPU draws to 16 and stops on 17</div></div>`
    : `<div class="col" style="align-items:center;gap:4px"><div class="t20">Round 3 · first to 5 points</div><div class="t14 quiet">CPU draws to 16 and stops on 17</div></div>`;
  return { w, h, html: `<div class="col" style="width:${w}px;height:${h}px;border-radius:20px;border:3px solid ${c.edge};background:${c.well};justify-content:space-between;align-items:center;padding:${wide ? 32 : 16}px 0">${side('CPU', 'opp', o.cpuTotal, o.cpu)}${mid}${side('You', 'you', o.myTotal, o.me)}</div>` };
};
const raceCtl = (c, done) => {
  const b = (t, cls, w) => `<div class="btn ${cls}" style="width:${w}px;${done && cls ? '' : ''}">${t}</div>`;
  return done
    ? { w: 358, h: 57, html: b('Next Round', 'main', 358), pcW: 240, pcH: 57, pcHtml: b('Next Round', 'main', 240) }
    : { w: 358, h: 57, html: `<div class="row" style="gap:12px">${b('Draw', 'main', 173)}${b('Stop', '', 173)}</div>`, pcW: 240, pcH: 120, pcHtml: `<div class="col" style="gap:16px">${b('Draw', 'main', 240)}${b('Stop', '', 240)}</div>` };
};

// ---------- Cup Pong (a true perspective picture) ----------
function cupPicture(rerack) {
  const W = 600, H = 915, a = 37 * Math.PI / 180, ca = Math.cos(a), sa = Math.sin(a), camY = 12, camZ = -7.5;
  const raw = ([x, y, z]) => { const dy = y - camY, dz = z - camZ, d = dz * ca - dy * sa; return [x / d, -(dy * ca + dz * sa) / d, d]; };
  const TW = 2.85, TL = 14.6;
  const ext = [[-TW, 0, -.2], [TW, 0, -.2], [-TW, -.6, -.2], [TW, -.6, -.2], [-TW, 0, TL], [TW, 0, TL], [-.6, 1.3, 13.3], [0, 5.2, 8]].map(raw);
  const xs = ext.map(p => p[0]), ys = ext.map(p => p[1]), bx = [Math.min(...xs), Math.max(...xs)], by = [Math.min(...ys), Math.max(...ys)];
  const f = Math.min((W - 28) / (bx[1] - bx[0]), (H - 40) / (by[1] - by[0]));
  const ox = W / 2 - f * (bx[0] + bx[1]) / 2, oy = H / 2 - f * (by[0] + by[1]) / 2;
  const pr = p => { const [x, y] = raw(p); return [ox + f * x, oy + f * y]; };
  const scale = p => f / raw(p)[2];
  const ring = (x, y, z, r, a0 = 0, a1 = 360, n = 48) => Array.from({ length: n + 1 }, (_, i) => { const t = (a0 + (a1 - a0) * i / n) * Math.PI / 180; return pr([x + r * Math.cos(t), y, z + r * Math.sin(t)]); });
  const hull = pts => { pts = [...pts].sort((p, q) => p[0] - q[0] || p[1] - q[1]); const cr = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]); const half = l => l.reduce((h, p) => { while (h.length > 1 && cr(h[h.length - 2], h[h.length - 1], p) <= 0) h.pop(); h.push(p); return h; }, []); return [...half(pts).slice(0, -1), ...half(pts.reverse()).slice(0, -1)]; };
  const quad = (x0, x1, z0, z1, y = 0) => P([pr([x0, y, z0]), pr([x1, y, z0]), pr([x1, y, z1]), pr([x0, y, z1])]) + 'Z';
  const COL = { b: ['#0E3C8C', '#1E63CE', '#4F97F5', '#C4DEFF', '#0A2A66'], r: ['#A32A20', '#E2483C', '#FF8074', '#FFD3CD', '#741B14'] };
  let defs = blur('soft', 6) + blur('soft2', 2.5) + noise('speck', '.5', [0, 0, 0], .5, -.2)
    + grad('floor', [[0, '#1B1230'], [1, '#382650']]) + grad('wood', [[0, '#A8713F'], [1, '#D29A5E']]) + grad('edge', [[0, '#8A5A30'], [1, '#4E2F17']])
    + grad('gloss', [[0, '#fff', .2], [.45, '#fff', .04], [1, '#000', .1]])
    + grad('ball', [[0, '#FFFFFF'], [.6, '#EDEBF2'], [1, '#9C97AE']], 'cx=".36" cy=".3" r=".75"', 'radial');
  for (const [k, [dk, md, lt, rim, deep]] of Object.entries(COL)) defs += grad('body' + k, [[0, dk], [.12, md], [.3, lt], [.5, md], [.85, dk], [1, md]], 'x1="0" y1="0" x2="1" y2="0"')
    + grad('in' + k, [[0, deep], [.55, dk], [1, md]]) + grad('rim' + k, [[0, rim], [.6, lt], [1, md]], 'x1="0" y1="0" x2="1" y2="1"');
  let s = `<rect width="${W}" height="${H}" fill="url(#floor)"/>`;
  // table: shadow, thickness, top, planks, grain
  s += `<path d="${quad(-TW - .1, TW + .5, -.7, TL, -1)}" fill="#000" opacity=".45" filter="url(#soft)"/>`;
  s += `<path d="${P([pr([-TW, 0, 0]), pr([TW, 0, 0]), pr([TW, -.55, 0]), pr([-TW, -.55, 0])])}Z" fill="url(#edge)"/>`;
  s += `<path d="${quad(-TW, TW, 0, TL)}" fill="url(#wood)"/><clipPath id="top"><path d="${quad(-TW, TW, 0, TL)}"/></clipPath><g clip-path="url(#top)">`;
  let seed = 5; const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const pw = 2 * TW / 6;
  for (let i = 0; i < 6; i++) {
    const x = -TW + i * pw;
    s += `<path d="${quad(x, x + pw, 0, TL)}" fill="${['#000', '#fff', '#5a2c08', '#fff', '#000', '#7a3d10'][i]}" opacity="${[.07, .06, .1, .03, .04, .12][i]}"/>`;
    for (let j = 0; j < 9; j++) { const gx = x + rnd() * pw, ph = rnd() * 9, amp = .02 + rnd() * .07, z0 = rnd() * 8 - 1, z1 = z0 + 4 + rnd() * 10;
      s += `<path d="${P(Array.from({ length: 30 }, (_, q) => { const z = z0 + (z1 - z0) * q / 29; return pr([gx + Math.sin(z * .9 + ph) * amp, 0, z]); }))}" fill="none" stroke="#5C3312" stroke-width="${n2(.6 + rnd() * 1.6)}" opacity="${n2(.18 + rnd() * .22)}"/>`; }
    s += `<path d="${P([pr([x, 0, 0]), pr([x, 0, TL])])}" stroke="#4A2708" stroke-width="2" opacity=".55"/>`;
  }
  s += `<rect width="${W}" height="${H}" filter="url(#speck)" opacity=".25"/></g>`;
  s += `<path d="${quad(-TW + .18, TW - .18, .18, TL - .18)}" fill="none" stroke="#F6E7C8" stroke-width="3" opacity=".8"/><path d="${quad(-TW + .18, TW - .18, 7.26, 7.34)}" fill="#F6E7C8" opacity=".85"/>`;
  s += `<path d="${quad(-TW, TW, 0, TL)}" fill="url(#gloss)"/><path d="${P([pr([-TW, 0, 0]), pr([TW, 0, 0])])}" stroke="#F2C48C" stroke-width="3"/>`;
  // cups
  const R = .5, B = .34, CH = 1.2;
  const cup = ([x, z, k]) => {
    const [dk, md, lt, rim, deep] = COL[k], rad = y => B + (R - B) * y / CH;
    const body = hull([...ring(x, CH, z, R), ...ring(x, 0, z, B)]);
    const inner = P(ring(x, CH, z, R * .87)) + 'Z', id = `o${k}${n2(x)}_${n2(z)}`.replace(/[.-]/g, 'm');
    const arc = (y, col, sw, op) => `<path d="${P(ring(x, y, z, rad(y), 180, 360, 30))}" fill="none" stroke="${col}" stroke-width="${n2(scale([x, y, z]) * sw)}" opacity="${op}"/>`;
    let o = `<path d="${P(ring(x + .28, 0, z + .12, .56))}Z" fill="#2A1204" opacity=".5" filter="url(#soft)"/><path d="${P(ring(x + .04, 0, z, B * 1.08))}Z" fill="#1E0C02" opacity=".65" filter="url(#soft2)"/>`;
    o += `<path d="${P(body)}Z" fill="url(#body${k})"/>`;
    o += arc(CH * .8, dk, .045, .8) + arc(CH * .77, lt, .022, .75) + arc(.2, dk, .035, .7) + arc(.17, lt, .018, .6) + arc(.015, deep, .03, .9);
    o += `<path d="${P([pr([x + R * Math.cos(4.02), CH * .74, z + R * .92 * Math.sin(4.02)]), pr([x + R * Math.cos(4.2), CH * .74, z + R * .92 * Math.sin(4.2)]), pr([x + B * Math.cos(4.2), .28, z + B * Math.sin(4.2)]), pr([x + B * Math.cos(4.06), .28, z + B * Math.sin(4.06)])])}Z" fill="#fff" opacity=".4" filter="url(#soft2)"/>`;
    o += `<path d="${P(ring(x, CH, z, R * 1.04))}Z" fill="url(#rim${k})" stroke="${dk}" stroke-width="1.5"/>`;
    o += `<path d="${inner}" fill="url(#in${k})"/><clipPath id="${id}"><path d="${inner}"/></clipPath><g clip-path="url(#${id})"><path d="${P(ring(x, .25, z, rad(.25) * .92))}Z" fill="${dk}"/><path d="${P(ring(x, .25, z, rad(.25) * .92, 20, 160, 20))}" fill="none" stroke="${lt}" stroke-width="2" opacity=".6"/><path d="${P(ring(x, CH * .7, z, rad(CH * .7) * .88, 0, 180, 30))}" fill="none" stroke="${lt}" stroke-width="2" opacity=".45"/></g>`;
    o += `<path d="${P(ring(x, CH, z, R * .955, 190, 300, 20))}" fill="none" stroke="#fff" stroke-width="2.5" stroke-linecap="round" opacity=".85"/><path d="${P(ring(x, CH, z, R * .87, 10, 170, 30))}" fill="none" stroke="${deep}" stroke-width="1.5"/>`;
    return o;
  };
  const rack = (rows, k, z0, dir) => rows.flatMap((n, r) => Array.from({ length: n }, (_, i) => [(i - (n - 1) / 2) * 1.1, z0 + dir * r * .98, k]));
  const far = rerack ? rack([3, 2, 1], 'r', 13.4, -1) : rack([4, 3, 2, 1], 'r', 13.4, -1);
  const near = rack([4, 3, 2, 1], 'b', 1.1, 1).filter((_, i) => !rerack || ![7, 9].includes(i));
  if (rerack) {
    rack([4, 3, 2, 1], 'r', 13.4, -1).forEach(([x, z]) => s += `<path d="${P(ring(x, 0, z, .38))}Z" fill="none" stroke="#FFF3D8" stroke-width="2" stroke-dasharray="5 5" opacity=".75"/>`);
    [[-2.3, 12.2, -1.5, 13.2, -1], [2.3, 12.2, 1.5, 13.2, 1], [1.7, 9.8, .9, 10.9, 1]].forEach(([x0, z0, x1, z1]) => { const p0 = pr([x0, 0, z0]), p1 = pr([x1, 0, z1]), t = Math.atan2(p1[1] - p0[1], p1[0] - p0[0]);
      s += `<path d="${P([p0, p1])} M${n2(p1[0] - 14 * Math.cos(t - .5))} ${n2(p1[1] - 14 * Math.sin(t - .5))} L${p1.map(n2).join(' ')} L${n2(p1[0] - 14 * Math.cos(t + .5))} ${n2(p1[1] - 14 * Math.sin(t + .5))}" fill="none" stroke="#FFD84D" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>`; });
  }
  const all = [...far, ...near].sort((p, q) => q[1] - p[1] || Math.abs(q[0]) - Math.abs(p[0]));
  all.forEach(c => s += cup(c));
  if (!rerack) {
    const path = t => [-.1 + .7 * t, 1 + 9.6 * t - 6.2 * t * t, 1.7 + 10.6 * t];
    for (let t = .08; t < .31; t += .04) { const p = pr(path(t)); s += `<circle cx="${n2(p[0])}" cy="${n2(p[1])}" r="${n2(scale(path(t)) * (.04 + t * .07))}" fill="#fff" opacity="${n2(.55 + t * .8)}"/>`; }
    const b = path(.36), bp = pr(b), br = scale(b) * .3;
    s += `<path d="${P(ring(b[0] + .3, 0, b[2], .34))}Z" fill="#2A1204" opacity=".45" filter="url(#soft)"/><circle cx="${n2(bp[0])}" cy="${n2(bp[1])}" r="${n2(br)}" fill="url(#ball)"/>`;
  }
  return `<defs>${defs}</defs>${s}`;
}
const picture = (W, H, body, rx = 24) => (mw, mh) => { const [w, h] = fit(W, H, mw, mh); return { w, h, html: svg(w, h, `<clipPath id="pic"><rect width="${W}" height="${H}" rx="${rx}"/></clipPath><g clip-path="url(#pic)">${body}</g><rect width="${W}" height="${H}" rx="${rx}" fill="none" stroke="#0C0618" stroke-width="${3 * W / w * 2}"/>`, `0 0 ${W} ${H}`) }; };

// ---------- 8 Ball Pool ----------
const BC = ['#FFC400', '#1656C9', '#E12B1F', '#5E2DA3', '#FF7600', '#0D8B47', '#8C1D30'];
function poolPicture(land) {
  const T = ([x, y]) => land ? [y, 100 - x] : [x, y];
  const poly = pts => P(pts.map(T)) + 'Z';
  const rect = (x0, y0, x1, y1, r, extra) => { const a = T([x0, y0]), b = T([x1, y1]); return `<rect x="${Math.min(a[0], b[0])}" y="${Math.min(a[1], b[1])}" width="${Math.abs(b[0] - a[0])}" height="${Math.abs(b[1] - a[1])}" rx="${r}" ${extra}/>`; };
  const [vx, vy, vw, vh] = land ? [-20, -20, 240, 140] : [-20, -20, 140, 240];
  let defs = blur('b1', .9) + blur('b2', .35) + noise('felt', '1.6', [0, .12, .05], 1.3, -.45) + noise('felt2', '1.9', [.7, 1, .85], 1.1, -.55, 9)
    + noise('grain', land ? '.02 .55' : '.55 .02', [.16, .06, 0], 2.2, -.8, 4)
    + grad('cloth', [[0, '#1FA36B'], [.55, '#148757'], [1, '#0A5C3B']], 'cx=".5" cy=".5" r=".7"', 'radial')
    + grad('wood', [[0, '#8C4A23'], [.5, '#6B3114'], [1, '#83431E']], 'x1="0" y1="0" x2="1" y2="1"')
    + grad('sphere', [[0, '#fff', .55], [.22, '#fff', .08], [.62, '#000', 0], [1, '#000', .55]], 'cx=".38" cy=".32" r=".68"', 'radial')
    + grad('hole', [[0, '#000'], [.75, '#050302'], [1, '#2A1A10']], 'cx=".5" cy=".5" r=".5"', 'radial')
    + grad('shaft', [[0, '#FFF0CE'], [.5, '#E3B878'], [1, '#9C6E3A']], land ? 'x1="0" y1="0" x2="0" y2="1"' : 'x1="0" y1="0" x2="1" y2="0"');
  let s = rect(-20, -20, 120, 220, 0, 'fill="#241838"');
  s += rect(-14, -13, 118, 218, 12, 'fill="#000" opacity=".5" filter="url(#b1)"');
  s += rect(-17, -17, 117, 217, 12, 'fill="url(#wood)"') + rect(-17, -17, 117, 217, 12, 'filter="url(#grain)" fill="#000"');
  s += rect(-16.4, -16.4, 116.4, 216.4, 11.5, 'fill="none" stroke="#C98652" stroke-width=".8" opacity=".7"');
  s += rect(-5.6, -5.6, 105.6, 205.6, 3, 'fill="#3A1B0A"');
  s += rect(-5, -5, 105, 205, 2.5, 'fill="url(#cloth)"') + rect(-5, -5, 105, 205, 2.5, 'fill="#000" filter="url(#felt)" opacity=".55"') + rect(-5, -5, 105, 205, 2.5, 'fill="#000" filter="url(#felt2)" opacity=".22"');
  // cushions, angled at the pocket jaws
  const cush = [[[8, 0], [92, 0], [95.5, -5], [4.5, -5]], [[8, 200], [92, 200], [95.5, 205], [4.5, 205]], [[0, 8], [0, 94], [-5, 96], [-5, 4.5]], [[0, 106], [0, 192], [-5, 195.5], [-5, 104]], [[100, 8], [100, 94], [105, 96], [105, 4.5]], [[100, 106], [100, 192], [105, 195.5], [105, 104]]];
  cush.forEach(c => { s += `<path d="${P([c[0], c[1]].map(([x, y]) => T([x + (x === 0 ? 1.4 : x === 100 ? -1.4 : 0), y + (y === 0 ? 1.4 : y === 200 ? -1.4 : 0)])))}" stroke="#000" stroke-width="2.6" opacity=".35" filter="url(#b1)"/><path d="${poly(c)}" fill="#107348"/><path d="${P([T(c[0]), T(c[1])])}" stroke="#3FC48A" stroke-width=".8" stroke-linecap="round"/>`; });
  // head line and spot
  s += `<path d="${P([T([1, 150]), T([99, 150])])}" stroke="#BFF0D6" stroke-width=".35" opacity=".45"/><circle cx="${T([50, 50])[0]}" cy="${T([50, 50])[1]}" r=".9" fill="#BFF0D6" opacity=".55"/>`;
  [[-2.2, -2.2, 7], [102.2, -2.2, 7], [-2.2, 202.2, 7], [102.2, 202.2, 7], [-4.6, 100, 5.8], [104.6, 100, 5.8]].forEach(([x, y, r]) => { const [a, b] = T([x, y]);
    s += `<circle cx="${a}" cy="${b}" r="${r + 1.3}" fill="#B9BEC9"/><circle cx="${a}" cy="${b}" r="${r + .6}" fill="#2B2320"/><circle cx="${a}" cy="${b}" r="${r}" fill="url(#hole)"/>`; });
  const sight = (x, y) => { const [a, b] = T([x, y]); return `<circle cx="${a}" cy="${b}" r="1.15" fill="#F4E9CE" stroke="#3A1B0A" stroke-width=".35"/>`; };
  [25, 50, 75].forEach(x => s += sight(x, -11) + sight(x, 211));
  [25, 50, 75, 125, 150, 175].forEach(y => s += sight(-11, y) + sight(111, y));
  const R = 4.5;
  const ball = (n, x, y, rot) => { const [a, b] = T([x, y]), col = n === 0 ? '#F7F3EA' : n === 8 ? '#17141C' : BC[(n - 1) % 8], stripe = n > 8;
    let o = `<ellipse cx="${a + 1.3}" cy="${b + 1.6}" rx="${R}" ry="${R * .9}" fill="#000" opacity=".48" filter="url(#b2)"/><circle cx="${a}" cy="${b}" r="${R}" fill="${stripe ? '#F7F3EA' : col}"/>`;
    if (stripe) o += `<clipPath id="s${n}"><circle cx="${a}" cy="${b}" r="${R}"/></clipPath><g clip-path="url(#s${n})"><rect x="${a - R - 1}" y="${b - R * .62}" width="${2 * R + 2}" height="${R * 1.24}" fill="${col}" transform="rotate(${rot} ${a} ${b})"/></g>`;
    if (n) o += `<circle cx="${a}" cy="${b}" r="${R * .55}" fill="#FBF8F0"/><text x="${a}" y="${b + R * .27}" font-size="${R * (n > 9 ? .72 : .8)}" text-anchor="middle" fill="#14101C" style="font-family:N;font-weight:800">${n}</text>`;
    return o + `<circle cx="${a}" cy="${b}" r="${R}" fill="url(#sphere)"/><ellipse cx="${a - R * .36}" cy="${b - R * .46}" rx="${R * .2}" ry="${R * .12}" fill="#fff" opacity=".9" transform="rotate(-35 ${a - R * .36} ${b - R * .46})"/>`; };
  const cue = [50, 146], target = [34, 82];
  const d = [target[0] - cue[0], target[1] - cue[1]], L = Math.hypot(...d), u = [d[0] / L, d[1] / L];
  const ghost = [target[0] - u[0] * R * 2, target[1] - u[1] * R * 2], along = k => T([cue[0] + u[0] * k, cue[1] + u[1] * k]);
  s += `<path d="${P([along(R + 2), T([ghost[0] - u[0] * R, ghost[1] - u[1] * R])])}" stroke="#fff" stroke-width=".7" stroke-dasharray="2.4 2" opacity=".85"/><circle cx="${T(ghost)[0]}" cy="${T(ghost)[1]}" r="${R}" fill="none" stroke="#fff" stroke-width=".6" opacity=".9"/>`;
  [[1, target[0] - 0, target[1], 0], [2, 71, 33, 0], [4, 16, 24, 0], [5, 82, 121, 0], [6, 27, 176, 0], [7, 63, 66, 0], [8, 55, 101, 0], [9, 86, 64, -25], [10, 20, 122, 35], [12, 48, 40, 10], [13, 77, 170, -40], [14, 12, 62, 60], [15, 66, 130, -10]].forEach(b => s += ball(...b));
  s += ball(0, ...cue, 0);
  // cue stick: stays on the table picture, clear of everything
  const n = [-u[1], u[0]], q = (k, w) => [T([cue[0] - u[0] * k + n[0] * w, cue[1] - u[1] * k + n[1] * w]), T([cue[0] - u[0] * k - n[0] * w, cue[1] - u[1] * k - n[1] * w])];
  const seg = (k0, w0, k1, w1, fill) => { const [a, b] = q(k0, w0), [c, e] = q(k1, w1); return `<path d="${P([a, c, e, b])}Z" fill="${fill}"/>`; };
  const sh = `<path d="${P([...[q(9, .7)[0], q(70, 1.6)[0], q(70, 1.6)[1], q(9, .7)[1]]])}Z" fill="#000" opacity=".35" transform="translate(2.5 3)" filter="url(#b1)"/>`;
  s += sh + seg(8, .65, 9.2, .7, '#3B82C4') + seg(9.2, .7, 11, .75, '#F5F1E6') + seg(11, .75, 48, 1.25, 'url(#shaft)') + seg(48, 1.25, 70, 1.65, '#3A1E12') + seg(52, 1.33, 54, 1.36, '#E8C46A') + seg(70, 1.65, 72, 1.65, '#161010');
  return { W: vw, H: vh, body: `<defs>${defs}</defs>${s}`, vb: `${vx} ${vy} ${vw} ${vh}` };
}
const poolBoard = (mw, mh, wide) => { const p = poolPicture(wide), [w, h] = fit(p.W, p.H, mw, mh); return { w, h, html: svg(w, h, p.body, p.vb, 'style="border-radius:20px"') }; };
const miniBall = (n) => { const col = BC[(n - 1) % 8]; return svg(16, 16, `<circle cx="8" cy="8" r="7.5" fill="${n > 8 ? '#F7F3EA' : col}" stroke="#0C0618"/>${n > 8 ? `<path d="M1.2 5 H14.8 Q16 8 14.8 11 H1.2 Q0 8 1.2 5Z" fill="${col}"/>` : ''}<circle cx="8" cy="8" r="4" fill="#fff"/><text x="8" y="10.4" font-size="${n > 9 ? 6 : 7}" text-anchor="middle" fill="#14101C" style="font-family:N;font-weight:800">${n}</text>`); };
const trayOf = l => `<span class="row" style="gap:4px">${l.map(miniBall).join('')}</span>`;

// ---------- Mini Golf ----------
function golfPicture() {
  const course = [[12, 8], [88, 8], [88, 66], [73, 84], [88, 104], [88, 160], [12, 160], [12, 104], [27, 84], [12, 66]];
  const d = P(course) + 'Z';
  let defs = blur('b1', 1.1) + blur('b2', .4)
    + noise('blade', '1.5 .9', [.02, .2, .02], 2, -.75) + noise('tip', '1.9', [.85, 1, .5], 1.8, -.85, 8) + noise('rough', '.7', [0, .1, 0], 2.2, -.8, 2) + noise('sand', '1.7', [.45, .28, .08], 1.8, -.7, 5) + noise('grain', '.04 .7', [.25, .1, 0], 2, -.75, 6)
    + grad('turf', [[0, '#5FBE48'], [1, '#3E9A33']]) + grad('sandg', [[0, '#D9B46E'], [.5, '#F0D597'], [1, '#F7E3AE']]) + grad('cupg', [[0, '#000'], [.6, '#16110C'], [1, '#6E6152']])
    + grad('sph', [[0, '#fff'], [.55, '#EEF0F4'], [1, '#8D93A3']], 'cx=".36" cy=".3" r=".75"', 'radial')
    + grad('woodtop', [[0, '#E1A866'], [.5, '#C2854A'], [1, '#D59A59']], 'x1="0" y1="0" x2="1" y2="1"') + grad('flag', [[0, '#FFE26A'], [.5, '#FFB81F'], [1, '#FFD447']], 'x1="0" y1="0" x2="1" y2="0"');
  let s = `<rect width="100" height="172" fill="#2E6B2C"/><rect width="100" height="172" filter="url(#rough)" fill="#000"/><rect width="100" height="172" filter="url(#tip)" fill="#000" opacity=".22"/>`;
  s += `<path d="${d}" fill="none" stroke="#000" stroke-width="7" stroke-linejoin="round" opacity=".45" filter="url(#b1)" transform="translate(1.5 3.5)"/>`;
  s += `<path d="${d}" fill="url(#turf)"/><clipPath id="c"><path d="${d}"/></clipPath><g clip-path="url(#c)">`;
  for (let i = 0; i < 12; i++) s += `<rect x="0" y="${8 + i * 14}" width="100" height="7" fill="#C9FF9A" opacity=".16"/>`;
  s += `<rect width="100" height="172" filter="url(#blade)" fill="#000" opacity=".55"/><rect width="100" height="172" filter="url(#tip)" fill="#000" opacity=".3"/>`;
  s += `<path d="${d}" fill="none" stroke="#000" stroke-width="11" opacity=".32" filter="url(#b1)"/>`;
  const bunker = (path) => `<path d="${path}" fill="#2F6B27" stroke="#2F6B27" stroke-width="2.4"/><path d="${path}" fill="url(#sandg)"/><path d="${path}" fill="#000" filter="url(#sand)" opacity=".8"/><clipPath id="k${path.length}"><path d="${path}"/></clipPath><path d="${path}" fill="none" stroke="#6E4A18" stroke-width="3.5" opacity=".5" filter="url(#b1)" clip-path="url(#k${path.length})" transform="translate(.8 1.4)"/>`;
  s += bunker('M15 30 C20 22 34 26 33 37 C32 45 38 50 30 56 C20 62 14 54 16 46 C18 39 12 36 15 30Z') + bunker('M66 45 C74 40 86 44 84 54 C82 62 70 64 65 58 C60 52 61 48 66 45Z') + '</g>';
  // wooden walls
  const wall = (path) => `<path d="${path}" fill="none" stroke="#5C3413" stroke-width="5.6" stroke-linejoin="round" transform="translate(0 2.4)"/><path d="${path}" fill="none" stroke="url(#woodtop)" stroke-width="5.6" stroke-linejoin="round"/><path d="${path}" fill="none" stroke="#FFE0AE" stroke-width=".6" stroke-linejoin="round" transform="translate(-1.6 -1.6)" opacity=".55"/>`;
  s += wall(d);
  s += `<mask id="wm" maskUnits="userSpaceOnUse" x="0" y="0" width="100" height="172"><path d="${d}" fill="none" stroke="#fff" stroke-width="5.6" stroke-linejoin="round"/></mask><rect width="100" height="172" mask="url(#wm)" fill="#000" filter="url(#grain)"/>`;
  course.forEach(([x, y]) => s += `<circle cx="${x}" cy="${y}" r="1" fill="#9AA0AE" stroke="#4A3018" stroke-width=".35"/>`);
  // wooden block
  s += `<rect x="40" y="81" width="24" height="9" rx="1.5" fill="#000" opacity=".4" filter="url(#b1)" transform="translate(1.5 4)"/><rect x="38" y="81" width="24" height="9" rx="1.5" fill="#6B3F1B"/><rect x="38" y="78" width="24" height="9" rx="1.5" fill="url(#woodtop)"/><rect x="38" y="78" width="24" height="9" rx="1.5" filter="url(#grain)" fill="#000"/><path d="M39 78.6 H61" stroke="#FFE0AE" stroke-width=".6" opacity=".8"/>`;
  // cup with depth, flag and its shadow
  s += `<path d="M50 30 L72 37.5" stroke="#000" stroke-width="1.6" opacity=".3" stroke-linecap="round" filter="url(#b2)"/><path d="M66 35.5 L78 34 L72.5 39Z" fill="#000" opacity=".28" filter="url(#b2)"/>`;
  s += `<ellipse cx="50" cy="30" rx="6.6" ry="5" fill="#2F6B27" opacity=".5"/><ellipse cx="50" cy="30" rx="5.8" ry="4.3" fill="#E9ECE4"/><ellipse cx="50" cy="30.3" rx="5" ry="3.6" fill="url(#cupg)"/><path d="M45.6 31.6 Q50 35.2 54.4 31.6" fill="none" stroke="#C9CCC0" stroke-width=".7" opacity=".8"/>`;
  s += `<rect x="49.3" y="7" width="1.4" height="24" rx=".6" fill="#F4F4F8"/><rect x="50.1" y="7" width=".6" height="24" fill="#9CA1AE"/><circle cx="50" cy="7" r="1.3" fill="#FFD84D"/><path d="M50.7 8.5 C55 6.5 58 11 66 10.5 C62 13.5 60 15 62 18 C57 18.5 54 15.5 50.7 17.5Z" fill="url(#flag)" stroke="#9A6A00" stroke-width=".4"/>`;
  // balls
  const ball = (x, y, ring, op = 1) => { const r = 3.5; let o = `<g opacity="${op}"><ellipse cx="${x + 1.4}" cy="${y + 2}" rx="${r}" ry="${r * .75}" fill="#000" opacity=".42" filter="url(#b2)"/><circle cx="${x}" cy="${y}" r="${r + 1.1}" fill="none" stroke="${ring}" stroke-width=".8"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#sph)"/>`;
    for (let j = -3; j <= 3; j++) for (let i = -3; i <= 3; i++) { const dx = (i + (j & 1) * .5) * .98, dy = j * .86, q = Math.hypot(dx, dy) / r; if (q < .86) o += `<circle cx="${n2(x + dx)}" cy="${n2(y + dy)}" r="${n2(.3 * (1 - q * .4))}" fill="#7E8598" opacity=".42"/>`; }
    return o + '</g>'; };
  s += ball(68, 112, '#FF7D70', .7);
  // aim: pull back below, dotted putt ahead
  for (let i = 1; i <= 8; i++) s += `<circle cx="${50 - i * 1.6}" cy="${140 - i * 6.4}" r="${1.15 - i * .07}" fill="#fff" opacity="${1 - i * .08}"/>`;
  s += `<path d="M50 140 L53.5 154" stroke="#fff" stroke-width="1.2" stroke-linecap="round" opacity=".75"/><circle cx="53.8" cy="155" r="2.4" fill="none" stroke="#fff" stroke-width="1"/>`;
  s += ball(50, 140, '#5AA5FF');
  return `<defs>${defs}</defs>${s}`;
}

// ---------- screens ----------
const T = (text, who, time, frac, note) => ({ text, who, time, frac, note });
const bars = (y, o) => ({ you: you(Object.assign({ turn: true }, y)), opp: opp(o) });
const plain = { of: 0 };
const screens = {
  four: (c, w) => frame(c, w, Object.assign({ board: fourBoard('win'), status: T('You win!', 'b') }, bars())),
  five: (c, w) => frame(c, w, Object.assign({ board: fiveBoard, status: T('You win!', 'b') }, bars())),
  filler: (c, w) => frame(c, w, Object.assign({ board: fillerBoard(c), status: T('Your turn', 'b', '0:14', .5), controls: { w: 352, h: 57, html: fillBtns(c, 52, 8, 6), pcW: 168, pcH: 264, pcHtml: fillBtns(c, 76, 16, 2) } },
    bars({ score: filler.mine.length, sub: 'Tiles', of: 0 }, { score: filler.theirs.length, sub: 'Tiles', of: 0 }))),
  race: (c, w) => frame(c, w, Object.assign({ board: raceBoard(c, { cpu: [['9', 1], [null]], cpuTotal: '9 + ?', me: [['K', 0], ['4', 2]], myTotal: 14 }), status: T('Draw or stop', 'b', '0:12', .6), controls: raceCtl(c) },
    bars({ sub: 'Points', of: 5, won: 2, score: 2 }, { name: 'CPU', flairs: [], sub: 'Points', of: 5, won: 1, score: 1 }))),
  'race-perfect': (c, w) => frame(c, w, Object.assign({ board: raceBoard(c, { perfect: true, cpu: [['Q', 1], ['8', 3]], cpuTotal: 18, me: [['A', 0], ['K', 2]], myTotal: 21 }), status: T('You win the round', 'b'), controls: raceCtl(c, true) },
    bars({ sub: 'Points', of: 5, won: 4, score: 4 }, { name: 'CPU', flairs: [], sub: 'Points', of: 5, won: 1, score: 1 }))),
  cup: (c, w) => frame(c, w, Object.assign({ board: picture(600, 915, cupPicture(false)), status: T('Your throw', 'b', '0:15', .7) }, bars({ sub: 'Cups left', of: 0, score: 10 }, { sub: 'Cups left', of: 0, score: 10 }))),
  'cup-reracking': (c, w) => frame(c, w, Object.assign({ board: picture(600, 915, cupPicture(true)), status: T('Reracking...', '') }, bars({ sub: 'Cups left', of: 0, score: 8, turn: false }, { sub: 'Cups left', of: 0, score: 6 }))),
  pool: (c, w) => frame(c, w, Object.assign({ board: poolBoard, status: T('Your shot', 'b', '0:24', .8, 'Drag to aim, pull the cue back and let go') },
    bars({ sub: 'Solids ' + trayOf([1, 2, 4, 5, 6, 7]), of: 0, score: 1 }, { sub: 'Stripes ' + trayOf([9, 10, 12, 13, 14, 15]), of: 0, score: 1 }))),
  golf: (c, w) => frame(c, w, Object.assign({ board: picture(100, 172, golfPicture(), 5), status: T('Hole 1 of 3 · Par 2', '', '2:47', .85) }, bars({ sub: 'Strokes', of: 0, score: 1 }, { sub: 'Strokes', of: 0, score: 2 }))),
};
(async () => {
  const want = process.argv.slice(2), pick = Object.fromEntries(Object.entries(screens).filter(([k]) => !want.length || want.includes(k)));
  const phoneOnly = ['race-perfect', 'cup-reracking'];
  const both = Object.fromEntries(Object.entries(pick).filter(([k]) => !phoneOnly.includes(k))), one = Object.fromEntries(Object.entries(pick).filter(([k]) => phoneOnly.includes(k)));
  if (Object.keys(both).length) await render(both);
  if (Object.keys(one).length) await render(one, { phone: [390, 844] });
  console.log('ok');
})();
