--!strict
-- Fills rows at a person's pace, now and then trying a word that does not fit.
-- It works from the answer and the colours, which both players can see.
local Breathe = require("../../Breathe")
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Rng = require("../../Rng")
local Types = require("../../Types")
local Answers = require("../WordGuess/Answers")
local Rules = require("./Rules")

local Cpu = {}

-- Seconds an average person needs for an easy, medium and hard row, and how often
-- the word they try does not fit.
Cpu.TIME = { 14, 24, 36 }
Cpu.MISS = { 0.1, 0.22, 0.32 }
local SLOWNESS: { [string]: number } = { easy = 1.23, medium = 0.95, hard = 0.76 }
local CARELESS: { [string]: number } = { easy = 1.2, medium = 1, hard = 0.7 }

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local at = #state.words[seat] + 1
	if Rules.result(state) or state.lives[seat] <= 0 then
		return 1, nil
	end
	local fits, misses = {}, {}
	for i, word in Answers do
		if i % 250 == 0 then
			Breathe()
		end
		local right = Rules.score(state.answer, word) == state.patterns[at]
		table.insert(if right then fits else misses, word)
	end
	local tier = Rules.TIERS[at]
	local word = rng:pick(if rng:chance(Cpu.MISS[tier] * CARELESS[level]) then misses else fits)
	-- Some matches go quicker than others, as with people.
	local mood = Rng.new(
		#state.answer + string.byte(state.answer, 1) * 131 + string.byte(state.answer, 3) * 7919 + seat
	)
	for _ = 1, 8 do
		mood:float()
	end
	local wait = Cpu.TIME[tier] * SLOWNESS[level] * mood:range(0.7, 1.3) * rng:range(0.5, 1.5)
	return math.max(1, wait), { word = word }
end

return Rounds.cpu(Untimed.cpu(Cpu, (Rules :: any).stopped, 4))
