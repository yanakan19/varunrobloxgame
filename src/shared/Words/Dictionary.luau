--!strict
-- English words of 3 to 8 letters. Each length is one sorted string of fixed-width
-- words, so loading is a single join: nothing to parse, and no table per word.
local Chunks = require("./Chunks")

local blocks: { [number]: string } = {}
for length = 3, 8 do
	local parts = {}
	for _, chunks in Chunks do
		table.insert(parts, chunks[length])
	end
	blocks[length] = table.concat(parts)
end

local Dictionary = {}

-- All words of one length, for code that scans them.
function Dictionary.block(length: number): string
	return blocks[length] or ""
end

-- Lower case only. Safe on any string.
function Dictionary.has(word: string): boolean
	local length = #word
	local block = blocks[length]
	if not block then
		return false
	end
	local low, high = 0, #block // length - 1
	while low <= high do
		local middle = (low + high) // 2
		local found = string.sub(block, middle * length + 1, middle * length + length)
		if found == word then
			return true
		elseif found < word then
			low = middle + 1
		else
			high = middle - 1
		end
	end
	return false
end

return Dictionary
