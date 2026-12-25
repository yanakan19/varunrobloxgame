--!strict
-- Plays at a human pace: each board takes it a while, longer the bigger it is,
-- and then it is solved. Stronger levels are simply quicker.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

-- Seconds a board of each size takes an average solver.
local TIMES: { [number]: number } = { [5] = 13, [6] = 22, [7] = 34 }
local SLOWNESS: { [string]: number } = { easy = 1.26, medium = 1.07, hard = 0.93 }

function Cpu.next(state: Rules.State, seat: number, level: Types.Level, rng: any, now: number): (number, any?)
	local index = state.at[seat]
	local board = state.boards[index]
	local wait = TIMES[board.size] * SLOWNESS[level] * rng:range(0.6, 1.4)
	-- A board that would take too long is given up, as a person would.
	local patience = Rules.SKIP + 15
	if wait > patience then
		return math.max(0.5, state.since[seat] + patience - now), { board = index, skip = true }
	end
	return wait, { board = index, lines = board.solution }
end

return Rounds.cpu(Cpu)
