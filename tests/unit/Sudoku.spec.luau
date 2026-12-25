local Board = require("../../src/shared/Games/Sudoku/Board")
local Cpu = require("../../src/shared/Games/Sudoku/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Sudoku/Rules")
local t = require("./t")

local SIZES = { 4, 6, 9 }

-- Every row, column and box holds each number once.
local function complete(cells: { number }, size: number): boolean
	local shape = Board.shape(size)
	for unit = 0, size - 1 do
		local row, column, box = {}, {}, {}
		for i = 0, size - 1 do
			row[cells[unit * size + i + 1]] = true
			column[cells[i * size + unit + 1]] = true
			local r = (unit // shape.tall) * shape.tall + i // shape.wide
			local c = (unit % shape.tall) * shape.wide + i % shape.wide
			box[cells[r * size + c + 1]] = true
		end
		for value = 1, size do
			if not (row[value] and column[value] and box[value]) then
				return false
			end
		end
	end
	return true
end

t.test("every puzzle has one answer, comes from the seed and is made quickly", function()
	for _, size in SIZES do
		local started, worst = os.clock(), 0
		for seed = 1, 200 do
			local before = os.clock()
			local puzzle, solution = Board.generate(seed, size)
			worst = math.max(worst, os.clock() - before)
			t.ok(complete(solution, size), "not a sudoku")
			t.eq(Board.count(puzzle, size, 2), 1)
			t.eq(Board.solve(puzzle, size), solution)
			local givens = 0
			for i, value in puzzle do
				t.ok(value == 0 or value == solution[i])
				givens += if value == 0 then 0 else 1
			end
			t.ok(givens <= Board.shape(size).givens + 5, "too many givens: " .. givens)
		end
		print(`{size}: mean {(os.clock() - started) * 5} ms (with checks), worst {worst * 1000} ms`)
		t.ok(worst < 0.25)
		t.eq(Board.generate(9, size), Board.generate(9, size))
	end
end)

local function answer(state: Rules.State, seat: number, count: number?)
	local left = count or math.huge
	for i, given in state.puzzle do
		if given == 0 and left > 0 then
			left -= 1
			if state.grid[seat][i] ~= state.solution[i] then
				Rules.apply(state, seat, { cell = i, value = state.solution[i] }, 1)
			end
		end
	end
end

local function blank(state: Rules.State, n: number): number
	for i, given in state.puzzle do
		if given == 0 then
			n -= 1
			if n == 0 then
				return i
			end
		end
	end
	error("no such blank")
end

local function given(state: Rules.State): number
	for i, value in state.puzzle do
		if value ~= 0 then
			return i
		end
	end
	error("no given")
end

t.test("the size follows the setting, anything odd is medium", function()
	for _, size in SIZES do
		local state = Rules.new(3, 1, { rounds = size })
		t.eq({ state.size, #state.puzzle }, { size, size * size })
	end
	t.eq(Rules.new(3, 1).size, 6)
	t.eq(Rules.new(3, 1, { rounds = 5 }).size, 6)
	t.eq(Rules.new(3, 1, { solo = true, rounds = 9 }).size, 9)
end)

t.test("cheaters are refused", function()
	local state = Rules.new(5, 1)
	local cell = blank(state, 1)
	for _, bad in
		{
			5,
			"x",
			{},
			{ cell = 0, value = 1 },
			{ cell = 37, value = 1 },
			{ cell = 1.5, value = 1 },
			{ cell = 0 / 0, value = 1 },
			{ cell = cell, value = 7 },
			{ cell = cell, value = -1 },
			{ cell = cell, value = 0 / 0 },
			{ cell = cell, value = 0 }, -- already empty
			{ cell = given(state), value = 1 },
			{ check = true }, -- not full
			{ check = 1 },
			{ hint = true }, -- practice only
		} :: { any }
	do
		t.ok(not Rules.validate(state, 1, bad, 1))
	end
	t.ok(not Rules.validate(state, 1, { cell = cell, value = 1 }, 241))
	t.ok(Rules.validate(state, 1, { cell = cell, value = 1 }, 1))
end)

t.test("a wrong check costs a life and shows only the mover which squares", function()
	local state = Rules.new(5, 1)
	answer(state, 1)
	local cell = blank(state, 1)
	Rules.apply(state, 1, { cell = cell, value = state.solution[cell] % 6 + 1 }, 1)
	for life = 2, 0, -1 do
		t.ok(Rules.validate(state, 1, { check = true }, 1))
		local events = Rules.apply(state, 1, { check = true }, 1)
		t.eq({ events[1].kind, events[1].only, (events[1] :: any).cells }, { "wrong", 1, { cell } })
		t.eq(state.lives[1], life)
	end
	t.ok(not Rules.validate(state, 1, { check = true }, 1), "out")
	t.eq(Rules.result(state), nil, "the other plays on")
	t.ok(Rules.validate(state, 2, { cell = blank(state, 1), value = 1 }, 1))
	Rules.finish(state, 240)
	t.eq({ (Rules.result(state) :: any).winner, (Rules.result(state) :: any).reason }, { 2, "lives" })
end)

t.test("first to solve wins and keeps the time", function()
	local state = Rules.new(5, 1)
	answer(state, 2)
	Rules.apply(state, 2, { check = true }, 41.6)
	local result = Rules.result(state) :: any
	t.eq({ result.winner, result.reason }, { 2, "solved" })
	t.eq({ Rules.best(state, 2), Rules.best(state, 1) }, { 42 })
	t.ok(not Rules.validate(state, 1, { cell = blank(state, 1), value = 1 }, 42))
end)

t.test("time, or both out: more right squares wins", function()
	local state = Rules.new(5, 1)
	answer(state, 1, 3)
	local cell = blank(state, 1)
	Rules.apply(state, 2, { cell = cell, value = state.solution[cell] % 6 + 1 }, 1)
	t.eq(Rules.view(state, 1).score, { 3, 1 }, "filled while playing")
	Rules.finish(state, 240)
	t.eq(Rules.view(state, 1).score, { 3, 0 }, "right at the end")
	t.eq((Rules.result(state) :: any).winner, 1)
	local level = Rules.new(5, 1)
	level.lives = { 0, 0 }
	t.eq({ (Rules.result(level) :: any).winner, (Rules.result(level) :: any).reason }, { 0, "squares" })
end)

t.test("practice: hints, no best after one, out of lives ends it", function()
	local state = Rules.new(5, 1, { solo = true, rounds = 4 })
	t.ok(not Rules.validate(state, 2, { cell = blank(state, 1), value = 1 }, 1))
	local cell = blank(state, 2)
	local events = Rules.apply(state, 1, { hint = true, cell = cell }, 1)
	t.eq({ events[1].kind, state.grid[1][cell] }, { "hint", state.solution[cell] })
	answer(state, 1)
	t.ok(not Rules.validate(state, 1, { hint = true }, 1), "nothing left to hint")
	Rules.apply(state, 1, { check = true }, 30)
	t.eq(Rules.best(state, 1), nil)
	local out = Rules.new(5, 1, { solo = true })
	out.lives[1] = 0
	t.eq((Rules.result(out) :: any).reason, "lives")
end)

t.test("the view never holds the answer", function()
	local state = Rules.new(5, 1)
	answer(state, 2, 4)
	local view = Rules.view(state, 1)
	t.eq({ view.solution, view.seed, view.theirFilled }, { nil, nil, 4 })
	t.eq(view.grid, state.puzzle, "their squares are not in it")
end)

t.test("CPU wins about 25, 50 and 75 percent against a sensible person", function()
	local rng = Rng.new(11)
	for level, target in { easy = 0.25, medium = 0.5, hard = 0.75 } do
		local line = level
		for _, size in SIZES do
			local wins, games = 0, if size == 9 then 200 else 400
			for n = 1, games do
				local state = Rules.new(n * 977, 1, { rounds = size })
				-- the person: their own speed today, a little uneven square by square
				local speed = rng:range(0.6, 1.4)
				local next = { 0, 0 }
				local planned: { any } = {}
				local open = {}
				for i, value in state.puzzle do
					if value == 0 then
						table.insert(open, i)
					end
				end
				local function person(): (number, any)
					local cell = table.remove(open)
					if not cell then
						return 1, { check = true }
					end
					return Cpu.PER[size] * speed * rng:range(0.5, 1.5),
						{ cell = cell, value = state.solution[cell] }
				end
				next[1], planned[1] = person()
				local wait, action = Cpu.next(state, 2, level :: any, rng, 0)
				next[2], planned[2] = wait, action
				while not Rules.result(state) do
					local seat = if next[1] <= next[2] then 1 else 2
					local now = next[seat]
					if now > state.limit then
						Rules.finish(state, state.limit)
						break
					end
					t.ok(Rules.validate(state, seat, planned[seat], now))
					Rules.apply(state, seat, planned[seat], now)
					if Rules.result(state) then
						break
					end
					local delay, chosen
					if seat == 1 then
						delay, chosen = person()
					else
						delay, chosen = Cpu.next(state, 2, level :: any, rng, now)
					end
					next[seat], planned[seat] = now + delay, chosen
				end
				wins += if (Rules.result(state) :: any).winner == 2 then 1 else 0
			end
			line ..= `  {size}: {math.floor(wins / games * 100 + 0.5)}%`
			t.ok(math.abs(wins / games - target) < 0.1, line)
		end
		print(line)
	end
end)

t.done()
