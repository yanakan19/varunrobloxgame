--!strict
-- The land, the flight of a shell and what it does. Only + - * / and math.sqrt with
-- a fixed step, so every device gets the same path. x is right and y is up.
-- `heights[i]` is the ground at x = i - 1; straight lines between.
local Rng = require("../../Rng")

export type Point = { x: number, y: number }
export type Flight = {
	path: { number }, -- x, y, x, y... one point every SAMPLE steps, then the end
	time: number,
	x: number,
	y: number,
	hit: string, -- "ground", "tank" or "out"
	tank: number, -- the tank struck, or 0
}

local Physics = {
	WIDTH = 100,
	STEP = 1 / 60,
	SAMPLE = 4,
	GRAVITY = 30,
	SPEED = 0.62, -- units a second for each point of power
	PUSH = 0.6, -- sideways pull of one point of wind
	BODY = 2.6, -- a tank's middle above the ground under it
	BARREL = 4.5,
	HIT = 3.2, -- this close to a tank's middle is a direct hit
	BLAST = 9, -- and this close still does some damage
	DIRECT = 50,
	CRATER = 6,
	FLOOR = 2,
	LONGEST = 480, -- steps
}

-- Unit vectors for whole degrees, by turning one degree at a time.
local DIRECTIONS: { Point } = {}
do
	local c, s = 0.9998476951563913, 0.01745240643728351
	local x, y = 1, 0
	for degree = 0, 180 do
		DIRECTIONS[degree] = { x = x, y = y }
		x, y = x * c - y * s, x * s + y * c
	end
end

-- Where a barrel points: `degrees` up from level, towards the other side.
function Physics.direction(seat: number, degrees: number): (number, number)
	local v = DIRECTIONS[degrees]
	return if seat == 1 then v.x else -v.x, v.y
end

function Physics.height(heights: { number }, x: number): number
	local at = math.clamp(x, 0, Physics.WIDTH)
	local i = math.min(math.floor(at), Physics.WIDTH - 1)
	local f = at - i
	return heights[i + 1] * (1 - f) + heights[i + 2] * f
end

local function bump(x: number, middle: number, half: number, tall: number): number
	local d = (x - middle) / half
	local k = 1 - d * d
	return if k > 0 then tall * k * k else 0
end

-- Two hills with a tank on each, and something in between.
function Physics.land(seed: number): ({ number }, { number })
	local rng = Rng.new(seed)
	local tanks = { 12 + rng:int(0, 6), Physics.WIDTH - 12 - rng:int(0, 6) }
	local base = rng:range(13, 17)
	local hills = {
		{ tanks[1], rng:range(14, 20), rng:range(6, 14) },
		{ tanks[2], rng:range(14, 20), rng:range(6, 14) },
		{ rng:range(40, 60), rng:range(13, 22), rng:range(2, 24) },
		{ rng:range(25, 75), rng:range(5, 9), rng:range(-4, 5) },
	}
	local heights = {}
	for i = 0, Physics.WIDTH do
		local h = base
		for _, hill in hills do
			h += bump(i, hill[1], hill[2], hill[3])
		end
		heights[i + 1] = h
	end
	for _, x in tanks do
		local level = heights[x + 1]
		for d = -4, 4 do
			heights[x + d + 1] = level
		end
	end
	return heights, tanks
end

-- The middle of the tank standing at `x`.
function Physics.tank(heights: { number }, x: number): Point
	return { x = x, y = Physics.height(heights, x) + Physics.BODY }
end

function Physics.fly(
	heights: { number },
	tanks: { number },
	seat: number,
	angle: number,
	power: number,
	wind: number
): Flight
	local from = Physics.tank(heights, tanks[seat])
	local marks = { Physics.tank(heights, tanks[1]), Physics.tank(heights, tanks[2]) }
	local ux, uy = Physics.direction(seat, angle)
	local x, y = from.x + ux * Physics.BARREL, from.y + uy * Physics.BARREL
	local vx, vy = ux * power * Physics.SPEED, uy * power * Physics.SPEED
	local ax, dt = wind * Physics.PUSH, Physics.STEP
	local path = { x, y }
	local hit, tank, steps = "out", 0, 0
	while steps < Physics.LONGEST do
		steps += 1
		vx += ax * dt
		vy -= Physics.GRAVITY * dt
		x += vx * dt
		y += vy * dt
		for side = 1, 2 do
			local dx, dy = x - marks[side].x, y - marks[side].y
			-- your own shell can only come back once it is well on its way
			if dx * dx + dy * dy <= Physics.HIT * Physics.HIT and (side ~= seat or steps > 30) then
				tank = side
			end
		end
		if tank > 0 then
			hit = "tank"
			break
		elseif x >= 0 and x <= Physics.WIDTH and y <= Physics.height(heights, x) then
			hit = "ground"
			y = Physics.height(heights, x)
			break
		elseif x < -30 or x > Physics.WIDTH + 30 or y < 0 then
			break
		end
		if steps % Physics.SAMPLE == 0 then
			table.insert(path, x)
			table.insert(path, y)
		end
	end
	table.insert(path, x)
	table.insert(path, y)
	return { path = path, time = steps * dt, x = x, y = y, hit = hit, tank = tank }
end

-- Health each tank loses to this shell.
function Physics.damage(heights: { number }, tanks: { number }, flight: Flight): { number }
	local out = { 0, 0 }
	if flight.hit == "out" then
		return out
	end
	for side = 1, 2 do
		local mark = Physics.tank(heights, tanks[side])
		local dx, dy = flight.x - mark.x, flight.y - mark.y
		local d = math.sqrt(dx * dx + dy * dy)
		if flight.tank == side then
			out[side] = Physics.DIRECT
		elseif d < Physics.BLAST then
			local near = (Physics.BLAST - math.max(d, Physics.HIT)) / (Physics.BLAST - Physics.HIT)
			out[side] = math.floor((Physics.DIRECT - 5) * near + 0.5)
		end
	end
	return out
end

-- Takes a round bite out of the land; what was above it falls in.
function Physics.crater(heights: { number }, x: number, y: number)
	local r = Physics.CRATER
	for i = math.max(0, math.ceil(x - r)), math.min(Physics.WIDTH, math.floor(x + r)) do
		local d = i - x
		local half = math.sqrt(math.max(0, r * r - d * d))
		local h = heights[i + 1]
		local cut = math.min(h, y + half) - math.max(Physics.FLOOR, y - half)
		if cut > 0 then
			heights[i + 1] = h - cut
		end
	end
end

return Physics
