--!strict
-- Map Pin: five places (or three, or ten), both pin the same one on the world map
-- at once. The nearer the pin, the more points; speed counts for nothing.
-- Action: { round = current round, lat = -90..90, lon = -180..180 } locks the pin.
-- Solo (practice): seat 1 alone, so its pin is what ends a round.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Places = require("./Places")

export type Pin = { lat: number, lon: number }
export type State = {
	places: { Places.Place },
	round: number,
	phase: "ask" | "reveal",
	phaseAt: number, -- when this phase began
	pins: { any }, -- [seat] = Pin, or false
	km: { number }, -- this round's distances, -1 = no pin
	gains: { number },
	score: { number },
	marks: { { number } }, -- [seat][round] points
	done: boolean,
	solo: boolean,
}

local Rules = {
	ROUNDS = 5,
	CHOICES = { 3, 5, 10 },
	ASK = 15,
	GRACE = 0.5, -- for the trip from the screen to the server
	REVEAL = 3.2,
	FULL = 100, -- km: this near is full marks
}

local RADIUS = 6371

-- Great-circle distance in km.
function Rules.distance(aLat: number, aLon: number, bLat: number, bLon: number): number
	local rad = math.pi / 180
	local up = math.sin((bLat - aLat) * rad / 2)
	local across = math.sin((bLon - aLon) * rad / 2)
	local h = up * up + math.cos(aLat * rad) * math.cos(bLat * rad) * across * across
	return 2 * RADIUS * math.asin(math.min(1, math.sqrt(h)))
end

-- 1000 within FULL km, then a smooth fall: about 720 at 1000 km, 440 at 2000,
-- 130 at 4000 and next to nothing past 8000.
function Rules.points(km: number): number
	local over = math.max(0, km - Rules.FULL) / 2200
	return math.floor(1000 * math.exp(-over ^ 1.25) + 0.5)
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local rng = Rng.new(seed)
	local wanted = options and (options :: any).rounds
	local total: number = if table.find(Rules.CHOICES, wanted) then wanted :: number else Rules.ROUNDS
	local split = if total == 3 then { 1, 1, 1 } elseif total == 10 then { 4, 3, 3 } else { 2, 2, 1 }
	local places: { Places.Place } = {}
	for tier, count in split do
		local pool = rng:shuffle(table.clone(Places[tier]))
		for i = 1, count do
			table.insert(places, pool[i])
		end
	end
	return {
		places = places,
		round = 1,
		phase = "ask",
		phaseAt = 0,
		pins = { false, false },
		km = { -1, -1 },
		gains = { 0, 0 },
		score = { 0, 0 },
		marks = { {}, {} },
		done = false,
		solo = options ~= nil and options.solo == true,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or state.phase ~= "ask" or type(action) ~= "table" then
		return false
	end
	local a = action :: any
	return a.round == state.round
		and Check.number(a.lat, -90, 90)
		and Check.number(a.lon, -180, 180)
		and state.pins[seat] == false
		and now - state.phaseAt <= Rules.ASK + Rules.GRACE
end

-- Scores only move here, so nothing gives a pin away early.
local function reveal(state: State, now: number): Types.Event
	local place = state.places[state.round]
	for seat = 1, 2 do
		local pin = state.pins[seat]
		local km = if pin then Rules.distance(pin.lat, pin.lon, place.lat, place.lon) else -1
		state.km[seat] = km
		state.gains[seat] = if pin then Rules.points(km) else 0
		state.score[seat] += state.gains[seat]
		state.marks[seat][state.round] = state.gains[seat]
	end
	state.phase = "reveal"
	state.phaseAt = now
	return { kind = "reveal" }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	state.pins[seat] = { lat = action.lat, lon = action.lon }
	local events: { Types.Event } = { { kind = "pick", seat = seat } }
	if state.solo or state.pins[3 - seat] then
		table.insert(events, reveal(state, now))
	end
	return events
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.done then
		return {}
	end
	if state.phase == "ask" then
		if now - state.phaseAt > Rules.ASK + Rules.GRACE then
			return { reveal(state, now) }
		end
		return {}
	end
	if now - state.phaseAt < Rules.REVEAL then
		return {}
	end
	if state.round >= #state.places then
		state.done = true
		return { { kind = "done" } }
	end
	state.round += 1
	state.phase = "ask"
	state.phaseAt = now
	state.pins = { false, false }
	state.km = { -1, -1 }
	state.gains = { 0, 0 }
	return { { kind = "round" } }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	local winner = if state.solo then 1 elseif a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "closest", score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	-- Only the usual length compares fairly.
	local usual = #state.places == Rules.ROUNDS
	return if usual and state.score[seat] > 0 then state.score[seat] else nil
end

-- Before the reveal: the name, your own pin, and whether the other has locked.
function Rules.view(state: State, seat: number): any
	local place = state.places[state.round]
	local shown = state.phase == "reveal"
	local ahead = { 0, 0 } -- places each was nearer on
	for round, points in state.marks[1] do
		local other = state.marks[2][round]
		if points > other then
			ahead[1] += 1
		elseif other > points then
			ahead[2] += 1
		end
	end
	local mine = state.pins[seat]
	return {
		round = state.round,
		rounds = #state.places,
		series = {
			mode = "questions",
			round = state.round,
			total = #state.places,
			wins = ahead,
			over = false,
			winner = 0,
		},
		phase = state.phase,
		phaseAt = state.phaseAt,
		name = place.name,
		pin = if mine then table.clone(mine) else false,
		opponentLocked = state.pins[3 - seat] ~= false,
		marks = table.clone(state.marks[seat]),
		score = table.clone(state.score),
		reveal = if shown
			then {
				lat = place.lat,
				lon = place.lon,
				pins = { state.pins[1], state.pins[2] },
				km = table.clone(state.km),
				gains = table.clone(state.gains),
			}
			else nil,
		done = state.done,
		solo = if state.solo then true else nil,
	}
end

return Rules
