--!strict
-- Element Symbols: Flags' clock and scoring, asked about the periodic table.
-- Most rounds show a symbol and offer four names; some turn it round.
-- Action: { round = current round, choice = 1..4 }
local Rng = require("../../Rng")
local Types = require("../../Types")
local Flags = require("../Flags/Rules")
local Elements = require("./Elements")

-- id and choices are symbols.
export type Round = { id: string, choices: { string }, answer: number, reversed: boolean }
export type State = Flags.State

local Rules = table.clone(Flags)

local REVERSED = 0.3 -- how often the name is shown and the symbol asked for

-- How easily `other` is taken for `target`: letters in common, then neighbours in
-- the table, and about as well known.
local function likeness(target: Elements.Element, other: Elements.Element): number
	local first = string.sub(target.symbol, 1, 1)
	local score = 0
	if string.sub(other.symbol, 1, 1) == first then
		score += 2
	end
	if string.sub(other.name, 1, 1) == first then
		score += 1
	end
	if string.sub(other.name, 1, 1) == string.sub(target.name, 1, 1) then
		score += 1.5
	end
	if math.abs(other.number - target.number) <= 2 then
		score += 1.5
	end
	-- An early question should not be given away by names nobody has heard.
	return score - 2 * math.abs(other.tier - target.tier)
end

-- Three other symbols that could be mistaken for `answer`.
function Rules.distractors(answer: string, rng: any): { string }
	local target = Elements.bySymbol[answer]
	local scored: { { symbol: string, score: number } } = {}
	for _, element in Elements.list do
		if element.symbol ~= answer then
			local score = likeness(target, element) + rng:float() * 1.5
			table.insert(scored, { symbol = element.symbol, score = score })
		end
	end
	table.sort(scored, function(x: { score: number }, y: { score: number })
		return x.score > y.score
	end)
	local pool = {}
	for i = 1, 6 do
		pool[i] = scored[i].symbol
	end
	rng:shuffle(pool)
	return { pool[1], pool[2], pool[3] }
end

function Rules.new(seed: number, first: number, options: Types.Options?): State
	-- Flags sets up the match and its length; only the questions are our own.
	local state = Flags.new(seed, first, options)
	local total = #state.rounds
	local rng = Rng.new(seed)
	local byTier: { { string } } = { {}, {}, {} }
	for _, element in Elements.list do
		table.insert(byTier[element.tier], element.symbol)
	end
	for _, pool in byTier do
		rng:shuffle(pool)
	end
	local split = if total == 5 then { 2, 2, 1 } elseif total == 15 then { 6, 5, 4 } else { 4, 3, 3 }
	local rounds: { Round } = {}
	for tier, count in split do
		for i = 1, count do
			local symbol = byTier[tier][i]
			local choices = Rules.distractors(symbol, rng)
			local answer = rng:int(1, 4)
			table.insert(choices, answer, symbol)
			-- The first question shows what the game is about.
			local reversed = #rounds > 0 and rng:chance(REVERSED)
			table.insert(rounds, { id = symbol, choices = choices, answer = answer, reversed = reversed })
		end
	end
	state.rounds = rounds :: any -- Flags's rounds, with a direction
	return state
end

function Rules.view(state: State, seat: number): any
	local round = state.rounds[state.round] :: any
	local view = Flags.board(state, seat)
	local element = Elements.bySymbol[round.id]
	local choices = {}
	for i, symbol in round.choices do
		choices[i] = if round.reversed then symbol else Elements.bySymbol[symbol].name
	end
	view.question = if round.reversed then element.name else element.symbol
	view.reversed = round.reversed
	view.choices = choices
	return view
end

return Rules
