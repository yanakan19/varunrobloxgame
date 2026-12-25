--!strict
--!native
-- easy: mostly random. medium: three moves ahead. hard: alpha-beta as deep as a
-- fixed node budget allows, so it costs about the same on every turn.
local Rounds = require("../../Rounds")
local Breathe = require("../../Breathe")
local Rules = require("./Rules")

local Cpu = {}

local COLUMNS, ROWS = Rules.COLUMNS, Rules.ROWS
local CELLS = COLUMNS * ROWS
local ORDER = { 4, 3, 5, 2, 6, 1, 7 } -- centre first cuts off far more branches
local WIN = 100000
local WEIGHT = { [0] = 0, 1, 5, 30, 0 } -- value of a window holding n discs of one side
local HARD_NODES = 40000
local NODES_PER_FRAME = 1000

-- Every group of four cells that would win, and which of them each cell is in.
local windows: { { number } } = {}
local cellWindows: { { number } } = {}
for cell = 1, CELLS do
	cellWindows[cell] = {}
end
for row = 0, ROWS - 1 do
	for column = 0, COLUMNS - 1 do
		for _, d in { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } } do
			local endColumn, endRow = column + d[1] * 3, row + d[2] * 3
			if endColumn < COLUMNS and endRow >= 0 and endRow < ROWS then
				local window = {}
				for i = 0, 3 do
					local cell = (row + d[2] * i) * COLUMNS + column + d[1] * i + 1
					table.insert(window, cell)
					table.insert(cellWindows[cell], #windows + 1)
				end
				table.insert(windows, window)
			end
		end
	end
end

type Search = {
	heights: { number },
	counts: { { number } }, -- [seat][window]
	score: number, -- good for seat 1
	moves: number,
	nodes: number,
	budget: number,
}

-- Returns true if the disc completes four.
local function make(s: Search, column: number, seat: number): boolean
	local cell = s.heights[column] * COLUMNS + column
	s.heights[column] += 1
	s.moves += 1
	local mine, theirs = s.counts[seat], s.counts[3 - seat]
	local gain, won = 0, false
	for _, window in cellWindows[cell] do
		local m, t = mine[window], theirs[window]
		if t == 0 then
			gain += WEIGHT[m + 1] - WEIGHT[m]
			won = won or m == 3
		elseif m == 0 then
			gain += WEIGHT[t] -- the opponent can no longer use this window
		end
		mine[window] = m + 1
	end
	s.score += if seat == 1 then gain else -gain
	return won
end

local function unmake(s: Search, column: number, seat: number, score: number)
	s.heights[column] -= 1
	s.moves -= 1
	local mine = s.counts[seat]
	for _, window in cellWindows[s.heights[column] * COLUMNS + column] do
		mine[window] -= 1
	end
	s.score = score
end

local function load(cells: { number }): Search
	local s: Search = {
		heights = table.create(COLUMNS, 0),
		counts = { table.create(#windows, 0), table.create(#windows, 0) },
		score = 0,
		moves = 0,
		nodes = 0,
		budget = math.huge,
	}
	-- Bottom row first, so each disc lands where it sits.
	for cell = 1, CELLS do
		if cells[cell] ~= 0 then
			make(s, (cell - 1) % COLUMNS + 1, cells[cell])
		end
	end
	return s
end

local negamax: (Search, number, number, number, number, number) -> number

-- Value for `seat` of playing `column`, looking `depth` moves in all.
local function try(
	s: Search,
	column: number,
	seat: number,
	depth: number,
	alpha: number,
	beta: number,
	ply: number
): number
	local before = s.score
	local value: number
	if make(s, column, seat) then
		value = WIN - ply -- sooner is better
	elseif s.moves == CELLS then
		value = 0
	elseif depth <= 1 then
		value = if seat == 1 then s.score else -s.score
	else
		value = -negamax(s, depth - 1, 3 - seat, -beta, -alpha, ply + 1)
	end
	unmake(s, column, seat, before)
	return value
end

function negamax(s: Search, depth: number, seat: number, alpha: number, beta: number, ply: number): number
	s.nodes += 1
	if s.nodes % NODES_PER_FRAME == 0 then
		Breathe()
	end
	if s.nodes > s.budget then
		return 0 -- the whole pass is thrown away
	end
	local best = -math.huge
	for _, column in ORDER do
		if s.heights[column] < ROWS then
			local value = try(s, column, seat, depth, alpha, beta, ply)
			if value > best then
				best = value
				if value > alpha then
					alpha = value
					if alpha >= beta then
						break
					end
				end
			end
		end
	end
	return best
end

local function winningColumn(s: Search, open: { number }, seat: number): number?
	for _, column in open do
		local before = s.score
		local won = make(s, column, seat)
		unmake(s, column, seat, before)
		if won then
			return column
		end
	end
	return nil
end

-- The best column at `depth`, picking among equals at random. `noise` blurs the scores.
local function root(
	s: Search,
	order: { number },
	seat: number,
	depth: number,
	rng: any,
	noise: number
): (number, number)
	local best, choices = -math.huge, {}
	for _, column in order do
		-- One below the best so far, so that ties come back exact.
		local alpha = if noise > 0 then -math.huge else best - 1
		local value = try(s, column, seat, depth, alpha, math.huge, 1)
		if noise > 0 then
			value += rng:int(0, noise)
		end
		if value > best then
			best, choices = value, { column }
		elseif value == best then
			table.insert(choices, column)
		end
	end
	return rng:pick(choices), best
end

local function deepen(s: Search, open: { number }, seat: number, rng: any): number
	local order = table.clone(open)
	local choice = order[1]
	s.budget = HARD_NODES
	for depth = 1, CELLS - s.moves do
		local column, value = root(s, order, seat, depth, rng, 0)
		if s.nodes > s.budget then
			break
		end
		choice = column
		if math.abs(value) > WIN - 100 then
			break -- a forced result; looking further changes nothing
		end
		table.remove(order, table.find(order, column) :: number)
		table.insert(order, 1, column)
	end
	return choice
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	local s = load(state.cells)
	local open: { number } = {}
	for _, column in ORDER do
		if s.heights[column] < ROWS then
			table.insert(open, column)
		end
	end
	local wait = rng:range(0.5, 1.1)

	local column: number
	if level == "easy" then
		local win = winningColumn(s, open, seat)
		column = if win and rng:chance(0.5) then win else rng:pick(open)
	elseif level == "medium" then
		column = root(s, open, seat, 3, rng, 6)
	else
		column = winningColumn(s, open, seat)
			or winningColumn(s, open, 3 - seat)
			or deepen(s, open, seat, rng)
	end
	return wait, { column = column }
end

return Rounds.cpu(Cpu)
