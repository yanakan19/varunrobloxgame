local Board = require("../../src/shared/Games/Anagrams/Board")
local Cpu = require("../../src/shared/Games/Anagrams/Cpu")
local Rules = require("../../src/shared/Games/Anagrams/Rules")
local Dictionary = require("../../src/shared/Words/Dictionary")
local Unspellable = require("../../src/shared/Words/Unspellable")
local Rng = require("../../src/shared/Rng")
local t = require("./t")

local function fixed(options)
	local s = Rules.new(1, 1, options)
	s.letters = "stroke"
	s.words = Board.solve(s.letters)
	return s
end

t.test("six letters: a six-letter word, 25 to 90 words, nothing rude", function()
	t.ok(#Board.bases >= 200, "too few bases")
	local slowest, fewest, most = 0, 999, 0
	for _, base in Board.bases do
		local started = os.clock()
		local words = Board.solve(base)
		slowest = math.max(slowest, os.clock() - started)
		fewest, most = math.min(fewest, #words), math.max(most, #words)
		t.ok(#words >= 25 and #words <= 90, `{base} has {#words}`)
		t.ok(table.find(words, base), base .. " is not a word")
		local function walk(code, rest)
			for i = 1, #rest do
				local nextCode = code * 27 + string.byte(rest, i) - 96
				t.ok(not Unspellable[nextCode], "rude from " .. base)
				walk(nextCode, string.sub(rest, 1, i - 1) .. string.sub(rest, i + 1))
			end
		end
		walk(0, base)
	end
	print(`{#Board.bases} bases, {fewest} to {most} words, slowest solve {math.floor(slowest * 1000)} ms`)
	t.ok(slowest < 0.1)
	for seed = 1, 100 do
		local s = Rules.new(seed, 1)
		t.ok(not Board.rude(s.letters))
		t.ok(#s.letters == 6 and not table.find(Board.bases, s.letters), "dealt spelled out")
		local six = false
		for _, word in s.words do
			t.ok(Dictionary.has(word) and Board.fits(s.letters, word))
			six = six or #word == 6
		end
		t.ok(six)
	end
	t.eq(Rules.new(9, 1).letters, Rules.new(9, 2).letters)
end)

t.test("only words from the tiles, each tile once", function()
	local s = fixed()
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { "to", "strokes", "toot", "zoo", "ROT", "r t", "ro\0", string.rep("s", 10000), 5, {} } do
		t.ok(not Rules.validate(s, 1, { word = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(Rules.validate(s, 1, { word = "stroke" }, 1))
	t.ok(Rules.validate(s, 1, { word = "xxx" }, 1) == false)
	t.ok(not Rules.validate(s, 1, { word = "rot" }, 61), "after time")
end)

t.test("found, already, unknown and points", function()
	local s = fixed()
	t.eq(
		Rules.apply(s, 1, { word = "rot" }, 1),
		{ { kind = "found", seat = 1, only = 1, word = "rot", points = 100 } }
	)
	t.eq(Rules.apply(s, 1, { word = "rot" }, 2)[1].kind, "already")
	t.eq(Rules.apply(s, 1, { word = "kts" }, 3)[1].kind, "unknown")
	Rules.apply(s, 2, { word = "rot" }, 4)
	Rules.apply(s, 2, { word = "stroke" }, 5)
	t.eq(s.score, { 100, 2100 })
	local points = {}
	for length = 3, 6 do
		table.insert(points, Rules.points(string.rep("a", length)))
	end
	t.eq(points, { 100, 400, 1200, 2000 })
	Rules.finish(s, 60)
	t.eq(Rules.result(s), { winner = 2, reason = "points", score = { 100, 2100 } })
	t.eq(Rules.best(s, 2), 2100)
end)

t.test("nothing of theirs or of the full list leaks before the end", function()
	local s = fixed()
	Rules.apply(s, 1, { word = "rot" }, 1)
	local view = Rules.view(s, 2)
	t.serialisable(view)
	t.eq(view.theirCount, 1)
	t.eq(view.theirs, nil)
	t.eq(view.missed, nil)
	t.eq(view.found, {})
	t.eq((view :: any).words, nil)
	Rules.finish(s, 60)
	local after = Rules.view(s, 2)
	t.eq(after.theirs, { "rot" })
	t.eq(#after.missed, 8)
	t.ok(not table.find(after.missed, "rot"))
end)

t.test("solo: seat 2 never acts and seat 1 wins at time up", function()
	local s = fixed({ solo = true })
	t.ok(not Rules.validate(s, 2, { word = "rot" }, 1))
	t.eq(Rules.best(s, 1), nil)
	Rules.apply(s, 1, { word = "rot" }, 1)
	Rules.finish(s, 60)
	t.eq(Rules.result(s), { winner = 1, reason = "points", score = { 100, 0 } })
	t.eq(Rules.best(s, 1), 100)
	local view = Rules.view(s, 1)
	t.eq(view.solo, true)
	t.eq(view.theirs, nil)
	t.eq(view.theirCount, nil)
	t.ok(view.missed)
end)

t.test("the CPU levels are clearly different", function()
	local totals = {}
	for _, level in { "easy", "medium", "hard" } do
		local count, points = 0, 0
		for seed = 1, 30 do
			local s = Rules.new(seed, 1)
			local rng = Rng.new(seed)
			local now = 0
			while true do
				local wait, action = Cpu.next(s, 1, level, rng, now)
				now += wait
				-- Nothing left to find is possible: the list is the everyday words.
				if now >= 60 or not action then
					break
				end
				t.ok(Rules.validate(s, 1, action, now))
				t.eq(Rules.apply(s, 1, action, now)[1].kind, "found")
			end
			count += #s.found[1]
			points += s.score[1]
		end
		totals[level] = points / 30
		print(`{level}: {count / 30} words, {points / 30} points`)
	end
	t.ok(totals.medium > totals.easy * 2 and totals.hard > totals.medium * 1.3)
end)

t.test("CPU against CPU win rates", function()
	for _, pair in { { "medium", "easy" }, { "hard", "medium" }, { "hard", "easy" } } do
		local wins = 0
		for seed = 1, 40 do
			wins += if t.playout(Rules, Cpu, pair, seed).winner == 1 then 1 else 0
		end
		print(`{pair[1]} beats {pair[2]}: {wins}/40`)
		t.ok(wins >= 34)
	end
end)

t.done()
