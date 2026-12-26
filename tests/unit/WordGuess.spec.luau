local Cpu = require("../../src/shared/Games/WordGuess/Cpu")
local Rules = require("../../src/shared/Games/WordGuess/Rules")
local Rng = require("../../src/shared/Rng")
local t = require("./t")

local function game(answer)
	local s = Rules.new(1, 1)
	s.answer = answer
	return s
end

local function guess(s, seat, word, now)
	t.ok(Rules.validate(s, seat, { word = word }, now or 0), "refused " .. word)
	return Rules.apply(s, seat, { word = word }, now or 0)
end

local function misses(s, seat, count, now)
	for i = 1, count do
		guess(s, seat, ({ "brick", "jumpy", "ghost", "flown", "dizzy", "vivid" })[i], now)
	end
end

t.test("repeated letters are marked only as often as the answer has them", function()
	t.eq(Rules.score("apple", "apple"), "22222")
	t.eq(Rules.score("apple", "puppy"), "10200")
	t.eq(Rules.score("crane", "eerie"), "00102")
	t.eq(Rules.score("abbey", "bobby"), "10202")
	t.eq(Rules.score("robot", "floor"), "00121")
	t.eq(Rules.score("sassy", "seeds"), "20001")
	t.eq(Rules.score("lemon", "level"), "22000")
end)

t.test("either case is accepted, and an unknown word costs nothing", function()
	local s = game("apple")
	guess(s, 1, "CRANE")
	t.eq(s.words[1], { "crane" })
	local events = guess(s, 1, "xqzvk")
	t.eq(events, { { kind = "unknown", seat = 1, only = 1, word = "xqzvk" } })
	t.eq(#s.rows[1], 1)
end)

t.test("hostile and late input", function()
	local s = game("apple")
	t.rejectsHostile(Rules, s, 1)
	for _, word in { "abc", "abcdef", "ab de", "abc1e", "", "éééé" } do
		t.ok(not Rules.validate(s, 1, { word = word }, 0), "accepted " .. word)
	end
	t.ok(not Rules.validate(s, 1, { word = 12345 }, 0))
	misses(s, 1, 6)
	t.ok(not Rules.validate(s, 1, { word = "crane" }, 0), "seventh guess")
	t.ok(Rules.validate(s, 2, { word = "crane" }, 0))
end)

t.test("a solve ends the match once the other cannot use fewer guesses", function()
	local s = game("apple")
	misses(s, 1, 2)
	misses(s, 2, 1)
	guess(s, 1, "apple", 30)
	t.eq(Rules.result(s), nil, "seat 2 can still solve in two")
	guess(s, 2, "brick", 31)
	t.eq(Rules.result(s), { winner = 1, reason = "solved it" })
	t.ok(not Rules.validate(s, 2, { word = "apple" }, 32), "guessed after the end")
end)

t.test("fewer guesses beats an earlier solve", function()
	local s = game("apple")
	misses(s, 1, 3)
	guess(s, 1, "apple", 20)
	guess(s, 2, "crane", 40)
	guess(s, 2, "apple", 90)
	t.eq(Rules.result(s), { winner = 2, reason = "fewer guesses" })
end)

t.test("a solve on the first guess ends at once", function()
	local s = game("apple")
	guess(s, 2, "apple", 5)
	t.eq(Rules.result(s).winner, 2)
end)

t.test("equal guesses go to the faster player", function()
	local s = game("apple")
	s.words, s.rows, s.solved = { { "a", "b" }, { "a", "b" } }, { { "a", "b" }, { "a", "b" } }, { 12, 9 }
	s.done = true
	t.eq(Rules.result(s), { winner = 2, reason = "faster" })
end)

t.test("neither solving is a draw, by guesses or by time", function()
	local s = game("apple")
	misses(s, 1, 6)
	t.eq(Rules.result(s), nil)
	misses(s, 2, 6)
	t.eq(Rules.result(s).winner, 0)
	local timed = game("apple")
	Rules.finish(timed, 180)
	t.eq(Rules.result(timed).winner, 0)
end)

t.test("time running out gives it to the one who solved", function()
	local s = game("apple")
	misses(s, 1, 4)
	guess(s, 1, "apple", 100)
	Rules.finish(s, 180)
	t.eq(Rules.result(s).winner, 1)
end)

local function mentions(value, needle)
	if type(value) == "string" then
		return string.find(value, needle, 1, true) ~= nil
	end
	if type(value) == "table" then
		for _, v in value do
			if mentions(v, needle) then
				return true
			end
		end
	end
	return false
end

t.test("neither the word nor the opponent's letters leak", function()
	local s = game("apple")
	local events = guess(s, 1, "crane")
	guess(s, 1, "puppy")
	local view = Rules.view(s, 2)
	t.serialisable(view)
	for _, secret in { "apple", "crane", "puppy" } do
		t.ok(not mentions(view, secret), "view leaks " .. secret)
	end
	t.eq(view.theirs, { "00102", "10200" })
	for _, event in events do
		if event.only ~= 1 then
			t.ok(not mentions(event, "crane"), "event leaks the guess")
		end
	end
	t.eq(view.theirWords, nil)
	-- once it is over, the letters give nothing away and are shown
	Rules.finish(s, 180)
	t.eq(Rules.view(s, 2).answer, "apple")
	t.eq(Rules.view(s, 2).theirWords, { "crane", "puppy" })
end)

t.test("the CPU never reads the answer", function()
	for _, level in { "easy", "medium", "hard" } do
		local a, b = game("apple"), game("zebra")
		a.words[1], a.rows[1] = { "crane" }, { Rules.score("apple", "crane") }
		b.words[1], b.rows[1] = { "crane" }, { Rules.score("apple", "crane") }
		local _, first = Cpu.next(a, 1, level, Rng.new(3), 0)
		local _, second = Cpu.next(b, 1, level, Rng.new(3), 0)
		t.eq(first, second, level)
	end
end)

t.test("each level is stronger than the one below", function()
	local solved, guesses, slowest = {}, {}, 0
	for _, level in { "easy", "medium", "hard" } do
		solved[level], guesses[level] = 0, 0
		local rng = Rng.new(11)
		for seed = 1, 150 do
			local s = Rules.new(seed, 1)
			while not s.done and #s.rows[1] < 6 and s.solved[1] < 0 do
				local started = os.clock()
				local wait, action = Cpu.next(s, 1, level, rng, 0)
				slowest = math.max(slowest, os.clock() - started)
				t.ok(wait >= 6 and wait <= 14, "delay " .. wait)
				t.ok(Rules.validate(s, 1, action, 0), "illegal guess")
				Rules.apply(s, 1, action, 0)
				s.done = false
			end
			solved[level] += if s.solved[1] >= 0 then 1 else 0
			guesses[level] += if s.solved[1] >= 0 then #s.rows[1] else 7
		end
		print(`{level}: solved {solved[level]}/150, average {guesses[level] / 150}`)
	end
	print(`slowest CPU guess {math.floor(slowest * 1000)} ms`)
	t.ok(solved.easy < 100, "easy solves too often")
	t.ok(solved.medium >= 130 and solved.hard >= 145)
	t.ok(guesses.hard < guesses.medium - 20 and guesses.medium < guesses.easy - 100)
	t.ok(slowest < 0.3, "too slow")
end)

t.test("CPU against CPU finishes", function()
	for seed = 1, 6 do
		local r = t.playout(Rules, Cpu, { "hard", "easy" }, seed)
		t.ok(r.winner == 0 or r.winner == 1 or r.winner == 2)
	end
end)

t.test("solo: seat 2 never acts, ends on a solve or the sixth miss", function()
	local s = Rules.new(1, 1, { solo = true })
	s.answer = "apple"
	t.ok(not Rules.validate(s, 2, { word = "crane" }, 0), "seat 2 moved")
	local events = guess(s, 1, "crane", 1)
	t.eq(#events, 1, "an event for nobody")
	t.eq(Rules.result(s), nil)
	t.eq(Rules.view(s, 1).answer, nil)
	t.eq(Rules.view(s, 1).score, { 1, 0 })
	guess(s, 1, "apple", 2)
	t.eq(Rules.result(s), { winner = 1, reason = "solved it" })
	t.eq(Rules.best(s, 1), 2)
	t.eq(Rules.view(s, 1).solo, true)

	local failed = Rules.new(1, 1, { solo = true })
	failed.answer = "apple"
	misses(failed, 1, 5)
	t.eq(Rules.result(failed), nil)
	guess(failed, 1, "crane")
	t.eq(Rules.result(failed), { winner = 1, reason = "nobody solved it" })
	t.eq(Rules.best(failed, 1), nil)
	t.eq(Rules.view(failed, 1).answer, "apple")
	t.eq(Rules.view(s, 1).theirs, {})
	t.eq(Rules.new(1, 1).solo, false)
end)

t.done()
