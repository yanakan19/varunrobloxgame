--!strict
-- The flight of one ball. Server and every client run this and must get the same
-- answer, so it only uses + - * / and math.sqrt/min/max/floor.
--
-- Table coordinates are always the thrower's: x across (0 in the middle), y from
-- the thrower towards the rack, z up. One unit is a cup's rim radius.
--
-- A flick is two numbers: x in -1..1 (where it lands across) and y in 0..1 (how
-- far it carries). Both are the whole input; everything else follows from them.

export type Cup = { x: number, y: number, up: boolean }
export type Point = { x: number, y: number, z: number }
export type Miss = "short" | "long" | "rim" | "side"
export type Flight = {
	hit: number, -- cup index, 0 = miss
	miss: Miss?,
	time: number, -- seconds until the ball is in the cup or comes to rest
	v: { x: number, y: number, z: number }, -- start velocity
	knocks: { number }, -- times at which the ball struck a rim
	table: number?, -- time it first touched the table
	path: { Point }?, -- one sample per SAMPLE seconds, when asked for
}

local CUP_RADIUS = 1
local CUP_HEIGHT = 2.4
local BALL_RADIUS = 0.4
local HALF_WIDTH = 7
local RELEASE_HEIGHT = 3
local AIM_RANGE = 6 -- across, at x = 1
local NEAR = 15 -- carry at y = 0
local CARRY = 12 -- extra carry at y = 1
local GRAVITY = 60
local AIR_TIME = 1 -- from release to rim height
local RISE = (CUP_HEIGHT - RELEASE_HEIGHT) / AIR_TIME + GRAVITY * AIR_TIME / 2
local BOUNCE = 0.35 -- share of the approach speed a rim gives back
local STEP = 1 / 240
local SAMPLE_STEPS = 4
local MAX_STEPS = 720

local Physics = {
	CUP_RADIUS = CUP_RADIUS,
	CUP_HEIGHT = CUP_HEIGHT,
	BALL_RADIUS = BALL_RADIUS,
	HALF_WIDTH = HALF_WIDTH,
	RELEASE_HEIGHT = RELEASE_HEIGHT,
	AIM_RANGE = AIM_RANGE,
	NEAR = NEAR,
	CARRY = CARRY,
	SAMPLE = SAMPLE_STEPS * STEP,
}

-- The flick that would carry the ball to (x, y) if nothing were in the way.
function Physics.flickAt(x: number, y: number): (number, number)
	return math.max(-1, math.min(1, x / AIM_RANGE)), math.max(0, math.min(1, (y - NEAR) / CARRY))
end

function Physics.simulate(aim: number, power: number, cups: { Cup }, record: boolean?): Flight
	local x, y, z = 0, 0, RELEASE_HEIGHT
	local vx = aim * AIM_RANGE / AIR_TIME
	local vy = (NEAR + power * CARRY) / AIR_TIME
	local vz = RISE
	local flight: Flight = {
		hit = 0,
		time = 0,
		v = { x = vx, y = vy, z = vz },
		knocks = {},
		path = if record then { { x = x, y = y, z = z } } else nil,
	}
	local sunk = 0
	local landed = false
	local steps = 0
	local reach = CUP_RADIUS + BALL_RADIUS
	local lastKnock = -1

	while steps < MAX_STEPS do
		steps += 1
		local now = steps * STEP
		vz -= GRAVITY * STEP
		x += vx * STEP
		y += vy * STEP
		z += vz * STEP

		if sunk > 0 then
			-- Inside a cup: settle towards its middle and stop at the bottom.
			local cup = cups[sunk]
			x += (cup.x - x) * 0.06
			y += (cup.y - y) * 0.06
			vx *= 0.9
			vy *= 0.9
			if z <= 0.8 then
				z = 0.8
				flight.time = now
				break
			end
		elseif not landed and z < CUP_HEIGHT + BALL_RADIUS then
			for i, cup in cups do
				if not cup.up then
					continue
				end
				local dx, dy = x - cup.x, y - cup.y
				local square = dx * dx + dy * dy
				if square >= reach * reach then
					continue
				end
				local d = math.sqrt(square)
				if d < CUP_RADIUS and z < CUP_HEIGHT - BALL_RADIUS * 0.5 then
					sunk = i
					break
				end
				-- Nearest point of the rim circle, then the offset from it to the ball.
				local nx, ny = 1, 0
				if d > 0.0001 then
					nx, ny = dx / d, dy / d
				end
				local ox, oy, oz =
					x - (cup.x + nx * CUP_RADIUS), y - (cup.y + ny * CUP_RADIUS), z - CUP_HEIGHT
				if z < CUP_HEIGHT then
					-- Below the rim the outer wall pushes sideways only.
					if d < CUP_RADIUS then
						continue
					end
					oz = 0
				end
				local gap = math.sqrt(ox * ox + oy * oy + oz * oz)
				if gap < BALL_RADIUS and gap > 0.0001 then
					local ux, uy, uz = ox / gap, oy / gap, oz / gap
					local into = vx * ux + vy * uy + vz * uz
					if into < 0 then
						local push = (1 + BOUNCE) * into
						vx -= push * ux
						vy -= push * uy
						vz -= push * uz
						-- A rim drags on the ball, so it rattles rather than skates.
						vx *= 0.8
						vy *= 0.8
						if now - lastKnock > 0.08 then
							table.insert(flight.knocks, now)
							lastKnock = now
						end
					end
					local out = BALL_RADIUS - gap
					x += ux * out
					y += uy * out
					z += uz * out
				end
			end
		end

		if z <= BALL_RADIUS and sunk == 0 then
			z = BALL_RADIUS
			if landed then
				flight.time = now
				break
			end
			landed = true
			flight.table = now
			if #flight.knocks > 0 then
				flight.miss = "rim"
			else
				local front, back = math.huge, -math.huge
				for _, cup in cups do
					if cup.up then
						front = math.min(front, cup.y)
						back = math.max(back, cup.y)
					end
				end
				flight.miss = if y < front - 0.5 then "short" elseif y > back + 0.5 then "long" else "side"
			end
			vz = -vz * 0.4
			vx *= 0.6
			vy *= 0.6
		end

		local path = flight.path
		if path and steps % SAMPLE_STEPS == 0 then
			table.insert(path, { x = x, y = y, z = z })
		end
	end

	if flight.time == 0 then
		flight.time = steps * STEP
	end
	flight.hit = sunk
	if sunk > 0 then
		flight.miss = nil
	elseif not flight.miss then
		flight.miss = "rim"
	end
	local path = flight.path
	if path then
		table.insert(path, { x = x, y = y, z = z })
	end
	return flight
end

return Physics
