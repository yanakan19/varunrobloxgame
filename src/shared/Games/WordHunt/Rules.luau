--!strict
-- Word Hunt: the same 4x4 letters for both, as many words as you can in 80 seconds.
-- Action: { path = { 1..16, ... } }  3 to 8 touching cells, left to right, top to bottom.
local Check = require("../../Check")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Dictionary = require("../../Words/Dictionary")
local Board = require("./Board")

export type State = {
	letters: string, -- 16, row by row
	words: { string }, -- every word on the board
	paths: { { number } }, -- one way to trace each
	found: { { string } }, -- per seat, in the order found
	score: { number },
	done: boolean,
}

local POINTS = { [3] = 100, [4] = 400, [5] = 800, [6] = 1400, [7] = 1800, [8] = 2200 }
local SHOWN_MISSED = 8

local Rules = { duration = 80 }

function Rules.points(word: string): number
	return POINTS[#word] or 0
end

function Rules.new(seed: number, _first: number): State
	local board = Board.generate(Rng.new(seed))
	return {
		letters = board.letters,
		words = board.words,
		paths = board.paths,
		found = { {}, {} },
		score = { 0, 0 },
		done = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

function Rules.validate(state: State, _seat: number, action: unknown, now: number): boolean
	if state.done or now > Rules.duration or type(action) ~= "table" then
		return false
	end
	local path = (action :: any).path
	if type(path) ~= "table" then
		return false
	end
	local length = #path
	if length < 3 or length > 8 then
		return false
	end
	local used: { [number]: boolean } = {}
	for i = 1, length do
		local cell = path[i]
		if not Check.int(cell, 1, 16) or used[cell] then
			return false
		end
		if i > 1 and not Board.touching(path[i - 1], cell) then
			return false
		end
		used[cell] = true
	end
	return true
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local word = Board.spell(state.letters, action.path)
	local kind = if table.find(state.found[seat], word)
		then "already"
		elseif Dictionary.has(word) then "found"
		else "unknown"
	local points = 0
	if kind == "found" then
		points = Rules.points(word)
		table.insert(state.found[seat], word)
		state.score[seat] += points
	end
	return { { kind = kind, seat = seat, only = seat, word = word, points = points } }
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
	return { winner = if a == b then 0 elseif a > b then 1 else 2, reason = "points", score = { a, b } }
end

-- The longest words neither player saw.
local function missed(state: State): { string }
	local rest: { string } = {}
	for _, word in state.words do
		if not table.find(state.found[1], word) and not table.find(state.found[2], word) then
			table.insert(rest, word)
		end
	end
	table.sort(rest, function(a: string, b: string)
		return if #a == #b then a < b else #a > #b
	end)
	return table.move(rest, 1, SHOWN_MISSED, 1, {})
end

function Rules.view(state: State, seat: number): any
	local other = 3 - seat
	return {
		letters = state.letters,
		found = state.found[seat],
		score = state.score,
		theirCount = #state.found[other],
		done = state.done,
		theirs = if state.done then state.found[other] else nil,
		missed = if state.done then missed(state) else nil,
	}
end

return Rules
