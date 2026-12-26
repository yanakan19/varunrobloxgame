--!strict
-- Backwords: Word Guess backwards. The answer is on show, with four rows of
-- colours under it, and each row (top first) wants a real word that would get
-- those colours. Actions: { word = "crane" }, and in practice { hint = true }.
--
-- A real word with other colours costs a life; a non-word costs nothing.
-- First to fill every row wins. If both run out of lives or the time does, more
-- rows wins. Practice keeps the seconds taken to fill them all without a hint.
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Dictionary = require("../../Words/Dictionary")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Answers = require("../WordGuess/Answers")
local WordGuess = require("../WordGuess/Rules")

export type State = {
	answer: string,
	patterns: { string }, -- colours as Word Guess writes them
	starts: { string }, -- the word each row was made from; only a hint reads it
	words: { { string } }, -- rows filled, per seat
	lives: { number },
	hint: number, -- the row last hinted, or 0
	solvedBy: number,
	solvedAt: number,
	over: boolean, -- time ran out
	solo: boolean,
	limit: number?,
	untimed: any,
}

local LIVES = 6
local ROWS = 4

-- Top to bottom: a row's tier is how many everyday words would give its colours.
local TIERS = { 1, 2, 2, 3 } -- easy, medium, medium, hard
local LEAST = { 31, 9, 3 }
local MOST = { math.huge, 30, 8 }

local Rules = { duration = 180, LIVES = LIVES, ROWS = ROWS, TIERS = TIERS }

Rules.score = WordGuess.score

-- Four different rows, each made from a family-friendly word, so each can be done.
local function make(answer: string, rng: Rng.Rng): ({ string }, { string })
	local found: { [string]: { string } } = {}
	local order: { string } = {} -- the same on every device, unlike the keys above
	for _, word in Answers do
		if word ~= answer then
			local row = Rules.score(answer, word)
			if not found[row] then
				found[row] = {}
				table.insert(order, row)
			end
			table.insert(found[row], word)
		end
	end
	local patterns, starts = {}, {}
	for i, tier in TIERS do
		local pool: { string } = {}
		for _, row in order do
			local count = #found[row]
			if count >= LEAST[tier] and count <= MOST[tier] and not table.find(patterns, row) then
				table.insert(pool, row)
			end
		end
		local row = rng:pick(pool) :: string
		patterns[i] = row
		starts[i] = rng:pick(found[row]) :: string
	end
	return patterns, starts
end

function Rules.new(seed: number, _first: number, options: Types.Options?): State
	local rng = Rng.new(seed)
	local answer = rng:pick(Answers)
	local patterns, starts = make(answer, rng)
	return {
		answer = answer,
		patterns = patterns,
		starts = starts,
		words = { {}, {} },
		lives = { LIVES, LIVES },
		hint = 0,
		solvedBy = 0,
		solvedAt = 0,
		over = false,
		solo = options ~= nil and options.solo == true,
	}
end

function Rules.turn(_state: State): number
	return 0
end

local function ended(state: State): boolean
	local out1, out2 = state.lives[1] <= 0, state.lives[2] <= 0
	return state.solvedBy ~= 0 or state.over or (out1 and (state.solo or out2))
end

function Rules.validate(state: State, seat: number, action: unknown, _now: number): boolean
	if ended(state) or (state.solo and seat ~= 1) or state.lives[seat] <= 0 or type(action) ~= "table" then
		return false
	end
	local sent = action :: any
	if sent.hint ~= nil then
		return state.solo and sent.hint == true and state.hint ~= #state.words[seat] + 1
	end
	local word = sent.word
	return type(word) == "string" and #word == 5 and string.find(word, "^[A-Za-z]+$") ~= nil
end

function Rules.apply(state: State, seat: number, action: any, now: number): { Types.Event }
	local mine = state.words[seat]
	local at = #mine + 1
	if action.hint then
		state.hint = at
		local letters = string.sub(state.starts[at], 1, 2)
		return { { kind = "hint", seat = seat, only = seat, letters = letters } }
	end
	local word = string.lower(action.word)
	if not Dictionary.has(word) then
		return { { kind = "unknown", seat = seat, only = seat, word = word } }
	end
	local row = Rules.score(state.answer, word)
	if row ~= state.patterns[at] then
		state.lives[seat] -= 1
		return {
			{ kind = "miss", seat = seat, only = seat, word = word, row = row },
			{ kind = "life", seat = seat, left = state.lives[seat] },
		}
	end
	table.insert(mine, word)
	if at == ROWS then
		state.solvedBy, state.solvedAt = seat, now
	end
	local own: Types.Event = { kind = "fill", seat = seat, only = seat, n = at, word = word }
	if state.solo then
		return { own }
	end
	return { own, { kind = "progress", seat = seat, only = 3 - seat, n = at } }
end

function Rules.finish(state: State, _now: number): { Types.Event }
	state.over = true
	return { { kind = "time" } }
end

function Rules.result(state: State): Types.Result?
	if not ended(state) then
		return nil
	end
	local a, b = #state.words[1], #state.words[2]
	if state.solo then
		local why = if state.solvedBy == 1 then "solved" elseif state.lives[1] <= 0 then "lives" else "time"
		return { winner = 1, reason = why, score = { a, 0 } }
	end
	if state.solvedBy ~= 0 then
		return { winner = state.solvedBy, reason = "filled", score = { a, b } }
	end
	local winner = if a == b then 0 elseif a > b then 1 else 2
	return { winner = winner, reason = "rows", score = { a, b } }
end

-- Seconds taken to fill every row, without help.
function Rules.best(state: State, seat: number): number?
	if state.solvedBy ~= seat or state.hint ~= 0 then
		return nil
	end
	return math.max(1, math.floor(state.solvedAt + 0.5))
end

-- The answer and the colours are the puzzle. Of the other player only how many
-- rows they have filled and their lives, never a word.
function Rules.view(state: State, seat: number): any
	local other = 3 - seat
	local mine = state.words[seat]
	return {
		target = state.answer,
		patterns = table.clone(state.patterns),
		mine = table.clone(mine),
		lives = state.lives[seat],
		start = if state.hint == #mine + 1 then string.sub(state.starts[state.hint], 1, 2) else nil,
		theirRows = if state.solo then nil else #state.words[other],
		theirLives = if state.solo then nil else state.lives[other],
		done = ended(state),
		solo = if state.solo then true else nil,
		score = { #state.words[1], #state.words[2] },
	}
end

local untimed = Untimed.wrap(Rules, {
	over = function(state: State, seat: number)
		return state.lives[seat] <= 0
	end,
	-- A row filled or a life spent; a word that is not one is neither.
	progress = function(_state, _seat, _action, events)
		return events[1].kind == "fill" or events[1].kind == "miss"
	end,
	ahead = function(state: State, seat: number)
		return #state.words[seat] > #state.words[3 - seat]
	end,
})

return Rounds.wrap(untimed, { choices = { 1, 3 }, usual = 1, low = true })
