--!strict
-- Looks one swipe ahead and likes empty cells, big tiles along the bottom left and
-- rows that step down evenly. Levels differ in pace and in how often it just swipes
-- anything. It reads only its own board.
local Rounds = require("../../Rounds")
local Untimed = require("../../Untimed")
local Types = require("../../Types")
local Rules = require("./Rules")

local Cpu = {}

-- Seconds between swipes, and the share made without looking.
local LEVELS: { [string]: { low: number, high: number, careless: number } } = {
	easy = { low = 0.55, high = 1.15, careless = 0.36 },
	medium = { low = 0.48, high = 0.9, careless = 0.19 },
	hard = { low = 0.4, high = 0.7, careless = 0.05 },
}

-- With no time limit speed counts for nothing, so only the care taken differs.
local UNTIMED_CARELESS: { [string]: number } = { easy = 0.56, medium = 0.19, hard = 0.02 }

-- Highest in the bottom left corner, falling away from it.
local WEIGHT = { 3, 2, 1, 0, 4, 3, 2, 1, 5, 4, 3, 2, 9, 7, 5, 3 }

local function worth(cells: { number }, gained: number): number
	local total = gained / 4
	for i, value in cells do
		if value == 0 then
			total += 12
		else
			total += WEIGHT[i] * math.sqrt(value)
		end
	end
	return total
end

-- The directions that move something, and the one that looks best.
function Cpu.choose(cells: { number }): ({ number }, number)
	local open: { number } = {}
	local best, bestWorth = 3, -math.huge
	for dir = 1, 4 do
		local after, gained, changed = Rules.slide(cells, dir)
		if changed then
			table.insert(open, dir)
			local value = worth(after, gained)
			if value > bestWorth then
				best, bestWorth = dir, value
			end
		end
	end
	return open, best
end

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local board = state.boards[seat]
	if board.stuck or state.over then
		return 1, nil
	end
	local how = LEVELS[level]
	local open, best = Cpu.choose(board.cells)
	local dir = if rng:chance(if state.untimed then UNTIMED_CARELESS[level] else how.careless)
		then rng:pick(open)
		else best
	return rng:range(how.low, how.high), { dir = dir, n = board.moves + 1 }
end

return Rounds.cpu(Untimed.cpu(Cpu, (Rules :: any).stopped, 0.06))
