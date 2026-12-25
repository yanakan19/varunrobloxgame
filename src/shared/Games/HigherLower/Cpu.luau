--!strict
-- Flags' computer player with two answers, so even a guess is right half the time.
-- The wider the gap between the two, the likelier it is to know.
local Items = require("./Items")
local Rules = require("./Rules")

local Cpu = {}

local LEVELS: { [string]: { accuracy: number, low: number, high: number } } = {
	easy = { accuracy = 0.68, low = 4, high = 7.5 },
	medium = { accuracy = 0.78, low = 2.5, high = 5 },
	hard = { accuracy = 0.855, low = 1.8, high = 3.5 },
}

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, now: number): (number, any?)
	if state.done or state.phase ~= "ask" or state.picks[seat] ~= 0 then
		return 0.2, nil
	end
	local skill = LEVELS[level] or LEVELS.medium
	local round = state.rounds[state.round]
	local ratio = Rules.ratio(Items[round.category], round.from.value, round.to.value)
	local accuracy = skill.accuracy + if ratio >= 2 then 0.1 elseif ratio < 1.45 then -0.1 else 0
	local choice = if rng:chance(accuracy) then round.answer else 3 - round.answer
	local wait = rng:range(skill.low, skill.high) - (now - state.phaseAt)
	return math.max(0.1, wait), { round = state.round, choice = choice }
end

return Cpu
