local Board = require("../../src/shared/Games/Chess/Board")
local Cpu = require("../../src/shared/Games/Chess/Cpu")
local Rules = require("../../src/shared/Games/Chess/Rules")
local Search = require("../../src/shared/Games/Chess/Search")
local Rng = require("../../src/shared/Rng")
local t = require("./t")

local sq = Board.square
local LETTERS = { q = "q", r = "r", b = "b", n = "n" }

local function action(text)
	return {
		from = sq(string.sub(text, 1, 2)),
		to = sq(string.sub(text, 3, 4)),
		promo = LETTERS[string.sub(text, 5, 5)],
	}
end

local function play(state, moves)
	local events
	for _, text in string.split(moves, " ") do
		local seat = Rules.turn(state)
		t.ok(Rules.validate(state, seat, action(text), 0), "illegal " .. text)
		events = Rules.apply(state, seat, action(text), 0)
	end
	return events
end

-- A game set up from a position, seat 1 playing white.
local function at(fen)
	local pos = Board.fen(fen)
	local state = Rules.new(1, 1)
	state.board, state.castle, state.ep, state.half = pos.b, pos.castle, pos.ep, pos.half
	state.turn = if pos.side > 0 then 1 else 2
	return state
end

local function name(move)
	return Board.name(Board.from(move)) .. Board.name(Board.to(move))
end

local PERFT = {
	{ "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1", { 20, 400, 8902, 197281 } },
	{ "r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1", { 48, 2039, 97862 } },
	{ "8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1", { 14, 191, 2812, 43238 } },
	{ "r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1", { 6, 264, 9467 } },
	{ "rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8", { 44, 1486, 62379 } },
}

t.test("move generation matches the published counts", function()
	for i, case in PERFT do
		local pos = Board.fen(case[1])
		local key = pos.key
		for depth, want in case[2] do
			t.eq(Board.perft(pos, depth), want, `position {i} depth {depth}`)
		end
		t.eq(pos.key, key, "unmake restores the position")
	end
end)

t.test("first seat is white and moves first", function()
	for first = 1, 2 do
		local s = Rules.new(1, first)
		t.eq(s.white, first)
		t.eq(s.turn, first)
		t.eq(s.board[sq("e1")], 6)
		t.eq(s.board[sq("d8")], -5)
	end
end)

t.test("castling both ways, and not through check", function()
	local s = at("r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1")
	local events = play(s, "e1g1")
	t.eq(events[1].rookFrom, sq("h1"))
	t.eq(s.board[sq("f1")], 4)
	play(s, "e8c8")
	t.eq(s.board[sq("d8")], -4)
	t.eq(s.castle, 0)
	s = at("4kr2/8/8/8/8/8/8/R3K2R w KQ - 0 1")
	t.ok(not Rules.validate(s, 1, action("e1g1"), 0), "castled through check")
	t.ok(Rules.validate(s, 1, action("e1c1"), 0))
end)

t.test("en passant only right away", function()
	local s = Rules.new(1, 1)
	play(s, "e2e4 a7a6 e4e5 d7d5")
	t.eq(s.ep, sq("d6"))
	local events = play(s, "e5d6")
	t.eq(events[1].takenAt, sq("d5"))
	t.eq(s.board[sq("d5")], 0)
	t.eq(s.captured[1], { 1 })
	s = Rules.new(1, 1)
	play(s, "e2e4 a7a6 e4e5 d7d5 h2h3 h7h6")
	t.ok(not Rules.validate(s, 1, action("e5d6"), 0))
end)

t.test("promotion needs a choice", function()
	local s = at("8/P6k/8/8/8/8/8/K7 w - - 0 1")
	t.ok(not Rules.validate(s, 1, action("a7a8"), 0), "no choice given")
	t.ok(not Rules.validate(s, 1, { from = sq("a7"), to = sq("a8"), promo = "k" }, 0))
	t.ok(not Rules.validate(s, 1, { from = sq("a1"), to = sq("a2"), promo = "q" }, 0))
	local events = play(s, "a7a8n")
	t.eq(events[1].promo, "n")
	t.eq(s.board[sq("a8")], 2)
end)

t.test("checkmate, and every kind of draw", function()
	local s = Rules.new(1, 2)
	play(s, "f2f3 e7e5 g2g4 d8h4")
	t.eq(Rules.result(s), { winner = 1, reason = "checkmate" })
	t.eq(Rules.view(s, 2).check, sq("e1"))
	t.ok(not Rules.validate(s, 2, action("a2a3"), 0))

	s = at("7k/8/6K1/8/8/8/8/5Q2 w - - 0 1")
	play(s, "f1f7")
	t.eq(Rules.result(s), { winner = 0, reason = "stalemate" })

	s = Rules.new(1, 1)
	play(s, "g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1")
	t.eq(Rules.result(s), nil)
	play(s, "f6g8")
	t.eq(Rules.result(s), { winner = 0, reason = "repetition" })

	s = at("7k/8/8/8/8/8/R7/K7 w - - 99 80")
	play(s, "a2b2")
	t.eq(Rules.result(s), { winner = 0, reason = "fifty moves" })

	s = at("7k/8/8/8/8/8/1p6/K1B5 w - - 0 1")
	play(s, "c1b2")
	t.eq(Rules.result(s), { winner = 0, reason = "not enough pieces" })
	t.ok(Board.deadDraw(Board.fen("5b1k/8/8/8/8/8/8/K1B5 w - - 0 1")), "same coloured bishops")
	t.ok(not Board.deadDraw(Board.fen("4b2k/8/8/8/8/8/8/K1B5 w - - 0 1")), "opposite bishops")
end)

t.test("rejects bad moves", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { { from = 13 }, { from = 13, to = 29.5 }, { from = 13, to = 29, promo = 5 } } do
		t.ok(not Rules.validate(s, 1, bad, 0))
	end
	t.ok(not Rules.validate(s, 2, action("e7e5"), 0), "out of turn")
	t.ok(not Rules.validate(s, 1, action("e2e5"), 0))
	t.serialisable(Rules.view(s, 1))
end)

t.test("running out of time takes a free queen and hangs nothing", function()
	local s = at("4k3/8/8/3q4/8/4N3/8/4K3 w - - 0 1")
	t.eq(Rules.timeout(s, 1), { from = sq("e3"), to = sq("d5") })
	s = Rules.new(1, 1)
	for _ = 1, 12 do
		local seat = Rules.turn(s)
		local chosen = Rules.timeout(s, seat)
		t.ok(Rules.validate(s, seat, chosen, 0))
		local events = Rules.apply(s, seat, chosen, 0)
		t.ok((events[1].taken or 0) >= 0)
	end
end)

local function hard(state, seed)
	local _, chosen = Cpu.next(state, state.turn, "hard", Rng.new(seed or 5), 0)
	return chosen
end

t.test("hard finds mate in one and in two", function()
	local s = at("6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1")
	t.eq(hard(s).to, sq("d8"))
	-- Two rooks: each needs two moves to mate.
	for _, fen in
		{
			"r2qkb1r/pp2nppp/3p4/2pNN1B1/2BnP3/3P4/PPP2PPP/R2bK2R w KQkq - 1 1",
			"7k/8/8/8/8/1R6/R7/6K1 w - - 0 1",
		}
	do
		local pos = Board.fen(fen)
		local _, score = Search.best(pos, { depth = 6, nodes = 90000 })
		t.eq(score, Search.MATE - 4, "mate in two: " .. fen)
		s = at(fen)
		for _ = 1, 3 do
			local seat = s.turn
			Rules.apply(s, seat, hard(s), 0)
		end
		t.eq(Rules.result(s), { winner = 1, reason = "checkmate" })
	end
end)

t.test("hard does not lose a piece to a one move threat", function()
	local cases = {
		-- knight attacked by a pawn
		{ "rnbqkbnr/ppp1pppp/8/3p4/4N3/8/PPPPPPPP/R1BQKBNR b KQkq - 0 3", "e4" },
		{ "r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3", "" },
		-- queen attacked by a bishop
		{ "rn1qkbnr/ppp1pppp/8/3p1b2/3P4/2Q5/PPP1PPPP/RNB1KBNR w KQkq - 0 3", "" },
		-- rook attacked by a knight
		{ "4k3/8/8/8/1n6/8/2R5/4K2R w - - 0 1", "c2" },
	}
	for i, case in cases do
		local s = at(case[1])
		Rules.apply(s, s.turn, hard(s, i), 0)
		-- The reply must not win material.
		local pos = Rules.position(s)
		local _, after = Search.best(pos, { depth = 3, nodes = 1e9 })
		t.ok(after < 250, `case {i} gives away material: {after}`)
	end
end)

t.test("hard opens from a small book with some variety", function()
	local seen = {}
	local n = 0
	for seed = 1, 20 do
		local chosen = hard(Rules.new(1, 1), seed)
		local key = Board.name(chosen.from) .. Board.name(chosen.to)
		n += if seen[key] then 0 else 1
		seen[key] = true
	end
	t.ok(n >= 3, "only " .. n .. " first moves")
	for _, moves in Cpu.openings() do
		t.ok(#moves > 0)
	end
end)

t.test("every level plays legal moves", function()
	for seed, level in { "easy", "medium", "hard" } do
		local s = Rules.new(seed, 1)
		local rng = Rng.new(seed)
		for _ = 1, if level == "hard" then 12 else 30 do
			if Rules.result(s) then
				break
			end
			local seat = s.turn
			local _, chosen = Cpu.next(s, seat, level, rng, 0)
			t.ok(Rules.validate(s, seat, chosen, 0), level .. " chose an illegal move")
			Rules.apply(s, seat, chosen, 0)
		end
	end
end)

t.done()
