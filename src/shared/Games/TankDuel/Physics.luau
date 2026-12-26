--!strict
-- The land, the obstacle, the flight of a shell and what it does. Only + - * / and math.sqrt with
-- a fixed step, so every device gets the same path. x is right and y is up.
-- `heights[i]` is the ground at x = i - 1; straight lines between.
local Rng = require("../../Rng")

export type Point = { x: number, y: number }
-- What stands between the tanks. Shells burst on the rectangle from the ground up
-- to `top`, `half` wide each side of `x`; `kind` only says how it is drawn.
export type Block = { kind: string, x: number, half: number, base: number, top: number }
export type Flight = {
	path: { number }, -- x, y, x, y... one point every SAMPLE steps, then the end
	time: number,
	x: number,
	y: number,
	hit: string, -- "ground", "block", "tank" or "out"
	tank: number, -- the tank struck, or 0
}

local Physics = {
	WIDTH = 100,
	STEP = 1 / 60,
	SAMPLE = 4,
	GRAVITY = 30,
	SPEED = 0.68, -- units a second for each point of power
	PUSH = 0.5, -- sideways pull of one point of wind
	BODY = 2.6, -- a tank's middle above the ground under it
	BARREL = 4.5,
	HIT = 3.2, -- this close to a tank's middle is a direct hit
	BLAST = 6.5, -- and a burst this close still costs a life
	LONGEST = 600, -- steps
	KINDS = { "tower", "windmill", "rocks" },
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

local SLOPE = 6 -- across the step between the two sides

-- Two flat sides, perhaps at different heights, with the obstacle on the higher
-- one and the step down just past it.
function Physics.land(seed: number): ({ number }, { number }, Block)
	local rng = Rng.new(seed)
	rng:float()
	local tanks = { 11 + rng:int(0, 6), Physics.WIDTH - 11 - rng:int(0, 6) }
	local left = rng:int(14, 19)
	local right = math.clamp(left + rng:int(-7, 7), 10, 24)
	local middle = 50 + rng:int(-5, 5)
	local half = 5
	local high = math.max(left, right)
	local block: Block = {
		kind = Physics.KINDS[rng:int(1, #Physics.KINDS)],
		x = middle,
		half = half,
		base = high,
		top = high + rng:int(13, 27),
	}
	-- where the step starts, and which way it goes
	local way = if left >= right then 1 else -1
	local edge = middle + way * half
	local heights = {}
	for i = 0, Physics.WIDTH do
		local k = math.clamp((i - edge) * way / SLOPE, 0, 1)
		local low = math.min(left, right)
		heights[i + 1] = high + (low - high) * k * k * (3 - 2 * k)
	end
	return heights, tanks, block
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
	wind: number,
	block: Block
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
		elseif math.abs(x - block.x) <= block.half and y <= block.top and y > Physics.height(heights, x) then
			hit = "block"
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

-- Whether each tank loses a life to this shell (0 or 1).
function Physics.damage(heights: { number }, tanks: { number }, flight: Flight): { number }
	local out = { 0, 0 }
	if flight.hit == "out" then
		return out
	end
	for side = 1, 2 do
		local mark = Physics.tank(heights, tanks[side])
		local dx, dy = flight.x - mark.x, flight.y - mark.y
		if flight.tank == side or dx * dx + dy * dy < Physics.BLAST * Physics.BLAST then
			out[side] = 1
		end
	end
	return out
end

return Physics
