--!strict
-- Rolls letter boards and finds every word on them.
local Rng = require("../../Rng")
local Dictionary = require("../../Words/Dictionary")
local Unspellable = require("../../Words/Unspellable")

export type Board = { letters: string, words: { string }, paths: { { number } } }

-- The classic sixteen dice, with the Qu face swapped for an E.
local DICE = {
	"aaeegn",
	"abbjoo",
	"achops",
	"affkps",
	"aoottw",
	"cimotu",
	"deilrx",
	"delrvy",
	"distty",
	"eeghnw",
	"eeinsu",
	"ehrtvw",
	"eiosst",
	"elrtty",
	"himneu",
	"hlnnrz",
}

local Board = {}

local neighbours: { { number } } = {}
for cell = 1, 16 do
	local list = {}
	local x, y = (cell - 1) % 4, (cell - 1) // 4
	for dy = -1, 1 do
		for dx = -1, 1 do
			local nx, ny = x + dx, y + dy
			if (dx ~= 0 or dy ~= 0) and nx >= 0 and nx < 4 and ny >= 0 and ny < 4 then
				table.insert(list, ny * 4 + nx + 1)
			end
		end
	end
	neighbours[cell] = list
end

function Board.touching(a: number, b: number): boolean
	return table.find(neighbours[a], b) ~= nil
end

function Board.spell(letters: string, path: { number }): string
	local parts = {}
	for i, cell in path do
		parts[i] = string.sub(letters, cell, cell)
	end
	return table.concat(parts)
end

-- Can any path of up to six cells spell something we never want to see?
function Board.rude(letters: string): boolean
	local used: { boolean } = table.create(16, false)
	local function walk(cell: number, code: number, length: number): boolean
		code = code * 27 + string.byte(letters, cell) - 96
		if Unspellable[code] then
			return true
		end
		if length == 6 then
			return false
		end
		used[cell] = true
		for _, next in neighbours[cell] do
			if not used[next] and walk(next, code, length + 1) then
				return true
			end
		end
		used[cell] = false
		return false
	end
	for cell = 1, 16 do
		if walk(cell, 0, 1) then
			return true
		end
	end
	return false
end

-- Every dictionary word on the board. Rather than walking every path, it reads
-- the dictionary once and drops a word at its first pair of letters that do not
-- touch, which leaves very few to actually trace.
function Board.solve(letters: string): ({ string }, { { number } })
	local cells: { { number } } = {} -- by letter code 1..26
	for code = 1, 26 do
		cells[code] = {}
	end
	local pairsTouch: { [number]: boolean } = {}
	local code: { number } = {}
	for cell = 1, 16 do
		code[cell] = string.byte(letters, cell) - 96
		table.insert(cells[code[cell]], cell)
	end
	for cell = 1, 16 do
		for _, next in neighbours[cell] do
			pairsTouch[code[cell] * 32 + code[next]] = true
		end
	end

	local words: { string } = {}
	local paths: { { number } } = {}
	local wanted: { number } = {}
	local path: { number } = {}
	local used: { boolean } = table.create(16, false)
	local length = 0

	local function trace(cell: number, at: number): boolean
		path[at] = cell
		if at == length then
			return true
		end
		used[cell] = true
		for _, next in neighbours[cell] do
			if not used[next] and code[next] == wanted[at + 1] and trace(next, at + 1) then
				used[cell] = false
				return true
			end
		end
		used[cell] = false
		return false
	end

	for size = 3, 8 do
		length = size
		local block = Dictionary.block(size)
		for offset = 0, #block - size, size do
			local previous = string.byte(block, offset + 1) - 96
			if #cells[previous] == 0 then
				continue
			end
			wanted[1] = previous
			local possible = true
			for i = 2, size do
				local letter = string.byte(block, offset + i) - 96
				if not pairsTouch[previous * 32 + letter] then
					possible = false
					break
				end
				wanted[i] = letter
				previous = letter
			end
			if possible then
				for _, start in cells[wanted[1]] do
					if trace(start, 1) then
						table.insert(words, string.sub(block, offset + 1, offset + size))
						table.insert(paths, table.move(path, 1, size, 1, {}))
						break
					end
				end
			end
		end
	end
	return words, paths
end

local function roll(rng: Rng.Rng): string
	local faces = {}
	for i, die in rng:shuffle(table.clone(DICE)) do
		local face = rng:int(1, 6)
		faces[i] = string.sub(die, face, face)
	end
	return table.concat(faces)
end

local function long(words: { string }): number
	local count = 0
	for _, word in words do
		count += if #word >= 6 then 1 else 0
	end
	return count
end

-- Rerolls until the board is worth 80 seconds: enough words, a few long ones.
function Board.generate(rng: Rng.Rng): Board
	local best: Board? = nil
	for _ = 1, 60 do
		local letters = roll(rng)
		if Board.rude(letters) then
			continue
		end
		local words, paths = Board.solve(letters)
		if #words >= 60 and #words <= 250 and long(words) >= 3 then
			return { letters = letters, words = words, paths = paths }
		end
		if not best or math.abs(#words - 120) < math.abs(#best.words - 120) then
			best = { letters = letters, words = words, paths = paths }
		end
	end
	return best :: Board
end

return Board
