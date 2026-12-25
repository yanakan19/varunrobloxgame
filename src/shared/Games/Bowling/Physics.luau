--!strict
-- The ball and the ten pins seen from above, in inches. x is across the lane (right
-- is positive), y runs from the foul line to the pins. Fixed steps and only
-- + - * / sqrt, so the server and both devices get the same fall.
local Physics = {}

Physics.HALF = 21 -- half the lane: a ball past this is in the gutter
Physics.HEAD = 360 -- the head pin
Physics.PIT = 412 -- where the ball drops out of sight
Physics.BALL = 4.25 -- radius
Physics.PIN = 2.4
Physics.SPOT = 18 -- how far from the middle the ball may be let go
Physics.ANGLE = 0.12 -- largest sideways step per step forwards
Physics.STEP = 1 / 240

local ROW = 10.392
-- Pin number 1 to 10: across, along.
Physics.PINS = {
	{ 0, 0 },
	{ -6, 1 },
	{ 6, 1 },
	{ -12, 2 },
	{ 0, 2 },
	{ 12, 2 },
	{ -18, 3 },
	{ -6, 3 },
	{ 6, 3 },
	{ 18, 3 },
}

function Physics.spot(pin: number): (number, number)
	local at = Physics.PINS[pin]
	return at[1], Physics.HEAD + at[2] * ROW
end

local SPEED = 250 -- the ball, inches a second
local HOOK_FROM = 150 -- the lane is oiled up to here: spin bites after it
local HOOK = 55 -- sideways pull at full spin
local HEAVY = 4.5 -- the ball, in pins
local WALL = Physics.HALF + 5 -- the boards beside the pins
local TOPPLE = 24 -- a knock that changes a pin's speed by this much fells it
local SQUARE, STALL = 0.3, 0.45
local LYING = 3.6 -- a falling pin reaches further than a standing one
local DRAG = 150 -- a sliding pin slows by this a second
local BOUNCE_BALL, BOUNCE_PIN, BOUNCE_WALL = 0.55, 0.7, 0.55
local EVERY = 8 -- steps between recorded pictures
local LONGEST = 1680 -- steps: seven seconds

export type Frame = { bx: number, by: number, x: { number }, y: { number }, down: { boolean } }
export type Roll = {
	fallen: { number }, -- pin numbers, in order
	gutter: boolean,
	time: number, -- seconds until everything is still
	hit: number, -- seconds until the first pin is touched, 0 if none
	frames: { Frame }?, -- one every EVERY steps, when asked for
}

-- `standing` are the pin numbers on the deck. x, dir and spin as the Rules allow.
function Physics.roll(standing: { number }, x: number, dir: number, spin: number, record: boolean?): Roll
	local dt = Physics.STEP
	-- index 0 is the ball, 1 to 10 the pins
	local px, py, vx, vy = {}, {}, {}, {}
	local on: { boolean } = table.create(11, false) -- still on the deck or lane
	local down: { boolean } = table.create(10, false)
	for i = 1, 10 do
		px[i], py[i] = Physics.spot(i)
		vx[i], vy[i] = 0, 0
		on[i] = table.find(standing, i) ~= nil
	end
	local length = math.sqrt(1 + dir * dir)
	local bx, by = x, 0
	local bvx, bvy = SPEED * dir / length, SPEED / length
	local ball, gutter = true, false
	local hit = 0
	local frames: { Frame }? = if record then {} else nil

	local function picture()
		if frames then
			local xs, ys, downs = {}, {}, {}
			for i = 1, 10 do
				xs[i], ys[i], downs[i] = px[i], py[i], down[i]
			end
			table.insert(frames, { bx = bx, by = by, x = xs, y = ys, down = downs })
		end
	end
	picture()

	local steps = 0
	while steps < LONGEST do
		steps += 1
		if ball then
			if by > HOOK_FROM and not gutter then
				bvx += spin * HOOK * dt
			end
			bx += bvx * dt
			by += bvy * dt
			if not gutter and (bx > Physics.HALF or bx < -Physics.HALF) and by < Physics.HEAD - 6 then
				gutter = true
				bx = if bx > 0 then Physics.HALF + 4 else -Physics.HALF - 4
				bvx = 0
			elseif not gutter and (bx > WALL or bx < -WALL) then
				-- off the side of the deck: gone
				ball = false
			end
			if by > Physics.PIT then
				ball = false
			end
		end
		local moving = false
		for i = 1, 10 do
			if on[i] then
				local speed = math.sqrt(vx[i] * vx[i] + vy[i] * vy[i])
				if speed > 0 then
					px[i] += vx[i] * dt
					py[i] += vy[i] * dt
					-- a pin that was only nudged stops almost at once
					local slow = math.max(0, speed - (if down[i] then DRAG else DRAG * 6) * dt)
					vx[i] *= slow / speed
					vy[i] *= slow / speed
					if px[i] > WALL or px[i] < -WALL then
						px[i] = if px[i] > 0 then WALL else -WALL
						vx[i] *= -BOUNCE_WALL
					end
					if py[i] > Physics.PIT then
						on[i] = false
						down[i] = true
					end
					moving = moving or slow > 6
				end
			end
		end
		-- knocks
		if ball and not gutter and by > Physics.HEAD - 12 then
			for i = 1, 10 do
				if on[i] then
					local dx, dy = px[i] - bx, py[i] - by
					local reach = Physics.BALL + (if down[i] then LYING else Physics.PIN)
					local apart = dx * dx + dy * dy
					if apart < reach * reach and apart > 0 then
						local d = math.sqrt(apart)
						local nx, ny = dx / d, dy / d
						local closing = (bvx - vx[i]) * nx + (bvy - vy[i]) * ny
						if closing > 0 then
							local j = (1 + BOUNCE_BALL) * closing / (1 / HEAVY + 1)
							bvx -= j * nx / HEAVY
							bvy -= j * ny / HEAVY
							vx[i] += j * nx
							vy[i] += j * ny
							if j > TOPPLE then
								down[i] = true
							end
							if hit == 0 then
								hit = steps * dt
								-- Square on the head pin stalls the ball and leaves
								-- splits: the pocket beside it is the place to hit.
								if i == 1 and nx < SQUARE and nx > -SQUARE then
									bvx *= STALL
									bvy *= STALL
								end
							end
						end
					end
				end
			end
		end
		for i = 1, 9 do
			if on[i] then
				for k = i + 1, 10 do
					if on[k] then
						local dx, dy = px[k] - px[i], py[k] - py[i]
						local reach = (if down[i] then LYING else Physics.PIN)
							+ (if down[k] then LYING else Physics.PIN)
						local apart = dx * dx + dy * dy
						if apart < reach * reach and apart > 0 then
							local d = math.sqrt(apart)
							local nx, ny = dx / d, dy / d
							local closing = (vx[i] - vx[k]) * nx + (vy[i] - vy[k]) * ny
							if closing > 0 then
								local j = (1 + BOUNCE_PIN) * closing / 2
								vx[i] -= j * nx
								vy[i] -= j * ny
								vx[k] += j * nx
								vy[k] += j * ny
								if j > TOPPLE then
									down[i], down[k] = true, true
								end
							end
						end
					end
				end
			end
		end
		if steps % EVERY == 0 then
			picture()
		end
		if not ball and not moving then
			break
		end
	end
	if steps % EVERY ~= 0 then
		picture()
	end

	local fallen = {}
	for i = 1, 10 do
		if down[i] and table.find(standing, i) then
			table.insert(fallen, i)
		end
	end
	return { fallen = fallen, gutter = gutter, time = steps * dt, hit = hit, frames = frames }
end

return Physics
