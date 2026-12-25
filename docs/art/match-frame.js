// Shared match frame and shared match screens. Run: node match-frame.js
const { tile, render } = require('./kit.js');
const assert = require('assert');

const svg = (w, h, b, vb, extra = '') => `<svg width="${w}" height="${h}" viewBox="${vb || `0 0 ${w} ${h}`}" ${extra}>${b}</svg>`;
const at = (x, y, w, h, b, style = '') => `<div style="position:absolute;left:${x}px;top:${y}px;width:${w}px;${h == null ? '' : `height:${h}px;`}${style}">${b}</div>`;
const ico = {
  back: col => svg(20, 20, `<path d="M13 3 L6 10 L13 17" fill="none" stroke="${col}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/>`),
  close: col => svg(16, 16, `<path d="M3 3 L13 13 M13 3 L3 13" stroke="${col}" stroke-width="4" stroke-linecap="round"/>`),
  chat: col => svg(28, 28, `<path d="M4 5 H24 Q27 5 27 8 V18 Q27 21 24 21 H13 L6 26 V21 H4 Q1 21 1 18 V8 Q1 5 4 5 Z" fill="${col}"/>${[8, 14, 20].map(x => `<circle cx="${x}" cy="13" r="2" fill="#7B4DF0"/>`).join('')}`),
};
// the two disc marks, so players are never told apart by colour alone
const mark = (x, y, r, who) => who === 'b'
  ? `<circle cx="${x}" cy="${y}" r="${r * .36}" fill="none" stroke="#fff" stroke-width="${r * .18}"/>`
  : `<path d="M${x} ${y - r * .48} L${x + r * .48} ${y} L${x} ${y + r * .48} L${x - r * .48} ${y} Z" fill="#fff"/>`;
const disc = (x, y, r, who) => {
  const [a, m, d] = who === 'b' ? ['#8CC4FF', '#3286F5', '#1C55B0'] : ['#FFB0A6', '#F5594C', '#AE2A22'];
  const id = `d${who}`;
  return `<defs><radialGradient id="${id}" cx=".35" cy=".28" r=".85"><stop offset="0" stop-color="${a}"/><stop offset=".5" stop-color="${m}"/><stop offset="1" stop-color="${d}"/></radialGradient></defs><circle cx="${x}" cy="${y + r * .1}" r="${r}" fill="#100A30" opacity=".55"/><circle cx="${x}" cy="${y}" r="${r}" fill="url(#${id})"/><circle cx="${x}" cy="${y}" r="${r * .72}" fill="none" stroke="${d}" stroke-width="${r * .08}"/>${mark(x, y, r, who)}`;
};
const dot = (s, who) => svg(s, s, disc(s / 2, s / 2 - 1, s / 2 - 2, who));
const lastRing = (x, y, r) => `<circle cx="${x}" cy="${y}" r="${r * 1.14}" fill="none" stroke="#FFD84D" stroke-width="${r * .2}"/>`;
const winLine = (x1, y1, x2, y2, r) => `<path d="M${x1} ${y1} L${x2} ${y2}" stroke="#1B1045" stroke-width="${r * .62}" stroke-linecap="round"/><path d="M${x1} ${y1} L${x2} ${y2}" stroke="#FFD84D" stroke-width="${r * .34}" stroke-linecap="round"/>`;
// one slab for both line-up games
const slab = (w, h, inner) => svg(w, h, `<defs><linearGradient id="slab" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#5A48B4"/><stop offset="1" stop-color="#3A2C80"/></linearGradient></defs><rect x="2" y="2" width="${w - 4}" height="${h - 4}" rx="20" fill="url(#slab)" stroke="#120A34" stroke-width="4"/><path d="M22 7 H${w - 22}" stroke="#8D7CE0" stroke-width="3" stroke-linecap="round"/>${inner}`);
function fourBoard(state = 'mid') {
  return (mw, mh) => {
    const cell = Math.floor(Math.min((mw - 16) / 7, (mh - 16) / 6)), w = cell * 7 + 16, h = cell * 6 + 16, r = cell * .4;
    const rows = state === 'win'
      ? ['.......', '.......', '....b..', '..rbrr.', '..brrb.', 'bbrrbbr']
      : ['.......', '.......', '.......', '...r...', '..brb..', '.rbbrr.'];
    const xy = (c, rr) => [8 + cell * (c + .5), 8 + cell * (rr + .5)];
    let s = '';
    rows.forEach((row, y) => [...row].forEach((v, x) => { const [X, Y] = xy(x, y); s += `<circle cx="${X}" cy="${Y}" r="${r * 1.04}" fill="#1A1148"/><path d="M${X - r} ${Y + r * .3} A${r * 1.04} ${r * 1.04} 0 0 0 ${X + r} ${Y + r * .3}" fill="none" stroke="#7D6BD6" stroke-width="2"/>`; if (v !== '.') s += disc(X, Y, r * .96, v); }));
    if (state === 'win') s += lastRing(...xy(4, 2), r) + winLine(...xy(1, 5), ...xy(4, 2), r); // blue diagonal
    else s += lastRing(...xy(3, 3), r);
    return { w, h, html: slab(w, h, s) };
  };
}

// ---- frame ----
const PHONE = { W: 390, H: 844 }, PC = { W: 1920, H: 1080 };
const card = (c, b, style = '') => `<div class="card" style="padding:0;${style}">${b}</div>`;
const sq = (c, b, s = 44, cls = '') => `<div class="btn ${cls}" style="width:${s}px;height:${s}px;padding:0;flex:none">${b}</div>`;
const dots = (c, n, of, col) => `<span class="row" style="gap:4px">${Array.from({ length: of }, (_, i) => `<i style="display:block;width:12px;height:12px;border-radius:50%;border:2px solid ${c.edge};background:${i < n ? col : c.line}"></i>`).join('')}</span>`;
const bar = (c, who, p) => {
  const col = who === 'b' ? c.you : c.opp;
  return card(c, `<div class="row" style="height:100%;gap:12px;padding:0 12px"><div style="width:32px;height:32px;flex:none">${dot(32, who)}</div>
  <div class="col" style="gap:4px;min-width:0"><div class="row" style="gap:4px;height:22px"><span class="t20" style="line-height:22px;margin-right:4px">${p.name}</span>${p.flairs.map(f => tile(f, 16)).join('')}</div>
  <div class="row t12 quiet" style="gap:8px;height:18px;white-space:nowrap">${p.sub}${p.of ? dots(c, p.won, p.of, col) : ''}</div></div>
  <div class="t28" style="margin-left:auto;color:${col}">${p.score}</div></div>`, `height:64px;${p.turn ? `border-color:${col};` : ''}`);
};
const status = (c, wide, s) => {
  const col = s.who === 'r' ? c.opp : s.who === 'b' ? c.you : c.text;
  const track = (w) => s.frac == null ? '' : `<div style="width:${w}px;height:8px;border-radius:4px;background:${c.line};overflow:hidden"><div style="width:${s.frac * 100}%;height:8px;background:${col}"></div></div>`;
  if (wide) return card(c, `<div class="col" style="align-items:center;gap:8px;padding:16px;text-align:center"><div class="t20" style="color:${col}">${s.text}</div>${s.time ? `<div class="t40">${s.time}</div>` : ''}${track(180)}${s.note ? `<div class="t14 quiet">${s.note}</div>` : ''}</div>`);
  return `<div class="row" style="justify-content:center">${card(c, `<div class="row" style="gap:12px;height:30px;padding:0 16px;white-space:nowrap;font:20px FO"><span style="color:${col}">${s.text}</span>${track(64)}${s.time ? `<span>${s.time}</span>` : ''}</div>`, 'height:36px;border-radius:16px')}</div>`;
};
const OPP = { name: 'Sam', flairs: ['cup', 'chess', 'golf'], sub: 'Level 14', of: 2, won: 0, score: 0 };
const YOU = { name: 'You', flairs: ['golf', 'four', 'pool'], sub: 'Level 12', of: 2, won: 1, score: 1 };
// o: board(maxW,maxH,wide)->{w,h,html}, status, controls:{w,h,html,pcW,pcH,pcHtml}, opp, you, overlay
function frame(c, wide, o) {
  const { W, H } = wide ? PC : PHONE;
  const oppY = 58, barH = 64, youY = H - 16 - barH, top = oppY + barH, bottom = youY, area = bottom - top, mid = (top + bottom) / 2;
  const ctl = o.controls;
  const reserve = wide ? 16 : Math.max(36 + 12, ctl ? ctl.h + 16 : 0) + 8;
  const maxW = wide ? W - 2 * (24 + 240 + 32) : W - 32, maxH = area - 2 * reserve;
  const b = o.board(maxW, maxH, wide);
  const bx = (W - b.w) / 2, by = mid - b.h / 2;
  assert(b.w <= maxW && b.h <= maxH, `board too big ${b.w}x${b.h} in ${maxW}x${maxH}`);
  assert(Math.abs((by + b.h / 2) - (top + bottom) / 2) < .5 && Math.abs(bx + b.w / 2 - W / 2) < .5, 'board not centred');
  const bw = wide ? 640 : W - 32, x0 = (W - bw) / 2;
  const oppW = bw - 2 * (44 + 8), youW = bw - 52 - 8;
  let h = [16, 60].map(x => at(x, 12, 36, 36, '', 'border-radius:50%;background:#8888')).join('');
  h += at(x0, oppY + 10, 44, 44, sq(c, ico.back(c.text)));
  h += at(x0 + 52, oppY, oppW, barH, bar(c, 'r', o.opp || OPP));
  h += at(x0 + bw - 44, oppY + 10, 44, 44, sq(c, '?'));
  h += at(x0, youY, youW, barH, bar(c, 'b', o.you || YOU));
  h += at(x0 + bw - 52, youY + 6, 52, 52, sq(c, ico.chat('#fff'), 52, 'brand'));
  h += at(bx, by, b.w, b.h, b.html);
  if (o.status) {
    if (wide) h += at(bx - 24 - 240, mid - 90, 240, 180, `<div class="col" style="height:180px;justify-content:center">${status(c, true, o.status)}</div>`);
    else { assert(by - 12 - 36 >= top + 4, 'status overlaps bar'); h += at(0, by - 12 - 36, W, 36, status(c, false, o.status)); }
  }
  if (ctl) {
    if (wide) h += at(bx + b.w + 24, mid - ctl.pcH / 2, ctl.pcW, ctl.pcH, ctl.pcHtml);
    else { assert(by + b.h + 16 + ctl.h <= bottom - 4, 'controls overlap bar'); h += at((W - ctl.w) / 2, by + b.h + 16, ctl.w, ctl.h, ctl.html); }
  }
  return h + (o.overlay || '');
}
const veil = (c, b, wide, w, alpha = .72) => `<div style="position:absolute;inset:0;background:rgba(12,6,24,${alpha})"></div><div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center"><div style="width:${w || (wide ? 440 : 342)}px">${b}</div></div>`;
module.exports = { frame, veil, svg, at, ico, mark, disc, dot, lastRing, winLine, slab, fourBoard, card, sq, dots, bar, OPP, YOU };

// ---- shared screens ----
if (require.main === module) {
  const st = { text: 'Your turn', who: 'b', time: '0:18', frac: .6 };
  const base = (c, wide, o = {}) => frame(c, wide, Object.assign({ board: fourBoard(), status: st, you: Object.assign({}, YOU, { turn: true }) }, o));
  const even = { opp: Object.assign({}, OPP, { won: 1, score: 1 }), you: Object.assign({}, YOU, { won: 1, score: 1 }) };
  const head = (c, t) => `<div class="row" style="justify-content:space-between;gap:12px"><div class="t28">${t}</div>${sq(c, ico.close(c.text))}</div>`;
  const panel = (c, b) => `<div class="card col" style="gap:16px">${b}</div>`;
  const pic = (c, b) => `<div style="width:64px;height:64px;flex:none;border-radius:16px;background:${c.well}">${svg(64, 64, b)}</div>`;
  const howLines = c => [
    [disc(32, 14, 9, 'b') + `<path d="M32 28 V44 M25 38 L32 46 L39 38" fill="none" stroke="${c.text}" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/><rect x="16" y="50" width="32" height="8" rx="4" fill="#5A48B4"/>`, 'Tap a column to drop your disc.'],
    [[0, 1, 2, 3].map(i => disc(11 + i * 14, 50 - i * 12, 7, 'b')).join('') + winLine(11, 50, 53, 14, 7), 'Line up four in any direction.'],
    [`<circle cx="32" cy="32" r="20" fill="none" stroke="${c.text}" stroke-width="5"/><path d="M32 20 V32 L41 38" fill="none" stroke="${c.brand}" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"/>`, 'Move before the timer runs out.'],
  ].map(([p, t]) => `<div class="row" style="gap:12px">${pic(c, p)}<div class="t16">${t}</div></div>`).join('');
  const btn = (t, cls = '') => `<div class="btn ${cls}" style="width:100%">${t}</div>`;
  const xp = (c, gain, total, pct) => `<div class="col" style="gap:8px"><div class="row t14" style="justify-content:space-between"><span>Level 12</span><span class="quiet">+${gain} XP · ${total} of 400</span></div><div style="height:16px;border-radius:8px;background:${c.well};overflow:hidden"><div style="width:${pct}%;height:16px;background:${c.brand}"></div></div></div>`;
  const result = won => (c, wide) => base(c, wide, { status: null, opp: Object.assign({}, OPP, won ? { won: 0, score: 0 } : { won: 2, score: 2 }), you: Object.assign({}, YOU, won ? { won: 2, score: 2 } : { won: 0, score: 0 }),
    overlay: veil(c, panel(c, `<div class="col" style="align-items:center;gap:4px"><div class="t40" style="color:${won ? c.good : c.opp}">${won ? 'You won!' : 'Sam won'}</div><div class="t14 quiet">Four in a Row against Sam</div></div>
    <div class="row t40" style="justify-content:center;gap:16px"><span class="you">${won ? 2 : 0}</span><span class="quiet">:</span><span class="opp">${won ? 0 : 2}</span></div>
    <div class="row" style="gap:8px">${[['Best streak today', won ? 3 : 2], ['Best streak all time', 7]].map(([l, v]) => `<div class="col" style="flex:1;align-items:center;gap:4px;background:${c.well};border-radius:16px;padding:12px"><div class="t28">${v}</div><div class="t12 quiet">${l}</div></div>`).join('')}</div>
    ${won ? xp(c, 40, 320, 80) : xp(c, 10, 290, 72)}
    <div class="col" style="gap:12px;padding-bottom:4px">${btn('Play Again', 'main')}${btn('Change Opponent')}${btn('Main Menu')}</div>`), wide) });
  const person = (c, n, sub, fl) => `<div class="row" style="gap:12px;background:${c.well};border-radius:16px;padding:8px 8px 12px 12px">${dot(32, 'r')}<div class="col" style="gap:4px"><div class="row" style="gap:4px"><span class="t20" style="margin-right:4px">${n}</span>${fl.map(f => tile(f, 16)).join('')}</div><div class="t12 quiet">${sub}</div></div><div class="btn brand" style="margin-left:auto;height:44px;padding:0 16px">Invite</div></div>`;
  const screens = {
    match: (c, w) => base(c, w),
    'how-to-play': (c, w) => base(c, w, { overlay: veil(c, panel(c, head(c, 'How to Play') + howLines(c) + `<div style="padding-bottom:4px">${btn('Got it', 'main')}</div>`), w) }),
    'round-start': (c, w) => base(c, w, { status: null, overlay: veil(c, `<div class="card col" style="align-items:center;gap:4px;padding:24px"><div class="t40">Round 2</div><div class="t16 quiet">Best of 3 · Sam goes first</div></div>`, w, null, .55) }),
    // banner sits beside the board on PC and above it on phone, so the winning line stays in view
    'round-end': (c, w) => {
      const banner = `<div class="card col" style="align-items:center;gap:4px"><div class="t28 you">You won the round</div><div class="row t40" style="gap:12px"><span class="you">1</span><span class="quiet">:</span><span class="opp">1</span></div><div class="t14 quiet">Round 3 starts in 3</div></div>`;
      return base(c, w, Object.assign({ status: null, board: fourBoard('win'), overlay: at(w ? 32 : 24, w ? 488 : 140, w ? 400 : 342, null, banner) }, even));
    },
    leave: (c, w) => base(c, w, { overlay: veil(c, panel(c, `<div class="col" style="gap:4px"><div class="t28">Leave the match?</div><div class="t16 quiet">It counts as a loss, and Sam wins.</div></div><div class="col" style="gap:12px;padding-bottom:4px">${btn('Keep Playing', 'main')}${btn(`<span class="opp">Leave Match</span>`)}</div>`), w) }),
    result: result(true),
    'change-opponent': (c, w) => base(c, w, { status: null, overlay: veil(c, panel(c, head(c, 'Change Opponent') + `<div class="col" style="gap:12px">${btn('Quick Match', 'main')}${btn('Play the CPU')}</div><div class="col" style="gap:8px"><div class="t20">Friends online</div>${person(c, 'Alex', 'You 4 : 2 Alex', ['pool', 'four'])}${person(c, 'Priya', 'You 1 : 3 Priya', ['chess'])}${person(c, 'Jo', 'Not played yet', [])}</div>`), w) }),
  };
  (async () => { await render(screens); await render({ 'result-loss': result(false) }, { phone: [390, 844] }); console.log('ok'); })();
}
