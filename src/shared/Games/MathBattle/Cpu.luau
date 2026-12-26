--!strict
-- Right answers in a minute: easy about 10, medium about 18, hard about 30.
local Rounds = require("../../Rounds")
local Rules = require("./Rules")

local Cpu = {}

local LEVELS: { [string]: { pace: number, accuracy: number } } = {
	easy = { pace = 5.5, accuracy = 0.85 },
	medium = { pace = 3.15, accuracy = 0.92 },
	hard = { pace = 1.85, accuracy = 0.97 },
}
-- How long each stage takes compared with the average.
local EFFORT = { 0.7, 0.85, 0.9, 1.2, 1, 1.05, 1.4 }

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	if state.done then
		return 1, nil
	end
	local skill = LEVELS[level] or LEVELS.medium
	local index = state.index[seat]
	local answer = Rules.solve(state.questions[index])
	if not rng:chance(skill.accuracy) then
		local off = rng:pick({ -2, -1, 1, 2, 10 })
		answer = if answer + off >= 0 then answer + off else answer - off
	end
	local wait = skill.pace * EFFORT[Rules.stage(index)] * rng:range(0.75, 1.25)
	return wait, { index = index, answer = answer }
end

return Rounds.cpu(Cpu)
