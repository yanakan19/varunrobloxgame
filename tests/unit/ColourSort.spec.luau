local Board = require("../../src/shared/Games/ColourSort/Board")
local Cpu = require("../../src/shared/Games/ColourSort/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/ColourSort/Rules")
local t = require("./t")

local function count(bolts)
	local seen = {}
	for _, bolt in bolts do
		assert(#bolt <= 4)
		for _, colour in bolt do
			seen[colour] = (seen[colour] or 0) + 1
		end
	end
	return seen
end

t.test("every puzzle is finished by the solver's own moves, over many seeds", function()
	for colours = 4, 7 do
		for seed = 1, 120 do
			local bolts = Board.generate(seed * 7919 + colours, colours)
			t.eq(#bolts, colours + 2)
			local nuts = count(bolts)
			t.eq(#nuts, colours)
			for _, n in nuts do
				t.eq(n, 4)
			end
			t.eq(Board.finished(bolts), 0)
			local moves = Board.solve(bolts)
			t.ok(moves, `no solution, {colours} colours, seed {seed}`)
			for _, move in moves do
				t.ok(Board.move(bolts, move.from, move.to) > 0, "an illegal move")
			end
			t.ok(Board.solved(bolts))
			t.eq(Board.finished(bolts), colours)
		end
	end
end)

t.test("nuts move in a group, onto their own colour or nothing", function()
	local bolts = { { 1, 2, 2 }, { 2, 2, 2 }, { 1 }, {} }
	t.eq(Board.count(bolts, 1, 2), 1) -- only one fits
	t.eq(Board.count(bolts, 1, 3), 0)
	t.eq(Board.count(bolts, 1, 4), 2)
	t.eq(Board.count(bolts, 4, 1), 0)
	t.eq(Board.count(bolts, 1, 1), 0)
	t.eq(Board.move(bolts, 1, 4), 2)
	t.eq(bolts, { { 1 }, { 2, 2, 2 }, { 1 }, { 2, 2 } })
end)

local function solve(state, seat, now)
	local side = state.sides[seat]
	local index = side.puzzle
	local moves = assert(Board.solve(side.bolts))
	local events
	for _, move in moves do
		local action = { puzzle = index, n = side.moves + 1, from = move.from, to = move.to }
		t.ok(Rules.validate(state, seat, action, now))
		events = Rules.apply(state, seat, action, now)
	end
	return events
end

local function first(state, seat)
	local side = state.sides[seat]
	for from = 1, #side.bolts do
		for to = 1, #side.bolts do
			if Board.count(side.bolts, from, to) > 0 then
				return { puzzle = side.puzzle, n = side.moves + 1, from = from, to = to }
			end
		end
	end
	error("no move")
end

t.test("same puzzles, solving, undo, restart and bad actions", function()
	local state = Rules.new(5, 1)
	t.rejectsHostile(Rules, state, 1)
	local view = Rules.view(state, 1)
	t.eq(view.bolts, Rules.view(state, 2).bolts)
	t.serialisable(view)
	t.eq(view.seed, nil)
	local start = Board.copy(state.sides[1].bolts)
	t.ok(not Rules.validate(state, 1, { puzzle = 1, n = 1, undo = true }, 1), "nothing to undo")
	for _, bad in { { from = 0 / 0, to = 1 }, { from = 1, to = 99 }, { from = 1.5, to = 2 }, {} } do
		bad.puzzle, bad.n = 1, 1
		t.ok(not Rules.validate(state, 1, bad, 1))
	end
	local move = first(state, 1)
	t.ok(not Rules.validate(state, 1, { puzzle = 2, n = 1, from = move.from, to = move.to }, 1))
	t.ok(not Rules.validate(state, 1, { puzzle = 1, n = 2, from = move.from, to = move.to }, 1))
	t.ok(not Rules.validate(state, 1, move, 121), "too late")
	Rules.apply(state, 1, move, 1)
	Rules.apply(state, 1, { puzzle = 1, n = 2, undo = true }, 1)
	t.eq(state.sides[1].bolts, start)
	Rules.apply(state, 1, first(state, 1), 1)
	Rules.apply(state, 1, first(state, 1), 1)
	Rules.apply(state, 1, { puzzle = 1, n = state.sides[1].moves + 1, restart = true }, 1)
	t.eq(state.sides[1].bolts, start)
	t.eq(solve(state, 1, 10)[1].kind, "solved")
	t.eq({ state.sides[1].puzzle, state.sides[1].score }, { 2, 1 })
	t.eq(state.sides[2].puzzle, 1)
	Rules.finish(state, 120)
	t.eq(Rules.result(state), { winner = 1, reason = "points", score = { 1, 0 } })
	t.ok(not Rules.validate(state, 1, first(state, 1), 10))
	t.eq(Rules.best(state, 1), 1)
	t.eq(Rules.best(state, 2), nil)
end)

t.test("level on puzzles, finished bolts decide", function()
	local state = Rules.new(9, 1)
	state.sides[2].bolts = { { 1, 1, 1, 1 }, { 2, 3 }, { 3, 2 }, {}, {}, {} }
	Rules.finish(state, 120)
	t.eq(Rules.result(state), { winner = 2, reason = "bolts", score = { 0, 0 } })
	state.sides[2].bolts = state.sides[1].bolts
	t.eq(Rules.result(state).winner, 0)
end)

t.test("practising alone", function()
	local state = Rules.new(3, 1, { solo = true })
	t.ok(Rules.view(state, 1).solo)
	t.eq(Rules.view(state, 1).theirBolts, nil)
	t.ok(not Rules.validate(state, 2, first(state, 2), 1))
end)

-- A sensible person: about half a minute for a small puzzle, more for a big one,
-- moving nut by nut, as quick or slow as the day has them.
local PERSON = { [4] = 22, [5] = 32, [6] = 44, [7] = 58 }

local function match(level, seed, rng)
	local state = Rules.new(seed, 1)
	local at, plan = { 0, 0 }, {}
	local person = { index = 0, moves = {}, pace = 1, step = 1 }
	local day = rng:range(0.75, 1.25)
	while true do
		local seat = if at[1] <= at[2] then 1 else 2
		local now = at[seat]
		if plan[seat] then
			if now > 120 then
				break
			end
			t.ok(Rules.validate(state, seat, plan[seat], now), "a bad action")
			Rules.apply(state, seat, plan[seat], now)
		elseif now > 120 then
			break
		end
		local side = state.sides[seat]
		if seat == 1 then
			if person.index ~= side.puzzle then
				local moves = assert(Board.solve(side.bolts))
				local seconds = PERSON[Rules.colours(side.puzzle)] * day * rng:range(0.7, 1.3)
				person = { index = side.puzzle, moves = moves, pace = seconds / #moves, step = 1 }
			end
			local move = person.moves[person.step]
			person.step += 1
			plan[1] = { puzzle = side.puzzle, n = side.moves + 1, from = move.from, to = move.to }
			at[1] = now + person.pace
		else
			local wait, action = Cpu.next(state, 2, level, rng, now)
			plan[2], at[2] = action, now + wait
		end
	end
	Rules.finish(state, 120)
	return Rules.result(state).winner
end

t.test("the levels win about a quarter, half and three quarters", function()
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local rng, wins, games = Rng.new(17), 0, 40
		for game = 1, games do
			local winner = match(level, game * 31, rng)
			wins += if winner == 2 then 1 elseif winner == 0 then 0.5 else 0
		end
		rates[level] = wins / games
	end
	print(
		string.format(
			"CPU win rates: easy %.2f, medium %.2f, hard %.2f",
			rates.easy,
			rates.medium,
			rates.hard
		)
	)
	t.ok(rates.easy > 0.15 and rates.easy < 0.35, "easy " .. rates.easy)
	t.ok(rates.medium > 0.4 and rates.medium < 0.6, "medium " .. rates.medium)
	t.ok(rates.hard > 0.65 and rates.hard < 0.85, "hard " .. rates.hard)
end)

t.done()
