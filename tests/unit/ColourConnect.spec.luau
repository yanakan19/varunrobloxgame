local Board = require("../../src/shared/Games/ColourConnect/Board")
local Cpu = require("../../src/shared/Games/ColourConnect/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/ColourConnect/Rules")
local t = require("./t")

local function solve(state, seat, now)
	local index = state.at[seat]
	local action = { board = index, lines = state.boards[index].solution }
	t.ok(Rules.validate(state, seat, action, now))
	return Rules.apply(state, seat, action, now)
end

t.test("thousands of boards can all be filled, none with a tiny line", function()
	for _, size in { 5, 6, 7 } do
		local count, unique, slowest, total = 1000, 0, 0, 0
		for seed = 1, count do
			local from = os.clock()
			local board = Board.generate(seed * 7919 + size, size)
			local took = os.clock() - from
			total += took
			slowest = math.max(slowest, took)
			t.ok(Board.solves(board, board.solution), `seed {seed} does not solve`)
			t.ok(#board.dots >= 4 and #board.dots <= Board.COLOURS)
			local straight = 0
			for _, line in board.solution do
				t.ok(#line >= 3, "a line of two")
				local step, bent = line[2] - line[1], false
				for i = 3, #line do
					bent = bent or line[i] - line[i - 1] ~= step
				end
				straight += if bent then 0 else 1
			end
			t.ok(straight <= 2, "too dull")
			if seed <= 200 and Board.solutions(size, board.dots, 100000) == 1 then
				unique += 1
			end
		end
		print(
			string.format(
				"%dx%d: %.0f%% one solution, %.1f ms a board, slowest %.0f ms",
				size,
				size,
				unique / 2,
				total * 1000 / count,
				slowest * 1000
			)
		)
		t.ok(total / count < 0.02, "too slow")
	end
end)

t.test("the same boards for both, growing", function()
	local state = Rules.new(5, 1)
	for i, size in { 5, 5, 6, 7, 7 } do
		t.eq(Rules.view(state, 1).size, size)
		local mine = Rules.view(state, 1).dots
		solve(state, 1, i)
		t.eq(state.boards[i].dots, mine)
	end
	t.eq(Rules.view(state, 2).dots, state.boards[1].dots)
	t.eq(Rules.new(5, 2).boards[1].dots, state.boards[1].dots)
	t.serialisable(state)
end)

t.test("only a full, legal board counts", function()
	local state = Rules.new(9, 1)
	local good = state.boards[1].solution
	local function refused(lines, why)
		t.ok(not Rules.validate(state, 1, { board = 1, lines = lines }, 1), why)
	end
	local function copy()
		local out = {}
		for i, line in good do
			out[i] = table.clone(line)
		end
		return out
	end
	refused({}, "nothing")
	local short = copy()
	table.remove(short[1], 2)
	refused(short, "a gap")
	local missing = copy()
	missing[#missing] = nil
	refused(missing, "a colour short")
	local twice = copy()
	twice[1] = table.clone(twice[2])
	refused(twice, "used twice")
	for _, bad in { 0, 26, 1.5, 0 / 0, math.huge, "1", {} } :: { any } do
		local lines = copy()
		lines[1][2] = bad
		refused(lines, "a bad square")
	end
	local backwards = copy()
	local line = backwards[1]
	for i = 1, #line // 2 do
		line[i], line[#line + 1 - i] = line[#line + 1 - i], line[i]
	end
	t.ok(Rules.validate(state, 1, { board = 1, lines = backwards }, 1), "either way round")
	t.ok(not Rules.validate(state, 1, { board = 2, lines = good }, 1), "not the board in hand")
	t.ok(not Rules.validate(state, 1, { board = 1, lines = good }, 121), "after the clock")
	t.rejectsHostile(Rules, state, 1)
end)

t.test("a skip after thirty seconds, without a point", function()
	local state = Rules.new(3, 1)
	t.ok(not Rules.validate(state, 1, { board = 1, skip = true }, 29))
	t.ok(not Rules.validate(state, 1, { board = 1, skip = "yes" }, 40))
	t.ok(Rules.validate(state, 1, { board = 1, skip = true }, 30))
	Rules.apply(state, 1, { board = 1, skip = true }, 30)
	t.eq({ state.at[1], state.score[1] }, { 2, 0 })
	t.ok(not Rules.validate(state, 1, { board = 2, skip = true }, 59), "each board has its own wait")
end)

t.test("most boards wins, then the quicker last board", function()
	local function ended(first, second)
		local state = Rules.new(4, 1)
		for _, at in first do
			solve(state, 1, at)
		end
		for _, at in second do
			solve(state, 2, at)
		end
		t.eq(Rules.result(state), nil)
		Rules.finish(state, 120)
		return Rules.result(state)
	end
	t.eq(ended({ 10, 20 }, { 5 }), { winner = 1, reason = "points", score = { 2, 1 } })
	t.eq(ended({ 50 }, { 40 }), { winner = 2, reason = "faster", score = { 1, 1 } })
	t.eq(ended({}, {}), { winner = 0, reason = "points", score = { 0, 0 } })
	local solo = Rules.new(4, 1, { solo = true })
	t.ok(not Rules.validate(solo, 2, { board = 1, lines = solo.boards[1].solution }, 1))
	t.eq(Rules.best(solo, 1), nil)
	solve(solo, 1, 3)
	t.eq(Rules.best(solo, 1), 1)
end)

t.test("the view gives away no answer and no later board", function()
	local state = Rules.new(12, 1)
	solve(state, 2, 1)
	local view = Rules.view(state, 1)
	t.ok(view.solution == nil and view.boards == nil and view.seed == nil)
	t.eq({ view.board, view.theirBoard, view.score }, { 1, 2, { 0, 1 } })
	view.dots[1][1] = 99
	t.ok(state.boards[1].dots[1][1] ~= 99)
end)

-- A sensible person: a few seconds to a small board, far longer for a big one,
-- now and then stuck until the skip.
local TIMES = { [5] = 13, [6] = 22, [7] = 34 }
local function person(state, rng, now)
	local index = state.at[1]
	local wait = TIMES[state.boards[index].size] * rng:range(0.5, 1.6)
	if wait > 40 then
		return state.since[1] + Rules.SKIP + 1 - now, { board = index, skip = true }
	end
	return wait, { board = index, lines = state.boards[index].solution }
end

t.test("the levels win about a quarter, half and three quarters", function()
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local rng, wins, games = Rng.new(17), 0, 400
		for game = 1, games do
			local state = Rules.new(game % 60 * 31, 1) -- boards are reused to keep this quick
			local at, plan = { 0, 0 }, {}
			while true do
				local seat = if at[1] <= at[2] then 1 else 2
				local now = at[seat]
				if plan[seat] then
					if now > 120 then
						break
					end
					t.ok(Rules.validate(state, seat, plan[seat], now))
					Rules.apply(state, seat, plan[seat], now)
				end
				local wait, action
				if seat == 1 then
					wait, action = person(state, rng, now)
				else
					wait, action = Cpu.next(state, 2, level, rng, now)
				end
				plan[seat], at[seat] = action, now + wait
			end
			Rules.finish(state, 120)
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
