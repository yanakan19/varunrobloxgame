--!strict
-- Name Them All: one category for both, as many of its members as you can type in
-- 60 seconds, a point each.
-- Action: { word = "new york" }, whatever was typed; it is judged here.
-- Solo (practice): seat 1 alone for the same minute.
local Rounds = require("../../Rounds")
local Check = require("../../Check")
local Types = require("../../Types")
local Categories = require("./Categories")

export type State = {
	category: number,
	found: { { string } }, -- per seat, the members' shown names, in the order named
	score: { number },
	done: boolean,
	solo: boolean,
}

local SHOWN_MISSED = 6
local LONGEST = 40

local Rules = { duration = 60 }

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	return {
		-- Rounds step the seed by a prime, so a match never repeats a category.
		category = seed % Categories.count + 1,
		found = { {}, {} },
		score = { 0, 0 },
		done = false,
		solo = options ~= nil and options.solo == true,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, seat: number, action: unknown, now: number): boolean
	if state.done or (state.solo and seat ~= 1) or now > Rules.duration or type(action) ~= "table" then
		return false
	end
	local word = (action :: any).word
	return Check.text(word, LONGEST) and string.match(word :: string, "^[%a '%.%-]*%a[%a '%.%-]*$") ~= nil
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local category = Categories.get(state.category)
	local member = Categories.find(category, action.word)
	if not member then
		return { { kind = "unknown", seat = seat, only = seat, word = action.word } }
	end
	local name = category.names[member]
	if table.find(state.found[seat], name) then
		return { { kind = "already", seat = seat, only = seat, word = name } }
	end
	table.insert(state.found[seat], name)
	state.score[seat] += 1
	return { { kind = "found", seat = seat, only = seat, word = name } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.done = true
	return {}
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.score[1], state.score[2]
	local winner = if state.solo then 1 elseif a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "points", score = { a, b } }
end

function Rules.best(state: State, seat: number): number?
	return if state.score[seat] > 0 then state.score[seat] else nil
end

-- A few that neither named, spread along the list.
local function missed(state: State): { string }
	local rest = {}
	for _, name in Categories.get(state.category).names do
		if not table.find(state.found[1], name) and not table.find(state.found[2], name) then
			table.insert(rest, name)
		end
	end
	local shown = math.min(SHOWN_MISSED, #rest)
	local out = {}
	for i = 1, shown do
		out[i] = rest[(i - 1) * #rest // shown + 1]
	end
	return out
end

-- Only the category's title goes out while the clock runs, never its list.
function Rules.view(state: State, seat: number): any
	local other = 3 - seat
	return {
		category = Categories.get(state.category).name,
		found = state.found[seat],
		score = state.score,
		theirCount = if state.solo then nil else #state.found[other],
		done = state.done,
		theirs = if state.done and not state.solo then state.found[other] else nil,
		missed = if state.done then missed(state) else nil,
		solo = if state.solo then true else nil,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3, 5 }, usual = 1 })
