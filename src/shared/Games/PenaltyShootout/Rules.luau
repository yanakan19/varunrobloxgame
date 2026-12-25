--!strict
-- Penalty Shootout. Both choose at once: the shooter a spot and a power, the
-- keeper a spot and how early to go. Nothing is random: the same two choices
-- always give the same kick.
-- Action: { kick = n, x = -1..1, y = 0..1, power = 0..1 }   the shooter
--         { kick = n, x = -1..1, y = 0..1, early = 0..1 }   the keeper
-- x is across the goal (posts at -1 and 1), y is height (bar at 1).
local Check = require("../../Check")
local Types = require("../../Types")

export type Shot = { x: number, y: number, power: number }
export type Dive = { x: number, y: number, early: number }
export type Outcome = "goal" | "save" | "miss"
export type Kick = {
	shooter: number,
	shot: Shot,
	dive: Dive,
	bx: number, -- where the ball went
	by: number,
	kx: number, -- where the gloves ended up
	ky: number,
	outcome: Outcome,
}

export type State = {
	shots: number, -- each, before sudden death
	cap: number, -- each, at most
	first: number,
	kick: number,
	shooter: number,
	phase: "aim" | "show",
	phaseAt: number,
	picks: { [number]: any }, -- by seat, secret until both are in
	history: { Kick },
	goals: { number },
	taken: { number },
	done: boolean,
}

local Rules = {
	DECIDE = 10,
	GRACE = 0.3,
	SHOW = 2.6,
	CAP = 10,
	HALF = 3.66, -- half the goal's width and its height, in metres
	HEIGHT = 2.44,
	CALM = 0.6, -- power above this carries the ball past the spot
	HOME = { x = 0, y = 0.35 }, -- where the keeper stands
}

local function clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

-- Where a shot really goes: too hard, and it flies wider and higher than aimed.
function Rules.landing(x: number, y: number, power: number): (number, number)
	local over = clamp((power - Rules.CALM) / (1 - Rules.CALM), 0, 1)
	return x * (1 + 0.22 * over), y * (1 + 0.28 * over)
end

function Rules.missed(bx: number, by: number): boolean
	return math.abs(bx) > 1 or by > 1
end

-- Where the gloves can get to on their way to a spot: going later, not as far.
function Rules.stretch(x: number, y: number, early: number): (number, number)
	local dx = (x - Rules.HOME.x) * Rules.HALF
	local dy = (y - Rules.HOME.y) * Rules.HEIGHT
	local length = math.sqrt(dx * dx + dy * dy)
	local travel = 1.1 + 2.8 * early
	local part = if length > travel then travel / length else 1
	return Rules.HOME.x + dx * part / Rules.HALF, Rules.HOME.y + dy * part / Rules.HEIGHT
end

-- The catch radius in metres: smaller at full stretch.
function Rules.reach(x: number, y: number): number
	local dx = (x - Rules.HOME.x) * Rules.HALF
	local dy = (y - Rules.HOME.y) * Rules.HEIGHT
	return 1.15 - 0.4 * math.min(1, math.sqrt(dx * dx + dy * dy) / 3.8)
end

-- How far a keeper who waits can still move towards the ball, in metres.
function Rules.reading(early: number, power: number): number
	return 1.8 * (1 - early) * (1 - power)
end

function Rules.resolve(shooter: number, shot: Shot, dive: Dive): Kick
	local bx, by = Rules.landing(shot.x, shot.y, shot.power)
	local kx, ky = Rules.stretch(dive.x, dive.y, dive.early)
	local reach = Rules.reach(kx, ky)
	local dx, dy = (bx - kx) * Rules.HALF, (by - ky) * Rules.HEIGHT
	local apart = math.sqrt(dx * dx + dy * dy)
	local shift = math.min(apart, Rules.reading(dive.early, shot.power))
	if apart > 0 then
		kx += dx / apart * shift / Rules.HALF
		ky += dy / apart * shift / Rules.HEIGHT
		apart -= shift
	end
	local outcome: Outcome = if Rules.missed(bx, by) then "miss" elseif apart <= reach then "save" else "goal"
	return {
		shooter = shooter,
		shot = shot,
		dive = dive,
		bx = bx,
		by = by,
		kx = kx,
		ky = ky,
		outcome = outcome,
	}
end

function Rules.new(_seed: number, first: number, options: Types.Options?): State
	local wanted = options and (options :: any).rounds
	local shots = if wanted == 3 or wanted == 10 then wanted :: number else 5
	return {
		shots = shots,
		cap = Rules.CAP,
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
	if not Check.number(pick.x, -1, 1) or not Check.number(pick.y, 0, 1) then
		return false
	end
	return Check.number(if seat == state.shooter then pick.power else pick.early, 0, 1)
end

local function play(state: State, now: number): Types.Event
	local shooter = state.shooter
	local keeper = 3 - shooter
	local kick = Rules.resolve(shooter, state.picks[shooter], state.picks[keeper])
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
	-- Only the fields that count, so nothing else a client adds is ever passed on.
	state.picks[seat] = if seat == state.shooter
		then { x = action.x, y = action.y, power = action.power }
		else { x = action.x, y = action.y, early = action.early }
	-- One choice in says nothing to anybody: no event.
	if state.picks[1] and state.picks[2] then
		return { play(state, now) }
	end
	return {}
end

-- Out of time: a soft shot to the middle, or staying put.
function Rules.timeout(state: State, seat: number): any
	return if seat == state.shooter
		then { kick = state.kick, x = 0, y = 0.2, power = 0.2 }
		else { kick = state.kick, x = Rules.HOME.x, y = Rules.HOME.y, early = 0 }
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
			state.picks[seat] = state.picks[seat] or Rules.timeout(state, seat)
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
