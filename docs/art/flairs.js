// Flair drawings. flair(id, size) returns SVG. Run directly to save renders/flairs.png.
const { tile, th, css } = require('./kit.js');
const K = '#241640';
const o = (w = 7) => `stroke="${K}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`;
const P = (d, f, w = 7) => `<path d="${d}" fill="${f}" ${o(w)}/>`;
const F = (d, f, a = 1) => `<path d="${d}" fill="${f}" opacity="${a}"/>`;
const C = (x, y, r, f, w = 7) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${f}" ${o(w)}/>`;
const shine = (x, y, rx = 9, ry = 5) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" transform="rotate(-35 ${x} ${y})" fill="#fff" opacity=".85"/>`;
const star = (cx, cy, R, r) => Array.from({ length: 10 }, (_, i) => { const a = -Math.PI / 2 + i * Math.PI / 5, d = i % 2 ? r : R; return `${i ? 'L' : 'M'}${(cx + d * Math.cos(a)).toFixed(1)} ${(cy + d * Math.sin(a)).toFixed(1)}`; }).join(' ') + 'Z';
const art = {
  // round coin on two ribbon tails
  bronze: P('M30 6 L48 6 L56 40 L38 46 Z', '#4b93ff') + P('M70 6 L52 6 L44 40 L62 46 Z', '#ff5d5d') + C(50, 63, 31, '#e08a45') + C(50, 63, 18, '#f7ad6b', 5) + shine(36, 50),
  // shield with a chevron
  silver: P('M50 5 L89 18 V50 Q86 80 50 96 Q14 80 11 50 V18 Z', '#c3cfe0') + F('M50 12 V88 Q80 73 82 50 V24 Z', '#8fa0bd') + P('M26 42 L50 60 L74 42 V55 L50 74 L26 55 Z', '#fff', 5) + shine(27, 25),
  gold: P(star(50, 54, 49, 25), '#ffcc22') + F(star(50, 55, 25, 13), '#fff0a0') + shine(41, 35, 7, 4),
  // winged hexagon
  platinum: P('M30 30 L3 22 L10 40 L3 44 L14 58 L30 66 Z', '#fff') + P('M70 30 L97 22 L90 40 L97 44 L86 58 L70 66 Z', '#fff') + P('M50 8 L79 27 V69 L50 90 L21 69 V27 Z', '#8ff0d8') + P('M50 30 L63 39 V59 L50 70 L37 59 V39 Z', '#e4fff8', 5) + shine(34, 30, 8, 4),
  // pointed gem
  diamond: P('M24 14 H76 L97 39 L50 93 L3 39 Z', '#4fd0ff') + F('M36 17 H64 L70 39 H30 Z', '#d5f5ff') + F('M30 39 H70 L50 88 Z', '#8fe3ff') + `<path d="M6 39 H94" fill="none" ${o(5)}/>` + shine(24, 29, 7, 4),
  // tall eight-sided cut stone
  ruby: P('M32 5 H68 L88 27 V73 L68 95 H32 L12 73 V27 Z', '#ee2f55') + P('M39 24 H61 L70 36 V64 L61 76 H39 L30 64 V36 Z', '#ff7590', 5) + F('M15 29 L32 9 H64 L57 20 H37 Z', '#fff', .45) + shine(42, 36, 8, 5),
  // crown
  legend: P('M10 78 L5 26 L30 46 L50 10 L70 46 L95 26 L90 78 Z', '#ffcc22') + P('M11 76 H89 V91 H11 Z', '#9b5cff') + C(5, 24, 6, '#ff5d9e', 5) + C(50, 10, 7, '#4fd0ff', 5) + C(95, 24, 6, '#ff5d9e', 5) + C(50, 59, 9, '#ee2f55', 5) + shine(22, 62, 8, 4),
  // flame: 10 wins in a row
  streak: P('M52 4 Q62 24 76 36 Q92 54 85 73 Q76 96 50 96 Q22 96 14 72 Q8 50 27 30 Q28 46 38 48 Q33 24 52 4 Z', '#ff6a2b') + F('M51 44 Q70 60 68 74 Q66 90 50 90 Q33 90 32 75 Q32 62 41 56 Q42 66 49 66 Q45 54 51 44 Z', '#ffd84d') + shine(27, 58, 7, 4),
  // trophy: 100 wins
  trophy: P('M26 18 H10 Q8 48 34 52 M74 18 H90 Q92 48 66 52', 'none', 8) + P('M24 8 H76 V34 Q74 62 50 64 Q26 62 24 34 Z', '#ffcc22') + P('M43 63 H57 V78 H43 Z', '#e8a514') + P('M26 77 H74 V94 H26 Z', '#9b5cff') + shine(37, 23),
  // four-colour pinwheel: played every game
  explorer: P('M50 50 V4 Q84 14 82 36 Z', '#ff5d5d') + P('M50 50 H96 Q86 84 64 82 Z', '#ffd23f') + P('M50 50 V96 Q16 86 18 64 Z', '#4fd68a') + P('M50 50 H4 Q14 16 36 18 Z', '#4b93ff') + C(50, 50, 9, '#fff', 6),
  // beaten robot: hard CPU
  robot: `<path d="M50 24 V10" fill="none" ${o(8)}/>` + C(50, 10, 7, '#ff5d5d', 5) + P('M4 46 H16 V70 H4 Z M84 46 H96 V70 H84 Z', '#9b5cff', 6) + P('M16 26 H84 Q90 26 90 34 V84 Q90 92 82 92 H18 Q10 92 10 84 V34 Q10 26 16 26 Z', '#a9bbd6') + `<path d="M24 45 L40 59 M40 45 L24 59 M60 45 L76 59 M76 45 L60 59" fill="none" ${o(8)}/>` + P('M32 72 H68 V81 H32 Z', '#fff', 5) + shine(24, 34, 8, 4),
  // two fanned cards with a sparkle: ten Perfect 21s
  perfect: `<g transform="rotate(-18 36 58)">${P('M14 22 H54 V88 H14 Z', '#4b93ff')}</g><g transform="rotate(12 62 56)">${P('M38 16 H86 Q90 16 90 22 V86 Q90 90 86 90 H38 Q34 90 34 86 V22 Q34 16 38 16 Z', '#fff')}${P(star(62, 53, 21, 9), '#ffcc22', 5)}</g>`,
  // rocket: founder
  founder: P('M30 52 L10 68 L12 88 L34 74 Z M70 52 L90 68 L88 88 L66 74 Z', '#ff5d5d') + P('M39 76 H61 L50 97 Z', '#ffcc22', 6) + P('M50 4 Q74 24 72 56 L66 78 H34 L28 56 Q26 24 50 4 Z', '#fff') + F('M50 8 Q63 18 68 31 H32 Q37 18 50 8 Z', '#9b5cff') + C(50, 47, 11, '#4fd0ff', 6),
  // heart: supporter
  supporter: P('M50 92 Q6 62 6 35 Q8 12 29 11 Q43 11 50 25 Q57 11 71 11 Q92 12 94 35 Q94 62 50 92 Z', '#ff5d9e') + shine(27, 29, 11, 6),
};
const names = { bronze: 'Bronze', silver: 'Silver', gold: 'Gold', platinum: 'Platinum', diamond: 'Diamond', ruby: 'Ruby', legend: 'Legend', streak: 'Hot Streak', trophy: 'Champion', explorer: 'Explorer', robot: 'CPU Crusher', perfect: 'Card Ace', founder: 'Founder', supporter: 'Supporter' };
const how = { bronze: 'Level 5', silver: 'Level 10', gold: 'Level 20', platinum: 'Level 35', diamond: 'Level 50', ruby: 'Level 75', legend: 'Level 100', streak: 'Win 10 in a row', trophy: '100 wins', explorer: 'Play every game', robot: 'Beat hard CPU, 5 games', perfect: '10 Perfect 21s', founder: 'First month', supporter: 'Supporter pass' };
// "g:chess" is the game flair: the game's own icon
const flair = (id, s = 24) => id.startsWith('g:') ? tile(id.slice(2), s) : `<svg width="${s}" height="${s}" viewBox="0 0 100 100">${art[id]}</svg>`;
module.exports = { flair, names, how, ids: Object.keys(art) };

if (require.main === module) (async () => {
  const { chromium } = require('playwright');
  const all = [...Object.keys(art), 'g:chess', 'g:golf', 'g:cup'], nm = id => names[id] || { 'g:chess': 'Chess fan', 'g:golf': 'Golf fan', 'g:cup': 'Cup Pong fan' }[id];
  const side = t => { const c = th[t]; return `<div style="width:800px;padding:32px;background:${c.bg};color:${c.text}"><div class="t28">${t} theme</div><div class="t14" style="color:${c.quiet};margin-top:4px">Large</div>
<div style="display:grid;grid-template-columns:repeat(5,1fr);gap:16px;margin-top:12px;justify-items:center">${all.map(id => `<div class="col" style="align-items:center;gap:4px">${flair(id, 96)}<div class="t16" style="font-family:FO;margin-top:8px">${nm(id)}</div><div class="t12" style="color:${c.quiet}">${how[id] || '25 matches'}</div></div>`).join('')}</div>
<div class="t14" style="color:${c.quiet};margin-top:32px">Real size, 24 px, next to a name</div>
<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-top:12px">${all.map(id => `<div class="row" style="gap:8px;height:44px;padding:0 12px;background:${c.card};border:3px solid ${c.edge};border-radius:16px"><span style="font:16px FO">Sam</span>${flair(id, 24)}<span class="t12" style="color:${c.quiet}">${nm(id)}</span></div>`).join('')}</div></div>`; };
  const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1600, height: 900 } });
  await p.setContent(`<style>${css(th.Dark)}body{overflow:visible}</style><div style="display:flex;align-items:stretch">${side('Dark')}${side('Light')}</div>`);
  await p.evaluate(() => document.fonts.ready); await p.screenshot({ path: __dirname + '/renders/flairs.png', fullPage: true }); await b.close();
})();
