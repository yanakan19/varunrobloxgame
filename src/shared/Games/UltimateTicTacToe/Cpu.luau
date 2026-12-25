--!strict
-- A short alpha-beta search over a hand-made score. The levels differ in how far
-- they look and how often they just play any square. The whole board is public.
local Rounds = require("../../Rounds")
local Breathe = require("../../Breathe")
local Rules = require("./Rules")

local Cpu = {}

-- depth in moves; slip = chance of a random square instead.
local LEVELS: { [string]: { depth: number, slip: number } } = {
	easy = { depth = 2, slip = 0.52 },
	medium = { depth = 2, slip = 0.27 },
	hard = { depth = 3, slip = 0.15 },
}
-- Positions looked at before the search stops going deeper, and between frames.
local BUDGET, BREATH = 6000, 300

local WORTH = { 1.2, 1, 1.2, 1, 1.5, 1, 1.2, 1, 1.2 } -- corners and centre count more
local WIN = 1000000

-- Each board's lines as cells, so scoring allocates nothing.
local SMALL: { { { number } } } = {}
for board = 1, 9 do
	SMALL[board] = {}
	for _, line in Rules.LINES do
		local cells = {}
		for _, square in line do
			table.insert(cells, Rules.cell(board, square))
		end
		table.insert(SMALL[board], cells)
	end
end

-- How good the position is for `me`.
local function score(state: any, me: number): number
	local cells, boards = state.cells, state.boards
	local them = 3 - me
	local total = 0
	for board = 1, 9 do
		local owner = boards[board]
		if owner == me then
			total += 40 * WORTH[board]
		elseif owner == them then
			total -= 40 * WORTH[board]
		elseif owner == 0 then
			local sum = 0
			for _, line in SMALL[board] do
				local a, b = 0, 0
				for _, cell in line do
					local mark = cells[cell]
					if mark == me then
						a += 1
					elseif mark == them then
						b += 1
					end
				end
				if b == 0 and a > 0 then
					sum += if a == 2 then 6 else 1
				elseif a == 0 and b > 0 then
					sum -= if b == 2 then 6 else 1
				end
			end
			total += sum * WORTH[board]
		end
	end
	for _, line in Rules.LINES do
		local a, b, dead = 0, 0, false
		for _, board in line do
			local owner = boards[board]
			if owner == me then
				a += 1
			elseif owner == them then
				b += 1
			elseif owner ~= 0 then
				dead = true
			end
		end
		if not dead and b == 0 and a > 0 then
			total += if a == 2 then 120 else 20
		elseif not dead and a == 0 and b > 0 then
			total -= if b == 2 then 120 else 20
		end
	end
	-- Being free to choose the board is worth something to whoever moves.
	if state.forced == 0 then
		total += if state.turn == me then 12 else -12
	end
	return total
end

local function copy(state: any): any
	local out = table.clone(state)
	out.cells = table.clone(state.cells)
	out.boards = table.clone(state.boards)
	return out
end

local looked = 0

local function search(state: any, me: number, depth: number, alpha: number, beta: number): number
	looked += 1
	if looked % BREATH == 0 then
		Breathe()
	end
	if state.done then
		return if state.winner == 0 then 0 elseif state.winner == me then WIN + depth else -WIN - depth
	end
	if depth == 0 or looked > BUDGET then
		return score(state, me)
	end
	local maximise = state.turn == me
	local best = if maximise then -math.huge else math.huge
	for _, cell in Rules.moves(state) do
		local after = copy(state)
		Rules.apply(after, after.turn, { cell = cell }, 0)
		local value = search(after, me, depth - 1, alpha, beta)
		if maximise then
			best = math.max(best, value)
			alpha = math.max(alpha, value)
		else
			best = math.min(best, value)
			beta = math.min(beta, value)
		end
		if alpha >= beta then
			break
		end
	end
	return best
end

function Cpu.next(state: any, seat: number, level: string, rng: any, _now: number): (number, any?)
	local wait = rng:range(0.5, 1.1)
	local moves = Rules.moves(state)
	if #moves == 0 then
		return wait, nil
	end
	local skill = LEVELS[level] or LEVELS.medium
	if rng:chance(skill.slip) then
		return wait, { cell = rng:pick(moves) }
	end

	-- Its own count and a copy: a search that yields must not be disturbed.
	local start = copy(state)
	start.series = nil
	looked = 0
	local best, choices = -math.huge, {}
	for _, cell in moves do
		local after = copy(start)
		Rules.apply(after, seat, { cell = cell }, 0)
		-- A fresh budget each move, shared out, so late moves are not judged blind.
		looked = math.max(0, BUDGET - math.max(120, BUDGET // #moves))
		local value = search(after, seat, skill.depth - 1, -math.huge, math.huge)
		if value > best + 1e-9 then
			best, choices = value, { cell }
		elseif value > best - 1e-9 then
			table.insert(choices, cell)
		end
	end
	return wait, { cell = rng:pick(choices) }
end

return Rounds.cpu(Cpu)
