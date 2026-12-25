// Draw harness shot JSON files to PNGs. usage: node render.js a.json b.json ...
const fs = require("fs");
const { chromium } = require("playwright");
const path = require("path");

const b64 = (file) => fs.readFileSync(file).toString("base64");
const face = (family, weight, name) =>
  `@font-face{font-family:${family};font-weight:${weight};src:url(data:font/woff2;base64,${b64(path.join(__dirname, "fonts", name + ".woff2"))})}`;
const FONTS = face("FredokaOne", 400, "fredoka-one-latin-400-normal") +
  [400, 500, 700].map((w) => face("Nunito", w, `nunito-latin-${w}-normal`)).join("");
// Text is Inter unless the shot names one of the game's fonts.
const FACE = {
  title: "font-family:FredokaOne,Inter;font-weight:400;",
  nunito: "font-family:Nunito,Inter;font-weight:500;",
  nunitoBold: "font-family:Nunito,Inter;font-weight:700;",
};

// Icon sheets, for tests that switch the pictures on.
const sheets = {};
const sheet = (name) =>
  (sheets[name] = sheets[name] || "data:image/png;base64," + b64(path.join(__dirname, "..", "..", "docs", "art", "icons", name)));

const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
const rgba = (c, mul) => `rgba(${c[0]},${c[1]},${c[2]},${mul === undefined ? c[3] : c[3] * mul})`;

// UIGradient multiplies the base colour and alpha
function gradient(g, base) {
  const stops = g.stops.map(([t, r, gg, b, a]) =>
    `rgba(${Math.round(base[0] * r)},${Math.round(base[1] * gg)},${Math.round(base[2] * b)},${base[3] * a}) ${(t * 100).toFixed(1)}%`);
  return `linear-gradient(${90 + g.rot}deg,${stops.join(",")})`;
}

function textHtml(n) {
  const t = n.text;
  const jx = { Left: "flex-start", Center: "center", Right: "flex-end" }[t.xa];
  const jy = { Top: "flex-start", Center: "center", Bottom: "flex-end" }[t.ya];
  let style = `position:absolute;left:${t.x}px;top:${t.y}px;width:${t.w}px;height:${t.h}px;display:flex;flex-direction:column;justify-content:${jy};` +
    (FACE[t.bold] || `font-weight:${t.bold ? 700 : 400};`) + `font-size:${t.font}px;line-height:${t.lh}px;color:${rgba(t.color)};`;
  if (n.textStroke) style += `-webkit-text-stroke:${n.textStroke.w * 2}px ${rgba(n.textStroke.c)};paint-order:stroke fill;`;
  const lines = t.lines.map((spans) => {
    const inner = spans.map((s) => {
      let st = "";
      if (s.b) st += "font-weight:700;";
      if (s.i) st += "font-style:italic;";
      if (s.u || s.s) st += `text-decoration:${s.u ? "underline " : ""}${s.s ? "line-through" : ""};`;
      if (s.color) st += `color:${s.color};`;
      if (s.size) st += `font-size:${(s.size * t.font) / t.size}px;`;
      if (n.grad && !n.bg) {
        st += `background-image:${gradient(n.grad, t.color)};-webkit-background-clip:text;color:transparent;`;
      }
      return `<span style="${st}">${esc(s.t)}</span>`;
    }).join("");
    return `<div style="display:flex;justify-content:${jx};height:${t.lh}px;flex:none"><span style="white-space:pre">${inner || " "}</span></div>`;
  }).join("");
  return `<div style="${style}">${lines}</div>`;
}

function imageHtml(n) {
  const i = n.img;
  if (i.sheet) {
    const [x, y, w, h] = i.rect, kx = n.w / w, ky = n.h / h;
    const at = `url(${sheet(i.sheet)}) ${-x * kx}px ${-y * ky}px/${1024 * kx}px ${1024 * ky}px no-repeat`;
    // A tinted picture: ImageColor3 multiplies, which for a white icon is a fill through its shape.
    // The plain interface icons (games-2, cells 5 on) are white, so their tint is a
    // fill through their shape.
    const paint = i.sheet === 'games-2.png' && y >= h
      ? `background:${rgba(i.color)};-webkit-mask:${at};mask:${at}`
      : `background:${at}`;
    return `<div style="position:absolute;inset:0;opacity:${i.a};${paint}"></div>`;
  }
  if (i.kind === "avatar") {
    return `<svg style="position:absolute;left:0;top:0;opacity:${i.a}" width="${n.w}" height="${n.h}" viewBox="0 0 100 100">` +
      `<circle cx="50" cy="50" r="50" fill="#9aa3ad"/><circle cx="50" cy="40" r="18" fill="#eef0f3"/><path d="M20 84a30 24 0 0 1 60 0a50 50 0 0 1-60 0z" fill="#eef0f3"/></svg>`;
  }
  const fs_ = Math.max(7, Math.min(12, n.w / 8));
  return `<div style="position:absolute;inset:0;opacity:${i.a};background:rgba(128,128,128,.55);border:1px dashed rgba(255,255,255,.7);box-sizing:border-box;` +
    `display:flex;align-items:center;justify-content:center;font-size:${fs_}px;color:#fff;overflow:hidden;border-radius:${n.r || 0}px;word-break:break-all;text-align:center">img ${esc(i.label)}</div>`;
}

function nodeHtml(n, px, py) {
  let style = `position:absolute;left:${n.x - px}px;top:${n.y - py}px;width:${n.w}px;height:${n.h}px;`;
  if (n.group !== undefined) style += `opacity:${n.group};isolation:isolate;`;
  if (n.rot) style += `transform:rotate(${n.rot}deg);`;
  let html = `<div data-n="${esc(n.n)}" style="${style}">`;
  const r = n.r || 0;
  const shadows = [];
  if (n.stroke) shadows.push(`0 0 0 ${n.stroke.w}px ${rgba(n.stroke.c)}`);
  if (n.border) shadows.push(`0 0 0 ${n.border.w}px ${rgba(n.border.c)}`);
  if (n.bg || shadows.length) {
    let bg = "position:absolute;inset:0;border-radius:" + r + "px;";
    if (n.bg) bg += n.grad ? `background:${gradient(n.grad, n.bg)};` : `background:${rgba(n.bg)};`;
    if (shadows.length) bg += `box-shadow:${shadows.join(",")};`;
    html += `<div style="${bg}"></div>`;
  }
  if (n.faces) {
    // an outline of the face's own colour closes the hairline seams between polygons
    const polys = n.faces.map((f) => `<polygon points="${f.p.join(" ")}" fill="${rgba(f.c)}"` +
      (f.c[3] === 1 ? ` stroke="${rgba(f.c)}" stroke-width="0.5"` : "") + "/>").join("");
    html += `<svg style="position:absolute;left:0;top:0;overflow:hidden" width="${n.w}" height="${n.h}">${polys}</svg>`;
  }
  if (n.img) html += imageHtml(n);
  if (n.text) html += textHtml(n);
  if (n.k) {
    const clip = n.clip ? `overflow:hidden;border-radius:${n.roundClip ? r : 0}px;` : "";
    html += `<div style="position:absolute;inset:0;${clip}">${n.k.map((c) => nodeHtml(c, n.x, n.y)).join("")}</div>`;
  }
  if (n.tint) html += `<div style="position:absolute;inset:0;background:${rgba(n.tint)};mix-blend-mode:multiply;border-radius:${r}px"></div>`;
  if (n.bar) html += `<div style="position:absolute;left:${n.bar.x}px;top:${n.bar.y}px;width:${n.bar.w}px;height:${n.bar.h}px;background:${rgba(n.bar.c)};border-radius:${n.bar.w / 2}px"></div>`;
  return html + "</div>";
}

function page(shot) {
  // Roblox top bar buttons, drawn faintly so overlap with them is visible
  const btn = (x, w) => `<div style="position:absolute;left:${x}px;top:${(shot.inset - 44) / 2}px;width:${w}px;height:44px;border-radius:22px;background:rgba(18,18,21,.55);outline:1px solid rgba(255,255,255,.15)"></div>`;
  return `<!doctype html><meta charset="utf-8"><style>html,body{margin:0;padding:0}body{width:${shot.w}px;height:${shot.h}px;overflow:hidden;position:relative;background:${shot.backdrop};font-family:Inter,"Noto Color Emoji",sans-serif}${FONTS}</style>` +
    shot.roots.map((n) => nodeHtml(n, 0, 0)).join("") + btn(12, 44) + btn(64, 44);
}

(async () => {
  const browser = await chromium.launch();
  const p = await browser.newPage({ deviceScaleFactor: 1 });
  for (const file of process.argv.slice(2)) {
    const shot = JSON.parse(fs.readFileSync(file, "utf8"));
    await p.setViewportSize({ width: Math.round(shot.w), height: Math.round(shot.h) });
    await p.setContent(page(shot));
    await p.evaluate(() => document.fonts.ready);
    const out = file.replace(/\.json$/, ".png");
    await p.screenshot({ path: out });
    console.log("shot " + out);
  }
  await browser.close();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
