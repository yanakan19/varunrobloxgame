--!strict
-- Darts, 301. Three darts a turn; landing on exactly zero wins, going below it
-- gives the turn's points back. Nothing is hidden or random: the ring sways on a
-- path set by the match seed and the clock, and a dart lands on its centre.
-- Action: { dart = n, x, y, at? }  the spot aimed at, and when it was let go
--         { dart = n, pass = true } out of time: the rest of the turn is lost
-- x is right and y is up, in units of the board's scoring radius. `at` is match
-- time; without it the server's own clock is used.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Rounds = require("../../Rounds")
local Types = require("../../Types")

export type Dart = { x: number, y: number, number: number, mult: number, points: number }
export type State = {
	left: { number },
	turn: number,
	turns: { number }, -- finished, by seat
	darts: { Dart }, -- this turn's
	last: { Dart }, -- the turn before, still in the board
	lastBy: number,
	from: number, -- what `turn` had left when the turn began
	count: number, -- darts thrown in the match, plus turns passed
	sway: { number },
	endsAt: number,
	lastAt: number,
	done: boolean,
	winner: number,
}

local Rules = {
	turnSeconds = 25,
	START = 301,
	THROWS = 3,
	CAP = 15, -- turns each, then the lower score wins
	FLY = 0.5,
	HANDOVER = 1.3,
	LATE = 0.8, -- how far from the server's clock a release may be
	EARLY = 0.25,
	REACH = 1.3, -- how far from the middle an aim may be
	NUMBERS = { 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5 },
	-- ring edges; the beds that score more are a little wider than on a real board
	BULL = 0.05,
	OUTER = 0.118,
	TREBLE_IN = 0.575,
	TREBLE_OUT = 0.645,
	DOUBLE_IN = 0.93,
	DOUBLE_OUT = 1,
}

-- The middle of each bed, clockwise from the top, as unit vectors. Built by
-- turning a quarter of them, so there is no sin or cos at run time.
local QUARTER = {
	{ 0, 1 },
	{ 0.3090169944, 0.9510565163 },
	{ 0.5877852523, 0.8090169944 },
	{ 0.8090169944, 0.5877852523 },
	{ 0.9510565163, 0.3090169944 },
}
local BEDS: { { number } } = {}
do
	for turn = 0, 3 do
		for _, v in QUARTER do
			local x, y = v[1], v[2]
			for _ = 1, turn do
				x, y = y, -x
			end
			table.insert(BEDS, { x, y })
		end
	end
end
Rules.BEDS = BEDS

-- What a dart at this spot scores: the bed's number, its multiplier (0 = off the
-- board) and the points. The bull is 25, doubled in the middle.
function Rules.hit(x: number, y: number): (number, number, number)
	local r = math.sqrt(x * x + y * y)
	if r <= Rules.BULL then
		return 25, 2, 50
	elseif r <= Rules.OUTER then
		return 25, 1, 25
	elseif r > Rules.DOUBLE_OUT then
		return 0, 0, 0
	end
	local bed, best = 1, -math.huge
	for i, v in BEDS do
		local along = x * v[1] + y * v[2]
		if along > best then
			bed, best = i, along
		end
	end
	local mult = if r >= Rules.DOUBLE_IN
		then 2
		elseif r >= Rules.TREBLE_IN and r <= Rules.TREBLE_OUT then 3
		else 1
	local number = Rules.NUMBERS[bed]
	return number, mult, number * mult
end

-- A smooth wave from -1 to 1 with period 1, using only + - *.
local function wave(p: number): number
	local f = (p % 1) * 2 - 1
	local a = if f < 0 then -f else f
	return 4 * f * (1 - a)
end

-- How far the ring is from the spot aimed at, at a moment of the match.
function Rules.sway(phase: { number }, at: number): (number, number)
	local x = 0.11 * wave(at / 2.6 + phase[1]) + 0.04 * wave(at / 1.45 + phase[2])
	local y = 0.1 * wave(at / 2.15 + phase[3]) + 0.04 * wave(at / 1.25 + phase[4])
	return x, y
end

-- Where one dart can finish from `left`: the number and multiplier, or nil.
function Rules.finisher(left: number): (number?, number?)
	if left >= 1 and left <= 20 then
		return left, 1
	elseif left == 25 then
		return 25, 1
	elseif left == 50 then
		return 25, 2
	elseif left <= 40 and left % 2 == 0 and left > 0 then
		return left // 2, 2
	elseif left <= 60 and left % 3 == 0 and left > 0 then
		return left // 3, 3
	end
	return nil, nil
end

-- The middle of a bed, to aim at.
function Rules.spot(number: number, mult: number): (number, number)
	if number == 25 then
		return 0, if mult == 2 then 0 else (Rules.BULL + Rules.OUTER) / 2
	end
	local v = BEDS[table.find(Rules.NUMBERS, number) or 1]
	local r = if mult == 3
		then (Rules.TREBLE_IN + Rules.TREBLE_OUT) / 2
		elseif mult == 2 then (Rules.DOUBLE_IN + Rules.DOUBLE_OUT) / 2
		else (Rules.TREBLE_OUT + Rules.DOUBLE_IN) / 2
	return v[1] * r, v[2] * r
end

function Rules.new(seed: number, first: number, _options: Types.Options?): State
	local rng = Rng.new(seed)
	return {
		left = { Rules.START, Rules.START },
		turn = first,
		turns = { 0, 0 },
		darts = {},
		last = {},
		lastBy = 0,
		from = Rules.START,
		count = 0,
		sway = { rng:float(), rng:float(), rng:float(), rng:float() },
		endsAt = Rules.turnSeconds,
		lastAt = 0,
		done = false,
		winner = 0,
	}
end

function Rules.turn(state: State): number
	return if state.done then 0 else state.turn
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or seat ~= state.turn or type(action) ~= "table" then
		return false
	end
	local a = action :: any
	if a.dart ~= state.count + 1 then
		return false
	end
	if a.pass ~= nil then
		return a.pass == true
	end
	if
		not Check.number(a.x, -Rules.REACH, Rules.REACH) or not Check.number(a.y, -Rules.REACH, Rules.REACH)
	then
		return false
	end
	if a.at == nil then
		return true
	end
	return Check.number(a.at, 0, 1e6)
		and a.at >= now - Rules.LATE
		and a.at <= now + Rules.EARLY
		and a.at >= state.lastAt
end

-- Hands over to the other seat, or ends the match at the cap.
local function handOver(state: State)
	local seat = state.turn
	state.turns[seat] += 1
	state.last, state.lastBy = state.darts, seat
	state.darts = {}
	if state.turns[1] >= Rules.CAP and state.turns[2] >= Rules.CAP then
		local a, b = state.left[1], state.left[2]
		state.done = true
		state.winner = if a == b then 0 elseif a < b then 1 else 2
		return
	end
	state.turn = 3 - seat
	state.from = state.left[state.turn]
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	state.count += 1
	local event: any
	if action.pass then
		handOver(state)
		event = { kind = "pass", seat = seat }
		state.endsAt = now + Rules.HANDOVER + Rules.turnSeconds
	else
		local at = action.at or now
		state.lastAt = at
		local sx, sy = Rules.sway(state.sway, at)
		local x, y = action.x + sx, action.y + sy
		local number, mult, points = Rules.hit(x, y)
		table.insert(state.darts, { x = x, y = y, number = number, mult = mult, points = points })
		local left = state.left[seat] - points
		local bust = left < 0
		event = {
			kind = "dart",
			seat = seat,
			n = state.count,
			x = x,
			y = y,
			number = number,
			mult = mult,
			points = points,
			bust = bust,
		}
		if left == 0 then
			state.left[seat] = 0
			state.done, state.winner = true, seat
			state.endsAt = now + Rules.turnSeconds
		elseif bust or #state.darts >= Rules.THROWS then
			state.left[seat] = if bust then state.from else left
			handOver(state)
			state.endsAt = now + Rules.FLY + Rules.HANDOVER + Rules.turnSeconds
		else
			state.left[seat] = left
			-- the turn's clock runs on; only the dart's flight is not counted
			state.endsAt += Rules.FLY
		end
	end
	-- The engine restarts its clock at now + turnSeconds + pause after every move.
	event.pause = state.endsAt - now - Rules.turnSeconds
	return { event }
end

function Rules.timeout(state: State, _seat: number): any
	return { dart = state.count + 1, pass = true }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local reason = if state.winner ~= 0 and state.left[state.winner] == 0 then "zero" else "limit"
	return { winner = state.winner, reason = reason, score = table.clone(state.left) }
end

-- Darts are thrown in the open: both seats see the same.
function Rules.view(state: State, _seat: number): any
	return {
		score = table.clone(state.left),
		turn = state.turn,
		turns = table.clone(state.turns),
		darts = table.clone(state.darts),
		last = table.clone(state.last),
		lastBy = state.lastBy,
		count = state.count,
		sway = state.sway,
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
