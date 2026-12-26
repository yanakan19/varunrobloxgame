// Country Shapes' outlines: shapes-1.png to shapes-8.png (4 x 4 cells of 256 px,
// white on nothing, so the game tints them), the same outlines as at most 60 bars
// each for when a picture is not uploaded (src/client/Games/CountryShapesArt.luau)
// and the list of countries (src/shared/Games/CountryShapes/Countries.luau).
//
// Data: Natural Earth 1:50m countries (public domain, naturalearthdata.com), taken
// from the npm package world-atlas (ISC licence). Not a dependency of the game:
//   npm install world-atlas@2 --prefix /some/temp/dir
//   node shapes.js /some/temp/dir
//
// Left out on purpose: outlines that are disputed (India, Pakistan, Ukraine, Israel,
// Palestine, Morocco, Western Sahara, Serbia, Kosovo, Cyprus, Somalia, Taiwan) and
// ones too small or too plain to tell apart.
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const from = process.argv[2];
if (!from) throw new Error('usage: node shapes.js <folder with node_modules/world-atlas>');
const topo = require(path.resolve(from, 'node_modules/world-atlas/countries-50m.json'));

// id | name | difficulty | name in the data, where it differs
const LIST = {
  europe: `it Italy 1|gb United_Kingdom 1|fr France 1|es Spain 1|gr Greece 1|no Norway 1|se Sweden 1
    is Iceland 1|de Germany 1|ie Ireland 1|ru Russia 1|fi Finland 2|pt Portugal 2|pl Poland 2
    ch Switzerland 2|at Austria 2|dk Denmark 2|ro Romania 2|bg Bulgaria 2|hr Croatia 2
    nl Netherlands 3|be Belgium 3|cz Czechia 3|sk Slovakia 3|hu Hungary 3|al Albania 3|ee Estonia 3
    lv Latvia 3|lt Lithuania 3|by Belarus 3|ba Bosnia 3 Bosnia_and_Herz.
    mk North_Macedonia 3 Macedonia`,
  asia: `cn China 1|vn Vietnam 1|th Thailand 1|lk Sri_Lanka 1|tr Turkey 1|sa Saudi_Arabia 1
    mm Myanmar 2|mn Mongolia 2|kz Kazakhstan 2|kr South_Korea 2|kp North_Korea 2|np Nepal 2
    bd Bangladesh 2|ir Iran 2|iq Iraq 2|ye Yemen 2|om Oman 2|af Afghanistan 2|kh Cambodia 2
    ae United_Arab_Emirates 3|qa Qatar 3|jo Jordan 3|sy Syria 3|uz Uzbekistan 3|tm Turkmenistan 3
    kg Kyrgyzstan 3|tj Tajikistan 3|la Laos 3|ge Georgia 3|az Azerbaijan 3|am Armenia 3`,
  pacific: `jp Japan 1|id Indonesia 1|au Australia 1|nz New_Zealand 1|ph Philippines 2|my Malaysia 2
    pg Papua_New_Guinea 2|fj Fiji 3`,
  africa: `eg Egypt 1|za South_Africa 1|mg Madagascar 1|ly Libya 2|dz Algeria 2|tn Tunisia 2|sd Sudan 2
    et Ethiopia 2|ke Kenya 2|tz Tanzania 2|ng Nigeria 2|ne Niger 2|td Chad 2|ml Mali 2|mr Mauritania 2
    sn Senegal 2|gm Gambia 2|ao Angola 2|na Namibia 2|mz Mozambique 2|cd DR_Congo 2 Dem._Rep._Congo
    tg Togo 2|ss South_Sudan 3 S._Sudan|ug Uganda 3|gh Ghana 3|ci Ivory_Coast 3 Côte_d'Ivoire
    cm Cameroon 3|bw Botswana 3|zw Zimbabwe 3|zm Zambia 3|mw Malawi 3|cg Congo 3|ga Gabon 3`,
  north: `us United_States 1 United_States_of_America|ca Canada 1|mx Mexico 1|cu Cuba 1|pa Panama 2
    jm Jamaica 2|gt Guatemala 3|hn Honduras 3|ni Nicaragua 3|cr Costa_Rica 3|ht Haiti 3
    do Dominican_Republic 3 Dominican_Rep.|bz Belize 3`,
  south: `br Brazil 1|ar Argentina 1|cl Chile 1|pe Peru 1|co Colombia 2|ve Venezuela 2|ec Ecuador 2
    bo Bolivia 2|py Paraguay 2|uy Uruguay 2|gy Guyana 3`,
};
// How far (km) an island may be from land already kept before it counts as far away.
const GAP = { my: 700, ru: 600, fj: 300, no: 300, ye: 300 };

const { scale, translate } = topo.transform;
const arcs = topo.arcs.map((arc) => {
  let x = 0, y = 0;
  return arc.map(([dx, dy]) => [(x += dx) * scale[0] + translate[0], (y += dy) * scale[1] + translate[1]]);
});
const ring = (ids) => ids.flatMap((i) => (i < 0 ? [...arcs[~i]].reverse() : arcs[i]));

const RAD = Math.PI / 180, R = 6371;
const vec = ([lon, lat]) => [Math.cos(lat * RAD) * Math.cos(lon * RAD), Math.cos(lat * RAD) * Math.sin(lon * RAD), Math.sin(lat * RAD)];
// Lambert azimuthal equal-area about `centre` (a unit vector), in km, north up.
function projector(centre) {
  const lon = Math.atan2(centre[1], centre[0]), lat = Math.asin(centre[2]);
  return ([x, y]) => {
    const l = x * RAD - lon, p = y * RAD;
    const k = R * Math.sqrt(2 / (1 + Math.sin(lat) * Math.sin(p) + Math.cos(lat) * Math.cos(p) * Math.cos(l)));
    return [k * Math.cos(p) * Math.sin(l), -k * (Math.cos(lat) * Math.sin(p) - Math.sin(lat) * Math.cos(p) * Math.cos(l))];
  };
}
const middle = (points) => {
  const sum = [0, 0, 0];
  for (const p of points) vec(p).forEach((v, i) => (sum[i] += v));
  const length = Math.hypot(...sum);
  return sum.map((v) => v / length);
};
const areaOf = (points) => {
  const flat = points.map(projector(middle(points)));
  return Math.abs(flat.reduce((s, [x, y], i) => {
    const [u, v] = flat[(i + 1) % flat.length];
    return s + x * v - u * y;
  }, 0)) / 2;
};
// The shortest distance between two outlines, from a sample of their points.
function gap(a, b) {
  const sample = (points) => points.filter((_, i) => i % Math.max(1, Math.floor(points.length / 300)) === 0).map(vec);
  const to = sample(b);
  let best = -1;
  for (const p of sample(a)) for (const q of to) best = Math.max(best, p[0] * q[0] + p[1] * q[1] + p[2] * q[2]);
  return R * Math.acos(Math.min(1, best));
}

function kept(id, name) {
  const found = topo.objects.countries.geometries.filter((g) => g.properties.name === name);
  if (!found.length) throw new Error('no country ' + name);
  let parts = found
    .flatMap((g) => (g.type === 'Polygon' ? [g.arcs] : g.arcs))
    .map((polygon) => polygon.map(ring))
    .map((rings) => ({ rings, area: areaOf(rings[0]) }))
    .sort((a, b) => b.area - a.area);
  // Crimea's status is disputed: Russia is drawn without it.
  if (id === 'ru') parts = parts.filter((p) => !p.rings[0].some(([x, y]) => x > 32 && x < 36.6 && y > 44 && y < 46.3));
  const out = [parts.shift()];
  const main = out[0].area;
  for (let grew = true; grew; ) {
    grew = false;
    for (let i = 0; i < parts.length; i++) {
      const near = Math.min(...out.map((o) => gap(parts[i].rings[0], o.rings[0])));
      if (near <= (GAP[id] || 350) && (parts[i].area > main * 0.0005 || near < 100)) {
        out.push(...parts.splice(i--, 1));
        grew = true;
      }
    }
  }
  return out;
}

const countries = Object.entries(LIST).flatMap(([region, text]) =>
  text.split(/[|\n]/).map((s) => s.trim()).filter(Boolean).map((line) => {
    const [id, name, difficulty, data] = line.split(' ').map((w) => w.replace(/_/g, ' '));
    const parts = kept(id, data || name);
    const project = projector(middle(parts[0].rings[0]));
    const flat = parts.map((p) => p.rings.map((r) => r.map(project)));
    const all = flat.flat(2);
    const [x0, x1] = [Math.min(...all.map((p) => p[0])), Math.max(...all.map((p) => p[0]))];
    const [y0, y1] = [Math.min(...all.map((p) => p[1])), Math.max(...all.map((p) => p[1]))];
    // Into a unit square, centred, keeping the proportions.
    const span = Math.max(x1 - x0, y1 - y0);
    const unit = flat.map((rings) => rings.map((r) => r.map(([x, y]) => [(x - (x0 + x1) / 2) / span + 0.5, (y - (y0 + y1) / 2) / span + 0.5])));
    return { id, name, region, difficulty: +difficulty, area: Math.round(parts.reduce((s, p) => s + p.area, 0) / 1000), unit };
  }));
if (countries.length > 128) throw new Error('more than eight sheets: ' + countries.length);

// A country's cell is a fixed shuffle, so the number says nothing about the name.
let seed = 20261225;
const order = countries.map((_, i) => i);
for (let i = order.length - 1; i > 0; i--) {
  seed = (seed * 48271) % 2147483647;
  const j = seed % (i + 1);
  [order[i], order[j]] = [order[j], order[i]];
}
order.forEach((country, cell) => (countries[country].cell = cell + 1));

// Bars: the filled cells of a GRID x GRID raster, covered by rectangles that lie
// inside the outline (they may overlap), biggest gain first, at most 60.
const GRID = 64, MAX = 60;
function bars(unit) {
  const cover = new Float32Array(GRID * GRID);
  const SUB = 4;
  for (let row = 0; row < GRID * SUB; row++) {
    const y = (row + 0.5) / (GRID * SUB);
    for (const rings of unit) {
      const xs = [];
      for (const r of rings) {
        for (let i = 0; i < r.length; i++) {
          const [ax, ay] = r[i], [bx, by] = r[(i + 1) % r.length];
          if (ay > y !== by > y) xs.push(ax + ((y - ay) / (by - ay)) * (bx - ax));
        }
      }
      xs.sort((a, b) => a - b);
      for (let i = 0; i + 1 < xs.length; i += 2) {
        for (let s = Math.ceil(xs[i] * GRID * SUB - 0.5); (s + 0.5) / (GRID * SUB) < xs[i + 1]; s++) {
          if (s >= 0 && s < GRID * SUB) cover[Math.floor(row / SUB) * GRID + Math.floor(s / SUB)] += 1 / (SUB * SUB);
        }
      }
    }
  }
  const full = Array.from(cover, (c) => c >= 0.4);
  const done = new Array(GRID * GRID).fill(false);
  const out = [];
  while (out.length < MAX) {
    let best = null, gain = 0;
    for (let top = 0; top < GRID; top++) {
      const open = new Array(GRID).fill(true), fresh = new Array(GRID).fill(0);
      for (let bottom = top; bottom < GRID; bottom++) {
        for (let x = 0; x < GRID; x++) {
          const i = bottom * GRID + x;
          open[x] = open[x] && full[i];
          if (!done[i]) fresh[x]++;
        }
        for (let x = 0, start = 0, sum = 0; x < GRID; x++) {
          if (!open[x]) { start = x + 1; sum = 0; continue; }
          sum += fresh[x];
          if (sum > gain) { gain = sum; best = [start, top, x - start + 1, bottom - top + 1]; }
        }
      }
    }
    if (!best) break;
    const [x, y, w, h] = best;
    for (let j = y; j < y + h; j++) for (let i = x; i < x + w; i++) done[j * GRID + i] = true;
    out.push(best);
  }
  return out;
}
// One character a number, from "#" up, stepping over the backslash.
const pack = (list) => String.fromCharCode(...list.flat().map((v) => (v + 35 >= 92 ? v + 36 : v + 35)));

const CELL = 256, PAD = 8, ACROSS = 4, ON_SHEET = ACROSS * ACROSS;
const d = (country) => country.unit.map((rings) => {
  const at = (country.cell - 1) % ON_SHEET;
  const x = (at % ACROSS) * CELL, y = Math.floor(at / ACROSS) * CELL;
  return rings.map((r) => 'M' + r.map(([u, v]) => `${(x + PAD + u * (CELL - 2 * PAD)).toFixed(2)} ${(y + PAD + v * (CELL - 2 * PAD)).toFixed(2)}`).join('L') + 'Z').join('');
});

const root = path.join(__dirname, '../../..');
const byCell = [...countries].sort((a, b) => a.cell - b.cell);
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1024, height: 1024 } });
  for (let n = 0; n * ON_SHEET < countries.length; n++) {
    // The hair of a stroke keeps thin land and small islands visible.
    const paths = byCell.slice(n * ON_SHEET, (n + 1) * ON_SHEET).flatMap(d)
      .map((p) => `<path d="${p}" fill="#fff" fill-rule="evenodd" stroke="#fff" stroke-width="0.8" stroke-linejoin="round"/>`);
    await page.setContent(`<style>*{margin:0}svg{display:block}</style><svg width="1024" height="1024">${paths.join('')}</svg>`);
    await page.screenshot({ path: `${__dirname}/shapes-${n + 1}.png`, omitBackground: true });
  }
  await browser.close();

  const note = '-- Generated by docs/art/icons/shapes.js (Natural Earth, public domain): do not edit.';
  fs.writeFileSync(path.join(root, 'src/shared/Games/CountryShapes/Countries.luau'), `--!strict
${note}
-- \`cell\` is the outline's place on the shapes sheets, \`area\` is in 1000 km2.
export type Country = {
\tid: string,
\tname: string,
\tregion: string,
\tdifficulty: number,
\tarea: number,
\tcell: number,
}

local Countries = {}

Countries.list = {
${countries.map((c) => `\t{ id = "${c.id}", name = "${c.name}", region = "${c.region}", difficulty = ${c.difficulty}, area = ${c.area}, cell = ${c.cell} },`).join('\n')}
} :: { Country }

Countries.byId = {} :: { [string]: Country }
for _, country in Countries.list do
\tCountries.byId[country.id] = country
end

return Countries
`);
  const made = byCell.map((c) => bars(c.unit));
  fs.writeFileSync(path.join(root, 'src/client/Games/CountryShapesArt.luau'), `--!strict
${note}
-- Each outline, by cell, as bars on a ${GRID} x ${GRID} grid: four characters a bar
-- (x, y, width, height), each its code less 35, or 36 past the backslash.
return {
\tgrid = ${GRID},
\tbars = {
${made.map((b) => `\t\t"${pack(b).replace(/"/g, '\\"')}",`).join('\n')}
\t},
}
`);
  console.log(countries.length, 'countries, most bars', Math.max(...made.map((b) => b.length)));
})();
