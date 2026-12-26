--!strict
-- Cup Pong: ten cups a side, two throws a turn, first to clear the other rack.
-- Action: { x = -1..1, y = 0..1 }  the flick (aim across, strength). See Physics.
-- racks[seat] are the cups that belong to `seat`, so seat throws at racks[3 - seat].
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Physics = require("./Physics")
local Types = require("../../Types")

export type Cup = Physics.Cup
export type State = {
	racks: { { Cup } },
	turn: number,
	thrown: number, -- throws used this turn
	made: number, -- of which landed
	bonus: boolean, -- balls are already back once this turn
	turns: number,
	tightened: { number }, -- cup count each rack was last re-racked at
	settled: number, -- match time before which no throw is taken: cups are moving
	done: boolean,
}

local THROWS = 2
local SPACING = 2.15
local ROW = 1.862 -- SPACING * sqrt(3) / 2
local MIDDLE = 21.2
local ROWS: { [number]: { number } } =
	{ [10] = { 4, 3, 2, 1 }, [6] = { 3, 2, 1 }, [3] = { 2, 1 }, [2] = { 2 }, [1] = { 1 } }
-- Shorter than the cups take to move on screen, so an honest throw never waits on it.
local SETTLE = 1.2
local MAX_TURNS = 100 -- far beyond a real game; it only stops an endless one

local Rules = { turnSeconds = 25, THROWS = THROWS, MAX_TURNS = MAX_TURNS }

-- How long the screens take, which the turn clock must not count.
Rules.PACE = 0.6 -- the ball is shown at this share of real speed, to be followed
Rules.BEAT = 0.7 -- the sink or the miss, looked at
Rules.RERACK = { note = 0.5, slide = 0.9, hold = 0.5 }

-- Seconds a flight of `time` is shown for. Long rattles are not drawn out.
function Rules.playTime(time: number): number
	return math.min(time / Rules.PACE, 2.6)
end

-- A centred triangle pointing at the thrower, back row first, left to right.
function Rules.layout(count: number): { { x: number, y: number } }
	local rows = ROWS[count]
	local spots = {}
	for row, width in rows do
		local y = MIDDLE + ((#rows + 1) / 2 - row) * ROW
		for i = 1, width do
			table.insert(spots, { x = (i - (width + 1) / 2) * SPACING, y = y })
		end
	end
	return spots
end

function Rules.count(rack: { Cup }): number
	local n = 0
	for _, cup in rack do
		if cup.up then
			n += 1
		end
	end
	return n
end

local function newRack(): { Cup }
	local rack = {}
	for i, spot in Rules.layout(10) do
		rack[i] = { x = spot.x, y = spot.y, up = true }
	end
	return rack
end

function Rules.new(_seed: number, first: number): State
	return {
		racks = { newRack(), newRack() },
		turn = first,
		thrown = 0,
		made = 0,
		bonus = false,
		turns = 1,
		tightened = { 10, 10 },
		settled = 0,
		done = false,
	}
end

function Rules.turn(state: State): number
	return state.turn
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or state.turn ~= seat or type(action) ~= "table" or now < state.settled then
		return false
	end
	local flick = action :: any
	return Check.number(flick.x, -1, 1) and Check.number(flick.y, 0, 1)
end

local function score(state: State): { number }
	return { 10 - Rules.count(state.racks[2]), 10 - Rules.count(state.racks[1]) }
end

-- Moves the cups that are left into a tight triangle, keeping their order so
-- none of them has to cross another.
local function rerack(state: State, owner: number): Types.Event?
	local rack = state.racks[owner]
	local count = Rules.count(rack)
	if not ROWS[count] or count == state.tightened[owner] then
		return nil
	end
	state.tightened[owner] = count
	local spots = Rules.layout(count)
	local nextSpot = 1
	for _, cup in rack do
		if cup.up then
			cup.x, cup.y = spots[nextSpot].x, spots[nextSpot].y
			nextSpot += 1
		end
	end
	local cups = {}
	for i, cup in rack do
		cups[i] = { x = cup.x, y = cup.y, up = cup.up }
	end
	local shown = Rules.RERACK
	return { kind = "rerack", rack = owner, cups = cups, pause = shown.note + shown.slide + shown.hold }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local rack = state.racks[3 - seat]
	local flight = Physics.simulate(action.x, action.y, rack)
	state.thrown += 1
	local events: { Types.Event } = {
		{
			kind = "throw",
			seat = seat,
			ball = state.thrown,
			x = action.x,
			y = action.y,
			v = flight.v,
			hit = flight.hit,
			miss = flight.miss,
			time = flight.time,
			pause = Rules.playTime(flight.time) + Rules.BEAT,
		},
	}
	if flight.hit > 0 then
		rack[flight.hit].up = false
		state.made += 1
		if Rules.count(rack) == 0 then
			state.done = true
			return events
		end
		-- as soon as a rack is down to six, three, two or one, for either side
		local tightened = rerack(state, 3 - seat)
		if tightened then
			state.settled = now + SETTLE
			table.insert(events, tightened)
		end
	end
	if state.thrown < THROWS then
		return events
	end

	state.thrown = 0
	if state.made == THROWS and not state.bonus then
		state.made = 0
		state.bonus = true
		local back: Types.Event = { kind = "bonus", seat = seat, pause = 0.8 }
		table.insert(events, back)
		return events
	end
	state.made = 0
	state.bonus = false
	if state.turns >= MAX_TURNS then
		state.done = true
		return events
	end
	state.turns += 1
	state.turn = 3 - seat
	return events
end

-- Out of time: a feeble lob that drops short.
function Rules.timeout(_state: State, _seat: number): any
	return { x = 0.2, y = 0.05 }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local s = score(state)
	local winner = if s[1] == s[2] then 0 elseif s[1] > s[2] then 1 else 2
	return { winner = winner, reason = if math.max(s[1], s[2]) == 10 then "cups" else "limit", score = s }
end

function Rules.view(state: State, _seat: number): any
	return {
		racks = state.racks,
		turn = state.turn,
		left = THROWS - state.thrown,
		bonus = state.bonus,
		score = score(state),
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
