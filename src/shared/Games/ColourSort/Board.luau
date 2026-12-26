--!strict
-- Puzzles of coloured nuts on bolts. A bolt is a list of colours from the bottom
-- up, four at most. A deal is only kept once the solver has finished it.
local Breathe = require("../../Breathe")
local Rng = require("../../Rng")

export type Bolts = { { number } }
export type Move = { from: number, to: number }

local Board = {}

Board.HIGH = 4
Board.SPARE = 2
Board.COLOURS = 7

local TRIED = 4000 -- positions the solver looks at before giving up on a deal

-- How many nuts of one colour lie on top.
function Board.run(bolt: { number }): number
	local count = 0
	for i = #bolt, 1, -1 do
		if bolt[i] ~= bolt[#bolt] then
			break
		end
		count += 1
	end
	return count
end

function Board.full(bolt: { number }): boolean
	return #bolt == Board.HIGH and Board.run(bolt) == Board.HIGH
end

-- How many nuts a move would carry; 0 when it may not be made.
function Board.count(bolts: Bolts, from: number, to: number): number
	local a, b = bolts[from], bolts[to]
	if from == to or not a or not b or #a == 0 or (#b > 0 and b[#b] ~= a[#a]) then
		return 0
	end
	return math.min(Board.run(a), Board.HIGH - #b)
end

function Board.move(bolts: Bolts, from: number, to: number): number
	local count = Board.count(bolts, from, to)
	for _ = 1, count do
		table.insert(bolts[to], table.remove(bolts[from]) :: number)
	end
	return count
end

function Board.copy(bolts: Bolts): Bolts
	local out = {}
	for i, bolt in bolts do
		out[i] = table.clone(bolt)
	end
	return out
end

function Board.finished(bolts: Bolts): number
	local count = 0
	for _, bolt in bolts do
		count += if Board.full(bolt) then 1 else 0
	end
	return count
end

function Board.solved(bolts: Bolts): boolean
	for _, bolt in bolts do
		if #bolt > 0 and not Board.full(bolt) then
			return false
		end
	end
	return true
end

-- A move that changes anything: tipping a bolt of one colour into an empty one
-- only swaps the two over.
local function useful(bolts: Bolts, from: number, to: number): boolean
	local count = Board.count(bolts, from, to)
	return count > 0 and not (#bolts[to] == 0 and count == #bolts[from])
end

function Board.stuck(bolts: Bolts): boolean
	for from = 1, #bolts do
		for to = 1, #bolts do
			if useful(bolts, from, to) then
				return false
			end
		end
	end
	return true
end

-- The bolts in a fixed order, so two positions that differ only in where the
-- bolts stand count as one.
function Board.key(bolts: Bolts): string
	local parts = {}
	for i, bolt in bolts do
		parts[i] = table.concat(bolt)
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

-- The moves that finish these bolts, or nil if none were found.
function Board.solve(start: Bolts): { Move }?
	local bolts = Board.copy(start)
	local seen: { [string]: boolean } = {}
	local path: { Move } = {}
	local tried = 0

	local function search(): boolean
		if Board.solved(bolts) then
			return true
		end
		local key = Board.key(bolts)
		if seen[key] or tried >= TRIED then
			return false
		end
		seen[key] = true
		tried += 1
		if tried % 200 == 0 then
			Breathe()
		end
		-- Moves onto a colour first, then into an empty bolt.
		for pass = 1, 2 do
			local emptyTried: { [number]: boolean } = {}
			for from = 1, #bolts do
				if Board.full(bolts[from]) then
					continue
				end
				for to = 1, #bolts do
					local empty = #bolts[to] == 0
					if empty ~= (pass == 2) or emptyTried[from] or not useful(bolts, from, to) then
						continue
					end
					if empty then
						emptyTried[from] = true -- one empty bolt is as good as another
					end
					local count = Board.move(bolts, from, to)
					table.insert(path, { from = from, to = to })
					if search() then
						return true
					end
					table.remove(path)
					for _ = 1, count do
						table.insert(bolts[from], table.remove(bolts[to]) :: number)
					end
				end
			end
		end
		return false
	end

	return if search() then path else nil
end

-- A shuffled deal onto `colours` bolts, two left empty, that the solver has
-- finished and that has no bolt already full.
function Board.generate(seed: number, colours: number): Bolts
	local rng = Rng.new(seed)
	for _ = 1, 8 do
		rng:float() -- neighbouring seeds start out alike
	end
	while true do
		local nuts = {}
		for colour = 1, colours do
			for _ = 1, Board.HIGH do
				table.insert(nuts, colour)
			end
		end
		rng:shuffle(nuts)
		local bolts: Bolts = {}
		for i = 1, colours do
			bolts[i] = table.move(nuts, (i - 1) * Board.HIGH + 1, i * Board.HIGH, 1, {})
		end
		for i = colours + 1, colours + Board.SPARE do
			bolts[i] = {}
		end
		if Board.finished(bolts) == 0 and Board.solve(bolts) then
			return bolts
		end
	end
end

return Board
