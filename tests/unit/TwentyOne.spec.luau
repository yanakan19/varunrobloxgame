local Cpu = require("../../src/shared/Games/TwentyOne/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/TwentyOne/Rules")
local t = require("./t")

local function move(s, seat, what, now)
	local action = { round = s.round, move = what }
	t.ok(Rules.validate(s, seat, action, now or 1), "refused")
	return Rules.apply(s, seat, action, now or 1)
end

t.test("each round's set is two of each card, and nobody starts over", function()
	for seed = 1, 300 do
		local s = Rules.new(seed, 1)
		t.eq(#s.decks, 15)
		for _, deck in s.decks do
			local count = table.create(11, 0)
			for _, card in deck do
				count[card] += 1
			end
			t.eq(count, table.create(11, 2))
			t.ok(deck[1] + deck[3] <= 21 and deck[2] + deck[4] <= 21)
		end
	end
end)

t.test("winner of a round", function()
	t.eq(Rules.winner(20, 19), 1)
	t.eq(Rules.winner(18, 21), 2)
	t.eq(Rules.winner(25, 3), 2)
	t.eq(Rules.winner(25, 22), 0)
	t.eq(Rules.winner(17, 17), 0)
end)

t.test("the opponent's first card and the coming cards stay hidden", function()
	for seed = 1, 100 do
		local s = Rules.new(seed, 1)
		local view = Rules.view(s, 1)
		t.eq(view.theirs[1], 0)
		t.eq(view.theirs[2], s.hands[2][2])
		t.eq(view.decks, nil)
		t.eq(view.hands, nil)
		t.eq(view.nextCard, nil)
		t.serialisable(view)
	end
end)

t.test("finishing by going over or reaching 21 is not shown to the opponent", function()
	for seed = 1, 200 do
		local s = Rules.new(seed, 1)
		while not s.stopped[2] do
			local events = move(s, 2, "draw")
			t.eq(events[1], { kind = "draw", seat = 2 })
			-- Only a reveal (seat 1 had started on 21) may come with it.
			t.ok(not events[2] or events[2].kind == "reveal")
		end
		if s.phase == "play" then
			t.ok(Rules.total(s.hands[2]) >= 21)
			local view = Rules.view(s, 1)
			t.eq(view.theyStopped, false)
			t.eq(view.winner, 0)
			t.eq(view.theirs[1], 0)
		end
	end
end)

t.test("both stopping reveals, then the next round starts", function()
	local s = Rules.new(4, 1)
	move(s, 1, "stop")
	t.eq(Rules.view(s, 2).theyStopped, true)
	local events = move(s, 2, "stop")
	t.eq(events[2].kind, "reveal")
	t.eq(Rules.view(s, 1).theirs, s.hands[2])
	t.eq(Rules.tick(s, 2), {})
	t.eq(Rules.tick(s, 3.6)[1].kind, "round")
	t.eq(s.round, 2)
	t.eq(Rules.view(s, 1).theirs[1], 0)
end)

t.test("the clock stops both", function()
	local s = Rules.new(4, 1)
	t.eq(Rules.tick(s, 15), {})
	t.eq(Rules.tick(s, 15.4)[1].kind, "reveal")
end)

t.test("a match where nobody draws still ends", function()
	local s = Rules.new(9, 1)
	local now = 0
	while not Rules.result(s) do
		now += 0.2
		t.ok(now < 400, "never ended")
		Rules.tick(s, now)
	end
	t.ok(s.round <= 15)
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { "hit", "", 1, 0 / 0, {} } :: { any } do
		t.ok(not Rules.validate(s, 1, { round = 1, move = bad }, 1))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, move = "draw" }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, move = "draw" }, 16), "too late")
	move(s, 1, "stop")
	t.ok(not Rules.validate(s, 1, { round = 1, move = "draw" }, 1), "drew after stopping")
end)

t.test("the hard CPU does not use the hidden card or the deck", function()
	local rng = Rng.new(1)
	for seed = 1, 100 do
		local s = Rules.new(seed, 1)
		if s.stopped[1] then
			continue
		end
		local _, a = Cpu.next(s, 1, "hard", Rng.new(seed), 0)
		s.hands[2][1] = 1 + (s.hands[2][1] + rng:int(0, 9)) % 11
		rng:shuffle(s.decks[1])
		local _, b = Cpu.next(s, 1, "hard", Rng.new(seed), 0)
		t.eq(a.move, b.move)
	end
end)

t.test("sensible choices for the hard CPU", function()
	t.ok(Cpu.shouldDraw({ 2, 3 }, { 0, 10 }, false), "stopped on 5")
	t.ok(not Cpu.shouldDraw({ 10, 10 }, { 0, 5 }, false), "drew on 20")
	t.ok(Cpu.shouldDraw({ 8, 8 }, { 0, 11, 9 }, true), "stood on a losing 16")
end)

t.test("CPU levels are clearly different", function()
	local function series(a, b, games)
		local wins, losses = 0, 0
		for seed = 1, games do
			local swap = seed % 2 == 0
			local result = t.playout(Rules, Cpu, if swap then { b, a } else { a, b }, seed)
			if result.winner ~= 0 then
				if (result.winner == 1) ~= swap then
					wins += 1
				else
					losses += 1
				end
			end
		end
		return wins, losses
	end
	for _, pair in { { "medium", "easy" }, { "hard", "medium" }, { "hard", "easy" } } do
		local w, l = series(pair[1], pair[2], 400)
		print(`{pair[1]} v {pair[2]}: {w}-{l}`)
		t.ok(w > l * 1.2, pair[1] .. " too weak against " .. pair[2])
	end
end)

t.done()
