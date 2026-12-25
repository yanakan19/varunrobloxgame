--!strict
-- Word Guess: both players hunt the same five-letter word, six guesses each.
-- Action: { word = "crane" }, either case.
-- A row of colours is five digits: 2 right spot, 1 wrong spot, 0 not in the word.
--
-- Winner: solving beats not solving, then fewer guesses, then the earlier solve.
-- The match ends as soon as that can no longer change.
local Dictionary = require("../../Words/Dictionary")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Answers = require("./Answers")

export type State = {
	answer: string,
	words: { { string } }, -- guesses, per seat
	rows: { { string } }, -- their colours
	solved: { number }, -- match time of the solving guess, or -1
	done: boolean,
}

local GUESSES = 6
local LENGTH = 5

local Rules = { duration = 180 }

function Rules.new(seed: number, _first: number): State
	return {
		answer = Rng.new(seed):pick(Answers),
		words = { {}, {} },
		rows = { {}, {} },
		solved = { -1, -1 },
		done = false,
	}
end

function Rules.turn(_state: State): number
	return 0
end

-- Right spots are claimed first, so a repeated letter is only marked as often as
-- the answer has it.
function Rules.score(answer: string, word: string): string
	local row = { "0", "0", "0", "0", "0" }
	local spare: { [string]: number } = {}
	for i = 1, LENGTH do
		local letter = string.sub(answer, i, i)
		if string.sub(word, i, i) == letter then
			row[i] = "2"
		else
			spare[letter] = (spare[letter] or 0) + 1
		end
	end
	for i = 1, LENGTH do
		local letter = string.sub(word, i, i)
		if row[i] == "0" and (spare[letter] or 0) > 0 then
			row[i] = "1"
			spare[letter] -= 1
		end
	end
	return table.concat(row)
end

local function finished(state: State, seat: number): boolean
	return state.solved[seat] >= 0 or #state.words[seat] >= GUESSES
end

-- Can the result still change?
local function open(state: State): boolean
	for seat = 1, 2 do
		local other = 3 - seat
		if state.solved[seat] >= 0 then
			-- A later solve only wins with strictly fewer guesses.
			return not finished(state, other) and #state.words[other] + 1 < #state.words[seat]
		end
	end
	return not (finished(state, 1) and finished(state, 2))
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if state.done or finished(state, seat) or type(action) ~= "table" then
		return false
	end
	local word = (action :: any).word
	return type(word) == "string" and #word == LENGTH and string.find(word, "^[A-Za-z]+$") ~= nil
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local word = string.lower(action.word)
	if not Dictionary.has(word) then
		return { { kind = "unknown", seat = seat, only = seat, word = word } }
	end
	local row = Rules.score(state.answer, word)
	table.insert(state.words[seat], word)
	table.insert(state.rows[seat], row)
	if word == state.answer then
		state.solved[seat] = now
	end
	state.done = not open(state)
	local n = #state.rows[seat]
	return {
		{ kind = "guess", seat = seat, only = seat, n = n, word = word, row = row },
		{ kind = "guess", seat = seat, only = 3 - seat, n = n, row = row },
	}
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.done = true
	return {}
end

function Rules.result(state: State): Types.Result?
	if not state.done then
		return nil
	end
	local a, b = state.solved[1], state.solved[2]
	if a < 0 and b < 0 then
		return { winner = 0, reason = "nobody solved it" }
	elseif a < 0 or b < 0 then
		return { winner = if a < 0 then 2 else 1, reason = "solved it" }
	end
	local used1, used2 = #state.rows[1], #state.rows[2]
	if used1 ~= used2 then
		return { winner = if used1 < used2 then 1 else 2, reason = "fewer guesses" }
	elseif a ~= b then
		return { winner = if a < b then 1 else 2, reason = "faster" }
	end
	return { winner = 0, reason = "dead heat" }
end

function Rules.view(state: State, seat: number): any
	local other = 3 - seat
	return {
		words = state.words[seat],
		rows = state.rows[seat],
		theirs = state.rows[other],
		solved = state.solved[seat] >= 0,
		theySolved = state.solved[other] >= 0,
		done = state.done,
		answer = if state.done then state.answer else nil,
	}
end

return Rules
