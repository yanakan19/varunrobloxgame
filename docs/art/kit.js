// Shared look for every render. Do not change it; ask the main session instead.
const { chromium } = require('playwright'), fs = require('fs'); const { tile, buddy } = require('./store-art.js');
const F = (p) => fs.readFileSync(`${__dirname}/node_modules/@fontsource/${p}.woff2`).toString('base64');
const th = {
  Dark: { bg: '#1A1130', card: '#2A1E4C', well: '#120B24', line: '#49397A', text: '#FFFFFF', quiet: '#BBAEDD', accent: '#FFD84D', onAccent: '#241640', you: '#5AA5FF', opp: '#FF7D70', good: '#4FD68A', brand: '#7B4DF0', edge: '#0C0618' },
  Light: { bg: '#F1EBFF', card: '#FFFFFF', well: '#E2D8FA', line: '#CBBBF0', text: '#241640', quiet: '#64558C', accent: '#FFD84D', onAccent: '#241640', you: '#1F5FC9', opp: '#BF3328', good: '#1A7542', brand: '#6638D2', edge: '#241640' },
};

const css = c => `@font-face{font-family:FO;src:url(data:font/woff2;base64,${F('fredoka-one/files/fredoka-one-latin-400-normal')})}@font-face{font-family:L;src:url(data:font/woff2;base64,${F('lilita-one/files/lilita-one-latin-400-normal')})}${[600, 800].map(w => `@font-face{font-family:N;font-weight:${w};src:url(data:font/woff2;base64,${F(`nunito/files/nunito-latin-${w}-normal`)})}`).join('')}
*{margin:0;box-sizing:border-box}body{background:${c.bg};color:${c.text};font:600 16px N;position:relative;overflow:hidden}svg text{font-family:L}svg{vertical-align:top;flex:none}
.t40{font:40px FO}.t28{font:28px FO}.t20{font:20px FO}.t16{font:600 16px N}.t14{font:600 14px N}.t12{font:800 12px N}.quiet{color:${c.quiet}}.you{color:${c.you}}.opp{color:${c.opp}}
.card{background:${c.card};border:3px solid ${c.edge};border-radius:20px;box-shadow:0 5px 0 ${c.edge};padding:16px}
.btn{display:inline-flex;align-items:center;justify-content:center;gap:8px;height:52px;padding:0 24px;border:3px solid ${c.edge};border-radius:16px;box-shadow:0 5px 0 ${c.edge};font:20px FO;background:${c.card};color:${c.text};white-space:nowrap}
.main{background:${c.accent};color:${c.onAccent}}.brand{background:${c.brand};color:#fff}
.row{display:flex;align-items:center}.col{display:flex;flex-direction:column}`;
// body(c, wide) returns HTML. Saves NAME-phone-dark.png, NAME-phone-light.png, NAME-pc-dark.png, NAME-pc-light.png.
async function render(screens, sizes = { phone: [390, 844], pc: [1920, 1080] }) {
  const b = await chromium.launch();
  await Promise.all(Object.entries(screens).map(async ([name, body]) => { for (const [size, [w, h]] of Object.entries(sizes)) for (const n of ['Dark', 'Light']) {
    const p = await b.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: size === 'phone' ? 2 : 1 });
    await p.setContent(`<style>${css(th[n])}html,body{width:${w}px;height:${h}px}</style>${body(th[n], size === 'pc')}`);
    await p.evaluate(() => document.fonts.ready); await p.screenshot({ path: `${__dirname}/renders/${name}-${size}-${n.toLowerCase()}.png` }); await p.close(); } }));
  await b.close();
}
module.exports = { th, tile, buddy, css, render };
