--!strict
-- Air Hockey in real time. The server owns the puck and the score.
--
-- A player's points arrive late, so the server only treats the puck as settled
-- WINDOW behind now. A point is placed at the moment it was made (at most WINDOW
-- ago) and everything after it is worked out again, so what a player saw their
-- mallet do is what happens, at the price of a goal counting that much later.
local Check = require("../../Check")
local Types = require("../../Types")
local Physics = require("./Physics")

local Rules = {}

Rules.duration = 120
Rules.WINDOW = 0.4

export type State = {
	base: Physics.Puck, -- settled: nothing still to arrive can change it
	keys: { { Physics.Key } },
	told: { number }, -- the score last announced
	over: boolean, -- the clock ran out
}

function Rules.new(_seed: number, first: number, _options: Types.Options?): State
	return {
		base = Physics.new(first),
		keys = { { Physics.home(1) }, { Physics.home(2) } },
		told = { 0, 0 },
		over = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

local function winner(score: { number }): number
	return if score[1] == score[2] then 0 elseif score[1] > score[2] then 1 else 2
end

local function full(state: State): boolean
	return math.max(state.base.score[1], state.base.score[2]) >= Physics.TARGET
end

-- Moves the settled puck up to `t`, and says so if a goal has now counted.
local function settle(state: State, t: number): { Types.Event }
	local events: { Types.Event } = {}
	local base = state.base
	local target = math.floor(t * Physics.HZ)
	while base.n < target and not full(state) do
		Physics.step(base, state.keys)
	end
	for seat = 1, 2 do
		if base.score[seat] > state.told[seat] then
			state.told[seat] = base.score[seat]
			local event: Types.Event = { kind = "goal", seat = seat }
			table.insert(events, event)
		end
		Physics.prune(state.keys[seat], base.n / Physics.HZ)
	end
	return events
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.over or full(state) or (seat ~= 1 and seat ~= 2) or now < 0 then
		return false
	end
	if type(action) ~= "table" then
		return false
	end
	local a = action :: any
	return Check.number(a.x, -1, 2)
		and Check.number(a.y, -1, 3)
		and (a.t == nil or Check.number(a.t, -10, 100000))
end

-- action = { x, y, t }: the mallet was at (x, y) at match time t.
function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local events = settle(state, now - Rules.WINDOW)
	local keys = state.keys[seat]
	local last = keys[#keys]
	local t = math.max(now - Rules.WINDOW, math.min(now, action.t or now))
	t = math.max(t, last.t + 0.001)
	local x, y = Physics.clamp(seat, action.x, action.y)
	-- No faster than a mallet can go, whatever was sent.
	local reach = Physics.MALLET_SPEED * math.min(t - last.t, 1) + 0.02
	local dx, dy = x - last.x, y - last.y
	local far = math.sqrt(dx * dx + dy * dy)
	if far > reach then
		x, y = last.x + dx * reach / far, last.y + dy * reach / far
	end
	table.insert(keys, { t = t, x = x, y = y })
	-- A flood of points cannot grow the state.
	while #keys > 24 do
		table.remove(keys, 1)
	end
	return events
end

function Rules.tick(state: State, now: number): { Types.Event }
	if state.over then
		return {}
	end
	return settle(state, math.min(now - Rules.WINDOW, Rules.duration))
end

function Rules.finish(state: State, _now: number): { Types.Event }
	local events = settle(state, Rules.duration)
	-- A puck already over the line counts.
	local base = state.base
	if base.goalAt >= 0 and base.n - base.goalAt < Physics.COUNT then
		base.score[base.goalBy] += 1
		state.told[base.goalBy] += 1
		local event: Types.Event = { kind = "goal", seat = base.goalBy }
		table.insert(events, event)
		base.goalAt = -1
	end
	state.over = true
	return events
end

function Rules.result(state: State): Types.Result?
	local score = state.base.score
	if not state.over and not full(state) then
		return nil
	end
	return {
		winner = winner(score),
		reason = if full(state) then "goals" else "time",
		score = table.clone(score),
	}
end

-- Nothing is hidden: both see the whole table.
function Rules.view(state: State, _seat: number): any
	local keys = {}
	for seat = 1, 2 do
		local list = table.create(#state.keys[seat])
		for i, key in state.keys[seat] do
			list[i] = { t = key.t, x = key.x, y = key.y }
		end
		keys[seat] = list
	end
	return {
		score = table.clone(state.base.score),
		base = Physics.copy(state.base),
		keys = keys,
		done = state.over or full(state),
	}
end

return Rules
