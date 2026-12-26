local Cpu = require("../../src/shared/Games/Game2048/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Game2048/Rules")
local t = require("./t")

local function row(a, b, c, d)
	local cells = table.create(16, 0)
	cells[1], cells[2], cells[3], cells[4] = a, b, c, d
	return cells
end

local function swipe(state, seat, dir)
	local action = { dir = dir, n = state.boards[seat].moves + 1 }
	t.ok(Rules.validate(state, seat, action, 1))
	return Rules.apply(state, seat, action, 1)[1]
end

local function first(cells)
	return { cells[1], cells[2], cells[3], cells[4] }
end

t.test("tiles slide, and each joins only once a swipe", function()
	local cases = {
		{ { 2, 2, 2, 2 }, 3, { 4, 4, 0, 0 }, 8 },
		{ { 2, 2, 2, 0 }, 3, { 4, 2, 0, 0 }, 4 },
		{ { 2, 2, 2, 0 }, 4, { 0, 0, 2, 4 }, 4 },
		{ { 4, 2, 2, 0 }, 3, { 4, 4, 0, 0 }, 4 },
		{ { 2, 0, 0, 2 }, 4, { 0, 0, 0, 4 }, 4 },
		{ { 8, 4, 2, 0 }, 3, { 8, 4, 2, 0 }, 0 },
	}
	for _, case in cases do
		local out, gained = Rules.slide(row(table.unpack(case[1])), case[2])
		t.eq(first(out), case[3])
		t.eq(gained, case[4])
	end
	local down = Rules.slide(row(2, 0, 0, 4), 2)
	t.eq({ down[13], down[16] }, { 2, 4 })
	t.eq(Rules.slide(down, 1)[1], 2)
	local _, _, changed = Rules.slide(row(8, 4, 2, 0), 3)
	t.ok(not changed)
end)

t.test("both get the same start and the same new tiles", function()
	local state = Rules.new(5, 1)
	t.eq(state.boards[1].cells, state.boards[2].cells)
	local tiles = 0
	for _, value in state.boards[1].cells do
		tiles += if value > 0 then 1 else 0
	end
	t.eq(tiles, 2)
	for _ = 1, 40 do
		if state.boards[1].stuck then
			break
		end
		local open = Cpu.choose(state.boards[1].cells)
		local mine = swipe(state, 1, open[1])
		local theirs = swipe(state, 2, open[1])
		t.eq(mine.spawn, theirs.spawn)
		t.eq(mine.only, 1)
	end
	t.eq(state.boards[1].cells, state.boards[2].cells)
	t.ok(Rules.new(6, 1).boards[1].draw ~= state.boards[1].draw)
end)

t.test("a swipe that moves nothing only counts", function()
	local state = Rules.new(1, 1)
	local board = state.boards[1]
	board.cells = row(2, 4, 8, 16)
	local draw = board.draw
	t.eq(swipe(state, 1, 1).spawn, nil)
	t.eq({ board.moves, board.draw, board.score }, { 1, draw, 0 })
end)

t.test("a stuck board waits, and the match ends when both are", function()
	local state = Rules.new(3, 1)
	local full = { 2, 4, 2, 4, 4, 2, 4, 2, 2, 4, 2, 4, 4, 2, 8, 8 }
	for seat = 1, 2 do
		t.eq(Rules.result(state), nil)
		state.boards[seat].cells = table.clone(full)
		swipe(state, seat, 3) -- the two 8s join; the new tile fills the gap
		state.boards[seat].cells[16] = 32
		state.boards[seat].stuck = Rules.stuck(state.boards[seat].cells)
		t.ok(state.boards[seat].stuck)
		t.ok(not Rules.validate(state, seat, { dir = 1, n = state.boards[seat].moves + 1 }, 2))
	end
	t.eq(Rules.result(state), { winner = 0, reason = "points", score = { 16, 16 } })

	local solo = Rules.new(3, 1, { solo = true })
	t.ok(not Rules.validate(solo, 2, { dir = 1, n = 1 }, 1))
	t.eq(Rules.best(solo, 1), nil)
	solo.boards[1].stuck = true
	t.eq(Rules.result(solo).winner, 1)
end)

t.test("time ends it and the higher score wins", function()
	local state = Rules.new(8, 1)
	state.boards[2].score = 12
	Rules.finish(state, 120)
	t.eq(Rules.result(state), { winner = 2, reason = "points", score = { 0, 12 } })
	t.ok(not Rules.validate(state, 1, { dir = 1, n = 1 }, 121))
end)

t.test("bad actions are refused", function()
	local state = Rules.new(1, 1)
	for _, action in
		{
			1,
			"x",
			{},
			{ dir = 1 },
			{ dir = 0, n = 1 },
			{ dir = 5, n = 1 },
			{ dir = 1.5, n = 1 },
			{ dir = 0 / 0, n = 1 },
			{ dir = 1, n = 2 },
			{ dir = 1, n = 0 / 0 },
			{ dir = 1, n = "1" },
		} :: { any }
	do
		t.ok(not Rules.validate(state, 1, action, 5))
	end
	t.ok(not Rules.validate(state, 1, { dir = 1, n = 1 }, 121), "after the clock")
end)

t.test("the view hides the sequence and their board", function()
	local state = Rules.new(12, 1)
	swipe(state, 2, (Cpu.choose(state.boards[2].cells))[1])
	local view = Rules.view(state, 1)
	t.eq(view.cells, state.boards[1].cells)
	t.ok(view.draw == nil and view.seed == nil and view.boards == nil)
	t.ok(view.theirTop >= 2 and view.theirs == nil)
	view.cells[1] = 999
	t.ok(state.boards[1].cells[1] ~= 999)
	t.eq(Rules.view(Rules.new(12, 1, { solo = true }), 1).theirTop, nil)
end)

-- A sensible person: looks at the board, swipes a little over once a second and a
-- half, and now and then slips.
local function person(state, seat, rng)
	local board = state.boards[seat]
	local open, best = Cpu.choose(board.cells)
	local dir = if rng:chance(0.2) then rng:pick(open) else best
	return rng:range(0.45, 0.95), { dir = dir, n = board.moves + 1 }
end

t.test("the levels win about a quarter, half and three quarters", function()
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local rng, wins, games = Rng.new(17), 0, 400
		for game = 1, games do
			local state = Rules.new(game * 31, 1)
			local at = { 0.6, 0.6 }
			while not Rules.result(state) do
				local seat = if state.boards[2].stuck or (at[1] <= at[2] and not state.boards[1].stuck)
					then 1
					else 2
				local now = at[seat]
				if now > 120 then
					Rules.finish(state, 120)
					break
				end
				local wait, action
				if seat == 1 then
					wait, action = person(state, 1, rng)
				else
					wait, action = Cpu.next(state, 2, level, rng, now)
				end
				t.ok(Rules.validate(state, seat, action, now))
				Rules.apply(state, seat, action, now)
				at[seat] = now + wait
			end
			local winner = Rules.result(state).winner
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
