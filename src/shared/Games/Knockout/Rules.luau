--!strict
-- Knockout. Each volley both aim all their pucks in secret, then everything
-- slides at once. After it the platform shrinks and anything left outside falls.
-- Action: { volley = n, moves = { {x, y}, {x, y}, {x, y}, {x, y} } }
-- A move is a direction times a power (length 0..1), one for each of your pucks.
-- Pucks 1-4 are seat 1's and 5-8 seat 2's. Nothing is random.
local Check = require("../../Check")
local Physics = require("./Physics")
local Rounds = require("../../Rounds")
local Types = require("../../Types")

export type Record = {
	number: number,
	from: { Physics.Puck }, -- where everything stood before
	moves: { Physics.Move }, -- all eight
	half: number, -- the platform it slid on
	next: number, -- and what it shrank to
}
export type State = {
	volley: number,
	half: number,
	pucks: { Physics.Puck },
	phase: "aim" | "show",
	phaseAt: number,
	showFor: number,
	picks: { [number]: any }, -- by seat, secret until both are in
	last: Record?,
	score: { number }, -- pucks left, as last shown
	done: boolean,
}

local Rules = {
	PUCKS = 4,
	DECIDE = 20,
	GRACE = 0.3,
	-- The platform's half width in each volley; the last stays.
	HALVES = { 50, 45, 40, 35, 31, 27, 24, 21 },
	VOLLEYS = 8,
	REVEAL = 0.8, -- the arrows are shown before anything moves
	SETTLE = 1.6, -- shrinking and a moment to take it in
}

local COLUMNS = { -27, -9, 9, 27 }
local ROW = 30

function Rules.halfFor(volley: number): number
	return Rules.HALVES[math.min(volley, #Rules.HALVES)]
end

-- Seat 2's start is seat 1's turned right round.
local function start(): { Physics.Puck }
	local pucks = {}
	for seat = 1, 2 do
		local turn = if seat == 1 then 1 else -1
		for i = 1, Rules.PUCKS do
			table.insert(pucks, { x = COLUMNS[i] * turn, y = -ROW * turn, out = false })
		end
	end
	return pucks
end

function Rules.new(_seed: number, _first: number, _options: Types.Options?): State
	return {
		volley = 1,
		half = Rules.halfFor(1),
		pucks = start(),
		phase = "aim",
		phaseAt = 0,
		showFor = 0,
		picks = {},
		score = { Rules.PUCKS, Rules.PUCKS },
		done = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.endsAt(state: State): number
	return state.phaseAt + Rules.DECIDE
end

function Rules.left(pucks: { Physics.Puck }, seat: number): number
	local n = 0
	for i = 1, Rules.PUCKS do
		if not pucks[(seat - 1) * Rules.PUCKS + i].out then
			n += 1
		end
	end
	return n
end

-- One volley on copies: slide, then shrink. Returns how it ends and how long the
-- sliding takes.
function Rules.resolve(
	pucks: { Physics.Puck },
	moves: { Physics.Move },
	half: number,
	nextHalf: number
): ({ Physics.Puck }, number)
	local sim = Physics.run(Physics.start(pucks, moves, half))
	local after = {}
	for i, body in sim.bodies do
		local out = not body.on
			or body.x > nextHalf
			or body.x < -nextHalf
			or body.y > nextHalf
			or body.y < -nextHalf
		after[i] = { x = body.x, y = body.y, out = out }
	end
	return after, sim.steps * Physics.STEP
end

-- The winner (0 = draw) once it is over, else nil.
local function decided(state: State): number?
	local a, b = Rules.left(state.pucks, 1), Rules.left(state.pucks, 2)
	if a > 0 and b > 0 and state.volley < Rules.VOLLEYS then
		return nil
	end
	return if a == b then 0 elseif a > b then 1 else 2
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or state.phase ~= "aim" or (seat ~= 1 and seat ~= 2) or type(action) ~= "table" then
		return false
	end
	local pick = action :: any
	if pick.volley ~= state.volley or state.picks[seat] or now > Rules.endsAt(state) + Rules.GRACE then
		return false
	end
	if type(pick.moves) ~= "table" then
		return false
	end
	for i = 1, Rules.PUCKS do
		local move = pick.moves[i]
		if type(move) ~= "table" or not Check.number(move.x, -1, 1) or not Check.number(move.y, -1, 1) then
			return false
		end
		if move.x * move.x + move.y * move.y > 1.001 then
			return false
		end
	end
	return true
end

local function play(state: State, now: number): Types.Event
	local from, moves = {}, {}
	for seat = 1, 2 do
		local pick = state.picks[seat]
		for i = 1, Rules.PUCKS do
			local at = (seat - 1) * Rules.PUCKS + i
			from[at] = table.clone(state.pucks[at])
			local move = pick and pick.moves[i]
			moves[at] = if move and not from[at].out then { x = move.x, y = move.y } else { x = 0, y = 0 }
		end
	end
	local nextHalf = Rules.halfFor(state.volley + 1)
	local after, seconds = Rules.resolve(from, moves, state.half, nextHalf)
	local record = { number = state.volley, from = from, moves = moves, half = state.half, next = nextHalf }
	state.pucks = after
	state.last = record
	state.phase = "show"
	state.phaseAt = now
	state.showFor = Rules.REVEAL + seconds + Rules.SETTLE
	return { kind = "volley", number = state.volley, record = record }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	-- Only the fields that count, so nothing else a client adds is ever passed on.
	local moves = {}
	for i = 1, Rules.PUCKS do
		moves[i] = { x = action.moves[i].x, y = action.moves[i].y }
	end
	state.picks[seat] = { moves = moves }
	-- One choice in says nothing to anybody: no event.
	if state.picks[1] and state.picks[2] then
		return { play(state, now) }
	end
	return {}
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.done then
		return {}
	end
	if state.phase == "aim" then
		if now <= Rules.endsAt(state) + Rules.GRACE then
			return {}
		end
		-- Out of time: pucks with nothing chosen stay where they are.
		return { play(state, now) }
	end
	if now - state.phaseAt < state.showFor then
		return {}
	end
	state.score = { Rules.left(state.pucks, 1), Rules.left(state.pucks, 2) }
	if decided(state) then
		state.done = true
		return { { kind = "done" } }
	end
	state.volley += 1
	state.half = Rules.halfFor(state.volley)
	state.phase = "aim"
	state.phaseAt = now
	state.picks = {}
	return { { kind = "next" } }
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local winner = decided(state) or 0
	local a, b = state.score[1], state.score[2]
	local reason = if a == 0 and b == 0
		then "all off"
		elseif a == 0 or b == 0 then "pushed off"
		elseif winner == 0 then "level pucks"
		else "most pucks"
	return { winner = winner, reason = reason, score = { a, b } }
end

-- A seat sees its own choice, and theirs only as part of a volley already gone.
function Rules.view(state: State, seat: number): any
	local mine = state.picks[seat]
	return {
		volley = state.volley,
		half = state.half,
		pucks = table.clone(state.pucks),
		phase = state.phase,
		endsAt = Rules.endsAt(state),
		mine = if state.phase == "aim" and mine then mine.moves else nil,
		last = state.last,
		score = table.clone(state.score),
		done = state.done,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
