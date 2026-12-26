--!strict
-- Archery. Three arrows a turn at one target; the wind is new for every arrow and
-- both get the same series. The sight sways on a path set by the match seed and
-- the clock, so it is the same at any frame rate, and the wind then pushes the
-- arrow sideways. A steady sight ("less movement") trades the sway for more wind.
-- Action: { arrow = n, x, y, at?, steady? }  the spot aimed at, and when let go
--         { arrow = n, pass = true }          out of time: this arrow is lost
-- x is right and y is up, in units of the target's scoring radius. `at` is match
-- time; without it the server's own clock is used.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type Shot = { x: number, y: number, points: number, pass: boolean? }
export type State = {
	ends: number, -- turns of three arrows each
	solo: boolean,
	turn: number,
	shots: { { Shot } }, -- by seat
	lastBy: number,
	wind: { number }, -- strength for each arrow, to the right when positive
	sway: { number },
	lastAt: number,
}

local Rules = {
	turnSeconds = 25,
	ARROWS = 3, -- a turn
	ENDS = 3, -- turns each, usually
	CHOICES = { 3, 5, 10 },
	WINDS = 6, -- strongest wind
	PUSH = 0.06, -- sideways, for each step of wind
	STEADY = 1.5, -- how much harder the wind pushes a steady sight's arrow
	FLY = 0.6,
	HANDOVER = 1.3,
	LATE = 0.8, -- how far from the server's clock a release may be
	EARLY = 0.25,
	REACH = 1.6, -- how far from the middle an aim may be
}

-- What an arrow at this spot scores: 10 in the middle down to 1, 0 off the target.
-- An arrow on a line takes the higher ring.
function Rules.points(x: number, y: number): number
	local r = math.sqrt(x * x + y * y)
	if r > 1 then
		return 0
	end
	return math.min(10, 11 - math.ceil(r * 10 - 1e-9))
end

-- A smooth wave from -1 to 1 with period 1, using only + - *.
local function wave(p: number): number
	local f = (p % 1) * 2 - 1
	local a = if f < 0 then -f else f
	return 4 * f * (1 - a)
end

-- How far the sight is from the spot aimed at, at a moment of the match.
function Rules.sway(phase: { number }, at: number): (number, number)
	local x = 0.075 * wave(at / 2.8 + phase[1]) + 0.03 * wave(at / 1.55 + phase[2])
	local y = 0.07 * wave(at / 2.3 + phase[3]) + 0.03 * wave(at / 1.35 + phase[4])
	return x, y
end

-- Where the arrow lands.
function Rules.land(
	phase: { number },
	wind: number,
	x: number,
	y: number,
	at: number,
	steady: boolean?
): (number, number)
	if steady then
		return x + wind * Rules.PUSH * Rules.STEADY, y
	end
	local sx, sy = Rules.sway(phase, at)
	return x + sx + wind * Rules.PUSH, y + sy
end

function Rules.new(seed: number, first: number, options: Types.Options?): State
	local rng = Rng.new(seed)
	local solo = options ~= nil and options.solo == true
	local wanted = options and options.rounds
	-- Practice is always the usual length, so bests compare.
	local ends = if not solo and wanted and table.find(Rules.CHOICES, wanted) then wanted else Rules.ENDS
	local sway = { rng:float(), rng:float(), rng:float(), rng:float() }
	local wind = {}
	for i = 1, ends * Rules.ARROWS do
		-- never dead calm: there is always something to allow for
		local strength = 1 + math.floor(rng:float() * Rules.WINDS)
		wind[i] = if rng:float() < 0.5 then -strength else strength
	end
	return {
		ends = ends,
		solo = solo,
		turn = if solo then 1 else first,
		shots = { {}, {} },
		lastBy = 0,
		wind = wind,
		sway = sway,
		lastAt = 0,
	}
end

local function done(state: State): boolean
	local all = state.ends * Rules.ARROWS
	return #state.shots[1] >= all and (state.solo or #state.shots[2] >= all)
end

local function count(state: State): number
	return #state.shots[1] + #state.shots[2]
end

local function total(state: State, seat: number): (number, number)
	local points, tens = 0, 0
	for _, shot in state.shots[seat] do
		points += shot.points
		tens += if shot.points == 10 then 1 else 0
	end
	return points, tens
end

function Rules.turn(state: State): number
	return if done(state) then 0 else state.turn
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if done(state) or seat ~= state.turn or type(action) ~= "table" then
		return false
	end
	local a = action :: any
	if a.arrow ~= count(state) + 1 then
		return false
	end
	if a.pass ~= nil then
		return a.pass == true
	end
	if a.steady ~= nil and type(a.steady) ~= "boolean" then
		return false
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

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local shots = state.shots[seat]
	local n = count(state) + 1
	local wind = state.wind[#shots + 1]
	local shot: Shot = { x = 0, y = 0, points = 0 }
	if action.pass then
		shot.pass = true
	else
		local at = action.at or now
		state.lastAt = at
		shot.x, shot.y = Rules.land(state.sway, wind, action.x, action.y, at, action.steady)
		shot.points = Rules.points(shot.x, shot.y)
	end
	table.insert(shots, shot)
	state.lastBy = seat
	local pause = if action.pass then 0 else Rules.FLY
	if #shots % Rules.ARROWS == 0 then
		pause += Rules.HANDOVER
		if not state.solo then
			state.turn = 3 - seat
		end
	end
	return {
		{
			kind = if action.pass then "pass" else "arrow",
			seat = seat,
			n = n,
			x = shot.x,
			y = shot.y,
			points = shot.points,
			wind = wind * Rules.PUSH * (if action.steady then Rules.STEADY else 1),
			pause = pause,
		},
	}
end

function Rules.timeout(state: State, _seat: number): any
	return { arrow = count(state) + 1, pass = true }
end

function Rules.result(state: State): Types.Result?
	if not done(state) then
		return nil
	end
	local a, tensA = total(state, 1)
	if state.solo then
		return { winner = 1, reason = "arrows", score = { a, 0 } }
	end
	local b, tensB = total(state, 2)
	local winner, reason = 0, "arrows"
	if a ~= b then
		winner = if a > b then 1 else 2
	elseif tensA ~= tensB then
		winner, reason = if tensA > tensB then 1 else 2, "tens"
	else
		reason = "level"
	end
	return { winner = winner, reason = reason, score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	-- Only a finished match of the usual length compares fairly.
	if state.ends ~= Rules.ENDS or #state.shots[seat] < state.ends * Rules.ARROWS then
		return nil
	end
	return (total(state, seat))
end

-- Arrows are shot in the open: both seats see the same. Only the wind for the
-- arrow about to fly is told.
function Rules.view(state: State, _seat: number): any
	local arrows = state.ends * Rules.ARROWS
	local shots = #state.shots[state.turn]
	local finished = done(state)
	return {
		score = { (total(state, 1)), (total(state, 2)) },
		turn = state.turn,
		solo = state.solo,
		arrows = arrows,
		shots = { table.clone(state.shots[1]), table.clone(state.shots[2]) },
		lastBy = state.lastBy,
		count = count(state),
		wind = if finished then 0 else state.wind[shots + 1],
		sway = state.sway,
		done = finished,
		series = {
			mode = "ends",
			round = math.min(state.ends, shots // Rules.ARROWS + 1),
			total = state.ends,
			wins = { 0, 0 },
			over = false,
			winner = 0,
		},
	}
end

return Rules
