const { chromium } = require('playwright'), fs = require('fs'); const { tile } = require('./store-art.js');
const F = (p) => fs.readFileSync(`${__dirname}/node_modules/@fontsource/${p}.woff2`).toString('base64');
const th = {
  Dark: { bg: '#1A1130', card: '#2A1E4C', well: '#120B24', line: '#49397A', text: '#FFFFFF', quiet: '#BBAEDD', accent: '#FFD84D', onAccent: '#241640', you: '#5AA5FF', opp: '#FF7D70', good: '#4FD68A', brand: '#7B4DF0', edge: '#0C0618' },
  Light: { bg: '#F1EBFF', card: '#FFFFFF', well: '#E2D8FA', line: '#CBBBF0', text: '#241640', quiet: '#64558C', accent: '#FFD84D', onAccent: '#241640', you: '#1F5FC9', opp: '#BF3328', good: '#1A7542', brand: '#6638D2', edge: '#241640' },
};
const lum = h => { const c = [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255).map(v => v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4); return .2126 * c[0] + .7152 * c[1] + .0722 * c[2]; };
const cr = (a, b) => { const [x, y] = [lum(a), lum(b)].sort((p, q) => q - p); return (x + .05) / (y + .05); };
for (const [n, c] of Object.entries(th)) console.log(n, ['text', 'quiet', 'you', 'opp', 'good'].map(k => `${k} ${cr(c[k], c.card).toFixed(1)}/${cr(c[k], c.bg).toFixed(1)}`).join('  '), 'button', cr(c.accent, c.onAccent).toFixed(1), 'brandwhite', cr(c.brand, '#ffffff').toFixed(1));
const half = (n, c) => {
  const box = `background:${c.card};border:3px solid ${c.edge};border-radius:20px;box-shadow:0 5px 0 ${c.edge};`;
  const btn = (t, bg, fg) => `<div style="background:${bg};color:${fg};border:3px solid ${c.edge};box-shadow:0 5px 0 ${c.edge};border-radius:16px;height:52px;padding:0 22px;display:flex;align-items:center;font:20px FO">${t}</div>`;
  const card = (g, t, d, fav) => `<div style="${box}width:200px;padding:16px;text-align:center;position:relative">${tile(g, 112)}<div style="font:20px FO;margin-top:12px">${t}</div><div style="font:600 14px N;color:${c.quiet};margin-top:4px">${d}</div><div style="position:absolute;right:12px;top:10px;font:24px N;color:${fav ? c.accent : c.line};-webkit-text-stroke:1.5px ${c.edge}">★</div></div>`;
  const bar = (name, lv, col, sc, g) => `<div style="${box}display:flex;align-items:center;height:68px;padding:0 16px;gap:12px;flex:1"><div style="width:40px;height:40px;border-radius:50%;background:${col};border:3px solid ${c.edge}"></div><div><div style="font:20px FO;display:flex;gap:8px;align-items:center">${name} <span style="background:${c.accent};color:${c.onAccent};font:800 12px N;padding:2px 8px;border-radius:9px;border:2px solid ${c.edge}">10</span>${tile(g, 26)}</div><div style="font:600 14px N;color:${c.quiet}">Level ${lv}</div></div><div style="margin-left:auto;font:32px FO;color:${col}">${sc}</div></div>`;
  const h = t => `<div style="font:20px FO;margin:28px 0 12px">${t}</div>`;
  return `<div style="width:980px;padding:36px 44px 44px;background:${c.bg};color:${c.text}">
  <div style="font:40px FO">${n} theme</div>
  ${h('Lettering: one font for titles, one for reading')}
  <div style="${box}padding:16px 24px;display:grid;grid-template-columns:1fr 1fr;gap:10px 24px;align-items:baseline">
   <div style="font:40px FO">Big title 40</div><div style="font:28px FO">Screen title 28</div>
   <div style="font:20px FO">Heading and button 20</div><div style="font:600 16px N">Normal reading text 16</div>
   <div style="font:600 14px N;color:${c.quiet}">Subtitle and description 14</div><div style="font:800 12px N;color:${c.quiet}">Small tag 12</div></div>
  ${h('Colours')}
  <div style="display:grid;grid-template-columns:repeat(6,1fr);gap:12px">${[['Background', 'bg'], ['Card', 'card'], ['Board', 'well'], ['Brand', 'brand'], ['Main button', 'accent'], ['Lines', 'line'], ['Text', 'text'], ['Quiet text', 'quiet'], ['You', 'you'], ['Opponent', 'opp'], ['Correct', 'good'], ['Outline', 'edge']].map(([l, k]) => `<div><div style="height:44px;border-radius:12px;background:${c[k]};border:3px solid ${c.edge}"></div><div style="font:600 14px N;margin-top:4px">${l}</div></div>`).join('')}</div>
  ${h('Game cards')}
  <div style="display:flex;gap:16px">${card('chess', 'Chess', 'The classic', 1)}${card('pool', '8 Ball Pool', 'Clear your group')}${card('hunt', 'Word Hunt', 'Swipe words')}${card('stack', 'Stack Up', 'Build it tall')}</div>
  ${h('Buttons')}
  <div style="display:flex;gap:16px">${btn('Quick Match', c.accent, c.onAccent)}${btn('Join with Code', c.card, c.text)}${btn('Invite Friends', c.brand, '#fff')}</div>
  ${h('Player bars, with a level badge and favourite game')}
  <div style="display:flex;gap:16px">${bar('You', 12, c.you, 3, 'golf')}${bar('Sam', 14, c.opp, 2, 'cup')}</div>
  ${h('Spacing: only these six gaps')}
  <div style="display:flex;gap:20px;align-items:flex-end">${[4, 8, 12, 16, 24, 32].map(v => `<div style="text-align:center"><div style="width:${v}px;height:32px;background:${c.brand};margin:0 auto 4px;border-radius:2px"></div><div style="font:800 14px N">${v}</div></div>`).join('')}<div style="font:600 16px N;color:${c.quiet};margin-left:12px;line-height:22px">4 title to subtitle · 8 inside a button · 12 icon to title<br>16 card edges and between cards · 24 between sections · 32 page edge</div></div>
  </div>`; };
(async () => { const b = await chromium.launch(), p = await b.newPage({ viewport: { width: 1960, height: 1160 }, deviceScaleFactor: 1.5 });
  await p.setContent(`<style>@font-face{font-family:FO;src:url(data:font/woff2;base64,${F('fredoka-one/files/fredoka-one-latin-400-normal')})}@font-face{font-family:L;src:url(data:font/woff2;base64,${F('lilita-one/files/lilita-one-latin-400-normal')})}${[600, 800].map(w => `@font-face{font-family:N;font-weight:${w};src:url(data:font/woff2;base64,${F(`nunito/files/nunito-latin-${w}-normal`)})}`).join('')}*{margin:0;box-sizing:border-box}body{display:flex;align-items:stretch;min-height:100%}svg text{font-family:L}svg{vertical-align:top}</style>${half('Dark', th.Dark)}${half('Light', th.Light)}`);
  await p.evaluate(() => document.fonts.ready); await p.screenshot({ path: 'theme-board.png', fullPage: true }); await b.close(); })();
