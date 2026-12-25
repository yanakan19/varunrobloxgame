--!strict
-- One stroke, from the hit until the ball rests, drops or gets wet. The server and
-- every client run exactly this, so only + - * / and sqrt, and a fixed step.
local Holes = require("./Holes")

export type Knock = { t: number, kind: string } -- "wall", "bumper", "lip"
export type Flight = {
	x: number, -- where the ball is next played from
	y: number,
	time: number, -- seconds
	outcome: "rest" | "sunk" | "water",
	path: { number }?, -- x, y, x, y ... every SAMPLE seconds
	knocks: { Knock },
}

local STEP = 1 / 120
local SAMPLE_STEPS = 2
local MAX_STEPS = 720 -- six seconds
local RADIUS = 2.4
local CUP_RADIUS = Holes.CUP
local CAPTURE = 3.6 -- how near the middle of the cup the ball's middle must be
local DROP_SPEED = 68 -- any faster and it lips over
local MIN_SPEED = 10
local MAX_SPEED = 190 -- under RADIUS a step, so nothing tunnels
local ROLL, DRAG = 30, 0.6
local SAND_ROLL, SAND_DRAG = 150, 4
local SLOPE = 24 -- less than ROLL: a slope bends a shot but a ball can lie on it
local WALL_BOUNCE = 0.78
local BUMPER_KICK = 45

local Physics = {
	STEP = STEP,
	SAMPLE = STEP * SAMPLE_STEPS,
	RADIUS = RADIUS,
	CUP_RADIUS = CUP_RADIUS,
}

function Physics.speed(power: number): number
	return MIN_SPEED + (MAX_SPEED - MIN_SPEED) * power
end

local function inside(rects: { any }, x: number, y: number): any
	for _, r in rects do
		if x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h then
			return r
		end
	end
	return nil
end

-- Where the moving block is `t` seconds into a stroke, and how fast it goes.
function Physics.mover(mover: Holes.Mover, t: number): (number, number, number, number)
	local u = t / mover.period
	u -= math.floor(u)
	local along = if u < 0.5 then u * 2 else 2 - u * 2
	local rate = (if u < 0.5 then 2 else -2) / mover.period
	return mover.x + mover.dx * along, mover.y + mover.dy * along, mover.dx * rate, mover.dy * rate
end

function Physics.simulate(
	hole: Holes.Hole,
	fromX: number,
	fromY: number,
	dirX: number,
	dirY: number,
	power: number,
	record: boolean?
): Flight
	local length = math.sqrt(dirX * dirX + dirY * dirY)
	local speed = Physics.speed(power)
	local x, y = fromX, fromY
	local vx, vy = dirX / length * speed, dirY / length * speed
	local path: { number }? = if record then { x, y } else nil
	local knocks: { Knock } = {}
	local outcome: "rest" | "sunk" | "water" = "rest"
	local walls, bumpers, mover = hole.walls, hole.bumpers, hole.mover
	local cupX, cupY = hole.cup.x, hole.cup.y
	local lastKnock, lipped = -1, false
	local steps = 0

	local function knock(kind: string)
		local t = steps * STEP
		if t - lastKnock > 0.06 then
			table.insert(knocks, { t = t, kind = kind })
			lastKnock = t
		end
	end

	-- Pushes the ball out of a block moving at (bx, by) and bounces it off.
	local function block(rx: number, ry: number, rw: number, rh: number, bx: number, by: number)
		if x <= rx - RADIUS or x >= rx + rw + RADIUS or y <= ry - RADIUS or y >= ry + rh + RADIUS then
			return
		end
		local nearX = if x < rx then rx elseif x > rx + rw then rx + rw else x
		local nearY = if y < ry then ry elseif y > ry + rh then ry + rh else y
		local nx, ny = x - nearX, y - nearY
		local d = nx * nx + ny * ny
		if d >= RADIUS * RADIUS then
			return
		end
		if d > 0 then
			d = math.sqrt(d)
			nx, ny = nx / d, ny / d
			x, y = nearX + nx * RADIUS, nearY + ny * RADIUS
		else
			-- the middle is inside: leave by the nearest side
			local left, right, up, down = x - rx, rx + rw - x, y - ry, ry + rh - y
			local least = math.min(left, right, up, down)
			if least == up then
				nx, ny, y = 0, -1, ry - RADIUS
			elseif least == down then
				nx, ny, y = 0, 1, ry + rh + RADIUS
			elseif least == left then
				nx, ny, x = -1, 0, rx - RADIUS
			else
				nx, ny, x = 1, 0, rx + rw + RADIUS
			end
		end
		local into = (vx - bx) * nx + (vy - by) * ny
		if into < 0 then
			vx -= (1 + WALL_BOUNCE) * into * nx
			vy -= (1 + WALL_BOUNCE) * into * ny
			if into < -8 then
				knock("wall")
			end
		end
	end

	while steps < MAX_STEPS do
		steps += 1
		local slope = inside(hole.slopes, x, y)
		if slope then
			vx += slope.dx * SLOPE * STEP
			vy += slope.dy * SLOPE * STEP
		end
		local roll, drag = ROLL, DRAG
		if inside(hole.sand, x, y) then
			roll, drag = SAND_ROLL, SAND_DRAG
		end
		speed = math.sqrt(vx * vx + vy * vy)
		local slower = speed - (roll + drag * speed) * STEP
		if slower <= 0 then
			vx, vy = 0, 0
		else
			vx *= slower / speed
			vy *= slower / speed
		end
		x += vx * STEP
		y += vy * STEP

		-- The moving block first, so a fixed wall has the last word.
		if mover then
			local mx, my, mvx, mvy = Physics.mover(mover, steps * STEP)
			block(mx, my, mover.w, mover.h, mvx, mvy)
		end
		for _, wall in walls do
			block(wall.x, wall.y, wall.w, wall.h, 0, 0)
		end
		for _, bumper in bumpers do
			local nx, ny = x - bumper.x, y - bumper.y
			local reach = bumper.r + RADIUS
			local d = nx * nx + ny * ny
			if d < reach * reach and d > 0 then
				d = math.sqrt(d)
				nx, ny = nx / d, ny / d
				x, y = bumper.x + nx * reach, bumper.y + ny * reach
				local into = vx * nx + vy * ny
				if into < 0 then
					-- springy: it always leaves with some life
					local out = math.max(-into * 0.95, BUMPER_KICK)
					vx += (out - into) * nx
					vy += (out - into) * ny
					knock("bumper")
				end
			end
		end
		if x < RADIUS then
			x, vx = RADIUS, math.abs(vx) * WALL_BOUNCE
			knock("wall")
		elseif x > Holes.W - RADIUS then
			x, vx = Holes.W - RADIUS, -math.abs(vx) * WALL_BOUNCE
			knock("wall")
		end
		if y < RADIUS then
			y, vy = RADIUS, math.abs(vy) * WALL_BOUNCE
			knock("wall")
		elseif y > Holes.H - RADIUS then
			y, vy = Holes.H - RADIUS, -math.abs(vy) * WALL_BOUNCE
			knock("wall")
		end

		if path and steps % SAMPLE_STEPS == 0 then
			table.insert(path, x)
			table.insert(path, y)
		end

		local hx, hy = x - cupX, y - cupY
		local near = hx * hx + hy * hy
		if near < CUP_RADIUS * CUP_RADIUS then
			local now = vx * vx + vy * vy
			if near < CAPTURE * CAPTURE and now <= DROP_SPEED * DROP_SPEED then
				outcome = "sunk"
				x, y = cupX, cupY
				break
			elseif now > DROP_SPEED * DROP_SPEED and not lipped then
				-- too fast: it jumps the rim and loses a little
				lipped = true
				vx *= 0.82
				vy *= 0.82
				knock("lip")
			end
		end
		if inside(hole.water, x, y) then
			outcome = "water"
			break
		end
		-- on a slope a ball at rest stays: the push is weaker than the grass
		if vx == 0 and vy == 0 then
			break
		end
	end

	if path then
		table.insert(path, x)
		table.insert(path, y)
	end
	if outcome == "water" then
		x, y = fromX, fromY
	end
	return { x = x, y = y, time = steps * STEP, outcome = outcome, path = path, knocks = knocks }
end

return Physics
