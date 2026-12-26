--!strict
-- Penalty Shootout. Both choose at once from five spots on the goal: the shooter
-- where to kick, the keeper where to dive. The same spot is a save, any other a
-- goal. A choice not locked in time is made at random.
-- Action: { kick = n, spot = 1..5 }  top left, top right, bottom left, bottom
-- right, centre, as both players see the goal.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")

export type Outcome = "goal" | "save"
export type Kick = {
	shooter: number,
	spot: number, -- where the ball went
	dive: number, -- where the keeper went
	outcome: Outcome,
}

export type State = {
	seed: number, -- picks the spot for someone out of time; never sent
	shots: number, -- each, before sudden death
	cap: number, -- each, at most
	first: number,
	kick: number,
	shooter: number,
	phase: "aim" | "show",
	phaseAt: number,
	picks: { [number]: number }, -- by seat, secret until both are in
	history: { Kick },
	goals: { number },
	taken: { number },
	done: boolean,
}

local Rules = {
	DECIDE = 10,
	GRACE = 0.3,
	SHOW = 2.6,
	SUDDEN = 10, -- pairs of sudden death before it is called a draw
	SPOTS = 5,
}

function Rules.new(seed: number, first: number, options: Types.Options?): State
	local wanted = options and (options :: any).rounds
	local shots = if wanted == 3 or wanted == 10 then wanted :: number else 5
	return {
		seed = seed,
		shots = shots,
		cap = shots + Rules.SUDDEN,
		first = first,
		kick = 1,
		shooter = first,
		phase = "aim",
		phaseAt = 0,
		picks = {},
		history = {},
		goals = { 0, 0 },
		taken = { 0, 0 },
		done = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.endsAt(state: State): number
	return state.phaseAt + Rules.DECIDE
end

-- The winner (0 = draw) once nothing left to take can change it, else nil.
function Rules.decided(state: State): number?
	local a, b = state.goals[1], state.goals[2]
	local ta, tb = state.taken[1], state.taken[2]
	local shots = state.shots
	if ta <= shots and tb <= shots then
		if a > b + (shots - tb) then
			return 1
		elseif b > a + (shots - ta) then
			return 2
		end
	end
	if ta == tb and ta >= shots then
		if a ~= b then
			return if a > b then 1 else 2
		elseif ta >= state.cap then
			return 0
		end
	end
	return nil
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or state.phase ~= "aim" or (seat ~= 1 and seat ~= 2) or type(action) ~= "table" then
		return false
	end
	local pick = action :: any
	if pick.kick ~= state.kick or state.picks[seat] or now > Rules.endsAt(state) + Rules.GRACE then
		return false
	end
	return Check.int(pick.spot, 1, Rules.SPOTS)
end

local function play(state: State, now: number): Types.Event
	local shooter = state.shooter
	local spot, dive = state.picks[shooter], state.picks[3 - shooter]
	local kick: Kick = {
		shooter = shooter,
		spot = spot,
		dive = dive,
		outcome = if spot == dive then "save" else "goal",
	}
	table.insert(state.history, kick)
	state.taken[shooter] += 1
	if kick.outcome == "goal" then
		state.goals[shooter] += 1
	end
	state.phase = "show"
	state.phaseAt = now
	return { kind = "kick", number = state.kick, record = kick }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	-- Only the spot is kept, so nothing else a client adds is ever passed on.
	state.picks[seat] = action.spot
	-- One choice in says nothing to anybody: no event.
	if state.picks[1] and state.picks[2] then
		return { play(state, now) }
	end
	return {}
end

-- Out of time: a spot at random.
function Rules.timeout(state: State, seat: number): any
	local rng = Rng.new((state.seed * 31 + state.kick * 104729 + seat * 7919) % 2 ^ 31)
	for _ = 1, 3 do
		rng:float()
	end
	return { kick = state.kick, spot = rng:int(1, Rules.SPOTS) }
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.done then
		return {}
	end
	if state.phase == "aim" then
		if now <= Rules.endsAt(state) + Rules.GRACE then
			return {}
		end
		for seat = 1, 2 do
			state.picks[seat] = state.picks[seat] or Rules.timeout(state, seat).spot
		end
		return { play(state, now) }
	end
	if now - state.phaseAt < Rules.SHOW then
		return {}
	end
	if Rules.decided(state) then
		state.done = true
		return { { kind = "done" } }
	end
	state.kick += 1
	state.shooter = 3 - state.shooter
	state.phase = "aim"
	state.phaseAt = now
	state.picks = {}
	return { { kind = "next" } }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local winner = Rules.decided(state) or 0
	local reason = if winner == 0
		then "all square"
		elseif math.max(state.taken[1], state.taken[2]) > state.shots then "sudden death"
		else "penalties"
	return { winner = winner, reason = reason, score = table.clone(state.goals) }
end

-- A seat sees its own choice, and theirs only as part of a kick already taken.
function Rules.view(state: State, seat: number): any
	return {
		kick = state.kick,
		shooter = state.shooter,
		phase = state.phase,
		endsAt = Rules.endsAt(state),
		shots = state.shots,
		cap = state.cap,
		mine = if state.phase == "aim" then state.picks[seat] else nil,
		history = table.clone(state.history),
		score = table.clone(state.goals),
		taken = table.clone(state.taken),
		done = state.done,
	}
end

return Rules
