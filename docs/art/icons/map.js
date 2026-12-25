// Map Pin's world map: play-map.png (1024 x 512, equirectangular, white land on
// nothing, so the game tints it) and the same land as rows of bars for when the
// picture is not uploaded (src/client/Games/MapPinLand.luau).
//
// Data: Natural Earth 1:50m land (public domain, naturalearthdata.com), taken from
// the npm package world-atlas (ISC licence). Not a dependency of the game:
//   npm install world-atlas@2 --prefix /some/temp/dir
//   node map.js /some/temp/dir
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const from = process.argv[2];
if (!from) throw new Error('usage: node map.js <folder with node_modules/world-atlas>');
const topo = require(path.resolve(from, 'node_modules/world-atlas/land-50m.json'));

// TopoJSON arcs are delta-encoded; a negative index runs its arc backwards.
const { scale, translate } = topo.transform;
const arcs = topo.arcs.map((arc) => {
  let x = 0, y = 0;
  return arc.map(([dx, dy]) => [(x += dx) * scale[0] + translate[0], (y += dy) * scale[1] + translate[1]]);
});
const ring = (ids) => ids.flatMap((i) => (i < 0 ? [...arcs[~i]].reverse() : arcs[i]));
const geometries = topo.objects.land.geometries || [topo.objects.land];
// A ring over the date line jumps across the whole map: unwrap it, and keep a
// copy a world to each side. Antarctica's edge along the South Pole is meant.
const unwrap = (points) => {
  let shift = 0;
  return points.map(([lon, lat], i) => {
    if (i > 0 && lat > -89) {
      const jump = lon - points[i - 1][0];
      if (jump > 180) shift -= 360;
      else if (jump < -180) shift += 360;
    }
    return [lon + shift, lat];
  });
};
const shapes = geometries
  .flatMap((g) => (g.type === 'Polygon' ? [g.arcs] : g.arcs))
  .map((polygon) => polygon.map((ids) => unwrap(ring(ids))));
const rings = [-360, 0, 360].flatMap((by) => shapes.map((polygon) => polygon.map((r) => r.map(([lon, lat]) => [lon + by, lat]))));

const W = 1024, H = 512;
// One path a polygon, so a copy to the side never cuts a hole in another.
const d = rings.map((polygon) => polygon
  .map((r) => 'M' + r.map(([lon, lat]) => `${(((lon + 180) / 360) * W).toFixed(2)} ${(((90 - lat) / 180) * H).toFixed(2)}`).join('L') + 'Z')
  .join(''));

// Rows of 1/COLS x 1/ROWS cells; a run of land cells becomes one bar.
const ROWS = 68, COLS = 180;
function bars() {
  const out = [];
  for (let row = 0; row < ROWS; row++) {
    // A cell is land when at least 2 of 5 scanlines cross land over its middle.
    const hits = new Array(COLS).fill(0);
    for (let s = 0; s < 5; s++) {
      const lat = 90 - ((row + (s + 0.5) / 5) * 180) / ROWS;
      const crossings = rings.map((polygon) => {
        const xs = [];
        for (const r of polygon) {
          for (let i = 0; i < r.length; i++) {
            const [x1, y1] = r[i], [x2, y2] = r[(i + 1) % r.length];
            if (y1 > lat !== y2 > lat) xs.push(x1 + ((lat - y1) / (y2 - y1)) * (x2 - x1));
          }
        }
        return xs;
      });
      for (let c = 0; c < COLS; c++) {
        const lon = -180 + ((c + 0.5) * 360) / COLS;
        if (crossings.some((xs) => xs.filter((x) => x < lon).length % 2 === 1)) hits[c]++;
      }
    }
    for (let c = 0; c < COLS; c++) {
      if (hits[c] < 2) continue;
      let end = c;
      while (end + 1 < COLS && hits[end + 1] >= 2) end++;
      out.push([row, c, end - c + 1]);
      c = end;
    }
  }
  return out;
}

(async () => {
  const table = bars();
  const lines = [];
  for (let i = 0; i < table.length; i += 6) {
    lines.push('\t' + table.slice(i, i + 6).map((b) => `{ ${b.join(', ')} },`).join(' '));
  }
  fs.writeFileSync(
    path.join(__dirname, '../../../src/client/Games/MapPinLand.luau'),
    `--!strict\n-- Made by docs/art/icons/map.js from Natural Earth land (public domain).\n-- Each bar is { row, first column, columns } of a ${COLS} x ${ROWS} equirectangular grid.\nreturn {\n\tcolumns = ${COLS},\n\trows = ${ROWS},\n\tbars = {\n${lines.map((l) => '\t' + l).join('\n')}\n\t},\n}\n`,
  );
  console.log('bars', table.length);
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: W, height: H } });
  await page.setContent(`<style>*{margin:0}</style><svg width="${W}" height="${H}">${d.map((p) => `<path d="${p}" fill="#fff" fill-rule="evenodd"/>`).join('')}</svg>`);
  await page.screenshot({ path: path.join(__dirname, 'play-map.png'), omitBackground: true });
  await browser.close();
})();
