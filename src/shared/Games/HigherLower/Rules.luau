--!strict
-- Higher or Lower: one thing with its number, the next without, both say which way
-- it goes at once. The hidden one is then the one to beat. Ten questions (or five,
-- or fifteen), in short runs from one category each, so units never mix.
-- Action: { round = current round, choice = 1 (higher) or 2 (lower) }
-- Solo (practice): seat 1 alone, so its answer is what ends a round.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Flags = require("../Flags/Rules")
local Items = require("./Items")

export type Round = {
	category: number,
	from: Items.Item, -- shown with its number
	to: Items.Item, -- shown without
	answer: number,
}
export type State = {
	rounds: { Round },
	round: number,
	phase: "ask" | "reveal",
	phaseAt: number,
	picks: { number }, -- 0 = not yet
	pickedAt: { number },
	gains: { number },
	score: { number },
	marks: { { boolean } },
	done: boolean,
	solo: boolean,
}

-- The turn order, result, best and the common view are Flags'.
local Rules = table.clone(Flags) :: any

Rules.ASK = 10
Rules.GRACE = 0.3 -- for the trip from the screen to the server
Rules.REVEAL = 2
Rules.FAIR = 1.15 -- no two in a question are closer than this, as a ratio
Rules.YEARS = 10 -- nor closer than this in years
Rules.NOW = 2026

-- How far apart the two should be, easiest first.
local GAPS = { { 2, 8 }, { 1.45, 2.4 }, { 1.15, 1.6 } }

-- What a gap is measured on. A year means its age: 1900 and 2000 are far apart,
-- though the numbers differ by five percent.
function Rules.size(category: Items.Category, value: number): number
	return if category.unit == "year" then Rules.NOW - value else value
end

function Rules.ratio(category: Items.Category, a: number, b: number): number
	local x, y = Rules.size(category, a), Rules.size(category, b)
	return math.max(x, y) / math.min(x, y)
end

local function fair(category: Items.Category, a: number, b: number): boolean
	return Rules.ratio(category, a, b) >= Rules.FAIR
		and (category.unit ~= "year" or math.abs(a - b) >= Rules.YEARS)
end

local function grouped(n: number): string
	local text = tostring(n)
	local count = 1
	while count > 0 do
		text, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
	end
	return text
end

function Rules.text(category: Items.Category, value: number): string
	local unit = category.unit
	if unit == "year" then
		return if value < 0 then `{-value} BC` else tostring(value)
	elseif unit == "million" then
		return `{grouped(value)} million`
	elseif unit == "area" then
		return `{grouped(value * 1000)} km²`
	end
	return `{grouped(value)} {unit}`
end

-- The next in a run: up or down on a coin's toss, about `gap` away from `from`.
local function follow(
	category: Items.Category,
	from: Items.Item,
	used: { [string]: boolean },
	gap: { number },
	rng: any
): Items.Item
	local up = rng:chance(0.5)
	local near: { Items.Item }, way: { Items.Item }, any: { Items.Item } = {}, {}, {}
	for _, item in category.items do
		if not used[item.name] and fair(category, from.value, item.value) then
			table.insert(any, item)
			local ratio = Rules.ratio(category, from.value, item.value)
			if ratio >= gap[1] and ratio <= gap[2] then
				table.insert(near, item)
				if (item.value > from.value) == up then
					table.insert(way, item)
				end
			end
		end
	end
	local pool = if #way > 0 then way elseif #near > 0 then near else any
	return pool[rng:int(1, #pool)]
end

function Rules.new(seed: number, first: number, options: Types.Options?): State
	-- Flags sets up the match and its length; only the questions are our own.
	local state = Flags.new(seed, first, options) :: any
	local total = #state.rounds
	local rng = Rng.new(seed)
	local runs = if total == 5 then { 3, 2 } elseif total == 15 then { 5, 5, 5 } else { 4, 3, 3 }
	local split = if total == 5 then { 2, 2, 1 } elseif total == 15 then { 6, 5, 4 } else { 4, 3, 3 }
	local order: { number } = {}
	for i = 1, #Items do
		order[i] = i
	end
	rng:shuffle(order)

	local rounds: { Round } = {}
	local tier, inTier = 1, 0
	for run, length in runs do
		local category = Items[order[run]]
		local from = category.items[rng:int(1, #category.items)]
		local used = { [from.name] = true }
		for _ = 1, length do
			if inTier == split[tier] then
				tier, inTier = tier + 1, 0
			end
			inTier += 1
			local to = follow(category, from, used, GAPS[tier], rng)
			used[to.name] = true
			table.insert(rounds, {
				category = order[run],
				from = from,
				to = to,
				answer = if to.value > from.value then 1 else 2,
			})
			from = to
		end
	end
	state.rounds = rounds
	return state
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or state.phase ~= "ask" or type(action) ~= "table" then
		return false
	end
	local round, choice = (action :: any).round, (action :: any).choice
	return round == state.round
		and Check.int(choice, 1, 2)
		and state.picks[seat] == 0
		and now - state.phaseAt <= Rules.ASK + Rules.GRACE
end

-- 100 for right, plus up to 50 for speed.
function Rules.points(seconds: number): number
	local slow = math.clamp((seconds - Rules.GRACE) / (Rules.ASK - Rules.GRACE), 0, 1)
	return 100 + math.floor(50 * (1 - slow) + 0.5)
end

-- Scores only move here, so a score can never give away a pick early.
local function reveal(state: State, now: number): Types.Event
	local round = state.rounds[state.round]
	for seat = 1, 2 do
		local right = state.picks[seat] == round.answer
		state.gains[seat] = if right then Rules.points(state.pickedAt[seat] - state.phaseAt) else 0
		state.score[seat] += state.gains[seat]
		state.marks[seat][state.round] = right
	end
	state.phase = "reveal"
	state.phaseAt = now
	return { kind = "reveal" }
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	state.picks[seat] = action.choice
	state.pickedAt[seat] = now
	local events: { Types.Event } = { { kind = "pick", seat = seat } }
	if state.solo or state.picks[3 - seat] ~= 0 then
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
	if state.round >= #state.rounds then
		state.done = true
		return { { kind = "done" } }
	end
	state.round += 1
	state.phase = "ask"
	state.phaseAt = now
	state.picks = { 0, 0 }
	state.gains = { 0, 0 }
	return { { kind = "round" } }
end

-- The hidden number is not in here until the reveal.
function Rules.view(state: State, seat: number): any
	local round = state.rounds[state.round]
	local category = Items[round.category]
	local view = Flags.board(state :: any, seat)
	view.title = category.title
	view.caption = category.caption
	view.from = { name = round.from.name, text = Rules.text(category, round.from.value) }
	view.to = { name = round.to.name }
	if view.reveal then
		view.reveal.text = Rules.text(category, round.to.value)
	end
	return view
end

return Rules
