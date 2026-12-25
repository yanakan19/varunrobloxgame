--!strict
-- Flags that can be drawn faithfully from simple shapes. Anything with a coat of
-- arms or fine artwork is left out on purpose: a wrong flag teaches something false.
--
-- A spec is in the flag's own units (`w` by `h`, the official proportions):
--   rect     { k, c, x, y, w, h }
--   disc     { k, c, x, y, r }
--   poly     { k, c, p = { x1, y1, x2, y2, ... } }
--   line     { k, c, p, t }               closed outline of thickness t
--   crescent { k, c, x, y, r, ix, iy, ir } the disc (x, y, r) minus the disc (ix, iy, ir)
-- Star angles are degrees clockwise from straight up.

export type Part = {
	k: string,
	c: string,
	x: number?,
	y: number?,
	w: number?,
	h: number?,
	r: number?,
	t: number?,
	ix: number?,
	iy: number?,
	ir: number?,
	p: { number }?,
}
export type Spec = { w: number, h: number, bg: string, parts: { Part } }
export type Country = {
	id: string,
	name: string,
	region: "africa" | "americas" | "asia" | "europe" | "oceania",
	difficulty: number, -- 1 well known .. 3 hard
	spec: Spec,
}

local function rect(c: string, x: number, y: number, w: number, h: number): Part
	return { k = "rect", c = c, x = x, y = y, w = w, h = h }
end

local function disc(c: string, x: number, y: number, r: number): Part
	return { k = "disc", c = c, x = x, y = y, r = r }
end

local function poly(c: string, p: { number }): Part
	return { k = "poly", c = c, p = p }
end

local function starPoints(x: number, y: number, r: number, points: number, angle: number, inner: number)
	local p: { number } = {}
	for i = 0, points * 2 - 1 do
		local a = math.rad(angle + i * 180 / points)
		local radius = if i % 2 == 0 then r else r * inner
		table.insert(p, x + radius * math.sin(a))
		table.insert(p, y - radius * math.cos(a))
	end
	return p
end

local function star(c: string, x: number, y: number, r: number, angle: number?): Part
	return poly(c, starPoints(x, y, r, 5, angle or 0, 0.382))
end

local function crescent(c: string, x: number, y: number, r: number, ix: number, iy: number, ir: number): Part
	return { k = "crescent", c = c, x = x, y = y, r = r, ix = ix, iy = iy, ir = ir }
end

-- Keeps the part of a polygon on one side of an axis-aligned edge.
local function clipSide(p: { number }, axis: number, limit: number, sign: number): { number }
	local out: { number } = {}
	local count = #p // 2
	for i = 1, count do
		local j = i % count + 1
		local a = { p[2 * i - 1], p[2 * i] }
		local b = { p[2 * j - 1], p[2 * j] }
		local da, db = (a[axis] - limit) * sign, (b[axis] - limit) * sign
		if da >= 0 then
			table.insert(out, a[1])
			table.insert(out, a[2])
		end
		if da * db < 0 then
			local t = da / (da - db)
			table.insert(out, a[1] + (b[1] - a[1]) * t)
			table.insert(out, a[2] + (b[2] - a[2]) * t)
		end
	end
	return out
end

-- A straight stripe of `width` through two points, trimmed to a w by h flag.
local function stripe(
	c: string,
	w: number,
	h: number,
	x1: number,
	y1: number,
	x2: number,
	y2: number,
	width: number
): Part
	local dx, dy = x2 - x1, y2 - y1
	local length = math.sqrt(dx * dx + dy * dy)
	local ux, uy = dx / length, dy / length
	local nx, ny = -uy * width / 2, ux * width / 2
	local ax, ay = x1 - ux * w, y1 - uy * w
	local bx, by = x2 + ux * w, y2 + uy * w
	local p = { ax + nx, ay + ny, bx + nx, by + ny, bx - nx, by - ny, ax - nx, ay - ny }
	p = clipSide(p, 1, 0, 1)
	p = clipSide(p, 1, w, -1)
	p = clipSide(p, 2, 0, 1)
	p = clipSide(p, 2, h, -1)
	return poly(c, p)
end

local function flag(w: number, h: number, bg: string, parts: { Part }?): Spec
	return { w = w, h = h, bg = bg, parts = parts or {} }
end

-- Horizontal (or, with `vertical`, side by side) bands. `weights` defaults to equal.
local function bands(
	w: number,
	h: number,
	colours: { string },
	weights: { number }?,
	vertical: boolean?,
	extra: { Part }?
): Spec
	local total = 0
	for i in colours do
		total += if weights then weights[i] else 1
	end
	local parts: { Part } = {}
	local before = 0
	for i, c in colours do
		local size = if weights then weights[i] else 1
		if i > 1 then
			-- Each band runs to the far edge and the next paints over it: no seams.
			table.insert(
				parts,
				if vertical
					then rect(c, w * before / total, 0, w - w * before / total, h)
					else rect(c, 0, h * before / total, w, h - h * before / total)
			)
		end
		before += size
	end
	for _, part in extra or {} do
		table.insert(parts, part)
	end
	return flag(w, h, colours[1], parts)
end

local function across(w: number, h: number, colours: { string }, weights: { number }?, extra: { Part }?)
	return bands(w, h, colours, weights, false, extra)
end

local function down(w: number, h: number, colours: { string }, weights: { number }?, extra: { Part }?)
	return bands(w, h, colours, weights, true, extra)
end

-- Off-centre cross, optionally with a second colour inside it.
local function nordic(
	w: number,
	h: number,
	bg: string,
	outer: string,
	x: number,
	y: number,
	size: number,
	inner: string?
): Spec
	local parts = { rect(outer, x, 0, size, h), rect(outer, 0, y, w, size) }
	if inner then
		local edge = size / 4
		table.insert(parts, rect(inner, x + edge, 0, size - 2 * edge, h))
		table.insert(parts, rect(inner, 0, y + edge, w, size - 2 * edge))
	end
	return flag(w, h, bg, parts)
end

-- Stripes alternating two colours from the top, then anything on top of them.
local function stripes(w: number, h: number, a: string, b: string, count: number, extra: { Part }): Spec
	local colours = {}
	for i = 1, count do
		colours[i] = if i % 2 == 1 then a else b
	end
	return across(w, h, colours, nil, extra)
end

local function hoist(c: string, h: number, apex: number): Part
	return poly(c, { 0, 0, apex, h / 2, 0, h })
end

local function usa(): Spec
	local canton, width = 70 / 13, 7.6
	local parts = { rect("#3C3B6E", 0, 0, width, canton) }
	for row = 1, 9 do
		local first = if row % 2 == 1 then 1 else 2
		for column = first, 12 - first, 2 do
			table.insert(parts, star("#FFFFFF", width / 12 * column, canton / 10 * row, 0.308))
		end
	end
	return stripes(19, 10, "#B22234", "#FFFFFF", 13, parts)
end

local function china(): Spec
	local parts = { star("#FFFF00", 5, 5, 3) }
	for _, at in { { 10, 2 }, { 12, 4 }, { 12, 7 }, { 10, 9 } } do
		-- Each small star has one point aimed at the big one.
		local angle = math.deg(math.atan2(5 - at[1], at[2] - 5))
		table.insert(parts, star("#FFFF00", at[1], at[2], 1, angle))
	end
	return flag(30, 20, "#EE1C25", parts)
end

local function serrated(c: string, h: number, base: number, tip: number, teeth: number): Part
	local p = { 0, 0, base, 0 }
	for i = 1, teeth do
		table.insert(p, tip)
		table.insert(p, h * (i - 0.5) / teeth)
		table.insert(p, base)
		table.insert(p, h * i / teeth)
	end
	table.insert(p, 0)
	table.insert(p, h)
	return poly(c, p)
end

local function pentagram(c: string, x: number, y: number, r: number, t: number): Part
	local p: { number } = {}
	for i = 0, 4 do
		local a = math.rad(i * 144)
		table.insert(p, x + r * math.sin(a))
		table.insert(p, y - r * math.cos(a))
	end
	return { k = "line", c = c, p = p, t = t }
end

local list: { Country } = {}

local function add(
	id: string,
	name: string,
	region: "africa" | "americas" | "asia" | "europe" | "oceania",
	difficulty: number,
	spec: Spec
)
	table.insert(list, { id = id, name = name, region = region, difficulty = difficulty, spec = spec })
end

local WHITE, BLACK = "#FFFFFF", "#000000"

-- Europe
add("fr", "France", "europe", 1, down(3, 2, { "#0055A4", WHITE, "#EF4135" }))
add("de", "Germany", "europe", 1, across(5, 3, { BLACK, "#DD0000", "#FFCE00" }))
add("it", "Italy", "europe", 1, down(3, 2, { "#009246", WHITE, "#CE2B37" }))
add("ie", "Ireland", "europe", 1, down(2, 1, { "#169B62", WHITE, "#FF883E" }))
add("be", "Belgium", "europe", 1, down(15, 13, { BLACK, "#FDDA24", "#EF3340" }))
add("nl", "Netherlands", "europe", 1, across(3, 2, { "#AE1C28", WHITE, "#21468B" }))
add("lu", "Luxembourg", "europe", 2, across(5, 3, { "#EF3340", WHITE, "#00A3E0" }))
add("ru", "Russia", "europe", 1, across(3, 2, { WHITE, "#0039A6", "#D52B1E" }))
add("at", "Austria", "europe", 1, across(3, 2, { "#C8102E", WHITE, "#C8102E" }))
add("hu", "Hungary", "europe", 2, across(2, 1, { "#CE2939", WHITE, "#477050" }))
add("bg", "Bulgaria", "europe", 2, across(5, 3, { WHITE, "#00966E", "#D62612" }))
add("ro", "Romania", "europe", 2, down(3, 2, { "#002B7F", "#FCD116", "#CE1126" }))
add("lt", "Lithuania", "europe", 2, across(5, 3, { "#FDB913", "#006A44", "#C1272D" }))
add("lv", "Latvia", "europe", 2, across(2, 1, { "#9E3039", WHITE, "#9E3039" }, { 2, 1, 2 }))
add("ee", "Estonia", "europe", 2, across(11, 7, { "#0072CE", BLACK, WHITE }))
add("ua", "Ukraine", "europe", 1, across(3, 2, { "#0057B7", "#FFD700" }))
add("pl", "Poland", "europe", 1, across(8, 5, { WHITE, "#DC143C" }))
add("dk", "Denmark", "europe", 1, nordic(37, 28, "#C8102E", WHITE, 12, 12, 4))
add("se", "Sweden", "europe", 1, nordic(16, 10, "#006AA7", "#FECC02", 5, 4, 2))
add("no", "Norway", "europe", 1, nordic(22, 16, "#BA0C2F", WHITE, 6, 6, 4, "#00205B"))
add("fi", "Finland", "europe", 1, nordic(18, 11, WHITE, "#002F6C", 5, 4, 3))
add("is", "Iceland", "europe", 2, nordic(25, 18, "#02529C", WHITE, 7, 7, 4, "#DC1E35"))
add(
	"ch",
	"Switzerland",
	"europe",
	1,
	flag(32, 32, "#DA291C", { rect(WHITE, 13, 6, 6, 20), rect(WHITE, 6, 13, 20, 6) })
)
add("cz", "Czechia", "europe", 2, across(3, 2, { WHITE, "#D7141A" }, nil, { hoist("#11457E", 2, 1.5) }))
add(
	"gr",
	"Greece",
	"europe",
	1,
	stripes(27, 18, "#0D5EAF", WHITE, 9, {
		rect("#0D5EAF", 0, 0, 10, 10),
		rect(WHITE, 4, 0, 2, 10),
		rect(WHITE, 0, 4, 10, 2),
	})
)

-- Asia
add("jp", "Japan", "asia", 1, flag(3, 2, WHITE, { disc("#BC002D", 1.5, 1, 0.6) }))
add("cn", "China", "asia", 1, china())
add("vn", "Vietnam", "asia", 1, flag(3, 2, "#DA251D", { star("#FFFF00", 1.5, 1, 0.6) }))
add("bd", "Bangladesh", "asia", 2, flag(5, 3, "#006A4E", { disc("#F42A41", 2.25, 1.5, 1) }))
add(
	"la",
	"Laos",
	"asia",
	3,
	across(3, 2, { "#CE1126", "#002868", "#CE1126" }, { 1, 2, 1 }, { disc(WHITE, 1.5, 1, 0.4) })
)
add("id", "Indonesia", "asia", 2, across(3, 2, { "#CE1126", WHITE }))
add(
	"th",
	"Thailand",
	"asia",
	2,
	across(3, 2, { "#A51931", "#F4F5F8", "#2D2A4A", "#F4F5F8", "#A51931" }, { 1, 1, 2, 1, 1 })
)
add(
	"mm",
	"Myanmar",
	"asia",
	3,
	across(3, 2, { "#FECB00", "#34B233", "#EA2839" }, nil, { star(WHITE, 1.5, 1.05, 0.8) })
)
add("am", "Armenia", "asia", 2, across(2, 1, { "#D90012", "#0033A0", "#F2A800" }))
add("ye", "Yemen", "asia", 3, across(3, 2, { "#CE1126", WHITE, BLACK }))
add(
	"jo",
	"Jordan",
	"asia",
	3,
	across(2, 1, { BLACK, WHITE, "#007A3D" }, nil, {
		hoist("#CE1126", 1, 1),
		poly(WHITE, starPoints(0.33, 0.5, 0.09, 7, 0, 0.45)),
	})
)
add(
	"ae",
	"United Arab Emirates",
	"asia",
	2,
	across(2, 1, { "#00732F", WHITE, BLACK }, nil, { rect("#FF0000", 0, 0, 0.5, 1) })
)
add(
	"kw",
	"Kuwait",
	"asia",
	3,
	across(2, 1, { "#007A3D", WHITE, "#CE1126" }, nil, {
		poly(BLACK, { 0, 0, 0.5, 1 / 3, 0.5, 2 / 3, 0, 1 }),
	})
)
add("qa", "Qatar", "asia", 2, flag(28, 11, "#8A1538", { serrated(WHITE, 11, 7, 10, 9) }))
add("bh", "Bahrain", "asia", 3, flag(5, 3, "#CE1126", { serrated(WHITE, 3, 1.25, 2, 5) }))
add(
	"tr",
	"Turkey",
	"asia",
	1,
	flag(3, 2, "#E30A17", {
		crescent(WHITE, 1, 1, 0.5, 1.125, 1, 0.4),
		star(WHITE, 1.6417, 1, 0.25, 270),
	})
)
add(
	"mv",
	"Maldives",
	"asia",
	3,
	flag(3, 2, "#D21034", {
		rect("#007E3A", 0.5, 0.5, 2, 1),
		crescent(WHITE, 1.48, 1, 0.34, 1.62, 1, 0.31),
	})
)
add(
	"tl",
	"Timor-Leste",
	"asia",
	3,
	flag(2, 1, "#DC241F", {
		hoist("#FFC726", 1, 1),
		hoist(BLACK, 1, 2 / 3),
		star(WHITE, 0.22, 0.5, 0.12, -55),
	})
)

-- Africa
add("ng", "Nigeria", "africa", 1, down(2, 1, { "#008751", WHITE, "#008751" }))
add("ci", "Ivory Coast", "africa", 2, down(3, 2, { "#F77F00", WHITE, "#009E60" }))
add("ml", "Mali", "africa", 3, down(3, 2, { "#14B53A", "#FCD116", "#CE1126" }))
add("gn", "Guinea", "africa", 3, down(3, 2, { "#CE1126", "#FCD116", "#009460" }))
add("sl", "Sierra Leone", "africa", 3, across(3, 2, { "#1EB53A", WHITE, "#0072C6" }))
add("ga", "Gabon", "africa", 3, across(4, 3, { "#009E60", "#FCD116", "#3A75C4" }))
add("mu", "Mauritius", "africa", 3, across(3, 2, { "#EA2839", "#1A206D", "#FFD500", "#00A551" }))
add(
	"gm",
	"Gambia",
	"africa",
	3,
	across(3, 2, { "#CE1126", WHITE, "#0C1C8C", WHITE, "#3A7728" }, { 6, 1, 4, 1, 6 })
)
add(
	"bw",
	"Botswana",
	"africa",
	3,
	across(3, 2, { "#6DA9D2", WHITE, BLACK, WHITE, "#6DA9D2" }, { 9, 1, 4, 1, 9 })
)
add(
	"gh",
	"Ghana",
	"africa",
	2,
	across(3, 2, { "#CE1126", "#FCD116", "#006B3F" }, nil, { star(BLACK, 1.5, 1.02, 0.34) })
)
add(
	"sn",
	"Senegal",
	"africa",
	2,
	down(3, 2, { "#00853F", "#FDEF42", "#E31B23" }, nil, { star("#00853F", 1.5, 1, 0.34) })
)
add(
	"cm",
	"Cameroon",
	"africa",
	2,
	down(3, 2, { "#007A5E", "#CE1126", "#FCD116" }, nil, { star("#FCD116", 1.5, 1, 0.34) })
)
add(
	"bf",
	"Burkina Faso",
	"africa",
	3,
	across(3, 2, { "#EF2B2D", "#009E49" }, nil, { star("#FCD116", 1.5, 1, 0.34) })
)
add("so", "Somalia", "africa", 2, flag(3, 2, "#4189DD", { star(WHITE, 1.5, 1, 0.54) }))
add("ma", "Morocco", "africa", 2, flag(3, 2, "#C1272D", { pentagram("#006233", 1.5, 1.04, 0.47, 0.06) }))
add(
	"tn",
	"Tunisia",
	"africa",
	3,
	flag(3, 2, "#E70013", {
		disc(WHITE, 1.5, 1, 0.5),
		crescent("#E70013", 1.5, 1, 0.375, 1.6, 1, 0.3),
		star("#E70013", 1.6, 1, 0.225, 270),
	})
)
add(
	"bj",
	"Benin",
	"africa",
	3,
	across(3, 2, { "#FCD116", "#E8112D" }, nil, { rect("#008751", 0, 0, 1.2, 2) })
)
add("mg", "Madagascar", "africa", 3, across(3, 2, { "#FC3D32", "#007E3A" }, nil, { rect(WHITE, 0, 0, 1, 2) }))
add(
	"gw",
	"Guinea-Bissau",
	"africa",
	3,
	across(2, 1, { "#FCD116", "#009E49" }, nil, {
		rect("#CE1126", 0, 0, 2 / 3, 1),
		star(BLACK, 1 / 3, 0.5, 0.18),
	})
)
add(
	"sd",
	"Sudan",
	"africa",
	3,
	across(2, 1, { "#D21034", WHITE, BLACK }, nil, { hoist("#007229", 1, 2 / 3) })
)
add(
	"dj",
	"Djibouti",
	"africa",
	3,
	across(3, 2, { "#6AB2E7", "#12AD2B" }, nil, {
		hoist(WHITE, 2, 1.732),
		star("#D7141A", 0.6, 1, 0.27),
	})
)
add(
	"st",
	"São Tomé and Príncipe",
	"africa",
	3,
	across(2, 1, { "#12AD2B", "#FFCE00", "#12AD2B" }, { 2, 3, 2 }, {
		hoist("#D21034", 1, 0.5),
		star(BLACK, 1, 0.5, 0.14),
		star(BLACK, 1.5, 0.5, 0.14),
	})
)
add(
	"lr",
	"Liberia",
	"africa",
	2,
	stripes(19, 10, "#BF0A30", WHITE, 11, {
		rect("#002868", 0, 0, 50 / 11, 50 / 11),
		star(WHITE, 25 / 11, 25 / 11, 1.45),
	})
)
add(
	"tg",
	"Togo",
	"africa",
	3,
	stripes(8.09, 5, "#006A4E", "#FFCE00", 5, {
		rect("#D21034", 0, 0, 3, 3),
		star(WHITE, 1.5, 1.5, 0.95),
	})
)
add(
	"tz",
	"Tanzania",
	"africa",
	3,
	flag(3, 2, "#1EB53A", {
		poly("#00A3DD", { 0, 2, 3, 0, 3, 2 }),
		stripe("#FCD116", 3, 2, 0, 2, 3, 0, 0.86),
		stripe(BLACK, 3, 2, 0, 2, 3, 0, 0.6),
	})
)
add(
	"cg",
	"Republic of the Congo",
	"africa",
	3,
	flag(3, 2, "#FBDE4A", {
		poly("#009543", { 0, 0, 2, 0, 0, 2 }),
		poly("#DC241F", { 3, 0, 3, 2, 1, 2 }),
	})
)
add(
	"cd",
	"DR Congo",
	"africa",
	3,
	flag(4, 3, "#007FFF", {
		stripe("#F7D618", 4, 3, 0, 3, 4, 0, 0.95),
		stripe("#CE1021", 4, 3, 0, 3, 4, 0, 0.65),
		star("#F7D618", 0.75, 0.75, 0.55),
	})
)
add(
	"cf",
	"Central African Republic",
	"africa",
	3,
	across(3, 2, { "#003082", WHITE, "#289728", "#FFCE00" }, nil, {
		rect("#D21034", 1.25, 0, 0.5, 2),
		star("#FFCE00", 0.4, 0.25, 0.22),
	})
)

-- Americas
add("us", "United States", "americas", 1, usa())
add(
	"cl",
	"Chile",
	"americas",
	1,
	across(3, 2, { WHITE, "#D52B1E" }, nil, {
		rect("#0039A6", 0, 0, 1, 1),
		star(WHITE, 0.5, 0.5, 0.26),
	})
)
add(
	"cu",
	"Cuba",
	"americas",
	1,
	stripes(2, 1, "#002A8F", WHITE, 5, {
		hoist("#CF142B", 1, 0.866),
		star(WHITE, 0.29, 0.5, 0.16),
	})
)
add(
	"pa",
	"Panama",
	"americas",
	2,
	flag(3, 2, WHITE, {
		rect("#D21034", 1.5, 0, 1.5, 1),
		rect("#005293", 0, 1, 1.5, 1),
		star("#005293", 0.75, 0.5, 0.27),
		star("#D21034", 2.25, 1.5, 0.27),
	})
)
add("co", "Colombia", "americas", 1, across(3, 2, { "#FCD116", "#003893", "#CE1126" }, { 2, 1, 1 }))
add("pe", "Peru", "americas", 2, down(3, 2, { "#D91023", WHITE, "#D91023" }))
add("bo", "Bolivia", "americas", 3, across(22, 15, { "#D52B1E", "#F9E300", "#007934" }))
add(
	"cr",
	"Costa Rica",
	"americas",
	2,
	across(5, 3, { "#001489", WHITE, "#DA291C", WHITE, "#001489" }, { 1, 1, 2, 1, 1 })
)
add(
	"sr",
	"Suriname",
	"americas",
	3,
	across(15, 10, { "#377E3F", WHITE, "#B40A2D", WHITE, "#377E3F" }, { 2, 1, 4, 1, 2 }, {
		star("#ECC81D", 7.5, 5, 2),
	})
)
add(
	"jm",
	"Jamaica",
	"americas",
	1,
	flag(2, 1, "#009B3A", {
		hoist(BLACK, 1, 1),
		poly(BLACK, { 2, 0, 1, 0.5, 2, 1 }),
		stripe("#FED100", 2, 1, 0, 0, 2, 1, 0.17),
		stripe("#FED100", 2, 1, 0, 1, 2, 0, 0.17),
	})
)
add(
	"bs",
	"Bahamas",
	"americas",
	2,
	across(2, 1, { "#00778B", "#FFC72C", "#00778B" }, nil, { hoist(BLACK, 1, 0.866) })
)
add(
	"tt",
	"Trinidad and Tobago",
	"americas",
	2,
	flag(5, 3, "#DA1A35", {
		poly(WHITE, { 0, 0, 1.4, 0, 5, 3, 3.6, 3 }),
		poly(BLACK, { 0.2, 0, 1.2, 0, 4.8, 3, 3.8, 3 }),
	})
)
add(
	"gy",
	"Guyana",
	"americas",
	3,
	flag(5, 3, "#009E49", {
		poly(WHITE, { 0, 0, 5, 1.5, 0, 3 }),
		poly("#FCD116", { 0, 0.17, 4.55, 1.5, 0, 2.83 }),
		poly(BLACK, { 0, 0, 2.5, 1.5, 0, 3 }),
		poly("#CE1126", { 0, 0.22, 2.17, 1.5, 0, 2.78 }),
	})
)

-- Oceania
add("pw", "Palau", "oceania", 3, flag(8, 5, "#4AADD6", { disc("#FFDE00", 3.6, 2.5, 1.5) }))

local byId: { [string]: Country } = {}
for _, country in list do
	byId[country.id] = country
end

return { list = list, byId = byId }
