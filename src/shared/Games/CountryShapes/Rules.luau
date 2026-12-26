--!strict
-- Country Shapes: Flags' questions, clock and scoring, asked about outlines.
-- Action: { round = current round, choice = 1..4 }
local Rng = require("../../Rng")
local Types = require("../../Types")
local Flags = require("../Flags/Rules")
local Countries = require("./Countries")

export type State = Flags.State

local Rules = table.clone(Flags)
local PER_SHEET = 16 -- outlines on one picture (docs/art/icons/shapes.js)

-- Three wrong names for `answer`: from its part of the world, and about its size,
-- so that neither gives it away.
function Rules.distractors(answer: string, rng: any): { string }
	local target = Countries.byId[answer]
	local scored: { { id: string, score: number } } = {}
	for _, country in Countries.list do
		if country.id ~= answer and country.region == target.region then
			local apart = math.abs(math.log(country.area / target.area))
			table.insert(scored, { id = country.id, score = apart + rng:float() * 0.5 })
		end
	end
	table.sort(scored, function(x: { score: number }, y: { score: number })
		return x.score < y.score
	end)
	local pool: { string } = {}
	for i = 1, math.min(6, #scored) do
		pool[i] = scored[i].id
	end
	rng:shuffle(pool)
	return { pool[1], pool[2], pool[3] }
end

function Rules.new(seed: number, first: number, options: Types.Options?): State
	-- Flags sets up the match and its length; only the questions are our own.
	local state = Flags.new(seed, first, options)
	local total = #state.rounds
	local rng = Rng.new(seed)
	local byDifficulty: { { string } } = { {}, {}, {} }
	for _, country in Countries.list do
		table.insert(byDifficulty[country.difficulty], country.id)
	end
	for _, pool in byDifficulty do
		rng:shuffle(pool)
	end
	local split = if total == 5 then { 2, 2, 1 } elseif total == 15 then { 6, 5, 4 } else { 4, 3, 3 }
	local rounds: { Flags.Round } = {}
	for difficulty, count in split do
		for i = 1, count do
			local id = byDifficulty[difficulty][i]
			local choices = Rules.distractors(id, rng)
			local answer = rng:int(1, 4)
			table.insert(choices, answer, id)
			table.insert(rounds, { id = id, choices = choices, answer = answer })
		end
	end
	state.rounds = rounds
	return state
end

function Rules.view(state: State, seat: number): any
	local round = state.rounds[state.round]
	local view = Flags.board(state, seat)
	local names = {}
	for i, id in round.choices do
		names[i] = Countries.byId[id].name
	end
	-- The outline's cell is a shuffled number: it carries no name.
	view.shape = Countries.byId[round.id].cell
	-- The picture sheets this match uses, to fetch early: sorted, so it does not
	-- say which round is on which.
	local used = {}
	for _, one in state.rounds do
		local sheet = (Countries.byId[one.id].cell - 1) // PER_SHEET + 1
		if not table.find(used, sheet) then
			table.insert(used, sheet)
		end
	end
	table.sort(used)
	view.sheets = used
	view.choices = names
	return view
end

return Rules
