--!strict
-- Word Hunt: the same 4x4 letters for both, as many words as you can in 80 seconds.
-- Action: { path = { 1..16, ... } }  3 to 8 touching cells, left to right, top to bottom.
-- Solo (practice): seat 1 alone for the same 80 seconds.
-- `claim` and `missed` are shared with Anagrams.
local Rounds = require("../../Rounds")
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
	solo: boolean,
}

local POINTS = { [3] = 100, [4] = 400, [5] = 800, [6] = 1400, [7] = 1800, [8] = 2200 }
local SHOWN_MISSED = 8

local Rules = { duration = 80 }

function Rules.points(word: string): number
	return POINTS[#word] or 0
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local board = Board.generate(Rng.new(seed))
	return {
		letters = board.letters,
		words = board.words,
		paths = board.paths,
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

-- Takes a word for `seat`: found, already theirs, or not a word.
function Rules.claim(
	found: { { string } },
	score: { number },
	seat: number,
	word: string,
	worth: number
): { Types.Event }
	local kind = if table.find(found[seat], word)
		then "already"
		elseif Dictionary.has(word) then "found"
		else "unknown"
	local points = 0
	if kind == "found" then
		points = worth
		table.insert(found[seat], word)
		score[seat] += points
	end
	return { { kind = kind, seat = seat, only = seat, word = word, points = points } }
end

function Rules.apply(state: State, seat: number, action: any, _now: number): { Types.Event }
	local word = Board.spell(state.letters, action.path)
	return Rules.claim(state.found, state.score, seat, word, Rules.points(word))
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

-- A typed or solved word is only shown to someone else when it is one of the
-- everyday words kept for that. The dictionary is far wider than what we print.
local showable: { [string]: boolean } = {}
for word in string.gmatch(require("../Anagrams/Common"), "%a+") do
	showable[word :: string] = true
end
for word in string.gmatch(require("../Anagrams/Bases"), "%a+") do
	showable[word :: string] = true
end
for _, word in require("../WordGuess/Answers") do
	showable[word] = true
end

function Rules.shown(words: { string }): { string }
	local out: { string } = {}
	for _, word in words do
		if showable[word] then
			table.insert(out, word)
		end
	end
	return out
end

-- The longest everyday words neither player saw.
function Rules.missed(words: { string }, found: { { string } }): { string }
	local rest: { string } = {}
	for _, word in Rules.shown(words) do
		if not table.find(found[1], word) and not table.find(found[2], word) then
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
		theirCount = if state.solo then nil else #state.found[other],
		done = state.done,
		theirs = if state.done and not state.solo then Rules.shown(state.found[other]) else nil,
		missed = if state.done then Rules.missed(state.words, state.found) else nil,
		solo = if state.solo then true else nil,
	}
end

return Rounds.wrap(Rules, { choices = { 1, 3 }, usual = 1 })
