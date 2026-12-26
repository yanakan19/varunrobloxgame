--!strict
-- Solves the grid from what anyone can see, then writes it in at a person's pace.
-- How quick it is in one match varies, as people do; the level scales it.
local Rng = require("../../Rng")
local Untimed = require("../../Untimed")
local Types = require("../../Types")
local Board = require("./Board")
local Rules = require("./Rules")

local Cpu = {}

-- Seconds an average person spends on each square of a grid of this size.
Cpu.PER = { [4] = 2.5, [6] = 4.5, [9] = 8 } :: { [number]: number }
local SLOWNESS: { [string]: number } = { easy = 1.24, medium = 1.01, hard = 0.82 }

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	if Rules.result(state) or state.lives[seat] <= 0 then
		return 1, nil
	end
	local answer = Board.solve(state.puzzle, state.size)
	local open = {}
	for i, value in state.grid[seat] do
		if value ~= answer[i] then
			table.insert(open, i)
		end
	end
	if #open == 0 then
		return rng:range(0.6, 1.2), { check = true }
	end
	local mood = Rng.new(state.seed % 100003 + seat * 7919)
	for _ = 1, 8 do
		mood:float()
	end
	local wait = Cpu.PER[state.size] * SLOWNESS[level] * mood:range(0.6, 1.4) * rng:range(0.5, 1.5)
	local cell = rng:pick(open)
	return math.max(0.5, wait), { cell = cell, value = answer[cell] }
end

return Untimed.cpu(Cpu, (Rules :: any).stopped, 0.3)
