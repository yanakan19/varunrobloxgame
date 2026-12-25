--!strict
-- Mini Golf: three holes (or six, or nine), both play at once, each at their own pace. Fewest
-- strokes wins. Action: { x, y = unit direction, power = 0..1 }
local Check = require("../../Check")
local Types = require("../../Types")
local Holes = require("./Holes")
local Physics = require("./Physics")

export type State = {
	course: { Holes.Pick },
	hole: { number }, -- per seat: the hole being played (stays on the last one at the end)
	ball: { Holes.Point },
	cards: { { number } }, -- per seat, one score per hole that is over
	strokes: { number }, -- on the current hole
	restAt: { number }, -- match time the last stroke comes to rest
	doneAt: { number }, -- match time the seat finished, -1 while playing
	holed: { number }, -- holes really finished
	solo: boolean,
	over: boolean, -- time ran out
}

local HOLES, LIMIT, FAIL = 3, 7, 8
local EARLY = 0.35 -- the next stroke may arrive this much before the ball has stopped
local CLEARLY = 5 -- seconds: how much sooner counts as a faster finish

local CHOICES = { 3, 6, 9 }
local PER_HOLE = 60 -- seconds

local Rules = { duration = HOLES * PER_HOLE, HOLES = HOLES, LIMIT = LIMIT, FAIL = FAIL }

function Rules.clock(state: any): number
	return #state.course * PER_HOLE
end

function Rules.hole(state: { course: { Holes.Pick } }, index: number): Holes.Hole
	local pick = state.course[index]
	return Holes.get(pick.id, pick.mirror)
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local wanted = options and (options :: any).rounds
	local course = Holes.course(seed, if table.find(CHOICES, wanted) then wanted :: number else HOLES)
	local tee = Holes.get(course[1].id, course[1].mirror).tee
	return {
		course = course,
		hole = { 1, 1 },
		ball = { { x = tee.x, y = tee.y }, { x = tee.x, y = tee.y } },
		cards = { {}, {} },
		strokes = { 0, 0 },
		restAt = { 0, 0 },
		doneAt = { -1, -1 },
		holed = { 0, 0 },
		solo = options ~= nil and options.solo == true,
		over = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.done(state: State, seat: number): boolean
	return state.doneAt[seat] >= 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.over or (state.solo and seat ~= 1) or Rules.done(state, seat) then
		return false
	end
	if now > Rules.clock(state) or now < state.restAt[seat] - EARLY or type(action) ~= "table" then
		return false
	end
	local a = action :: any
	local x, y, power = a.x, a.y, a.power
	if not (Check.number(x, -1.01, 1.01) and Check.number(y, -1.01, 1.01)) then
		return false
	end
	local length = x * x + y * y
	return length > 0.98 and length < 1.02 and Check.number(power, 0, 1)
end

-- Strokes so far, counting the hole in hand.
function Rules.total(state: State, seat: number): number
	local total = state.strokes[seat]
	for _, score in state.cards[seat] do
		total += score
	end
	return total
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local index = state.hole[seat]
	local hole = Rules.hole(state, index)
	local from = state.ball[seat]
	local flight = Physics.simulate(hole, from.x, from.y, action.x, action.y, action.power)
	state.strokes[seat] += 1
	state.restAt[seat] = now + flight.time
	local strokes = state.strokes[seat]
	local sunk = flight.outcome == "sunk"
	local event: Types.Event = {
		kind = "stroke",
		seat = seat,
		hole = index,
		fromX = from.x,
		fromY = from.y,
		x = action.x,
		y = action.y,
		power = action.power,
		time = flight.time,
		outcome = flight.outcome,
		strokes = strokes,
		complete = false,
	}
	state.ball[seat] = { x = flight.x, y = flight.y }
	if sunk or strokes >= LIMIT then
		local score = if sunk then strokes else FAIL
		table.insert(state.cards[seat], score)
		state.strokes[seat] = 0
		event.complete = true
		event.score = score
		if sunk then
			state.holed[seat] += 1
		end
		if index < #state.course then
			state.hole[seat] = index + 1
			local tee = Rules.hole(state, index + 1).tee
			state.ball[seat] = { x = tee.x, y = tee.y }
		else
			state.doneAt[seat] = state.restAt[seat]
		end
	end
	return { event }
end

-- Time is up: every hole not finished scores FAIL.
function Rules.finish(state: State, _now: number): { Types.Event }
	for seat = 1, if state.solo then 1 else 2 do
		if not Rules.done(state, seat) then
			while #state.cards[seat] < #state.course do
				table.insert(state.cards[seat], FAIL)
			end
			state.strokes[seat] = 0
			state.doneAt[seat] = Rules.clock(state)
		end
	end
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	if not (Rules.done(state, 1) and (state.solo or Rules.done(state, 2))) then
		return nil
	end
	local a, b = Rules.total(state, 1), Rules.total(state, 2)
	if state.solo then
		return { winner = 1, reason = "strokes", score = { a, 0 } }
	end
	local winner = 0
	if a ~= b then
		winner = if a < b then 1 else 2
	elseif math.abs(state.doneAt[1] - state.doneAt[2]) >= CLEARLY then
		winner = if state.doneAt[1] < state.doneAt[2] then 1 else 2
	end
	return {
		winner = winner,
		reason = if a == b and winner ~= 0 then "faster" else "strokes",
		score = { a, b },
	}
end

function Rules.best(state: State, seat: number): number?
	-- Only the usual length compares fairly.
	return if #state.course == HOLES and state.holed[seat] == HOLES then Rules.total(state, seat) else nil
end

function Rules.view(state: State, seat: number): any
	local won = { 0, 0 }
	for hole = 1, math.min(#state.cards[1], #state.cards[2]) do
		local a, b = state.cards[1][hole], state.cards[2][hole]
		if a ~= b then
			won[if a < b then 1 else 2] += 1
		end
	end
	return {
		series = {
			mode = "holes",
			round = state.hole[seat],
			total = #state.course,
			wins = won,
			over = false,
			winner = 0,
		},
		course = state.course,
		hole = state.hole,
		ball = state.ball,
		cards = state.cards,
		strokes = state.strokes,
		done = { Rules.done(state, 1), Rules.done(state, 2) },
		restAt = state.restAt[seat], -- when my ball stops
		score = { Rules.total(state, 1), Rules.total(state, 2) },
		solo = state.solo,
		over = state.over,
	}
end

return Rules
