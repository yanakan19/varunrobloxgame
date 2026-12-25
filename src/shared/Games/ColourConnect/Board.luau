--!strict
-- Makes boards. A path through every square is stirred at random and cut into
-- pieces, one to a colour, so every board can be solved with every square
-- filled. Cells are 1 .. size*size, left to right, then down.
local Rng = require("../../Rng")

export type Board = {
	size: number,
	dots: { { number } }, -- per colour, its two squares
	solution: { { number } }, -- per colour, one way to join them. Never leaves the server
}

local Board = {}

Board.COLOURS = 8
Board.SHORTEST = 3 -- squares in a line

-- Colours on a board of each size.
local PIECES: { [number]: { number } } = { [5] = { 4, 5 }, [6] = { 5, 7 }, [7] = { 6, 8 } }
local CANDIDATES = 6 -- boards looked at for one with a single solution
local NODES = 1200 -- search steps allowed on each, so no board takes long

local cache: { [number]: { { number } } } = {}

function Board.neighbours(size: number): { { number } }
	local made = cache[size]
	if not made then
		made = {}
		for cell = 1, size * size do
			local column, row = (cell - 1) % size, (cell - 1) // size
			local list = {}
			if row > 0 then
				table.insert(list, cell - size)
			end
			if column > 0 then
				table.insert(list, cell - 1)
			end
			if column < size - 1 then
				table.insert(list, cell + 1)
			end
			if row < size - 1 then
				table.insert(list, cell + size)
			end
			made[cell] = list
		end
		cache[size] = made
	end
	return made :: { { number } }
end

local function reverse(list: { number }, from: number, to: number)
	while from < to do
		list[from], list[to] = list[to], list[from]
		from += 1
		to -= 1
	end
end

-- Stirs a path through every square: join an end to a neighbour and cut the loop
-- that makes ("backbite").
local function stir(path: { number }, near: { { number } }, rng: any, times: number)
	for _ = 1, times do
		if rng:chance(0.5) then
			reverse(path, 1, #path)
		end
		local head = path[1]
		local other = rng:pick(near[head])
		local at = table.find(path, other) :: number
		if at > 2 then
			reverse(path, 1, at - 1)
		end
	end
end

-- Cuts the path where a line would run along itself, then until there are enough
-- colours. nil if the pieces come out too short, too many or too dull.
local function cut(path: { number }, size: number, rng: any): { { number } }?
	local near = Board.neighbours(size)
	local low, high = PIECES[size][1], PIECES[size][2]
	local pieces: { { number } } = {}
	local piece: { number } = {}
	local inside: { [number]: boolean } = {}
	for _, cell in path do
		local last = piece[#piece]
		for _, other in near[cell] do
			if inside[other] and other ~= last then
				table.insert(pieces, piece)
				piece, inside = {}, {}
				break
			end
		end
		table.insert(piece, cell)
		inside[cell] = true
	end
	table.insert(pieces, piece)
	for _, each in pieces do
		if #each < Board.SHORTEST then
			return nil
		end
	end
	if #pieces > high then
		return nil
	end
	local wanted = rng:int(math.max(low, #pieces), high)
	while #pieces < wanted do
		local longest = 1
		for i, each in pieces do
			if #each > #pieces[longest] then
				longest = i
			end
		end
		local whole = pieces[longest]
		if #whole < 2 * Board.SHORTEST then
			break
		end
		local at = rng:int(Board.SHORTEST, #whole - Board.SHORTEST)
		pieces[longest] = table.move(whole, 1, at, 1, {})
		table.insert(pieces, table.move(whole, at + 1, #whole, 1, {}))
	end
	if #pieces < low then
		return nil
	end
	local straight = 0
	for _, each in pieces do
		local step = each[2] - each[1]
		local bent = false
		for i = 3, #each do
			bent = bent or each[i] - each[i - 1] ~= step
		end
		straight += if bent then 0 else 1
	end
	return if straight <= 2 then pieces else nil
end

-- How many ways there are to fill the board, stopping at two. Lines that run
-- along themselves are not counted. nil when the step allowance ran out.
function Board.solutions(size: number, dots: { { number } }, allowance: number): number?
	local near = Board.neighbours(size)
	local cells, colours = size * size, #dots
	local owner = table.create(cells, 0)
	local head, goal, done = {}, {}, {}
	for colour, pair in dots do
		head[colour], goal[colour], done[colour] = pair[1], pair[2], false
		owner[pair[1]], owner[pair[2]] = colour, colour
	end
	local free = cells - 2 * colours
	local open = colours
	local found, nodes = 0, 0
	local region = table.create(cells, 0)
	local stack = table.create(cells, 0)
	local tip = table.create(cells, false) -- a square a line can still be joined to

	-- Every empty square must still be able to have a line through it, and every
	-- line still open must be able to reach its dot.
	local function hopeful(): boolean
		table.clear(tip)
		for i = 1, cells do
			tip[i] = false
		end
		for colour = 1, colours do
			if not done[colour] then
				tip[head[colour]], tip[goal[colour]] = true, true
			end
		end
		for i = 1, cells do
			region[i] = 0
		end
		local regions = 0
		for start = 1, cells do
			if owner[start] ~= 0 then
				continue
			end
			local ways = 0
			for _, other in near[start] do
				if owner[other] == 0 or tip[other] then
					ways += 1
				end
			end
			if ways < 2 then
				return false
			end
			if region[start] == 0 then
				regions += 1
				region[start] = regions
				local count = 1
				stack[1] = start
				while count > 0 do
					local cell = stack[count]
					count -= 1
					for _, other in near[cell] do
						if owner[other] == 0 and region[other] == 0 then
							region[other] = regions
							count += 1
							stack[count] = other
						end
					end
				end
			end
		end
		local served = 0 -- bits, one per region that some line can pass through
		for colour = 1, colours do
			if done[colour] then
				continue
			end
			local from, to = head[colour], goal[colour]
			local reaches = table.find(near[from], to) ~= nil
			for _, a in near[from] do
				local id = region[a]
				if id > 0 then
					for _, b in near[to] do
						if region[b] == id then
							reaches = true
							served = bit32.bor(served, bit32.lshift(1, id - 1))
						end
					end
				end
			end
			if not reaches then
				return false
			end
		end
		return regions > 31 or served == bit32.lshift(1, regions) - 1
	end

	local function touches(cell: number, colour: number): boolean
		for _, other in near[cell] do
			if owner[other] == colour and other ~= head[colour] and other ~= goal[colour] then
				return true
			end
		end
		return false
	end

	local function search(): boolean -- false to give up
		nodes += 1
		if nodes > allowance then
			return false
		end
		if open == 0 then
			if free == 0 then
				found += 1
			end
			return true
		end
		-- the line with the fewest ways to go
		local pick, fewest = 0, 9
		local moves: { number } = {}
		for colour = 1, colours do
			if done[colour] then
				continue
			end
			local list = {}
			for _, other in near[head[colour]] do
				if other == goal[colour] then
					list = { other } -- beside its dot, a line must take it
					break
				elseif owner[other] == 0 and not touches(other, colour) then
					table.insert(list, other)
				end
			end
			if #list < fewest then
				pick, fewest, moves = colour, #list, list
			end
		end
		local from = head[pick]
		for _, to in moves do
			if to == goal[pick] then
				done[pick] = true
				open -= 1
				local going = not hopeful() or search()
				done[pick] = false
				open += 1
				if not going then
					return false
				end
			else
				owner[to], head[pick] = pick, to
				free -= 1
				local going = not hopeful() or search()
				owner[to], head[pick] = 0, from
				free += 1
				if not going then
					return false
				end
			end
			if found >= 2 then
				break
			end
		end
		return true
	end

	local whole = search()
	return if whole or found >= 2 then found else nil
end

-- The same seed gives the same board everywhere.
function Board.generate(seed: number, size: number): Board
	local rng = Rng.new(seed)
	for _ = 1, 8 do
		rng:float() -- neighbouring seeds start out alike
	end
	local near = Board.neighbours(size)
	local path = {}
	for row = 0, size - 1 do
		for column = 0, size - 1 do
			table.insert(path, row * size + 1 + (if row % 2 == 0 then column else size - 1 - column))
		end
	end
	stir(path, near, rng, size * size * 8)

	local spare: Board? = nil
	local looked = 0
	while true do
		stir(path, near, rng, size * 2)
		local pieces = cut(path, size, rng)
		if not pieces then
			continue
		end
		rng:shuffle(pieces)
		local dots = {}
		for colour, each in pieces do
			dots[colour] = { each[1], each[#each] }
		end
		local board = { size = size, dots = dots, solution = pieces }
		local count = Board.solutions(size, dots, NODES)
		if count == 1 then
			return board
		end
		spare = spare or board
		looked += 1
		if looked >= CANDIDATES then
			return spare :: Board
		end
	end
end

-- Whether `lines` (one list of squares for each colour) solves the board. Safe on
-- anything a client sends.
function Board.solves(board: Board, lines: unknown): boolean
	if type(lines) ~= "table" then
		return false
	end
	local list = lines :: any
	local size, dots = board.size, board.dots
	if #list ~= #dots then
		return false
	end
	local near = Board.neighbours(size)
	local used: { [number]: boolean } = {}
	local filled = 0
	for colour, pair in dots do
		local line = list[colour]
		if type(line) ~= "table" or #line < 2 or filled + #line > size * size then
			return false
		end
		for i, cell in ipairs(line) do
			if type(cell) ~= "number" or not near[cell] or used[cell] then
				return false
			end
			if i > 1 and not table.find(near[line[i - 1]], cell) then
				return false
			end
			used[cell] = true
			filled += 1
		end
		local first, last = line[1], line[#line]
		if not (first == pair[1] and last == pair[2]) and not (first == pair[2] and last == pair[1]) then
			return false
		end
	end
	return filled == size * size
end

return Board
