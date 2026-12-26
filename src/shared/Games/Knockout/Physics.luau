--!strict
-- Pucks sliding on ice: constant friction, round collisions, and off the edge is
-- out. Only + - * / and sqrt with a fixed step, so the server and every client
-- reach the same end from the same start.
-- The platform is a square from -half to half; y points up.
local Physics = {
	RADIUS = 5,
	STEP = 1 / 120,
	SLOW = 45, -- friction, units a second each second
	REACH = 65, -- how far a full-power puck slides with nothing in the way
	BOUNCE = 0.92,
}

export type Body = { x: number, y: number, vx: number, vy: number, on: boolean, fellAt: number? }
export type Sim = { bodies: { Body }, half: number, steps: number, hits: number, done: boolean }
export type Puck = { x: number, y: number, out: boolean }
export type Move = { x: number, y: number } -- direction times power, no longer than 1

local CAP = 120 * 8

-- A move of length 1 slides REACH units; half the length, half as far.
function Physics.velocity(move: Move): (number, number)
	local length = math.sqrt(move.x * move.x + move.y * move.y)
	if length <= 0 then
		return 0, 0
	end
	local power = math.min(length, 1)
	local speed = math.sqrt(2 * Physics.SLOW * Physics.REACH * power)
	return move.x / length * speed, move.y / length * speed
end

function Physics.start(pucks: { Puck }, moves: { Move }, half: number): Sim
	local bodies = {}
	for i, puck in pucks do
		local move = moves[i]
		local vx, vy = 0, 0
		if move and not puck.out then
			vx, vy = Physics.velocity(move)
		end
		bodies[i] = { x = puck.x, y = puck.y, vx = vx, vy = vy, on = not puck.out }
	end
	return { bodies = bodies, half = half, steps = 0, hits = 0, done = false }
end

local function collide(sim: Sim, a: Body, b: Body)
	local dx, dy = b.x - a.x, b.y - a.y
	local d2 = dx * dx + dy * dy
	local reach = 2 * Physics.RADIUS
	if d2 >= reach * reach or d2 == 0 then
		return
	end
	local d = math.sqrt(d2)
	local nx, ny = dx / d, dy / d
	local push = (reach - d) / 2
	a.x -= nx * push
	a.y -= ny * push
	b.x += nx * push
	b.y += ny * push
	local closing = (a.vx - b.vx) * nx + (a.vy - b.vy) * ny
	if closing <= 0 then
		return
	end
	local j = closing * (1 + Physics.BOUNCE) / 2
	a.vx -= j * nx
	a.vy -= j * ny
	b.vx += j * nx
	b.vy += j * ny
	sim.hits += 1
end

function Physics.step(sim: Sim)
	local dt, drop = Physics.STEP, Physics.SLOW * Physics.STEP
	local moving = false
	for _, body in sim.bodies do
		if body.on then
			local speed = math.sqrt(body.vx * body.vx + body.vy * body.vy)
			if speed > drop then
				local keep = (speed - drop) / speed
				body.vx *= keep
				body.vy *= keep
				body.x += body.vx * dt
				body.y += body.vy * dt
				moving = true
			else
				body.vx, body.vy = 0, 0
			end
		end
	end
	local count = #sim.bodies
	for i = 1, count - 1 do
		local a = sim.bodies[i]
		if a.on then
			for j = i + 1, count do
				local b = sim.bodies[j]
				if b.on then
					collide(sim, a, b)
				end
			end
		end
	end
	sim.steps += 1
	local half = sim.half
	for _, body in sim.bodies do
		if body.on and (body.x > half or body.x < -half or body.y > half or body.y < -half) then
			body.on = false
			body.fellAt = sim.steps
		end
	end
	sim.done = not moving or sim.steps >= CAP
end

function Physics.run(sim: Sim): Sim
	while not sim.done do
		Physics.step(sim)
	end
	return sim
end

return Physics
