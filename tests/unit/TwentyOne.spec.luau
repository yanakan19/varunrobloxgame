local Cpu = require("../../src/shared/Games/TwentyOne/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/TwentyOne/Rules")
local t = require("./t")

local A, TWO, SIX, TEN, KING = 1, 2, 6, 10, 13

local function move(s, seat, what, now)
	local action = { round = s.round, move = what }
	t.ok(Rules.validate(s, seat, action, now or 1), "refused")
	return Rules.apply(s, seat, action, now or 1)
end

local function dealt(mine, theirs)
	local s = Rules.new(1, 1)
	s.hands = { mine, theirs }
	s.stopped = { false, false }
	return s
end

t.test("card values, ranks and shapes", function()
	t.eq(Rules.total({ A, KING }), 21)
	t.eq(Rules.total({ A, A }), 12)
	t.eq(Rules.total({ A, SIX }), 17)
	t.eq(Rules.total({ A, SIX, TEN }), 17)
	t.eq(Rules.total({ 11, 12, 13 }), 30)
	t.eq(Rules.total({ 14, 27, 40 }), 13)
	t.eq(Rules.rank(14), 1)
	t.eq(Rules.shape(1), "circle")
	t.eq(Rules.shape(52), "hexagon")
	local s = Rules.new(5, 1)
	local seen = {}
	for _, card in s.deck do
		t.ok(card >= 1 and card <= 52 and not seen[card])
		seen[card] = true
	end
	t.eq(#s.deck, 52)
end)

t.test("winner of a round, and a Perfect 21", function()
	local function round(a, b)
		local winner, points = Rules.winner(a, b)
		return { winner, points }
	end
	t.eq(round({ TEN, TEN }, { TEN, 9 }), { 1, 1 })
	t.eq(round({ TEN, TEN, TWO }, { TWO, TWO }), { 2, 1 })
	t.eq(round({ TEN, TEN, TWO }, { TEN, TEN, TEN }), { 0, 0 })
	t.eq(round({ TEN, 7 }, { KING, 7 }), { 0, 0 })
	t.eq(round({ A, KING }, { TEN, 5, SIX }), { 1, 2 })
	t.eq(round({ TEN, 5, SIX }, { A, 12 }), { 2, 2 })
	t.eq(round({ A, 11 }, { A, 12 }), { 0, 0 })
end)

t.test("a Perfect 21 scores 2, is announced at the reveal and counted", function()
	local s = dealt({ A, KING }, { TEN, TEN })
	s.stopped = { true, false }
	t.eq(Rules.view(s, 2).perfects, { 0, 0 })
	local events = move(s, 2, "stop")
	t.eq(events[2], { kind = "reveal", winner = 1, points = 2 })
	t.eq(events[3], { kind = "perfect21", seat = 1 })
	t.eq(s.wins, { 2, 0 })
	t.eq(s.perfects, { 1, 0 })
end)

t.test("the opponent's first card and the deck stay hidden", function()
	for seed = 1, 100 do
		local s = Rules.new(seed, 1)
		local view = Rules.view(s, 1)
		t.eq(view.theirs[1], 0)
		t.eq(view.theirs[2], s.hands[2][2])
		t.eq(view.deck, nil)
		t.eq(view.hands, nil)
		t.eq(view.s, nil)
		t.serialisable(view)
	end
end)

t.test("going over or reaching 21 by drawing is not shown", function()
	for seed = 1, 200 do
		local s = Rules.new(seed, 1)
		while not s.stopped[2] do
			local events = move(s, 2, "draw", 14)
			t.eq(events[1], { kind = "draw", seat = 2 })
		end
		if s.phase == "play" then
			local view = Rules.view(s, 1)
			t.eq(view.theyStopped, false)
			t.eq(view.winner, 0)
			t.eq(view.theirs[1], 0)
			t.eq(view.endsAt, Rules.PLAY, "the clock gave something away")
		end
	end
end)

t.test("a late Stop leaves the other time; the clock stops both", function()
	local s = dealt({ TEN, SIX }, { TEN, TWO })
	move(s, 1, "stop", 14)
	t.eq(Rules.endsAt(s), 19)
	t.eq(Rules.tick(s, 18), {})
	t.ok(Rules.validate(s, 2, { round = 1, move = "draw" }, 19))
	t.eq(Rules.tick(s, 19.4)[1].kind, "reveal")
	t.eq(Rules.tick(s, 20), {})
	t.eq(Rules.tick(s, 22)[1].kind, "round")
	t.eq(s.round, 2)
	t.eq(Rules.view(s, 1).theirs[1], 0)
end)

t.test("first to 3, 5 or 7 points, and a match of no draws still ends", function()
	for _, target in { 3, 5, 7 } do
		for seed = 1, 30 do
			local result = t.playout(Rules, Cpu, { "easy", "easy" }, seed, nil, { rounds = target })
			t.ok(result.winner == 0 or math.max(result.score[1], result.score[2]) >= 1)
		end
		local s = Rules.new(9, 1, { rounds = target })
		t.eq(Rules.view(s, 1).series.total, target)
		local now = 0
		while not Rules.result(s) do
			now += 0.2
			t.ok(now < 600, "never ended")
			Rules.tick(s, now)
		end
		t.ok(s.round <= 3 * target)
	end
	t.eq(Rules.new(1, 1).target, 5)
	t.eq(Rules.new(1, 1, { rounds = 4 }).target, 5)
end)

t.test("rejects hostile and stale input", function()
	local s = dealt({ TEN, SIX }, { TEN, TWO })
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { "hit", "", 1, 0 / 0, {} } :: { any } do
		t.ok(not Rules.validate(s, 1, { round = 1, move = bad }, 1))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, move = "draw" }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, move = "draw" }, 16), "too late")
	move(s, 1, "stop")
	t.ok(not Rules.validate(s, 1, { round = 1, move = "draw" }, 1), "drew after stopping")
end)

t.test("the CPU waits for the player, draws to 16 and stops on 17", function()
	local rng = Rng.new(1)
	local s = dealt({ TEN, SIX }, { TEN, SIX })
	local _, waiting = Cpu.next(s, 2, "easy", rng, 3)
	t.eq(waiting, nil)
	local _, late = Cpu.next(s, 2, "easy", rng, 11)
	t.eq((late :: any).move, "draw")
	move(s, 1, "stop")
	for _, level in { "easy", "medium", "hard" } do
		local _, action = Cpu.next(s, 2, level, rng, 3)
		t.eq((action :: any).move, "draw")
	end
	s.hands[2] = { A, SIX }
	local _, soft = Cpu.next(s, 2, "hard", rng, 3)
	t.eq((soft :: any).move, "stop")
end)

t.test("even odds when both stop on 17 (200,000 rounds)", function()
	local rng = Rng.new(11)
	local deck = {}
	for card = 1, 52 do
		deck[card] = card
	end
	local wins, losses, ties, points = 0, 0, 0, { 0, 0 }
	local rounds = 200000
	for _ = 1, rounds do
		rng:shuffle(deck)
		local hands = { { deck[1], deck[3] }, { deck[2], deck[4] } }
		local at = 5
		for seat = 1, 2 do
			while Rules.total(hands[seat]) < 17 do
				table.insert(hands[seat], deck[at])
				at += 1
			end
		end
		local winner, worth = Rules.winner(hands[1], hands[2])
		if winner == 0 then
			ties += 1
		else
			points[winner] += worth
			if winner == 1 then
				wins += 1
			else
				losses += 1
			end
		end
	end
	local w, l = 100 * wins / rounds, 100 * losses / rounds
	print(`21 Race: won {w}%, lost {l}%, tied {100 * ties / rounds}%, points {points[1]}-{points[2]}`)
	t.ok(math.abs(w - l) < 1)
end)

t.done()
