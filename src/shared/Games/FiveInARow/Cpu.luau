--!strict
--!native
-- easy: plays loosely beside the stones and sometimes misses a threat.
-- medium: the best-looking point by pattern, one move deep.
-- hard: forced wins by fours, then alpha-beta over the dozen best points.
local Rounds = require("../../Rounds")
local Breathe = require("../../Breathe")
local Rules = require("./Rules")

local Cpu = {}

local SIZE, CELLS = Rules.SIZE, Rules.CELLS
local WIN = 10000000
-- Worth of adding a stone to a window of five that already holds n of one side.
local ATTACK = { [0] = 2, 12, 90, 700, 100000 }
local DEFEND = { [0] = 0, 9, 70, 600, 20000 }
local VALUE = { [0] = 0, 1, 12, 90, 600, 0 } -- what a window holding n stones is worth
local WIDTH = 12
local HARD_NODES = 1500
local VCF_NODES = 4000 -- per move, all forced-win searches together

-- Every run of five points, and which of them each point is in.
local windows: { { number } } = {}
local cellWindows: { { number } } = {}
for cell = 1, CELLS do
	cellWindows[cell] = {}
end
for row = 0, SIZE - 1 do
	for column = 0, SIZE - 1 do
		for _, d in { { 1, 0 }, { 0, 1 }, { 1, 1 }, { 1, -1 } } do
			local endColumn, endRow = column + d[1] * 4, row + d[2] * 4
			if endColumn < SIZE and endRow >= 0 and endRow < SIZE then
				local window = {}
				for i = 0, 4 do
					local cell = (row + d[2] * i) * SIZE + column + d[1] * i + 1
					table.insert(window, cell)
					table.insert(cellWindows[cell], #windows + 1)
				end
				table.insert(windows, window)
			end
		end
	end
end

-- Points within two steps: nothing further from the stones is worth a look.
local neighbours: { { number } } = {}
for cell = 1, CELLS do
	local column, row = (cell - 1) % SIZE, (cell - 1) // SIZE
	local list = {}
	for r = math.max(0, row - 2), math.min(SIZE - 1, row + 2) do
		for c = math.max(0, column - 2), math.min(SIZE - 1, column + 2) do
			table.insert(list, r * SIZE + c + 1)
		end
	end
	neighbours[cell] = list
end

type Search = {
	stones: { number },
	near: { number },
	counts: { { number } }, -- [seat][window]
	value: { number }, -- [seat]
	nodes: number,
}

local function make(s: Search, cell: number, seat: number)
	s.stones[cell] = seat
	for _, other in neighbours[cell] do
		s.near[other] += 1
	end
	local mine, theirs = s.counts[seat], s.counts[3 - seat]
	for _, window in cellWindows[cell] do
		local m, t = mine[window], theirs[window]
		if t == 0 then
			s.value[seat] += VALUE[m + 1] - VALUE[m]
		elseif m == 0 then
			s.value[3 - seat] -= VALUE[t] -- spoiled for them
		end
		mine[window] = m + 1
	end
end

local function unmake(s: Search, cell: number, seat: number)
	s.stones[cell] = 0
	for _, other in neighbours[cell] do
		s.near[other] -= 1
	end
	local mine, theirs = s.counts[seat], s.counts[3 - seat]
	for _, window in cellWindows[cell] do
		local m, t = mine[window] - 1, theirs[window]
		if t == 0 then
			s.value[seat] -= VALUE[m + 1] - VALUE[m]
		elseif m == 0 then
			s.value[3 - seat] += VALUE[t]
		end
		mine[window] = m
	end
end

local function load(board: string): Search
	local s: Search = {
		stones = table.create(CELLS, 0),
		near = table.create(CELLS, 0),
		counts = { table.create(#windows, 0), table.create(#windows, 0) },
		value = { 0, 0 },
		nodes = 0,
	}
	for cell = 1, CELLS do
		local seat = Rules.at(board, cell)
		if seat ~= 0 then
			make(s, cell, seat)
		end
	end
	return s
end

-- Yield by the clock: a node's cost varies too much to count them.
local slice = 0
local function breathe()
	if os.clock() - slice > 0.004 then
		Breathe()
		slice = os.clock()
	end
end

type Move = { cell: number, score: number }

-- Empty points near the stones, scored for `seat`. Also the points that make five
-- for `seat` (wins) and for the other side (blocks).
local function scan(s: Search, seat: number): ({ Move }, { number }, { number })
	local moves: { Move }, wins: { number }, blocks: { number } = {}, {}, {}
	local mine, theirs = s.counts[seat], s.counts[3 - seat]
	for cell = 1, CELLS do
		if s.stones[cell] == 0 and s.near[cell] > 0 then
			local score, win, block = 0, false, false
			for _, window in cellWindows[cell] do
				local m, t = mine[window], theirs[window]
				if t == 0 then
					score += ATTACK[m]
					win = win or m == 4
				end
				if m == 0 then
					score += DEFEND[t]
					block = block or t == 4
				end
			end
			table.insert(moves, { cell = cell, score = score })
			if win then
				table.insert(wins, cell)
			end
			if block then
				table.insert(blocks, cell)
			end
		end
	end
	return moves, wins, blocks
end

local function byScore(a: Move, b: Move): boolean
	if a.score == b.score then
		return a.cell < b.cell
	end
	return a.score > b.score
end

-- The first move of a win made of one four after another, or nil. The other side
-- has no choice but to answer each, so this reaches far deeper than plain search.
local function forced(s: Search, seat: number, depth: number): number?
	s.nodes += 1
	breathe()
	local moves, wins, blocks = scan(s, seat)
	if wins[1] then
		return wins[1]
	end
	if depth == 0 or #blocks > 1 or s.nodes > VCF_NODES then
		return nil
	end
	local mine, theirs = s.counts[seat], s.counts[3 - seat]
	for _, move in moves do
		local cell = move.cell
		if blocks[1] and cell ~= blocks[1] then
			continue
		end
		local four = false
		for _, window in cellWindows[cell] do
			four = four or (mine[window] == 3 and theirs[window] == 0)
		end
		if not four then
			continue
		end
		make(s, cell, seat)
		local _, threats, replies = scan(s, seat)
		local won = false
		if not replies[1] then
			if #threats >= 2 then
				won = true
			elseif threats[1] then
				make(s, threats[1], 3 - seat)
				won = forced(s, seat, depth - 1) ~= nil
				unmake(s, threats[1], 3 - seat)
			end
		end
		unmake(s, cell, seat)
		if won then
			return cell
		end
	end
	return nil
end

local function negamax(s: Search, depth: number, seat: number, alpha: number, beta: number): number
	s.nodes += 1
	breathe()
	local moves, wins, blocks = scan(s, seat)
	if wins[1] then
		return WIN + depth -- sooner is better
	end
	if #blocks > 1 then
		return -WIN - depth
	end
	if #moves == 0 then
		return 0
	end
	if s.nodes > HARD_NODES then
		return 0 -- the whole depth is thrown away
	end
	-- A four must be answered first, so never judge a position in the middle of one.
	if depth <= 0 and (not blocks[1] or depth <= -4) then
		-- A point that makes two fours at once, or an open four, wins from here.
		local mine, theirs = s.counts[seat], s.counts[3 - seat]
		for _, move in moves do
			if move.score >= 2 * ATTACK[3] and not blocks[1] then
				local ends: { [number]: boolean }, found = {}, 0
				for _, window in cellWindows[move.cell] do
					if mine[window] == 3 and theirs[window] == 0 then
						for _, other in windows[window] do
							if other ~= move.cell and s.stones[other] == 0 and not ends[other] then
								ends[other] = true
								found += 1
							end
						end
					end
				end
				if found >= 2 then
					return WIN + depth - 2
				end
			end
		end
		-- The side to move gets the better use of its own lines.
		return s.value[seat] * 1.3 - s.value[3 - seat]
	end
	if blocks[1] then
		moves = { { cell = blocks[1], score = 0 } }
	else
		table.sort(moves, byScore)
	end
	local best = -math.huge
	for i = 1, math.min(#moves, WIDTH) do
		local cell = moves[i].cell
		make(s, cell, seat)
		local value = -negamax(s, depth - 1, 3 - seat, -beta, -alpha)
		unmake(s, cell, seat)
		best = math.max(best, value)
		alpha = math.max(alpha, value)
		if alpha >= beta then
			break
		end
	end
	return best
end

local function deepen(s: Search, moves: { Move }, seat: number): number
	-- Keep only moves that leave the other side no forced win.
	local order: { number } = {}
	for i = 1, #moves do
		if #order == WIDTH or (i > WIDTH and #order > 0) then
			break
		end
		local cell = moves[i].cell
		make(s, cell, seat)
		if not forced(s, 3 - seat, 6) then
			table.insert(order, cell)
		end
		unmake(s, cell, seat)
	end
	local choice = order[1] or moves[1].cell
	s.nodes = 0

	for _, depth in { 2, 4, 6 } do
		local best, bestCell = -math.huge, choice
		for _, cell in order do
			make(s, cell, seat)
			local value = -negamax(s, depth - 1, 3 - seat, -math.huge, -best)
			unmake(s, cell, seat)
			if s.nodes > HARD_NODES then
				return choice -- a half-finished depth proves nothing
			end
			if value > best then
				best, bestCell = value, cell
			end
		end
		choice = bestCell
		if math.abs(best) >= WIN then
			break
		end
		local found = table.find(order, choice)
		if found then
			table.remove(order, found)
			table.insert(order, 1, choice)
		end
	end
	return choice
end

local function choose(s: Search, board: string, seat: number, level: string, rng: any): number
	local moves, wins, blocks = scan(s, seat)
	-- An empty board, or a lone opening stone.
	if #moves == 0 then
		local middle = (CELLS + 1) // 2
		return if s.stones[middle] == 0 then middle else rng:int(1, CELLS)
	end
	-- Break ties differently each game; openings vary most.
	local stones = 0
	for _, stone in s.stones do
		stones += if stone ~= 0 then 1 else 0
	end
	local noise = if level == "medium" then 25 elseif stones < 5 then 16 else 3
	for _, move in moves do
		move.score += rng:int(0, noise)
	end
	table.sort(moves, byScore)

	local open: { Move } = {}
	for _, move in moves do
		if Rules.open(board, move.cell) then
			table.insert(open, move)
		end
	end

	if level == "easy" then
		if wins[1] and rng:chance(0.8) then
			return wins[1]
		elseif blocks[1] and rng:chance(0.65) then
			return blocks[1]
		elseif rng:chance(0.45) then
			return open[rng:int(1, math.min(4, #open))].cell
		end
		-- Anywhere right beside a stone.
		local beside: { number } = {}
		for _, move in open do
			local column, row = (move.cell - 1) % SIZE, (move.cell - 1) // SIZE
			for _, other in neighbours[move.cell] do
				local c, r = (other - 1) % SIZE, (other - 1) // SIZE
				if s.stones[other] ~= 0 and math.abs(c - column) <= 1 and math.abs(r - row) <= 1 then
					table.insert(beside, move.cell)
					break
				end
			end
		end
		return rng:pick(if #beside > 0 then beside else { open[1].cell })
	end

	local must = wins[1] or blocks[1]
	if must then
		return must
	end
	if level == "medium" then
		return open[1].cell
	end
	return forced(s, seat, 10) or deepen(s, open, seat)
end

function Cpu.next(state: Rules.State, seat: number, level: string, rng: any, _now: number): (number, any?)
	local wait = rng:range(0.5, 1.1)
	return wait, { cell = choose(load(state.board), state.board, seat, level, rng) }
end

return Rounds.cpu(Cpu)
