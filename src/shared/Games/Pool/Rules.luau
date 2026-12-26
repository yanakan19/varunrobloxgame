--!strict
-- Eight ball. Balls 1-7 are solids, 9-15 stripes, the 8 comes last.
-- Action: { x, y, power, cx?, cy? }  unit direction, strength 0..1, and where to
-- put the cue ball first when it is in hand. See Physics for the table.
-- state.balls[1] is the cue ball, state.balls[n + 1] is ball n.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Physics = require("./Physics")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type Ball = Physics.Ball
export type Group = string -- "solid" | "stripe" | "" while the table is open
export type State = {
	balls: { Ball },
	turn: number,
	groups: { Group },
	broken: boolean,
	hand: boolean, -- the player to move may place the cue ball
	shots: number,
	done: boolean,
	winner: number,
	reason: string,
}

local R = Physics.RADIUS
local HEAD = 150 -- the head string; the break is played from behind it
local FOOT = 55 -- the front ball of the rack
local MAX_SHOTS = 120 -- far beyond a real game; it only stops an endless one

local Rules = { turnSeconds = 40, HEAD = HEAD, MAX_SHOTS = MAX_SHOTS }

function Rules.group(number: number): Group
	if number >= 1 and number <= 7 then
		return "solid"
	elseif number >= 9 and number <= 15 then
		return "stripe"
	end
	return ""
end

-- How many of a group are still on the table.
function Rules.left(balls: { Ball }, group: Group): number
	local n = 0
	for i, ball in balls do
		if ball.on and group ~= "" and Rules.group(i - 1) == group then
			n += 1
		end
	end
	return n
end

-- May the cue ball touch ball `number` first?
function Rules.legalTarget(balls: { Ball }, group: Group, number: number): boolean
	if number < 1 then
		return false
	elseif group == "" then
		return number ~= 8
	elseif Rules.left(balls, group) == 0 then
		return number == 8
	end
	return Rules.group(number) == group
end

-- Is this a free spot for the cue ball?
function Rules.canPlace(balls: { Ball }, x: number, y: number, behindHead: boolean): boolean
	if x < R or x > Physics.WIDTH - R or y < (if behindHead then HEAD else R) or y > Physics.LENGTH - R then
		return false
	end
	for _, pocket in Physics.POCKETS do
		local dx, dy = x - pocket.x, y - pocket.y
		if dx * dx + dy * dy < (pocket.r + 0.5) * (pocket.r + 0.5) then
			return false
		end
	end
	for i = 2, #balls do
		local ball = balls[i]
		if ball.on then
			local dx, dy = x - ball.x, y - ball.y
			if dx * dx + dy * dy < 4 * R * R then
				return false
			end
		end
	end
	return true
end

-- A free spot as close to (x, y) as a coarse search finds.
local function freeSpot(balls: { Ball }, x: number, y: number, behindHead: boolean): (number, number)
	for row = 0, 40 do
		for column = 0, 24 do
			local side = if column % 2 == 0 then column // 2 else -(column + 1) // 2
			local px, py = x + side * R, y + (if row % 2 == 0 then row // 2 else -(row + 1) // 2) * R
			if Rules.canPlace(balls, px, py, behindHead) then
				return px, py
			end
		end
	end
	return x, y -- sixteen balls cannot cover that much cloth
end

local function rack(seed: number): { Ball }
	local balls: { Ball } = { { x = Physics.WIDTH / 2, y = HEAD, on = true } }
	local rng = Rng.new(seed)
	local solids = rng:shuffle({ 2, 3, 4, 5, 6, 7 })
	local stripes = rng:shuffle({ 9, 10, 11, 12, 13, 14, 15 })
	-- 1 at the front, 8 in the middle, one of each group in the back corners
	local backLeft = table.remove(solids) :: number
	local backRight = table.remove(stripes) :: number
	for _, n in stripes do
		table.insert(solids, n)
	end
	local order = rng:shuffle(solids)
	table.insert(order, 1, 1)
	table.insert(order, 5, 8)
	table.insert(order, 11, backLeft)
	table.insert(order, 15, backRight)
	local gap = 2 * R + 0.02
	local index = 1
	for row = 0, 4 do
		for k = 0, row do
			balls[order[index] + 1] = {
				x = Physics.WIDTH / 2 + (k - row / 2) * gap,
				y = FOOT - row * gap * 0.8661,
				on = true,
			}
			index += 1
		end
	end
	return balls
end

function Rules.new(seed: number, first: number): State
	return {
		balls = rack(seed),
		turn = first,
		groups = { "", "" },
		broken = false,
		hand = true,
		shots = 0,
		done = false,
		winner = 0,
		reason = "",
	}
end

function Rules.turn(state: State): number
	return state.turn
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" then
		return false
	end
	local shot = action :: any
	if not (Check.number(shot.x, -1.01, 1.01) and Check.number(shot.y, -1.01, 1.01)) then
		return false
	end
	local length = shot.x * shot.x + shot.y * shot.y
	if length < 0.98 or length > 1.02 or not Check.number(shot.power, 0, 1) then
		return false
	end
	if shot.cx == nil and shot.cy == nil then
		return true
	end
	return state.hand
		and Check.number(shot.cx, 0, Physics.WIDTH)
		and Check.number(shot.cy, 0, Physics.LENGTH)
		and Rules.canPlace(state.balls, shot.cx, shot.cy, not state.broken)
end

local function score(state: State): { number }
	local out = { 0, 0 }
	for seat = 1, 2 do
		local group = state.groups[seat]
		if group ~= "" then
			out[seat] = 7 - Rules.left(state.balls, group)
		end
	end
	if state.reason == "eight" then
		out[state.winner] += 1
	end
	return out
end

local function copyBalls(balls: { Ball }): { Ball }
	local out = {}
	for i, ball in balls do
		out[i] = { x = ball.x, y = ball.y, on = ball.on }
	end
	return out
end

local function finish(state: State, winner: number, reason: string)
	state.done, state.winner, state.reason = true, winner, reason
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local balls = state.balls
	if state.hand and action.cx then
		balls[1].x, balls[1].y = action.cx, action.cy
	end
	local start = copyBalls(balls)
	local x, y = Physics.unit(action.x, action.y)
	local group = state.groups[seat]
	local cleared = group ~= "" and Rules.left(balls, group) == 0
	local breaking = not state.broken

	local sim = Physics.run(Physics.start(balls, x, y, action.power))
	state.balls = Physics.balls(sim)
	balls = state.balls

	local scratch = table.find(sim.potted, 0) ~= nil
	local eight = table.find(sim.potted, 8) ~= nil
	local foul = ""
	if scratch then
		foul = "Cue ball potted"
	elseif sim.first == 0 then
		foul = "No ball hit"
	elseif not breaking and not Rules.legalTarget(start, group, sim.first) then
		foul = if sim.first == 8 then "Hit the 8 first" else "Wrong ball first"
	end

	state.shots += 1
	state.broken = true
	state.hand = false
	local event: Types.Event = {
		kind = "shot",
		seat = seat,
		balls = start,
		x = x,
		y = y,
		power = action.power,
		potted = sim.potted,
		foul = foul,
		again = false,
		group = "", -- the shooter's group, when this shot decided it
		breaking = breaking,
		pause = sim.time + 1,
	}

	if eight and not breaking then
		if cleared and foul == "" then
			finish(state, seat, "eight")
		else
			finish(state, 3 - seat, "early8")
		end
		event.over, event.reason = state.winner, state.reason
		return { event }
	end
	if eight then
		-- off the break it simply comes back
		local eightBall = balls[9]
		eightBall.on = false
		eightBall.x, eightBall.y = freeSpot(balls, Physics.WIDTH / 2, FOOT, false)
		eightBall.on = true
	end

	local own = false
	if foul == "" then
		if not breaking and group == "" then
			for _, number in sim.potted do
				group = Rules.group(number)
				if group ~= "" then
					state.groups[seat] = group
					state.groups[3 - seat] = if group == "solid" then "stripe" else "solid"
					event.group = group
					own = true
					break
				end
			end
		else
			for _, number in sim.potted do
				if breaking and number ~= 8 or group ~= "" and Rules.group(number) == group then
					own = true
				end
			end
		end
	end

	if scratch then
		local cue = balls[1]
		cue.x, cue.y = freeSpot(balls, Physics.WIDTH / 2, HEAD, false)
		cue.on = true
	end
	if foul ~= "" then
		state.hand = true
	end

	if state.shots >= MAX_SHOTS then
		local s = score(state)
		finish(state, if s[1] == s[2] then 0 elseif s[1] > s[2] then 1 else 2, "limit")
		event.over, event.reason = state.winner, state.reason
	elseif own then
		event.again = true
	else
		state.turn = 3 - seat
	end
	return { event }
end

-- Out of time: a soft roll into the nearest ball that may be hit.
function Rules.timeout(state: State, seat: number): any
	local cue = state.balls[1]
	local best, bx, by = math.huge, 0, -1
	for i = 2, #state.balls do
		local ball = state.balls[i]
		if ball.on and Rules.legalTarget(state.balls, state.groups[seat], i - 1) then
			local dx, dy = ball.x - cue.x, ball.y - cue.y
			local far = math.sqrt(dx * dx + dy * dy)
			local ux, uy = Physics.unit(dx, dy)
			local _, hit = Physics.cast(state.balls, cue.x, cue.y, ux, uy)
			-- a clear path counts for more than a short one
			local cost = far + (if hit == i then 0 else 500)
			if cost < best then
				best, bx, by = cost, ux, uy
			end
		end
	end
	return { x = bx, y = by, power = 0.25 }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	return { winner = state.winner, reason = state.reason, score = score(state) }
end

function Rules.view(state: State, _seat: number): any
	return {
		balls = state.balls,
		turn = state.turn,
		groups = state.groups,
		broken = state.broken,
		hand = state.hand,
		score = score(state),
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
