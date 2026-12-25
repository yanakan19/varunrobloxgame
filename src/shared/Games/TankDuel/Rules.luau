--!strict
-- Tank Duel. Two tanks on hills take turns: an angle, a power, and a wind that
-- changes each turn. Shells bite holes in the land and hurt by closeness.
-- Out of health loses; after CAP turns each, more health wins.
-- Action: { shot = n, angle = 5..89, power = 10..100 }  whole numbers
--         { shot = n, pass = true }  out of time: the turn is lost
-- The wind to come stays on the server.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Physics = require("./Physics")

export type State = {
	seed: number,
	heights: { number },
	tanks: { number }, -- x of each
	hp: { number },
	turn: number,
	turns: { number }, -- taken, by seat
	count: number,
	wind: number, -- this turn's
	paths: { { number } }, -- each seat's last shot
	aims: { { number } }, -- each seat's last angle and power
	done: boolean,
	winner: number,
}

local Rules = {
	turnSeconds = 25,
	HEALTH = 100,
	CAP = 12, -- turns each
	WIND = 10,
}

local function windFor(seed: number, turn: number): number
	local rng = Rng.new((seed * 31 + turn * 104729 + 7) % 2 ^ 31)
	for _ = 1, 3 do
		rng:float()
	end
	return rng:int(-Rules.WIND, Rules.WIND)
end

function Rules.new(seed: number, first: number, _options: Types.Options?): State
	local heights, tanks = Physics.land(seed)
	return {
		seed = seed,
		heights = heights,
		tanks = tanks,
		hp = { Rules.HEALTH, Rules.HEALTH },
		turn = first,
		turns = { 0, 0 },
		count = 0,
		wind = windFor(seed, 0),
		paths = { {}, {} },
		aims = { { 45, 60 }, { 45, 60 } },
		done = false,
		winner = 0,
	}
end

function Rules.turn(state: State): number
	return if state.done then 0 else state.turn
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or seat ~= state.turn or type(action) ~= "table" then
		return false
	end
	local a = action :: any
	if a.shot ~= state.count + 1 then
		return false
	end
	if a.pass ~= nil then
		return a.pass == true
	end
	return Check.int(a.angle, 5, 89) and Check.int(a.power, 10, 100)
end

local function handOver(state: State)
	state.turns[state.turn] += 1
	local a, b = state.hp[1], state.hp[2]
	if a <= 0 or b <= 0 or (state.turns[1] >= Rules.CAP and state.turns[2] >= Rules.CAP) then
		state.done = true
		state.winner = if a == b then 0 elseif a > b then 1 else 2
		return
	end
	state.turn = 3 - state.turn
	state.wind = windFor(state.seed, state.count)
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	state.count += 1
	if action.pass then
		handOver(state)
		return { { kind = "pass", seat = seat } }
	end
	local flight = Physics.fly(state.heights, state.tanks, seat, action.angle, action.power, state.wind)
	local damage = Physics.damage(state.heights, state.tanks, flight)
	for side = 1, 2 do
		state.hp[side] = math.max(0, state.hp[side] - damage[side])
	end
	if flight.hit ~= "out" then
		Physics.crater(state.heights, flight.x, flight.y)
	end
	state.paths[seat] = flight.path
	state.aims[seat] = { action.angle, action.power }
	local event: Types.Event = {
		kind = "shot",
		seat = seat,
		n = state.count,
		angle = action.angle,
		power = action.power,
		wind = state.wind,
		path = flight.path,
		time = flight.time,
		x = flight.x,
		y = flight.y,
		hit = flight.hit,
		damage = damage,
		pause = flight.time + 1,
	}
	handOver(state)
	return { event }
end

function Rules.timeout(state: State, _seat: number): any
	return { shot = state.count + 1, pass = true }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local reason = if state.hp[1] <= 0 or state.hp[2] <= 0 then "knockout" else "limit"
	return { winner = state.winner, reason = reason, score = table.clone(state.hp) }
end

-- Everything on the field is in the open. The seed, and so the wind to come, is not.
function Rules.view(state: State, _seat: number): any
	return {
		heights = table.clone(state.heights),
		tanks = table.clone(state.tanks),
		score = table.clone(state.hp),
		turn = state.turn,
		left = { Rules.CAP - state.turns[1], Rules.CAP - state.turns[2] },
		count = state.count,
		wind = state.wind,
		paths = table.clone(state.paths),
		aims = table.clone(state.aims),
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
