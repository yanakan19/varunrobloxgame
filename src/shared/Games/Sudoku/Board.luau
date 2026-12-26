--!strict
-- Sudoku grids of 4, 6 and 9: making one with a single answer, and solving it.
-- Cells are a flat array, row by row; 0 is empty.
local Rng = require("../../Rng")

local Board = {}

export type Shape = { size: number, tall: number, wide: number, givens: number, time: number }

-- A box is `tall` rows by `wide` columns. `givens` is what generation aims for.
local SHAPES: { [number]: Shape } = {
	[4] = { size = 4, tall = 2, wide = 2, givens = 7, time = 120 },
	[6] = { size = 6, tall = 2, wide = 3, givens = 16, time = 240 },
	[9] = { size = 9, tall = 3, wide = 3, givens = 34, time = 600 },
}

function Board.shape(size: number): Shape
	return SHAPES[size]
end

-- Counts solutions up to `most`, leaving the first one found in `out`. Always
-- fills the square with the fewest choices next, which keeps it very quick.
local function search(cells: { number }, shape: Shape, most: number, out: { number }?): number
	local size, tall, wide = shape.size, shape.tall, shape.wide
	local rows, columns, boxes = table.create(size, 0), table.create(size, 0), table.create(size, 0)
	local where: { { number } } = {}
	local open: { number } = {}
	for i = 1, size * size do
		local r, c = (i - 1) // size, (i - 1) % size
		where[i] = { r + 1, c + 1, (r // tall) * tall + c // wide + 1 }
		local value = cells[i]
		if value == 0 then
			table.insert(open, i)
		else
			local bit, at = bit32.lshift(1, value - 1), where[i]
			rows[at[1]] += bit
			columns[at[2]] += bit
			boxes[at[3]] += bit
		end
	end
	local work = table.clone(cells)
	local found = 0
	local all = bit32.lshift(1, size) - 1
	local function step(left: number)
		if left == 0 then
			found += 1
			if found == 1 and out then
				table.move(work, 1, size * size, 1, out)
			end
			return
		end
		local best, bestMask, bestCount = 0, 0, math.huge
		for n = 1, left do
			local at = where[open[n]]
			local mask = bit32.band(all, bit32.bnot(bit32.bor(rows[at[1]], columns[at[2]], boxes[at[3]])))
			local count, bits = 0, mask
			while bits ~= 0 do
				bits = bit32.band(bits, bits - 1)
				count += 1
			end
			if count < bestCount then
				best, bestMask, bestCount = n, mask, count
				if count <= 1 then
					break
				end
			end
		end
		local cell = open[best]
		local at = where[cell]
		open[best], open[left] = open[left], cell
		for value = 1, size do
			local bit = bit32.lshift(1, value - 1)
			if bit32.band(bestMask, bit) ~= 0 then
				work[cell] = value
				rows[at[1]] += bit
				columns[at[2]] += bit
				boxes[at[3]] += bit
				step(left - 1)
				rows[at[1]] -= bit
				columns[at[2]] -= bit
				boxes[at[3]] -= bit
				if found >= most then
					break
				end
			end
		end
		work[cell] = 0
		open[best], open[left] = open[left], open[best]
	end
	step(#open)
	return found
end

function Board.count(cells: { number }, size: number, most: number): number
	return search(cells, SHAPES[size], most)
end

function Board.solve(cells: { number }, size: number): { number }
	local out = table.clone(cells)
	search(cells, SHAPES[size], 1, out)
	return out
end

-- The order of rows (or columns): whole bands shuffled, then the lines in each.
local function order(rng: any, size: number, band: number): { number }
	local bands = {}
	for i = 1, size // band do
		bands[i] = i - 1
	end
	rng:shuffle(bands)
	local out = {}
	for _, b in bands do
		local lines = {}
		for i = 1, band do
			lines[i] = b * band + i - 1
		end
		for _, line in rng:shuffle(lines) do
			table.insert(out, line)
		end
	end
	return out
end

-- A puzzle and its only answer, the same for the same seed.
function Board.generate(seed: number, size: number): ({ number }, { number })
	local shape = SHAPES[size]
	local rng = Rng.new(seed)
	for _ = 1, 8 do
		rng:float() -- neighbouring seeds start out alike
	end
	local rows, columns = order(rng, size, shape.tall), order(rng, size, shape.wide)
	local digits = {}
	for i = 1, size do
		digits[i] = i
	end
	rng:shuffle(digits)
	local solution = {}
	for _, r in rows do
		for _, c in columns do
			table.insert(solution, digits[(shape.wide * (r % shape.tall) + r // shape.tall + c) % size + 1])
		end
	end
	local puzzle = table.clone(solution)
	local cells = {}
	for i = 1, size * size do
		cells[i] = i
	end
	local givens = size * size
	for _, cell in rng:shuffle(cells) do
		if givens <= shape.givens then
			break
		end
		puzzle[cell] = 0
		if search(puzzle, shape, 2) == 1 then
			givens -= 1
		else
			puzzle[cell] = solution[cell]
		end
	end
	return puzzle, solution
end

return Board
