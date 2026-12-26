-- Best-of matches and round choices, through every game that has them.
local Rng = require("../../src/shared/Rng")
local Rounds = require("../../src/shared/Rounds")
local t = require("./t")

local function load(id: string): (any, any)
	local require_: any = require
	return require_("../../src/shared/Games/" .. id .. "/Rules"),
		require_("../../src/shared/Games/" .. id .. "/Cpu")
end

-- A made-up turn game: whoever moves first wins, or nobody when told to draw.
local Coin = Rounds.wrap({
	new = function(_seed: number, first: number)
		return { turn = first, winner = -1 }
	end,
	turn = function(s: any)
		return s.turn
	end,
	validate = function(s: any, seat: number)
		return s.winner < 0 and s.turn == seat
	end,
	apply = function(s: any, seat: number, action: any)
		s.winner = if action.draw then 0 else seat
		return {}
	end,
	result = function(s: any)
		return if s.winner < 0 then nil else { winner = s.winner, reason = "x" }
	end,
	view = function(_s: any)
		return {}
	end,
}, { choices = { 1, 3, 5 }, usual = 1 })

local function round(s: any, now: number, draw: boolean?)
	local seat = Coin.turn(s)
	t.ok(Coin.validate(s, seat, { draw = draw }, now))
	Coin.apply(s, seat, { draw = draw }, now)
end

t.test("one round is the game untouched", function()
	local s = Coin.new(1, 2)
	t.eq(s, { turn = 2, winner = -1 })
	t.eq(Coin.view(s, 1), {})
	t.eq(Coin.tick(s, 5), {})
	round(s, 1)
	t.eq(Coin.result(s), { winner = 2, reason = "x" })
	t.eq(Coin.new(1, 1, { rounds = 2 }).series, nil, "an odd choice means the usual")
end)

t.test("the starter alternates, a pause between, over once it cannot change", function()
	local s = Coin.new(1, 1, { rounds = 5 })
	round(s, 1)
	t.eq(Coin.turn(s), 0)
	t.ok(not Coin.validate(s, 1, {}, 2), "moved between rounds")
	t.eq(Coin.tick(s, 3.9), {})
	t.eq(Coin.tick(s, 4.1), { { kind = "round", round = 2 } })
	t.eq(Coin.turn(s), 2)
	round(s, 5, true) -- drawn: nobody's
	Coin.tick(s, 9)
	t.eq(Coin.turn(s), 1)
	round(s, 10)
	t.eq(Coin.result(s), nil, "2-0 with two left can still be drawn level")
	Coin.tick(s, 14)
	round(s, 15, true)
	t.eq(Coin.result(s), { winner = 1, reason = "rounds", score = { 2, 0 } })
end)

t.test("level when the rounds run out is a draw", function()
	local s = Coin.new(1, 1, { rounds = 3 })
	for i = 1, 3 do
		round(s, i * 10, true)
		Coin.tick(s, i * 10 + 4)
	end
	t.eq(Coin.result(s), { winner = 0, reason = "rounds", score = { 0, 0 } })
end)

local GAMES = {
	MathBattle = { 1, 3, 5 },
	FourInARow = { 1, 3, 5 },
	FiveInARow = { 1, 3, 5 },
	Filler = { 1, 3, 5 },
	DotsAndBoxes = { 1, 3, 5 },
	TicTacToe = { 1, 3, 5 },
	UltimateTicTacToe = { 1, 3 },
	WordGuess = { 1, 3 },
	Backwords = { 1, 3 },
	WordHunt = { 1, 3 },
	Anagrams = { 1, 3 },
	CupPong = { 1, 3 },
	Pool = { 1, 3 },
	SeaBattle = { 1, 3 },
	StackUp = { 1, 3 },
	Game2048 = { 1, 3 },
	ColourConnect = { 1, 3 },
	Flags = { 5, 10, 15 },
	CountryShapes = { 5, 10, 15 },
	HigherLower = { 5, 10, 15 },
	Capitals = { 5, 10, 15 },
	OddOneOut = { 5, 10, 15 },
	ElementSymbols = { 5, 10, 15 },
	NameThemAll = { 1, 3, 5 },
	MapPin = { 3, 5, 10 },
	MiniGolf = { 3, 6, 9 },
	TwentyOne = { 3, 5, 7 },
	Darts = { 1, 3 },
	TankDuel = { 1, 3 },
	Bowling = { 3, 5, 10 },
	-- choices Shuffleboard
	-- choices ColourSort
	-- choices MemoryMatch
	-- choices Checkers
	-- choices Reversi
	-- choices Archery
	-- choices EmojiRiddles
	-- choices MysteryAnimal
	-- choices WordBits
	-- choices WordCross
	-- choices WordRescue
	-- choices Minesweeper
	-- choices Knockout
	-- choices AirHockey
	-- choices ReactionDuel
	-- choices Mancala
	-- choices BlockTower
}
local COUNTED = {
	Flags = true,
	HigherLower = true,
	Capitals = true,
	OddOneOut = true,
	ElementSymbols = true,
	CountryShapes = true,
	MapPin = true,
	MiniGolf = true,
	Bowling = true,
	-- counted Shuffleboard
	-- counted ColourSort
	-- counted MemoryMatch
	-- counted Checkers
	-- counted Reversi
	-- counted Archery
	-- counted EmojiRiddles
	-- counted MysteryAnimal
	-- counted WordBits
	-- counted WordCross
	-- counted WordRescue
	-- counted Minesweeper
	-- counted Knockout
	-- counted AirHockey
	-- counted ReactionDuel
	-- counted Mancala
	-- counted BlockTower
	TicTacToe = true,
	TwentyOne = true,
}

for id, choices in GAMES do
	t.test(id .. ": a full match at every choice", function()
		local rules, cpu = load(id)
		for _, choice in choices do
			local seen = 0
			local result, seconds = t.playout(
				rules,
				cpu,
				{ "medium", "medium" },
				choice,
				200000,
				{ rounds = choice },
				function(state)
					local series = rules.view(state, 1).series
					if series then
						t.eq(series.total, choice, "total")
						t.ok(#series.wins == 2 and series.round >= 1)
						seen = math.max(seen, series.round)
					else
						t.eq(choice, 1, "no series")
					end
				end
			)
			t.ok(result and result.winner >= 0)
			t.ok(seconds < 1500, "too near the engine's cap: " .. seconds)
			if choice > 1 and not COUNTED[id] then
				t.eq(result.reason, "rounds")
				t.ok(seen >= (choice + 1) // 2 and seen <= choice, "rounds played: " .. seen)
			end
		end
	end)
end

-- Seat 2 drops in round 2: the engine holds the seat, then forfeits. Until then the
-- rules must carry on with one player silent, and show nothing new.
t.test("a player gone in the middle of round 2", function()
	for id in GAMES do
		local rules, cpu = load(id)
		if COUNTED[id] then
			continue
		end
		local rng = Rng.new(4)
		local state = rules.new(4, 1, { rounds = 3 })
		local now = 0
		while not (state.series.round == 2 and not state.series.over) do
			now += 0.5
			local turn = rules.turn(state)
			for seat = 1, 2 do
				if turn == 0 or turn == seat then
					local _, action = cpu.next(state, seat, "medium", rng, now)
					if action and rules.validate(state, seat, action, now) then
						rules.apply(state, seat, action, now)
						break
					end
				end
			end
			rules.tick(state, now)
			local limit = rules.clock and rules.clock(state)
			if limit and now >= limit then
				rules.finish(state, limit)
			end
			t.ok(now < 1700 and not rules.result(state), id .. " never reached round 2")
		end
		now += 1
		rules.tick(state, now)
		for seat = 1, 2 do
			local view = rules.view(state, seat)
			t.serialisable(view)
			t.eq(view.series.round, 2, id)
			t.eq(view.series.seed, nil, id)
			t.eq(view.answer, nil, id .. " shows the answer")
			-- Word Guess shows their colours, which are public; never their words.
			if id ~= "WordGuess" then
				t.eq(view.theirs, nil, id .. " shows the other side")
			end
			t.eq(view.words == nil or id == "WordGuess", true, id .. " shows the word list")
		end
		t.eq(rules.result(state), nil)
	end
end)

t.test("a timed match keeps its best round and never stalls its clock", function()
	local rules = load("Anagrams")
	local s = rules.new(1, 1, { rounds = 3 })
	t.eq(rules.clock(s), 60)
	s.score = { 500, 100 }
	rules.finish(s, 60)
	t.eq(rules.clock(s), 123)
	rules.tick(s, 63)
	t.eq(rules.clock(s), 123)
	s.score = { 300, 900 }
	rules.finish(s, 123)
	rules.tick(s, 126)
	s.score = { 200, 100 }
	rules.finish(s, rules.clock(s))
	t.eq(rules.result(s), { winner = 1, reason = "rounds", score = { 2, 1 } })
	t.eq(rules.best(s, 1), 500)
	t.eq(rules.best(s, 2), 900)
	local solo = rules.new(1, 1, { solo = true, rounds = 3 })
	t.eq(solo.series, nil)

	local math_ = load("MathBattle")
	t.eq(math_.clock(math_.new(1, 1, { rounds = 1 })), 30)
	t.eq(math_.clock(math_.new(1, 1, { solo = true })), 60)
	t.eq(math_.new(1, 1).series.total, 3)
	local golf = load("MiniGolf")
	for _, holes in { 3, 6, 9 } do
		local g = golf.new(7, 1, { rounds = holes })
		t.eq(golf.clock(g), holes * 60)
		local ids = {}
		for _, pick in g.course do
			t.ok(not ids[pick.id], "the same hole twice")
			ids[pick.id] = true
		end
		t.eq(#g.course, holes)
		golf.finish(g, golf.clock(g))
		t.ok(golf.result(g))
	end
end)

t.done()
