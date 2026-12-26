--!strict
-- Capitals: Flags' questions, clock and scoring, asked about capital cities.
-- Action: { round = current round, choice = 1..4 }
local Rng = require("../../Rng")
local Types = require("../../Types")
local Flags = require("../Flags/Rules")
local Countries = require("./Countries")

export type State = Flags.State

local Rules = table.clone(Flags)

-- Three other countries of `answer`'s part of the world, mostly ones about as
-- well known, so that the famous city is not the giveaway.
function Rules.distractors(answer: string, rng: any): { string }
	local target = Countries.byName[answer]
	local scored: { { name: string, score: number } } = {}
	for _, country in Countries.list do
		if country.name ~= answer and country.region == target.region then
			local apart = math.abs(country.difficulty - target.difficulty)
			table.insert(scored, { name = country.name, score = apart + rng:float() * 2 })
		end
	end
	table.sort(scored, function(x: { score: number }, y: { score: number })
		return x.score < y.score
	end)
	return { scored[1].name, scored[2].name, scored[3].name }
end

function Rules.new(seed: number, first: number, options: Types.Options?): State
	-- Flags sets up the match and its length; only the questions are our own.
	local state = Flags.new(seed, first, options)
	local total = #state.rounds
	local rng = Rng.new(seed)
	local byDifficulty: { { string } } = { {}, {}, {} }
	for _, country in Countries.list do
		table.insert(byDifficulty[country.difficulty], country.name)
	end
	for _, pool in byDifficulty do
		rng:shuffle(pool)
	end
	local split = if total == 5 then { 2, 2, 1 } elseif total == 15 then { 6, 5, 4 } else { 4, 3, 3 }
	local rounds: { Flags.Round } = {}
	for difficulty, count in split do
		for i = 1, count do
			local name = byDifficulty[difficulty][i]
			local choices = Rules.distractors(name, rng)
			local answer = rng:int(1, 4)
			table.insert(choices, answer, name)
			table.insert(rounds, { id = name, choices = choices, answer = answer })
		end
	end
	state.rounds = rounds
	return state
end

function Rules.view(state: State, seat: number): any
	local round = state.rounds[state.round]
	local view = Flags.board(state, seat)
	local capitals = {}
	for i, name in round.choices do
		capitals[i] = Countries.byName[name].capital
	end
	view.country = round.id
	view.choices = capitals
	return view
end

return Rules
