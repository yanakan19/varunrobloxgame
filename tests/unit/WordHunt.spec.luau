local Board = require("../../src/shared/Games/WordHunt/Board")
local Cpu = require("../../src/shared/Games/WordHunt/Cpu")
local Rules = require("../../src/shared/Games/WordHunt/Rules")
local Dictionary = require("../../src/shared/Words/Dictionary")
local t = require("./t")

local function fixed()
	local s = Rules.new(1, 1)
	s.letters = "catsxxxxxxxxxxxx"
	return s
end

t.test("paths must be 3 to 8 touching cells, none twice", function()
	local s = fixed()
	t.rejectsHostile(Rules, s, 1)
	local bad = {
		{},
		{ 1, 2 },
		{ 1, 2, 3, 4, 8, 7, 6, 5, 9 },
		{ 1, 2, 1 },
		{ 1, 3, 4 },
		{ 4, 5, 6 }, -- wraps from one row to the next
		{ 0, 1, 2 },
		{ 15, 16, 17 },
		{ 1, 2, 2.5 },
		{ 1, 2, "3" },
		{ 1, 2, {} },
		{ 1, 2, 0 / 0 },
		{ 1, [3] = 3, [4] = 4 },
		{ a = 1, b = 2, c = 3 },
	}
	for i, path in bad do
		t.ok(Rules.validate(s, 1, { path = path }, 1) == false, "accepted path " .. i)
	end
	for _, path in { "123", 5, true } do
		t.ok(not Rules.validate(s, 1, { path = path }, 1))
	end
	t.ok(Rules.validate(s, 1, { path = { 1, 2, 3 } }, 1))
	t.ok(Rules.validate(s, 1, { path = { 1, 6, 3, 8, 7, 2, 5, 9 } }, 1), "diagonals")
	t.ok(not Rules.validate(s, 1, { path = { 1, 2, 3 } }, 81), "after time")
end)

t.test("found, already and unknown, and both may take the same word", function()
	local s = fixed()
	local events = Rules.apply(s, 1, { path = { 1, 2, 3 } }, 1)
	t.eq(events, { { kind = "found", seat = 1, only = 1, word = "cat", points = 100 } })
	t.eq(Rules.apply(s, 1, { path = { 1, 2, 3 } }, 2)[1].kind, "already")
	t.eq(Rules.apply(s, 1, { path = { 3, 2, 1 } }, 3)[1].kind, "unknown")
	t.eq(Rules.apply(s, 2, { path = { 1, 2, 3 } }, 4)[1].kind, "found")
	Rules.apply(s, 2, { path = { 1, 2, 3, 4 } }, 5)
	t.eq(s.score, { 100, 500 })
	Rules.finish(s, 80)
	t.eq(Rules.result(s), { winner = 2, reason = "points", score = { 100, 500 } })
end)

t.test("longer words score far more", function()
	local points = {}
	for length = 3, 8 do
		table.insert(points, Rules.points(string.rep("a", length)))
	end
	t.eq(points, { 100, 400, 800, 1400, 1800, 2200 })
end)

t.test("words stay private until the end, then the best missed ones show", function()
	local s = Rules.new(5, 1)
	Rules.apply(s, 1, { path = s.paths[1] }, 1)
	local view = Rules.view(s, 2)
	t.serialisable(view)
	t.eq(view.theirCount, 1)
	t.eq(view.theirs, nil)
	t.eq(view.missed, nil)
	t.eq(view.found, {})
	t.eq((view :: any).words, nil)
	Rules.finish(s, 80)
	local after = Rules.view(s, 2)
	t.eq(after.theirs, Rules.shown({ s.words[1] }))
	t.eq(#after.missed, 8)
	t.ok(#after.missed[1] >= 4 and not table.find(after.missed, s.words[1]))
	t.eq(Rules.shown(after.missed), after.missed)
	-- A dictionary word that is not an everyday one stays with whoever typed it.
	t.eq(Rules.shown({ "cat", "aah" }), { "cat" })
end)

t.test("fifty boards: enough words, long ones, all traceable, nothing rude, fast", function()
	local total, slowest = 0, 0
	for seed = 1, 50 do
		local started = os.clock()
		local s = Rules.new(seed, 1)
		local took = os.clock() - started
		total += took
		slowest = math.max(slowest, took)
		t.ok(#s.letters == 16)
		t.ok(#s.words >= 60 and #s.words <= 250, `seed {seed} has {#s.words} words`)
		t.ok(not Board.rude(s.letters))
		local long, seen = 0, {}
		for i, word in s.words do
			long += if #word >= 6 then 1 else 0
			t.ok(not seen[word] and Dictionary.has(word))
			seen[word] = true
			t.ok(Rules.validate(s, 1, { path = s.paths[i] }, 0), "bad path for " .. word)
			t.eq(Board.spell(s.letters, s.paths[i]), word)
		end
		t.ok(long >= 3, `seed {seed} has {long} long words`)
	end
	print(`new(): average {math.floor(total * 20)} ms, slowest {math.floor(slowest * 1000)} ms`)
	t.ok(slowest < 0.15)
	t.eq(Rules.new(9, 1).letters, Rules.new(9, 1).letters)
end)

t.test("the solver misses nothing a plain search finds", function()
	local s = Rules.new(3, 1)
	local found = {}
	local path = {}
	local function walk(cell)
		table.insert(path, cell)
		local word = Board.spell(s.letters, path)
		if #path >= 3 and Dictionary.has(word) then
			found[word] = true
		end
		if #path < 6 then
			for next = 1, 16 do
				if Board.touching(cell, next) and not table.find(path, next) then
					walk(next)
				end
			end
		end
		table.remove(path)
	end
	for cell = 1, 16 do
		walk(cell)
	end
	for word in found do
		t.ok(table.find(s.words, word), "solver missed " .. word)
	end
end)

t.test("rude words cannot be traced", function()
	-- Letter codes, so the word is not written here.
	local word = string.char(102, 117, 99, 107)
	t.ok(Board.rude(word .. string.rep("e", 12)))
	t.ok(not Board.rude(string.rep("e", 16)))
end)

t.test("the CPU levels find more and longer words the stronger they are", function()
	local totals = {}
	for _, level in { "easy", "medium", "hard" } do
		local count, points, longest = 0, 0, 0
		for seed = 1, 8 do
			local s = Rules.new(seed, 1)
			local rng = require("../../src/shared/Rng").new(seed)
			local now = 0
			while true do
				local wait, action = Cpu.next(s, 1, level, rng, now)
				now += wait
				if now >= 80 then
					break
				end
				t.ok(Rules.validate(s, 1, action, now))
				t.eq(Rules.apply(s, 1, action, now)[1].kind, "found")
			end
			count += #s.found[1]
			points += s.score[1]
			for _, w in s.found[1] do
				longest = math.max(longest, #w)
			end
		end
		totals[level] = points / 8
		print(`{level}: {count / 8} words, {points / 8} points, longest {longest}`)
		local low, high = table.unpack(({ easy = { 8, 13 }, medium = { 18, 26 }, hard = { 35, 46 } })[level])
		t.ok(count / 8 >= low and count / 8 <= high, level .. " found " .. count / 8)
	end
	t.ok(totals.medium > totals.easy * 2 and totals.hard > totals.medium * 2)
end)

t.test("CPU against CPU finishes and hard wins", function()
	local wins = 0
	for seed = 1, 6 do
		wins += if t.playout(Rules, Cpu, { "hard", "easy" }, seed).winner == 1 then 1 else 0
	end
	t.eq(wins, 6)
end)

t.test("solo: seat 1 alone, ends at time, best is its points", function()
	local s = Rules.new(1, 1, { solo = true })
	s.letters = "catsxxxxxxxxxxxx"
	t.ok(not Rules.validate(s, 2, { path = { 1, 2, 3 } }, 1))
	t.ok(Rules.validate(s, 1, { path = { 1, 2, 3 } }, 1))
	t.eq(Rules.best(s, 1), nil)
	Rules.apply(s, 1, { path = { 1, 2, 3 } }, 1)
	Rules.finish(s, 80)
	t.eq(Rules.result(s), { winner = 1, reason = "points", score = { 100, 0 } })
	t.eq(Rules.best(s, 1), 100)
	local view = Rules.view(s, 1)
	t.eq({ view.solo, view.theirs, view.theirCount }, { true })
	t.eq(view.score, { 100, 0 })
end)

t.done()
