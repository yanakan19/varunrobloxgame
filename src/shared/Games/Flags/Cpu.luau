--!strict
-- easy: right half the time and slow. medium: three in four. hard: fast, 95%.
local Rules = require("./Rules")

local Cpu = {}

local LEVELS: { [string]: { accuracy: number, low: number, high: number } } = {
	easy = { accuracy = 0.5, low = 3.5, high = 6.5 },
	medium = { accuracy = 0.75, low = 2.2, high = 4.2 },
	hard = { accuracy = 0.95, low = 1.1, high = 2.2 },
}

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, now: number): (number, any?)
	if state.done or state.phase ~= "ask" or state.picks[seat] ~= 0 then
		return 0.2, nil
	end
	local skill = LEVELS[level] or LEVELS.medium
	local answer = state.rounds[state.round].answer
	local choice = answer
	if not rng:chance(skill.accuracy) then
		choice = (answer - 1 + rng:int(1, 3)) % 4 + 1
	end
	local wait = rng:range(skill.low, skill.high) - (now - state.phaseAt)
	return math.max(0.1, wait), { round = state.round, choice = choice }
end

return Cpu
