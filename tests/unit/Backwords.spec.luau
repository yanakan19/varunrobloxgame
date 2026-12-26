--!strict
local Answers = require("../../src/shared/Games/WordGuess/Answers")
local Cpu = require("../../src/shared/Games/Backwords/Cpu")
local Dictionary = require("../../src/shared/Words/Dictionary")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Backwords/Rules")
local t = require("./t")

local function fitting(state: any, row: number, fits: boolean): string
	for _, word in Answers do
		if (Rules.score(state.answer, word) == state.patterns[row]) == fits then
			return word
		end
	end
	error("no word")
end

local function fill(state: any, seat: number, rows: number, now: number?)
	for _ = 1, rows do
		Rules.apply(state, seat, { word = fitting(state, #state.words[seat] + 1, true) }, now or 1)
	end
end

local function miss(state: any, seat: number, times: number)
	for _ = 1, times do
		Rules.apply(state, seat, { word = fitting(state, #state.words[seat] + 1, false) }, 1)
	end
end

t.test("every row can be done, differs, is not all green and ramps up", function()
	for seed = 1, 300 do
		local state = Rules.new(seed, 1)
		t.ok(table.find(Answers, state.answer))
		local seen = {}
		local counts = {}
		for i, pattern in state.patterns do
			t.ok(#pattern == 5 and pattern ~= "22222" and not seen[pattern])
			seen[pattern] = true
			t.eq(Rules.score(state.answer, state.starts[i]), pattern)
			t.ok(Dictionary.has(state.starts[i]) and state.starts[i] ~= state.answer)
			counts[i] = 0
			for _, word in Answers do
				counts[i] += if Rules.score(state.answer, word) == pattern then 1 else 0
			end
		end
		t.eq(#state.patterns, 4)
		t.ok(counts[1] > counts[2] and counts[1] > counts[3], "the first row is not the easiest")
		t.ok(
			counts[4] < counts[2] and counts[4] < counts[3] and counts[4] >= 3,
			"the last is not the hardest"
		)
		t.eq(Rules.new(seed, 1).patterns, state.patterns)
	end
end)

t.test("repeated letters are scored as Word Guess scores them", function()
	t.eq(Rules.score("apple", "puppy"), "10200")
	t.eq(Rules.score("abbey", "bobby"), "10202")
end)

t.test("lives: wrong colours cost one, a non-word nothing", function()
	local state = Rules.new(7, 1)
	local events = Rules.apply(state, 1, { word = "zzzzz" }, 1)
	t.eq(events[1].kind, "unknown")
	t.eq(state.lives[1], 6)
	events = Rules.apply(state, 1, { word = fitting(state, 1, false) }, 1)
	t.eq(events[1].kind, "miss")
	t.eq(state.lives[1], 5)
	-- the answer itself is all green, which no row is
	Rules.apply(state, 1, { word = string.upper(state.answer) }, 1)
	t.eq(state.lives[1], 4)
	fill(state, 1, 1)
	t.eq(#state.words[1], 1)
	miss(state, 1, 4)
	t.eq(state.lives[1], 0)
	t.ok(not Rules.validate(state, 1, { word = "crane" }, 1), "out of lives still plays")
	t.eq(Rules.result(state), nil)
end)

t.test("first to fill all rows wins; else more rows; equal is a draw", function()
	local state = Rules.new(3, 1)
	fill(state, 2, 4, 40)
	t.eq(Rules.result(state), { winner = 2, reason = "filled", score = { 0, 4 } })
	t.ok(not Rules.validate(state, 1, { word = "crane" }, 1))

	state = Rules.new(3, 1)
	fill(state, 1, 2)
	miss(state, 1, 6)
	miss(state, 2, 6)
	t.eq(Rules.result(state), { winner = 1, reason = "rows", score = { 2, 0 } })

	state = Rules.new(3, 1)
	fill(state, 1, 1)
	fill(state, 2, 1)
	Rules.finish(state, 180)
	t.eq(Rules.result(state), { winner = 0, reason = "rows", score = { 1, 1 } })
end)

t.test("practice: hint, best and how it ends", function()
	local state = Rules.new(5, 1, { solo = true })
	t.ok(not Rules.validate(state, 2, { word = "crane" }, 1))
	fill(state, 1, 4, 62.4)
	t.eq(Rules.result(state), { winner = 1, reason = "solved", score = { 4, 0 } })
	t.eq(Rules.best(state, 1), 62)

	state = Rules.new(5, 1, { solo = true })
	t.ok(Rules.validate(state, 1, { hint = true }, 1))
	local events = Rules.apply(state, 1, { hint = true }, 1)
	t.eq(events[1].letters, string.sub(state.starts[1], 1, 2))
	t.eq(Rules.view(state, 1).start, events[1].letters)
	t.ok(not Rules.validate(state, 1, { hint = true }, 1), "one hint a row")
	fill(state, 1, 1)
	t.eq(Rules.view(state, 1).start, nil)
	t.ok(Rules.validate(state, 1, { hint = true }, 1))
	fill(state, 1, 3)
	t.eq(Rules.best(state, 1), nil)

	state = Rules.new(5, 1, { solo = true })
	miss(state, 1, 6)
	t.eq((Rules.result(state) :: any).reason, "lives")
	t.ok(not Rules.validate(Rules.new(5, 1), 1, { hint = true }, 1), "no hint against a person")
end)

t.test("the view keeps the other player's words and the hint words to itself", function()
	local state = Rules.new(9, 1)
	fill(state, 2, 2)
	local view = Rules.view(state, 1)
	t.serialisable(view)
	t.eq(view.mine, {})
	t.eq(view.theirRows, 2)
	t.eq(view.starts, nil)
	t.eq(view.words, nil)
	t.eq(view.score, { 0, 2 })
	for _, event in Rules.apply(state, 2, { word = fitting(state, 3, true) }, 1) do
		t.ok(event.only == 2 or event.word == nil, "their word is sent")
	end
end)

t.test("hostile moves", function()
	local state = Rules.new(1, 1)
	t.rejectsHostile(Rules, state, 1)
	for _, bad in
		{ { word = 5 }, { word = "abc" }, { word = "abcdef" }, { word = "ab de" }, { hint = 1 } } :: { any }
	do
		t.ok(not Rules.validate(state, 1, bad, 1))
	end
end)

-- An ordinary player, unsteady as people are; each level is measured against them.
local function person(seed: number)
	local rng = Rng.new(seed * 31 + 5)
	local mood = rng:range(0.65, 1.35)
	return {
		next = function(state: any, seat: number): (number, any)
			local at = #state.words[seat] + 1
			local tier = Rules.TIERS[at]
			local good = not rng:chance(Cpu.MISS[tier])
			local wait = Cpu.TIME[tier] * mood * rng:range(0.4, 1.6)
			return wait, { word = fitting(state, at, good) }
		end,
	}
end

t.test("CPU levels win about a quarter, half and three quarters", function()
	local games = 300
	for _, level in { { "easy", 0.25 }, { "medium", 0.5 }, { "hard", 0.75 } } :: { { any } } do
		local won = 0
		for seed = 1, games do
			local you = person(seed)
			local both = {
				next = function(state: any, seat: number, l: any, rng: any, now: number)
					if seat == 1 then
						return you.next(state, seat)
					end
					return Cpu.next(state, seat, l, rng, now)
				end,
			}
			local result = t.playout(Rules, both, { "medium", level[1] }, seed)
			won += if result.winner == 2 then 1 elseif result.winner == 0 then 0.5 else 0
		end
		local rate = won / games
		print(`{level[1]}: {math.floor(rate * 100 + 0.5)}%`)
		t.ok(math.abs(rate - level[2]) < 0.08, level[1] .. " " .. rate)
	end
end)

t.done()
