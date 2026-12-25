--!strict
-- Odd One Out: Flags' clock and scoring, asked about four words.
-- Action: { round = current round, choice = 1..4 }
local Rng = require("../../Rng")
local Types = require("../../Types")
local Flags = require("../Flags/Rules")
local Puzzles = require("./Puzzles")

export type State = Flags.State

local Rules = table.clone(Flags)

Rules.ASK = 10

export type Puzzle = { words: { string }, why: string }

-- By difficulty; the last word of each is the odd one.
local puzzles: { { Puzzle } } = {}
for difficulty, lines in Puzzles do
	puzzles[difficulty] = {}
	for i, line in lines do
		local words, rest = string.match(line, "^(.-)|(.+)$")
		puzzles[difficulty][i] = {
			words = string.split(words :: string, " "),
			why = "The others " .. (rest :: string),
		}
	end
end
(Rules :: any).puzzles = puzzles

function Rules.new(seed: number, first: number, options: Types.Options?): State
	-- Flags sets up the match and its length; only the questions are our own.
	local state = Flags.new(seed, first, options)
	local total = #state.rounds
	local rng = Rng.new(seed)
	local split = if total == 5 then { 2, 2, 1 } elseif total == 15 then { 6, 5, 4 } else { 4, 3, 3 }
	local rounds: { Flags.Round } = {}
	for difficulty, count in split do
		local pool = table.clone(puzzles[difficulty])
		rng:shuffle(pool)
		for i = 1, count do
			local choices = table.clone(pool[i].words)
			local odd = choices[4]
			rng:shuffle(choices)
			table.insert(rounds, {
				id = pool[i].why,
				choices = choices,
				answer = table.find(choices, odd) :: number,
			})
		end
	end
	state.rounds = rounds
	state.ask = Rules.ASK
	return state
end

function Rules.view(state: State, seat: number): any
	local round = state.rounds[state.round]
	local view = Flags.board(state, seat)
	view.choices = table.clone(round.choices)
	-- The reason names the odd one, so it waits for the reveal with the answer.
	if view.reveal then
		view.reveal.why = round.id
	end
	return view
end

return Rules
