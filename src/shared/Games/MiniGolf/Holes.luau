--!strict
-- The holes, on a portrait course 100 wide and 140 tall, y downwards (tee at the
-- bottom). Everything is an axis-aligned rectangle or a circle.
local Rng = require("../../Rng")

export type Rect = { x: number, y: number, w: number, h: number }
export type Circle = { x: number, y: number, r: number }
export type Point = { x: number, y: number }
-- dx, dy: unit direction of the push
export type Slope = { x: number, y: number, w: number, h: number, dx: number, dy: number }
-- Slides to (x + dx, y + dy) and back once every `period` seconds of a stroke.
export type Mover = { x: number, y: number, w: number, h: number, dx: number, dy: number, period: number }
export type Hole = {
	name: string,
	tier: number, -- 1 easy, 2 medium, 3 tricky
	par: number,
	tee: Point,
	cup: Point,
	walls: { Rect },
	bumpers: { Circle },
	sand: { Rect },
	water: { Rect },
	slopes: { Slope },
	mover: Mover?,
}
export type Pick = { id: number, mirror: boolean }

local Holes = { W = 100, H = 140, CUP = 4 }

local function rect(x: number, y: number, w: number, h: number): Rect
	return { x = x, y = y, w = w, h = h }
end

local function hole(
	name: string,
	tier: number,
	par: number,
	tee: { number },
	cup: { number },
	parts: { [string]: any }
): Hole
	return {
		name = name,
		tier = tier,
		par = par,
		tee = { x = tee[1], y = tee[2] },
		cup = { x = cup[1], y = cup[2] },
		walls = parts.walls or {},
		bumpers = parts.bumpers or {},
		sand = parts.sand or {},
		water = parts.water or {},
		slopes = parts.slopes or {},
		mover = parts.mover,
	}
end

local list: { Hole } = {
	hole("The Gate", 1, 2, { 36, 120 }, { 62, 24 }, {
		walls = { rect(0, 68, 34, 6), rect(66, 68, 34, 6) },
	}),
	hole("Pebble", 1, 2, { 50, 121 }, { 50, 24 }, {
		bumpers = { { x = 50, y = 72, r = 9 } },
	}),
	hole("Beach", 1, 2, { 50, 120 }, { 50, 24 }, {
		walls = { rect(0, 58, 16, 30), rect(84, 58, 16, 30) },
		sand = { rect(30, 60, 40, 24) },
	}),
	hole("Camber", 1, 2, { 38, 120 }, { 56, 24 }, {
		slopes = { { x = 0, y = 50, w = 100, h = 44, dx = 1, dy = 0 } },
	}),
	hole("Posts", 1, 2, { 50, 120 }, { 50, 22 }, {
		bumpers = { { x = 30, y = 58, r = 6 }, { x = 70, y = 58, r = 6 } },
		sand = { rect(8, 8, 24, 26), rect(68, 8, 24, 26) },
	}),
	hole("Dogleg", 2, 3, { 24, 120 }, { 24, 24 }, {
		walls = { rect(0, 66, 64, 8) },
		sand = { rect(74, 8, 26, 22) },
	}),
	hole("Pond", 2, 3, { 50, 120 }, { 50, 24 }, {
		water = { rect(22, 56, 56, 28) },
	}),
	hole("Pinball", 2, 3, { 50, 122 }, { 50, 18 }, {
		bumpers = {
			{ x = 27, y = 66, r = 8 },
			{ x = 73, y = 66, r = 8 },
			{ x = 50, y = 88, r = 8 },
			{ x = 50, y = 42, r = 8 },
		},
	}),
	hole("Switchback", 2, 3, { 20, 122 }, { 80, 18 }, {
		walls = { rect(0, 88, 62, 6), rect(38, 46, 62, 6) },
	}),
	hole("The Fork", 2, 3, { 50, 122 }, { 50, 20 }, {
		walls = { rect(45, 42, 10, 56) },
		water = { rect(0, 58, 14, 26) },
		sand = { rect(76, 58, 24, 26) },
	}),
	hole("Creek", 2, 3, { 22, 120 }, { 22, 24 }, {
		water = { rect(0, 62, 60, 14) },
		sand = { rect(72, 34, 28, 16) },
	}),
	hole("Zigzag", 3, 4, { 16, 124 }, { 16, 18 }, {
		walls = { rect(0, 101, 68, 5), rect(32, 70, 68, 5), rect(0, 39, 68, 5) },
	}),
	hole("Moat", 3, 3, { 30, 122 }, { 48, 25 }, {
		water = { rect(22, 10, 9, 34), rect(22, 44, 46, 9) },
		walls = { rect(68, 30, 5, 32) },
	}),
	hole("Shutter", 3, 3, { 30, 122 }, { 66, 22 }, {
		walls = { rect(0, 66, 14, 6), rect(86, 66, 14, 6) },
		mover = { x = 18, y = 66, w = 32, h = 6, dx = 32, dy = 0, period = 2.8 },
		bumpers = { { x = 50, y = 42, r = 6 } },
	}),
	hole("Uphill", 3, 3, { 50, 122 }, { 50, 20 }, {
		slopes = { { x = 0, y = 48, w = 100, h = 40, dx = 0, dy = 1 } },
		walls = { rect(34, 56, 32, 6) },
		water = { rect(0, 8, 24, 24), rect(76, 8, 24, 24) },
	}),
	hole("Keep", 3, 3, { 50, 122 }, { 46, 26 }, {
		walls = { rect(24, 46, 48, 5), rect(24, 10, 5, 36) },
		bumpers = { { x = 84, y = 50, r = 6 } },
		sand = { rect(36, 0, 28, 12) },
	}),
}
Holes.list = list

local function flipRects<T>(rects: { T }): { T }
	local out = {}
	for i, r in rects :: { any } do
		local copy = table.clone(r)
		copy.x = Holes.W - r.x - r.w
		if copy.dx then
			copy.dx = -copy.dx
		end
		out[i] = copy
	end
	return out :: any
end

local function flip(p: any): any
	local copy = table.clone(p)
	copy.x = Holes.W - p.x
	return copy
end

local mirrored: { Hole } = {}

-- The hole as it is played: perhaps mirrored left to right.
function Holes.get(id: number, mirror: boolean): Hole
	local base = list[id]
	if not mirror then
		return base
	end
	local made = mirrored[id]
	if not made then
		local copy = table.clone(base)
		copy.tee, copy.cup = flip(base.tee), flip(base.cup)
		copy.walls, copy.sand, copy.water = flipRects(base.walls), flipRects(base.sand), flipRects(base.water)
		copy.slopes = flipRects(base.slopes)
		local bumpers = {}
		for i, bumper in base.bumpers do
			bumpers[i] = flip(bumper)
		end
		copy.bumpers = bumpers
		if base.mover then
			copy.mover = flipRects({ base.mover })[1]
		end
		made = copy
		mirrored[id] = made
	end
	return made
end

-- A third each of easy, medium and tricky, in that order, never the same hole
-- twice. All from the seed.
function Holes.course(seed: number, count: number?): { Pick }
	local rng = Rng.new(seed)
	-- the first numbers of nearby seeds are alike
	for _ = 1, 8 do
		rng:float()
	end
	local course: { Pick } = {}
	for tier = 1, 3 do
		local ids: { number } = {}
		for id, h in list do
			if h.tier == tier then
				table.insert(ids, id)
			end
		end
		for _ = 1, (count or 3) // 3 do
			local id = table.remove(ids, rng:int(1, #ids)) :: number
			table.insert(course, { id = id, mirror = rng:chance(0.5) })
		end
	end
	return course
end

return Holes
