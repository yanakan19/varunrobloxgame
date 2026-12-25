local Dictionary = require("../../src/shared/Words/Dictionary")
local Answers = require("../../src/shared/Games/WordGuess/Answers")
local t = require("./t")

t.test("everyday words are in", function()
	local sample = "cat dog sun the run jump play tree apple house crane slate water friend school "
		.. "banana garden pencil rabbit monkey kitchen blanket elephant sandwich butter brain grass "
		.. "class assist peacock cocoon spicy twitter shatter peer scatter brass title night classic"
	for word in string.gmatch(sample, "%a+") do
		t.ok(Dictionary.has(word), "missing " .. word)
	end
end)

t.test("nonsense, wrong lengths and upper case are out", function()
	for _, word in { "", "a", "at", "xqzv", "zzz", "Crane", "cr ne", "abcdefghi", "crane1" } do
		t.ok(not Dictionary.has(word), "has " .. word)
	end
end)

-- Stored as letter codes so that no rude word sits in the repo.
t.test("common offensive words and their inflections are out", function()
	local coded = {
		{ 102, 117, 99, 107 },
		{ 102, 117, 99, 107, 105, 110, 103 },
		{ 115, 104, 105, 116 },
		{ 115, 104, 105, 116, 116, 121 },
		{ 99, 117, 110, 116 },
		{ 98, 105, 116, 99, 104, 101, 115 },
		{ 110, 105, 103, 103, 101, 114 },
		{ 102, 97, 103 },
		{ 100, 105, 99, 107 },
		{ 99, 111, 99, 107 },
		{ 112, 101, 110, 105, 115 },
		{ 119, 104, 111, 114, 101 },
		{ 115, 108, 117, 116 },
		{ 112, 111, 114, 110 },
		{ 114, 97, 112, 101, 100 },
		{ 104, 101, 114, 111, 105, 110 },
		{ 98, 97, 115, 116, 97, 114, 100 },
		{ 97, 115, 115 },
		{ 115, 101, 120, 121 },
		{ 116, 105, 116, 115 },
		{ 99, 114, 97, 112 },
		{ 100, 97, 109, 110 },
	}
	for i, codes in coded do
		t.ok(not Dictionary.has(string.char(table.unpack(codes))), "has offensive word number " .. i)
	end
end)

t.test("every block is sorted and fixed width", function()
	for length = 3, 8 do
		local block = Dictionary.block(length)
		t.ok(#block % length == 0 and #block > 0, "bad block " .. length)
		local previous = ""
		for at = 1, #block, length do
			local word = string.sub(block, at, at + length - 1)
			t.ok(word > previous and string.find(word, "^%l+$"), "out of order at " .. word)
			previous = word
		end
	end
end)

t.test("the answer pool is friendly-sized, unique, playable and free of plurals", function()
	t.ok(#Answers >= 600, "only " .. #Answers)
	local seen = {}
	for _, word in Answers do
		t.ok(#word == 5 and Dictionary.has(word), "not a guessable word: " .. word)
		t.ok(not seen[word], "twice: " .. word)
		seen[word] = true
		local plural = string.sub(word, -1) == "s"
			and string.sub(word, -2) ~= "ss"
			and Dictionary.has(string.sub(word, 1, 4))
		t.ok(not plural, "plural: " .. word)
	end
end)

t.done()
