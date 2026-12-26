--!strict
-- Builds a small crossword from the everyday words a wheel of letters can spell.
local Rng = require("../../Rng")
local Common = require("../Anagrams/Common")
local Six = require("../Anagrams/Bases")
local Five = require("../WordGuess/Answers")
local Seven = require("./Bases")

-- x and y count from 1. These are public; the words are not.
export type Slot = { x: number, y: number, down: boolean, len: number }
export type Grid = {
	letters: string, -- the wheel, in the order shown
	cols: number,
	rows: number,
	slots: { Slot },
	words: { string }, -- words[i] fills slots[i]
}

local Grid = {}

-- Wide rather than tall: the wheel needs the height of a phone.
Grid.COLS, Grid.ROWS = 9, 5

local words: { string } = {} -- every word a grid may hold
local bases: { [number]: { string } } = { [5] = {}, [6] = {}, [7] = {} }
do
	local seen: { [string]: boolean } = {}
	local function add(word: string)
		if not seen[word] then
			seen[word] = true
			table.insert(words, word)
		end
	end
	for word in string.gmatch(Common, "%a+") do
		add(word :: string)
	end
	for _, word in Five do
		add(word)
		table.insert(bases[5], word)
	end
	for word in string.gmatch(Six, "%a+") do
		add(word :: string)
		table.insert(bases[6], word :: string)
	end
	for word in string.gmatch(Seven, "%a+") do
		add(word :: string)
		table.insert(bases[7], word :: string)
	end
end

local function counts(letters: string): { number }
	local have = table.create(26, 0)
	for i = 1, #letters do
		have[string.byte(letters, i) - 96] += 1
	end
	return have
end

-- Every everyday word these letters can spell, each letter used once.
function Grid.fitting(letters: string): { string }
	local have = counts(letters)
	local out = {}
	local used = table.create(26, 0)
	for _, word in words do
		local i = 1
		while i <= #word do
			local code = string.byte(word, i) - 96
			if used[code] == have[code] then
				break
			end
			used[code] += 1
			i += 1
		end
		if i > #word then
			table.insert(out, word)
		end
		for k = 1, i - 1 do
			used[string.byte(word, k) - 96] -= 1
		end
	end
	return out
end

function Grid.key(letters: string): string
	local list = string.split(letters, "")
	table.sort(list)
	return table.concat(list)
end

type Placed = { word: string, x: number, y: number, down: boolean }
type Cells = { [number]: { letter: string, across: boolean, down: boolean } }

local function at(x: number, y: number): number
	return y * 64 + x
end

-- May `word` start at x, y? It must cross something, and may touch nothing else.
local function allowed(cells: Cells, word: string, x: number, y: number, down: boolean): boolean
	local dx, dy = if down then 0 else 1, if down then 1 else 0
	if cells[at(x - dx, y - dy)] or cells[at(x + dx * #word, y + dy * #word)] then
		return false
	end
	local crosses = 0
	for i = 1, #word do
		local cx, cy = x + dx * (i - 1), y + dy * (i - 1)
		local cell = cells[at(cx, cy)]
		if cell then
			if cell.letter ~= string.sub(word, i, i) or (if down then cell.down else cell.across) then
				return false
			end
			crosses += 1
		elseif cells[at(cx + dy, cy + dx)] or cells[at(cx - dy, cy - dx)] then
			return false
		end
	end
	return crosses > 0 and crosses < #word
end

local function write(cells: Cells, p: Placed)
	for i = 1, #p.word do
		local key = at(p.x + (if p.down then 0 else i - 1), p.y + (if p.down then i - 1 else 0))
		local cell = cells[key] or { letter = string.sub(p.word, i, i), across = false, down = false }
		if p.down then
			cell.down = true
		else
			cell.across = true
		end
		cells[key] = cell
	end
end

-- The base word across the middle, then others wherever they keep the grid
-- smallest.
local function weave(
	rng: Rng.Rng,
	base: string,
	pool: { string },
	target: number
): ({ Placed }, number, number)
	local cells: Cells = {}
	local placed: { Placed } = { { word = base, x = 20, y = 20, down = false } }
	write(cells, placed[1])
	local left, right, top, bottom = 20, 19 + #base, 20, 20
	for _, word in rng:shuffle(pool) do
		if #placed == target then
			break
		end
		local choice: Placed? = nil
		local best = math.huge
		for _, other in placed do
			for j = 1, #other.word do
				for i = 1, #word do
					if string.byte(word, i) ~= string.byte(other.word, j) then
						continue
					end
					local down = not other.down
					local x = if down then other.x + j - 1 else other.x - (i - 1)
					local y = if down then other.y - (i - 1) else other.y + j - 1
					local ex = if down then x else x + #word - 1
					local ey = if down then y + #word - 1 else y
					local wide = math.max(right, ex) - math.min(left, x) + 1
					local tall = math.max(bottom, ey) - math.min(top, y) + 1
					local score = wide * tall + rng:float()
					if
						score < best
						and wide <= Grid.COLS
						and tall <= Grid.ROWS
						and allowed(cells, word, x, y, down)
					then
						choice, best = { word = word, x = x, y = y, down = down }, score
					end
				end
			end
		end
		if choice then
			table.insert(placed, choice)
			write(cells, choice)
			left = math.min(left, choice.x)
			top = math.min(top, choice.y)
			right = math.max(right, choice.x + (if choice.down then 0 else #word - 1))
			bottom = math.max(bottom, choice.y + (if choice.down then #word - 1 else 0))
		end
	end
	for _, p in placed do
		p.x -= left - 1
		p.y -= top - 1
	end
	return placed, right - left + 1, bottom - top + 1
end

-- One grid takes a few milliseconds, and they are made one at a time as a player
-- reaches them, so there is nothing to yield for (the server must not).
-- size: letters on the wheel. used: keys of wheels already dealt this match.
function Grid.generate(rng: Rng.Rng, size: number, used: { [string]: boolean }?): Grid
	local target = size - 1 -- 4, 5 or 6 words
	local best: { Placed }? = nil
	local bestBase, bestCols, bestRows = "", 0, 0
	for _ = 1, 40 do
		local base: string = rng:pick(bases[size])
		if used and used[Grid.key(base)] then
			continue
		end
		local pool = {}
		for _, word in Grid.fitting(base) do
			if word ~= base then
				table.insert(pool, word)
			end
		end
		if #pool < target then
			continue
		end
		local placed, cols, rows = weave(rng, base, pool, target)
		if not best or #placed > #best then
			best, bestBase, bestCols, bestRows = placed, base, cols, rows
		end
		if #placed == target then
			break
		end
	end

	local list = assert(best, "no grid")
	-- Reading order, so the slots say nothing about which word came first.
	table.sort(list, function(a: Placed, b: Placed)
		if a.y ~= b.y then
			return a.y < b.y
		elseif a.x ~= b.x then
			return a.x < b.x
		end
		return b.down and not a.down
	end)
	local slots, answers = {}, {}
	for i, p in list do
		slots[i] = { x = p.x, y = p.y, down = p.down, len = #p.word }
		answers[i] = p.word
	end
	local letters = bestBase
	local faces = string.split(bestBase, "")
	-- Never start with the long word already spelled round the wheel.
	while letters == bestBase do
		letters = table.concat(rng:shuffle(faces))
	end
	return { letters = letters, cols = bestCols, rows = bestRows, slots = slots, words = answers }
end

return Grid
