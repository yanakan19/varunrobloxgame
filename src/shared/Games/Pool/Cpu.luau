--!strict
-- Finds pots by geometry: where the cue ball has to be at contact (the ghost
-- ball), whether both paths are clear, and how thin the cut is. Hard also plays
-- its best ideas out on a copy of the table. The levels then miss by different
-- amounts.
local Rounds = require("../../Rounds")
local Breathe = require("../../Breathe")
local Physics = require("./Physics")
local Rules = require("./Rules")

type Ball = Physics.Ball
type Shot = {
	x: number,
	y: number,
	power: number,
	cx: number?,
	cy: number?,
	quality: number,
}

local Cpu = {}

-- Spread of the aim, as sideways movement per unit forward.
local SPREAD: { [string]: number } = { easy = 0.07, medium = 0.022, hard = 0.004 }
local TRIES = 10 -- shots a hard player plays out in its head

local R = Physics.RADIUS
local TOUCH = 2 * R

-- Where to send a ball for each pocket: a little way inside the mouth.
local MOUTHS = {
	{ x = 2.6, y = 2.6 },
	{ x = Physics.WIDTH - 2.6, y = 2.6 },
	{ x = 0.7, y = Physics.LENGTH / 2 },
	{ x = Physics.WIDTH - 0.7, y = Physics.LENGTH / 2 },
	{ x = 2.6, y = Physics.LENGTH - 2.6 },
	{ x = Physics.WIDTH - 2.6, y = Physics.LENGTH - 2.6 },
}

-- Each Breathe costs a whole frame, so only take one when a slice is used up.
local sliceStart = os.clock()
local function breathe()
	if os.clock() - sliceStart > 0.003 then
		Breathe()
		sliceStart = os.clock()
	end
end

-- Roughly a normal distribution, spread 1.
local function noise(rng: any): number
	local sum = 0
	for _ = 1, 12 do
		sum += rng:float()
	end
	return sum - 6
end

-- Can a ball roll from a to b without touching any ball but those named?
local function clear(balls: { Ball }, ax: number, ay: number, bx: number, by: number, skip: number): boolean
	local dx, dy = bx - ax, by - ay
	local length2 = dx * dx + dy * dy
	for i = 2, #balls do
		local ball = balls[i]
		if ball.on and i ~= skip then
			local t = 0
			if length2 > 0 then
				t = math.clamp(((ball.x - ax) * dx + (ball.y - ay) * dy) / length2, 0, 1)
			end
			local ox, oy = ball.x - ax - dx * t, ball.y - ay - dy * t
			if ox * ox + oy * oy < (TOUCH - 0.2) * (TOUCH - 0.2) then
				return false
			end
		end
	end
	return true
end

-- The straight pot of ball index `target` into pocket `p` with the cue ball at
-- (cx, cy), or nil if it is not on.
local function pot(balls: { Ball }, cx: number, cy: number, target: number, p: number): Shot?
	local ball, mouth = balls[target], MOUTHS[p]
	local tx, ty = mouth.x - ball.x, mouth.y - ball.y
	local run = math.sqrt(tx * tx + ty * ty)
	if run < 0.5 then
		return nil
	end
	tx, ty = tx / run, ty / run
	-- a side pocket only takes balls coming at it fairly squarely
	local square = if p == 3 or p == 4 then math.abs(tx) else 1
	if square < 0.55 then
		return nil
	end
	local gx, gy = ball.x - tx * TOUCH, ball.y - ty * TOUCH
	if gx < R or gx > Physics.WIDTH - R or gy < R or gy > Physics.LENGTH - R then
		return nil
	end
	local ax, ay = gx - cx, gy - cy
	local reach = math.sqrt(ax * ax + ay * ay)
	if reach < 0.5 then
		return nil
	end
	ax, ay = ax / reach, ay / reach
	local cut = ax * tx + ay * ty
	if cut < 0.3 then
		return nil
	end
	if
		not clear(balls, cx, cy, gx, gy, target) or not clear(balls, ball.x, ball.y, mouth.x, mouth.y, target)
	then
		return nil
	end
	-- enough speed to reach the pocket with some to spare, worked backwards
	local speed = (60 + 1.1 * run) / (cut * 0.97) + 0.8 * reach + 20
	return {
		x = ax,
		y = ay,
		power = Physics.powerFor(speed),
		quality = cut * cut * square / (1 + (reach + 1.6 * run) * (2 - cut) / 90),
	}
end

local function targets(state: Rules.State, seat: number): { number }
	local out = {}
	for i = 2, #state.balls do
		if state.balls[i].on and Rules.legalTarget(state.balls, state.groups[seat], i - 1) then
			table.insert(out, i)
		end
	end
	return out
end

-- Every straight pot there is, best first. With the ball in hand, each is tried
-- from a spot lined up behind it.
local function pots(state: Rules.State, seat: number): { Shot }
	local balls = state.balls
	local cue = balls[1]
	local out: { Shot } = {}
	for _, target in targets(state, seat) do
		for p = 1, 6 do
			local shot = pot(balls, cue.x, cue.y, target, p)
			if shot then
				table.insert(out, shot)
			end
			if state.hand then
				local ball, mouth = balls[target], MOUTHS[p]
				local tx, ty = Physics.unit(mouth.x - ball.x, mouth.y - ball.y)
				for _, back in { 16, 30 } do
					local cx = ball.x - tx * (TOUCH + back)
					local cy = ball.y - ty * (TOUCH + back)
					if Rules.canPlace(balls, cx, cy, false) then
						local placed = pot(balls, cx, cy, target, p)
						if placed then
							placed.cx, placed.cy = cx, cy
							table.insert(out, placed)
							break
						end
					end
				end
			end
		end
		breathe()
	end
	table.sort(out, function(a: Shot, b: Shot)
		return a.quality > b.quality
	end)
	return out
end

-- With no pot on: touch a legal ball, straight or off one cushion.
local function escape(state: Rules.State, seat: number, rng: any): Shot
	local balls = state.balls
	local cue = balls[1]
	local all = targets(state, seat)
	local found: { Shot } = {}
	for _, target in all do
		local ball = balls[target]
		local ux, uy = Physics.unit(ball.x - cue.x, ball.y - cue.y)
		local _, hit = Physics.cast(balls, cue.x, cue.y, ux, uy)
		if hit == target then
			table.insert(found, { x = ux, y = uy, power = 0.4, quality = 1 })
		end
	end
	if #found == 0 then
		for _, target in all do
			local ball = balls[target]
			for _, mirror in
				{
					{ x = 2 * R - ball.x, y = ball.y },
					{ x = 2 * (Physics.WIDTH - R) - ball.x, y = ball.y },
					{ x = ball.x, y = 2 * R - ball.y },
					{ x = ball.x, y = 2 * (Physics.LENGTH - R) - ball.y },
				}
			do
				local ux, uy = Physics.unit(mirror.x - cue.x, mirror.y - cue.y)
				local far, hit = Physics.cast(balls, cue.x, cue.y, ux, uy)
				if not hit then
					local x, y = cue.x + ux * far, cue.y + uy * far
					local wall = x <= R + 0.1 or x >= Physics.WIDTH - R - 0.1
					local vx, vy = if wall then -ux * 0.75 else ux, if wall then uy else -uy * 0.75
					vx, vy = Physics.unit(vx, vy)
					local _, after = Physics.cast(balls, x, y, vx, vy)
					if after == target then
						table.insert(found, { x = ux, y = uy, power = 0.5, quality = 1 })
					end
				end
			end
		end
	end
	if #found > 0 then
		return rng:pick(found)
	end
	local ball = balls[if #all > 0 then rng:pick(all) else 9]
	local ux, uy = Physics.unit(ball.x - cue.x, ball.y - cue.y)
	return { x = ux, y = uy, power = 0.55, quality = 0 }
end

-- How good the table is after a shot, from the shooter's side.
local function judge(state: Rules.State, seat: number, shot: Shot): number
	local balls = table.clone(state.balls)
	if shot.cx then
		balls[1] = { x = shot.cx, y = shot.cy :: number, on = true }
	end
	local sim = Physics.run(Physics.start(balls, shot.x, shot.y, shot.power), breathe)
	local group = state.groups[seat]
	local cleared = group ~= "" and Rules.left(state.balls, group) == 0
	local scratch = table.find(sim.potted, 0) ~= nil
	local foul = scratch or sim.first == 0 or not Rules.legalTarget(state.balls, group, sim.first)
	if table.find(sim.potted, 8) then
		return if cleared and not foul then 100 else -100
	end
	if foul then
		return -20
	end
	local own, theirs = 0, 0
	for _, number in sim.potted do
		local kind = Rules.group(number)
		if group == "" or kind == group then
			own += 1
		else
			theirs += 1
		end
	end
	-- where that leaves the next shot
	local after = table.clone(state)
	after.balls = Physics.balls(sim)
	after.hand = false
	if group == "" and own > 0 then
		group = Rules.group(sim.potted[1])
		after.groups = table.clone(state.groups)
		after.groups[seat] = group
	end
	local next = pots(after, if own > 0 then seat else 3 - seat)
	local position = if next[1] then next[1].quality else 0
	if own > 0 then
		return 10 * own - 4 * theirs + 8 * position
	end
	return -4 - 4 * theirs - 6 * position
end

local function breakShot(state: Rules.State, rng: any): Shot
	local cx = Physics.WIDTH / 2 + rng:range(-14, 14)
	local cy = Rules.HEAD
	local apex = state.balls[2]
	local ux, uy = Physics.unit(apex.x + rng:range(-1.5, 1.5) - cx, apex.y - cy)
	return { x = ux, y = uy, power = rng:range(0.9, 1), cx = cx, cy = cy, quality = 0 }
end

local function choose(state: Rules.State, seat: number, level: string, rng: any): Shot
	if not state.broken then
		return breakShot(state, rng)
	end
	local found = pots(state, seat)
	if level == "easy" then
		-- anything that looks as if it might work
		if #found > 0 and rng:chance(0.7) then
			return found[rng:int(1, #found)]
		end
		return escape(state, seat, rng)
	end
	if level == "medium" then
		return found[1] or escape(state, seat, rng)
	end
	local ideas: { Shot } = {}
	for i = 1, math.min(#found, TRIES) do
		local shot = found[i]
		table.insert(ideas, shot)
		if i <= 3 then
			local firmer = table.clone(shot)
			firmer.power = math.min(1, shot.power * 1.3 + 0.08)
			table.insert(ideas, firmer)
		end
	end
	if #ideas == 0 then
		for _ = 1, 6 do
			table.insert(ideas, escape(state, seat, rng))
		end
	end
	local best, value = ideas[1], -math.huge
	for _, shot in ideas do
		-- a likely pot is worth more than a lucky one
		local score = judge(state, seat, shot) + 6 * shot.quality
		if score > value then
			best, value = shot, score
		end
		breathe()
	end
	return best
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	sliceStart = os.clock()
	local shot = choose(state, seat, level, rng)
	local slip = if state.broken then noise(rng) * SPREAD[level] else 0
	local x, y = Physics.unit(shot.x - shot.y * slip, shot.y + shot.x * slip)
	local power = math.clamp(shot.power * (1 + noise(rng) * SPREAD[level] * 2), 0.05, 1)
	local action = { x = x, y = y, power = power, cx = shot.cx, cy = shot.cy }
	return rng:range(0.5, 1.2), action
end

return Rounds.cpu(Cpu)
