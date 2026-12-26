--!strict
-- Plays from its own coloured rows only; it never reads the answer.
-- easy: keeps the green letters, and not always even those. medium: any word that
-- fits every clue. hard: picks the guess that splits what is left the best.
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Answers = require("./Answers")
local Rules = require("./Rules")

local Cpu = {}

local OPENERS = { "crane", "slate", "trace", "crate", "stare" }
local PROBES = 60

local DELAY: { [string]: { number } } = {
	easy = { 9, 14 },
	medium = { 8, 13 },
	hard = { 6, 11 },
}

local function fits(word: string, words: { string }, rows: { string }): boolean
	for i, guess in words do
		if Rules.score(word, guess) ~= rows[i] then
			return false
		end
	end
	return true
end

local function keepsGreens(word: string, words: { string }, rows: { string }): boolean
	for i, guess in words do
		for at = 1, 5 do
			if
				string.sub(rows[i], at, at) == "2"
				and string.sub(word, at, at) ~= string.sub(guess, at, at)
			then
				return false
			end
		end
	end
	return true
end

local function filter(list: { string }, keep: (string) -> boolean): { string }
	local out = {}
	for _, word in list do
		if keep(word) then
			table.insert(out, word)
		end
	end
	return out
end

-- The sum of squared group sizes: lower means the guess narrows things down more.
local function spread(guess: string, candidates: { string }): number
	local groups: { [string]: number } = {}
	for _, answer in candidates do
		local row = Rules.score(answer, guess)
		groups[row] = (groups[row] or 0) + 1
	end
	local total = 0
	for row, size in groups do
		total += if row == "22222" then 0 else size * size
	end
	return total
end

local function choose(words: { string }, rows: { string }, level: Types.Level, rng: Rng.Rng): string
	local function unused(word: string): boolean
		return table.find(words, word) == nil
	end
	if level == "easy" then
		local careless = rng:chance(0.35)
		return rng:pick(filter(Answers, function(word)
			return unused(word) and (careless or keepsGreens(word, words, rows))
		end))
	end
	if level == "hard" and #words == 0 then
		return rng:pick(OPENERS)
	end
	local candidates = filter(Answers, function(word)
		return fits(word, words, rows)
	end)
	-- Only reachable if the answer were not in the pool.
	if #candidates == 0 then
		return rng:pick(filter(Answers, unused))
	end
	if level == "medium" or #candidates <= 2 then
		return rng:pick(candidates)
	end
	-- Weighing every candidate is too slow on a phone while the list is long.
	local tries = if #candidates <= 40 then table.clone(candidates) else {}
	while #tries < PROBES do
		table.insert(tries, rng:pick(if #tries % 2 == 0 then candidates else Answers))
	end
	local sample = candidates
	if #candidates > 120 then
		sample = table.move(rng:shuffle(table.clone(candidates)), 1, 120, 1, {})
	end
	local best, bestScore = candidates[1], math.huge
	for _, guess in tries do
		-- A small bonus for guesses that could be the answer itself.
		local value = spread(guess, sample) - (if table.find(candidates, guess) then 1.5 else 0)
		if value < bestScore and unused(guess) then
			best, bestScore = guess, value
		end
	end
	return best
end

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local words, rows = state.words[seat], state.rows[seat]
	if state.solved[seat] >= 0 or #rows >= 6 or state.done then
		return 5, nil
	end
	local delay = DELAY[level]
	return rng:range(delay[1], delay[2]), { word = choose(words, rows, level, rng) }
end

return Rounds.cpu(Untimed.cpu(Cpu, (Rules :: any).stopped, 3))
