local Cpu = require("../../src/shared/Games/WordCross/Cpu")
local Grid = require("../../src/shared/Games/WordCross/Grid")
local Rules = require("../../src/shared/Games/WordCross/Rules")
local Dictionary = require("../../src/shared/Words/Dictionary")
local Rng = require("../../src/shared/Rng")
local t = require("./t")

-- The wheel letters that spell `word`.
local function path(letters, word)
	local out, used = {}, {}
	for i = 1, #word do
		for at = 1, #letters do
			if not used[at] and string.sub(letters, at, at) == string.sub(word, i, i) then
				used[at] = true
				out[i] = at
				break
			end
		end
		if not out[i] then
			return nil
		end
	end
	return out
end

local function play(s, seat, word, now)
	local grid = s.grids[s.at[seat]]
	local action = { grid = s.at[seat], path = path(grid.letters, word) }
	t.ok(Rules.validate(s, seat, action, now or 1), "illegal " .. word)
	return Rules.apply(s, seat, action, now or 1)[1]
end

local function check(grid, size)
	t.eq(#grid.letters, size)
	t.ok(grid.cols <= Grid.COLS and grid.rows <= Grid.ROWS, "too big")
	t.ok(#grid.words >= size - 2 and #grid.words == #grid.slots, "words " .. #grid.words)
	local cells, seen = {}, {}
	for i, slot in grid.slots do
		local word = grid.words[i]
		t.eq(#word, slot.len)
		t.ok(Dictionary.has(word) and path(grid.letters, word), "cannot spell " .. word)
		t.ok(not seen[word], "twice " .. word)
		seen[word] = true
		for k = 1, #word do
			local x = slot.x + (if slot.down then 0 else k - 1)
			local y = slot.y + (if slot.down then k - 1 else 0)
			t.ok(x >= 1 and x <= grid.cols and y >= 1 and y <= grid.rows)
			local key = y * 64 + x
			t.ok(not cells[key] or cells[key] == string.sub(word, k, k), "crossing disagrees")
			cells[key] = string.sub(word, k, k)
		end
	end
	-- Every run of two or more letters, either way, is exactly one of the words.
	local runs = 0
	for _, step in { 1, 64 } do
		for key in cells do
			if not cells[key - step] and cells[key + step] then
				local run, k = "", key
				while cells[k] do
					run ..= cells[k]
					k += step
				end
				local found = false
				for i, slot in grid.slots do
					found = found
						or (
							slot.y * 64 + slot.x == key
							and slot.down == (step == 64)
							and grid.words[i] == run
						)
				end
				t.ok(found, "a stray run " .. run)
				runs += 1
			end
		end
	end
	t.eq(runs, #grid.words)
	-- All joined up.
	local first = next(cells)
	local reached, queue = { [first] = true }, { first }
	while #queue > 0 do
		local key = table.remove(queue)
		for _, step in { 1, -1, 64, -64 } do
			if cells[key + step] and not reached[key + step] then
				reached[key + step] = true
				table.insert(queue, key + step)
			end
		end
	end
	for key in cells do
		t.ok(reached[key], "two islands")
	end
end

t.test("grids over many seeds: crossings right, joined, spellable, quick", function()
	local total, made, short, slowest = 0, 0, 0, 0
	for seed = 1, 60 do
		local s = Rules.new(seed * 977, 1)
		local keys = {}
		for k = 1, 9 do
			local started = os.clock()
			local grid = Rules.grid(s, k)
			local took = os.clock() - started
			total += took
			slowest = math.max(slowest, took)
			made += 1
			check(grid, Rules.size(k))
			short += if #grid.words < Rules.size(k) - 1 then 1 else 0
			t.ok(not keys[Grid.key(grid.letters)], "wheel repeated")
			keys[Grid.key(grid.letters)] = true
		end
	end
	print(`{made} grids, {short} a word short, average {total / made * 1000} ms, slowest {slowest * 1000} ms`)
	t.ok(short < made / 20)
	local a, b = Rules.new(9, 1), Rules.new(9, 2)
	t.eq(Rules.grid(a, 4), Rules.grid(b, 4))
end)

t.test("every base word can carry a full grid", function()
	local rng = Rng.new(1)
	for _, size in { 5, 6, 7 } do
		for _ = 1, 60 do
			check(Grid.generate(rng, size), size)
		end
	end
end)

t.test("only honest moves get through", function()
	local s = Rules.new(3, 1)
	t.rejectsHostile(Rules, s, 1)
	for i, action in
		{
			{ grid = 1, path = { 1, 2 } },
			{ grid = 1, path = { 1, 2, 3, 4, 5, 1 } },
			{ grid = 1, path = { 1, 2, 1 } },
			{ grid = 1, path = { 0, 1, 2 } },
			{ grid = 1, path = { 1, 2, 6 } },
			{ grid = 1, path = { 1, 2, 2.5 } },
			{ grid = 1, path = { 1, 2, 0 / 0 } },
			{ grid = 1, path = { 1, 2, "3" } },
			{ grid = 2, path = { 1, 2, 3 } },
			{ grid = 0 / 0, path = { 1, 2, 3 } },
			{ path = { 1, 2, 3 } },
			{ grid = 1, path = "123" },
		}
	do
		t.ok(not Rules.validate(s, 1, action, 1), "accepted " .. i)
	end
	t.ok(Rules.validate(s, 1, { grid = 1, path = { 1, 2, 3 } }, 1))
	t.ok(not Rules.validate(s, 1, { grid = 1, path = { 1, 2, 3 } }, 121), "after time")
end)

t.test("words fill, others give a little, a full grid moves on", function()
	local s = Rules.new(4, 1)
	local grid = s.grids[1]
	local first = grid.words[1]
	local event = play(s, 1, first)
	t.eq({ event.kind, event.slot, event.points }, { "grid", 1, #first * 100 })
	t.eq(play(s, 1, first).kind, "already")
	local extra
	for _, word in Grid.fitting(grid.letters) do
		if not table.find(grid.words, word) then
			extra = word
			break
		end
	end
	if extra then
		t.eq({ play(s, 1, extra).kind, play(s, 1, extra).kind }, { "bonus", "already" })
	end
	t.eq(s.at, { 1, 1 })
	local last
	for i = 2, #grid.words do
		last = play(s, 1, grid.words[i])
	end
	t.eq(last.cleared, Rules.CLEAR)
	t.eq(s.at, { 2, 1 })
	t.eq(Rules.view(s, 1).grid, 2)
	t.eq(Rules.view(s, 1).bonus, {})
	t.eq(Rules.view(s, 2).them, { grid = 2, filled = 0, of = #s.grids[2].words })
	Rules.finish(s, 120)
	t.eq(Rules.result(s).winner, 1)
end)

t.test("the view holds no word this seat has not found", function()
	local s = Rules.new(11, 1)
	local word = s.grids[1].words[2]
	play(s, 2, word)
	local view = Rules.view(s, 1)
	t.serialisable(view)
	for _, slot in view.slots do
		t.eq(slot.word, nil)
	end
	t.eq({ view.words, view.grids, view.seed, view.bonus }, { nil, nil, nil, {} })
	local mine = Rules.view(s, 2)
	t.eq(mine.slots[2].word, word)
	t.eq(mine.slots[1].word, nil)
end)

t.test("solo: seat 1 alone, best is its points", function()
	local s = Rules.new(1, 1, { solo = true })
	t.ok(not Rules.validate(s, 2, { grid = 1, path = { 1, 2, 3 } }, 1))
	t.eq(Rules.best(s, 1), nil)
	play(s, 1, s.grids[1].words[1])
	Rules.finish(s, 120)
	t.eq(Rules.result(s).winner, 1)
	t.eq(Rules.best(s, 1), s.score[1])
	local view = Rules.view(s, 1)
	t.eq({ view.solo, view.them }, { true })
end)

-- A person who spots a fitting word every 3 to 7 seconds, sooner or later at random.
local function person(s, seat, rng)
	local view = Rules.view(s, seat)
	local found = Cpu.guess(view, rng)
	return rng:range(2.8, 6.8), if found then { grid = view.grid, path = found } else nil
end

local function match(level, seed)
	local s = Rules.new(seed, 1)
	local rng, other = Rng.new(seed), Rng.new(seed + 5000)
	local wake = { 0, 0 }
	local planned = {}
	for step = 1, 1200 do
		local now = step / 10
		for seat = 1, 2 do
			if now >= wake[seat] then
				if planned[seat] then
					t.ok(Rules.validate(s, seat, planned[seat], now))
					Rules.apply(s, seat, planned[seat], now)
				end
				local wait, action
				if seat == 1 then
					wait, action = Cpu.next(s, 1, level, rng, now)
				else
					wait, action = person(s, 2, other)
				end
				wake[seat], planned[seat] = now + wait, action
			end
		end
	end
	return s
end

t.test("CPU levels against a sensible player", function()
	local games = 40
	for _, level in { "easy", "medium", "hard" } do
		local won, points, grids = 0, 0, 0
		for seed = 1, games do
			local s = match(level, seed)
			won += if s.score[1] > s.score[2] then 1 elseif s.score[1] == s.score[2] then 0.5 else 0
			points += s.score[1]
			grids += s.at[1] - 1
		end
		local rate = won / games
		print(`{level}: wins {math.floor(rate * 100)}%, {points // games} points, {grids / games} grids`)
		local low, high =
			table.unpack(({ easy = { 0.05, 0.4 }, medium = { 0.35, 0.65 }, hard = { 0.6, 0.95 } })[level])
		t.ok(rate >= low and rate <= high, level .. " " .. rate)
	end
end)

t.done()
