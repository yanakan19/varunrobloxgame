--!strict
-- Picks six letters and lists the everyday words they can spell, each letter once.
local Rng = require("../../Rng")
local Dictionary = require("../../Words/Dictionary")
local Bases = require("./Bases")
local Common = require("./Common")
local Unspellable = require("../../Words/Unspellable")

export type Board = { letters: string, words: { string } }

local Board = {}

local bases: { string } = {}
for word in string.gmatch(Bases, "%a+") do
	table.insert(bases, word :: string)
end

Board.bases = bases

local common: { [string]: boolean } = {}
for word in string.gmatch(Common, "%a+") do
	common[word :: string] = true
end

local function count(letters: string): { number }
	local counts = table.create(26, 0)
	for i = 1, #letters do
		counts[string.byte(letters, i) - 96] += 1
	end
	return counts
end

-- Can `word` be made from `letters`? Lower case only.
function Board.fits(letters: string, word: string): boolean
	local left = count(letters)
	for i = 1, #word do
		local code = string.byte(word, i) - 96
		if code < 1 or code > 26 or left[code] == 0 then
			return false
		end
		left[code] -= 1
	end
	return true
end

-- Every dictionary word of 3 to 6 letters on these letters. One pass over the
-- dictionary that gives up on a word at its first missing letter: a few ms.
function Board.solve(letters: string): { string }
	local have = count(letters)
	local used = table.create(26, 0)
	local words: { string } = {}
	for size = 3, 6 do
		local block = Dictionary.block(size)
		for offset = 0, #block - size, size do
			local i = 1
			while i <= size do
				local code = string.byte(block, offset + i) - 96
				if used[code] == have[code] then
					break
				end
				used[code] += 1
				i += 1
			end
			if i > size then
				table.insert(words, string.sub(block, offset + 1, offset + size))
			end
			for k = 1, i - 1 do
				used[string.byte(block, offset + k) - 96] -= 1
			end
		end
	end
	return words
end

-- Do the tiles, read in a row, spell something we never want to see?
function Board.rude(letters: string): boolean
	for from = 1, #letters do
		local code = 0
		for at = from, #letters do
			code = code * 27 + string.byte(letters, at) - 96
			if Unspellable[code] then
				return true
			end
		end
	end
	return false
end

function Board.generate(rng: Rng.Rng): Board
	local base = rng:pick(bases)
	local faces = string.split(base, "")
	local letters = base
	-- Never start with the six-letter word already spelled out, or with a word
	-- we never want to see across the tiles.
	while table.find(bases, letters) or Board.rude(letters) do
		letters = table.concat(rng:shuffle(faces))
	end
	local words = {}
	for _, word in Board.solve(letters) do
		if common[word] then
			table.insert(words, word)
		end
	end
	return { letters = letters, words = words }
end

return Board
