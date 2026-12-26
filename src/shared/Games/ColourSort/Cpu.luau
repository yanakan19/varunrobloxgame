--!strict
-- Solves the puzzle it can see and makes the moves at a human pace: longer for a
-- bigger puzzle, quicker at stronger levels.
local Rounds = require("../../Rounds")
local Types = require("../../Types")
local Board = require("./Board")
local Rules = require("./Rules")

local Cpu = {}

-- Seconds an average solver takes, by number of colours.
local TIMES: { [number]: number } = { [4] = 22, [5] = 32, [6] = 44, [7] = 58 }
local SLOWNESS: { [string]: number } = { easy = 1.18, medium = 1.0, hard = 0.86 }

type Plan = { next: { [string]: { string } }, pace: number }

-- For each state, the plan for the puzzle each seat is on. Weak, so it goes with
-- the match.
local plans: { [any]: { [string]: Plan } } = setmetatable({}, { __mode = "k" }) :: any

-- The moves of a solution, filed under the position each is made from. Bolts are
-- named by what is on them, as the key does not care where they stand.
local function plan(bolts: Board.Bolts): { [string]: { string } }
	local moves = Board.solve(bolts)
	local out = {}
	if moves then
		local here = Board.copy(bolts)
		for _, move in moves do
			out[Board.key(here)] = { table.concat(here[move.from]), table.concat(here[move.to]) }
			Board.move(here, move.from, move.to)
		end
	end
	return out
end

local function find(bolts: Board.Bolts, what: string, other: number?): number?
	for i, bolt in bolts do
		if i ~= other and table.concat(bolt) == what then
			return i
		end
	end
	return nil
end

function Cpu.next(
	state: Rules.State,
	seat: number,
	level: Types.Level,
	rng: any,
	_now: number
): (number, any?)
	local side = state.sides[seat]
	if state.over then
		return 1, nil
	end
	local mine = plans[state]
	if not mine then
		mine = {}
		plans[state] = mine
	end
	local id = `{seat}:{side.puzzle}`
	local current = mine[id]
	if not current then
		local moves = plan(side.bolts)
		local length = 0
		for _ in moves do
			length += 1
		end
		local seconds = TIMES[Rules.colours(side.puzzle)] * SLOWNESS[level] * rng:range(0.7, 1.3)
		current = { next = moves, pace = seconds / math.max(1, length) }
		mine[id] = current
	end
	local step = current.next[Board.key(side.bolts)]
	local action: any = { puzzle = side.puzzle, n = side.moves + 1 }
	local from = step and find(side.bolts, step[1])
	local to = step and find(side.bolts, step[2], from)
	if from and to then
		action.from, action.to = from, to
	elseif #side.history > 0 then
		action.restart = true -- off the plan: begin again
	else
		return 1, nil
	end
	return current.pace * rng:range(0.6, 1.4), action
end

return Rounds.cpu(Cpu)
