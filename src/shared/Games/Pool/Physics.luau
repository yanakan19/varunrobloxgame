--!strict
-- The table. 100 wide, 200 long, y growing towards the head (breaking) end.
-- Only + - * / and sqrt, with a fixed step, so the server and every device reach
-- exactly the same resting balls from the same shot.
export type Ball = { x: number, y: number, on: boolean }
export type Point = { x: number, y: number }
type Body = { x: number, y: number, vx: number, vy: number, on: boolean }

export type Sim = {
	bodies: { Body }, -- 1 = cue ball, n + 1 = ball n
	time: number,
	done: boolean,
	first: number, -- number of the first ball the cue ball touched, 0 = none yet
	potted: { number }, -- numbers in the order they dropped, 0 = cue ball
	pocket: { number }, -- which pocket each of those went into
	clicks: number, -- ball contacts so far, for sound
}

local Physics = {}

local WIDTH, LENGTH, RADIUS = 100, 200, 4.15
local STEP = 1 / 120
local MAX_TIME = 6.8
local MIN_SPEED, MAX_SPEED = 25, 540
local DRAG, ROLL = 0.4, 24 -- speed lost: a share per second, plus a flat amount
local BOUNCE, CUSHION = 0.96, 0.78
local STOP = 1.5
local CORNER, SIDE = 11, 7.6 -- where the cushions end next to a pocket
local DIAMETER = RADIUS * 2

Physics.WIDTH, Physics.LENGTH, Physics.RADIUS = WIDTH, LENGTH, RADIUS
Physics.STEP, Physics.MAX_TIME = STEP, MAX_TIME
Physics.CORNER, Physics.SIDE = CORNER, SIDE

-- x, y: centre of the pocket; r: a ball centre this close drops in.
Physics.POCKETS = {
	{ x = -1, y = -1, r = 8.8 },
	{ x = WIDTH + 1, y = -1, r = 8.8 },
	{ x = -2.9, y = LENGTH / 2, r = 6.8 },
	{ x = WIDTH + 2.9, y = LENGTH / 2, r = 6.8 },
	{ x = -1, y = LENGTH + 1, r = 8.8 },
	{ x = WIDTH + 1, y = LENGTH + 1, r = 8.8 },
}

function Physics.unit(x: number, y: number): (number, number)
	local length = math.sqrt(x * x + y * y)
	if length == 0 then
		return 0, -1
	end
	return x / length, y / length
end

function Physics.speed(power: number): number
	return MIN_SPEED + (MAX_SPEED - MIN_SPEED) * power * (0.35 + 0.65 * power)
end

function Physics.powerFor(speed: number): number
	local k = math.clamp((speed - MIN_SPEED) / (MAX_SPEED - MIN_SPEED), 0, 1)
	return (math.sqrt(0.35 * 0.35 + 4 * 0.65 * k) - 0.35) / 1.3
end

function Physics.start(balls: { Ball }, dx: number, dy: number, power: number): Sim
	local bodies: { Body } = {}
	for i, ball in balls do
		bodies[i] = { x = ball.x, y = ball.y, vx = 0, vy = 0, on = ball.on }
	end
	local ux, uy = Physics.unit(dx, dy)
	local speed = Physics.speed(power)
	bodies[1].vx, bodies[1].vy = ux * speed, uy * speed
	return { bodies = bodies, time = 0, done = false, first = 0, potted = {}, pocket = {}, clicks = 0 }
end

-- A jaw: the rounded end of a cushion, a fixed point to bounce off.
local function jaw(b: Body, x: number, y: number)
	local dx, dy = b.x - x, b.y - y
	local d2 = dx * dx + dy * dy
	if d2 >= RADIUS * RADIUS or d2 == 0 then
		return
	end
	local d = math.sqrt(d2)
	local nx, ny = dx / d, dy / d
	b.x, b.y = x + nx * RADIUS, y + ny * RADIUS
	local into = b.vx * nx + b.vy * ny
	if into < 0 then
		b.vx -= (1 + CUSHION) * into * nx
		b.vy -= (1 + CUSHION) * into * ny
	end
end

local function cushions(b: Body)
	-- the long rails, broken by two corner pockets and a side pocket
	if b.x < RADIUS or b.x > WIDTH - RADIUS then
		local low = b.x < RADIUS
		local rail = if low then 0 else WIDTH
		local y = b.y
		if y >= CORNER and y <= LENGTH - CORNER and (y <= LENGTH / 2 - SIDE or y >= LENGTH / 2 + SIDE) then
			b.x = if low then 2 * RADIUS - b.x else 2 * (WIDTH - RADIUS) - b.x
			if (low and b.vx < 0) or (not low and b.vx > 0) then
				b.vx = -b.vx * CUSHION
			end
		else
			jaw(b, rail, CORNER)
			jaw(b, rail, LENGTH / 2 - SIDE)
			jaw(b, rail, LENGTH / 2 + SIDE)
			jaw(b, rail, LENGTH - CORNER)
		end
	end
	if b.y < RADIUS or b.y > LENGTH - RADIUS then
		local low = b.y < RADIUS
		local rail = if low then 0 else LENGTH
		if b.x >= CORNER and b.x <= WIDTH - CORNER then
			b.y = if low then 2 * RADIUS - b.y else 2 * (LENGTH - RADIUS) - b.y
			if (low and b.vy < 0) or (not low and b.vy > 0) then
				b.vy = -b.vy * CUSHION
			end
		else
			jaw(b, CORNER, rail)
			jaw(b, WIDTH - CORNER, rail)
		end
	end
end

-- The pocket a ball at this point falls into, or nil.
function Physics.pocketAt(x: number, y: number): number?
	for i, pocket in Physics.POCKETS do
		local dx, dy = x - pocket.x, y - pocket.y
		if dx * dx + dy * dy < pocket.r * pocket.r then
			return i
		end
	end
	-- anything that left the cloth went through a mouth
	if x < 0 or x > WIDTH or y < 0 or y > LENGTH then
		local side = if x < WIDTH / 2 then 0 else 1
		local third = if y < LENGTH / 4 then 0 elseif y < LENGTH * 3 / 4 then 1 else 2
		return third * 2 + side + 1
	end
	return nil
end

local function collide(sim: Sim, i: number, j: number)
	local a, b = sim.bodies[i], sim.bodies[j]
	local dx, dy = b.x - a.x, b.y - a.y
	local d2 = dx * dx + dy * dy
	if d2 >= DIAMETER * DIAMETER then
		return
	end
	local rvx, rvy = b.vx - a.vx, b.vy - a.vy
	local closing = dx * rvx + dy * rvy
	if closing >= 0 then
		return
	end
	-- Step back to the moment they touched, so cut shots leave at the true angle.
	local v2 = rvx * rvx + rvy * rvy
	local back = (closing + math.sqrt(closing * closing - v2 * (d2 - DIAMETER * DIAMETER))) / v2
	back = math.min(back, STEP)
	a.x, a.y = a.x - a.vx * back, a.y - a.vy * back
	b.x, b.y = b.x - b.vx * back, b.y - b.vy * back
	local nx, ny = Physics.unit(b.x - a.x, b.y - a.y)
	local hit = (rvx * nx + rvy * ny) * (1 + BOUNCE) / 2
	if hit < 0 then
		a.vx, a.vy = a.vx + hit * nx, a.vy + hit * ny
		b.vx, b.vy = b.vx - hit * nx, b.vy - hit * ny
		sim.clicks += 1
		if i == 1 and sim.first == 0 then
			sim.first = j - 1
		end
	end
	a.x, a.y = a.x + a.vx * back, a.y + a.vy * back
	b.x, b.y = b.x + b.vx * back, b.y + b.vy * back
end

-- Pushes apart whatever still overlaps once everything has stopped.
local function settle(bodies: { Body })
	for _ = 1, 40 do
		local moved = false
		for i, a in bodies do
			if not a.on then
				continue
			end
			for j = i + 1, #bodies do
				local b = bodies[j]
				if not b.on then
					continue
				end
				local dx, dy = b.x - a.x, b.y - a.y
				local d2 = dx * dx + dy * dy
				if d2 < DIAMETER * DIAMETER then
					local nx, ny = Physics.unit(dx, dy)
					local push = (DIAMETER - math.sqrt(d2)) / 2 + 0.001
					a.x, a.y = a.x - nx * push, a.y - ny * push
					b.x, b.y = b.x + nx * push, b.y + ny * push
					cushions(a)
					cushions(b)
					moved = true
				end
			end
		end
		if not moved then
			return
		end
	end
end

-- Advances one STEP. Returns false once everything is still.
function Physics.step(sim: Sim): boolean
	if sim.done then
		return false
	end
	local bodies = sim.bodies
	local top = 0
	for _, b in bodies do
		if b.on then
			top = math.max(top, b.vx * b.vx + b.vy * b.vy)
		end
	end
	-- no ball moves more than about 2 units between collision checks
	local parts = if top > 240 * 240 then 2 else 1
	local dt = STEP / parts
	for _ = 1, parts do
		for i, b in bodies do
			if not b.on or (b.vx == 0 and b.vy == 0) then
				continue
			end
			b.x += b.vx * dt
			b.y += b.vy * dt
			if b.x < RADIUS or b.x > WIDTH - RADIUS or b.y < RADIUS or b.y > LENGTH - RADIUS then
				local pocket = Physics.pocketAt(b.x, b.y)
				if not pocket then
					cushions(b)
					pocket = Physics.pocketAt(b.x, b.y)
				end
				if pocket then
					b.on, b.vx, b.vy = false, 0, 0
					table.insert(sim.potted, i - 1)
					table.insert(sim.pocket, pocket)
				end
			end
		end
		for i, a in bodies do
			if not a.on or (a.vx == 0 and a.vy == 0) then
				continue
			end
			for j, b in bodies do
				-- each pair once: skip the moving balls already paired with this one
				if j == i or not b.on or (j < i and (b.vx ~= 0 or b.vy ~= 0)) then
					continue
				end
				local dx, dy = b.x - a.x, b.y - a.y
				if dx * dx + dy * dy < DIAMETER * DIAMETER then
					if i < j then
						collide(sim, i, j)
					else
						collide(sim, j, i)
					end
				end
			end
		end
	end
	local moving = false
	for _, b in bodies do
		if b.vx ~= 0 or b.vy ~= 0 then
			local speed = math.sqrt(b.vx * b.vx + b.vy * b.vy)
			local next = speed * (1 - DRAG * STEP) - ROLL * STEP
			if next < STOP then
				b.vx, b.vy = 0, 0
			else
				b.vx, b.vy = b.vx * next / speed, b.vy * next / speed
				moving = true
			end
		end
	end
	sim.time += STEP
	if not moving or sim.time >= MAX_TIME then
		for _, b in bodies do
			b.vx, b.vy = 0, 0
		end
		settle(bodies)
		sim.done = true
	end
	return not sim.done
end

-- Runs a shot to rest. `breathe` is called now and then by a CPU on a phone.
function Physics.run(sim: Sim, breathe: (() -> ())?): Sim
	local steps = 0
	while Physics.step(sim) do
		steps += 1
		if breathe and steps % 30 == 0 then
			breathe()
		end
	end
	return sim
end

function Physics.balls(sim: Sim): { Ball }
	local out = {}
	for i, b in sim.bodies do
		out[i] = { x = b.x, y = b.y, on = b.on }
	end
	return out
end

-- Where a ball sent from (x, y) along (dx, dy) first meets another ball or a
-- cushion: the distance travelled, and the ball's index if it was a ball.
function Physics.cast(balls: { Ball }, x: number, y: number, dx: number, dy: number): (number, number?)
	local best, hit = math.huge, nil
	if dx > 0 then
		best = (WIDTH - RADIUS - x) / dx
	elseif dx < 0 then
		best = (RADIUS - x) / dx
	end
	if dy > 0 then
		best = math.min(best, (LENGTH - RADIUS - y) / dy)
	elseif dy < 0 then
		best = math.min(best, (RADIUS - y) / dy)
	end
	best = math.max(best, 0)
	for i, ball in balls do
		local ox, oy = ball.x - x, ball.y - y
		if ball.on and ox * ox + oy * oy > 0.01 then
			local along = ox * dx + oy * dy
			local off2 = ox * ox + oy * oy - along * along
			if along > 0 and off2 < DIAMETER * DIAMETER then
				local at = along - math.sqrt(DIAMETER * DIAMETER - off2)
				if at < best then
					best, hit = math.max(at, 0), i
				end
			end
		end
	end
	return best, hit
end

return Physics
