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

-- The squares of each row, column and box, told apart from the module's own way.
local function units(size: number): { { number } }
	local shape = Board.shape(size)
	local out = {}
	for unit = 0, size - 1 do
		local row, column, box = {}, {}, {}
		for i = 0, size - 1 do
			table.insert(row, unit * size + i + 1)
			table.insert(column, i * size + unit + 1)
			local r = (unit // shape.tall) * shape.tall + i // shape.wide
			local c = (unit % shape.tall) * shape.wide + i % shape.wide
			table.insert(box, r * size + c + 1)
		end
		table.insert(out, row)
		table.insert(out, column)
		table.insert(out, box)
	end
	return out
end

local function glows(events: { any }): { { number } }
	for _, event in events do
		if event.kind == "right" then
			t.eq(event.only, event.seat, "the other player must not hear of it")
			return event.groups
		end
	end
	return {}
end

-- Fills every blank of a group but the last, which is returned.
local function allButOne(state: any, unit: { number }, seat: number): number?
	local open = {}
	for _, i in unit do
		if state.puzzle[i] == 0 then
			table.insert(open, i)
		end
	end
	local last = table.remove(open)
	for _, i in open do
		Rules.apply(state, seat, { cell = i, value = state.solution[i] }, 1)
	end
	return last
end

local function firstOpenUnit(state: any): ({ number }, number)
	for _, unit in units(state.size) do
		local blanks = 0
		for _, i in unit do
			blanks += if state.puzzle[i] == 0 then 1 else 0
		end
		if blanks >= 2 then
			return unit, blanks
		end
	end
	error("no group with two blanks")
end

local function holds(groups: { { number } }, unit: { number }): boolean
	local want = table.clone(unit)
	table.sort(want)
	for _, group in groups do
		local got = table.clone(group)
		table.sort(got)
		if table.concat(got, ",") == table.concat(want, ",") then
			return true
		end
	end
	return false
end

t.test("a finished group glows once, and again only when broken and mended", function()
	for _, size in SIZES do
		local state = Rules.new(5, 1, { rounds = size })
		local unit = firstOpenUnit(state)
		local last = allButOne(state, unit, 1) :: number
		local right = state.solution[last]
		local events = Rules.apply(state, 1, { cell = last, value = right }, 1)
		t.ok(holds(glows(events), unit), "no glow at " .. size)
		-- another write elsewhere says nothing more about it
		for i, given in state.puzzle do
			if given == 0 and not table.find(unit, i) then
				local more = Rules.apply(state, 1, { cell = i, value = state.solution[i] }, 2)
				t.ok(not holds(glows(more), unit), "glowed twice")
				break
			end
		end
		t.eq(glows(Rules.apply(state, 1, { cell = last, value = right % size + 1 }, 3)), {})
		t.ok(holds(glows(Rules.apply(state, 1, { cell = last, value = right }, 4)), unit), "mended")
		Rules.apply(state, 1, { cell = last, value = 0 }, 5)
		t.ok(holds(glows(Rules.apply(state, 1, { cell = last, value = right }, 6)), unit), "mended")
	end
end)

t.test("a wrong group gives no sign at all", function()
	local state = Rules.new(5, 1, { rounds = 9 })
	local unit = firstOpenUnit(state)
	local last = allButOne(state, unit, 1) :: number
	local events = Rules.apply(state, 1, { cell = last, value = state.solution[last] % 9 + 1 }, 1)
	t.eq(#events, 1)
	t.eq(events[1].kind, "set")
end)

t.test("trying numbers until one glows runs out", function()
	local state = Rules.new(5, 1, { rounds = 9 })
	local unit = firstOpenUnit(state)
	local open = {}
	for _, i in unit do
		if state.puzzle[i] == 0 then
			table.insert(open, i)
		end
	end
	allButOne(state, unit, 1)
	local a, b = open[#open - 1], open[#open]
	local va, vb = state.solution[a], state.solution[b]
	Rules.apply(state, 1, { cell = a, value = 0 }, 1)
	-- the two numbers the wrong way round: a full group, no repeat, wrong
	for _ = 1, 10 do
		Rules.apply(state, 1, { cell = a, value = vb }, 1)
		Rules.apply(state, 1, { cell = b, value = va }, 1)
		Rules.apply(state, 1, { cell = a, value = 0 }, 1)
		Rules.apply(state, 1, { cell = b, value = 0 }, 1)
	end
	Rules.apply(state, 1, { cell = a, value = va }, 2)
	t.eq(glows(Rules.apply(state, 1, { cell = b, value = vb }, 2)), {}, "still answering")
	-- quiet, not gone: it is told at a later write
	local other = 0
	for i, given in state.puzzle do
		if given == 0 and not table.find(unit, i) then
			other = i
			break
		end
	end
	local later = Rules.apply(state, 1, { cell = other, value = state.solution[other] }, 100)
	t.ok(holds(glows(later), unit))
	-- and the other seat has its own count
	local theirs = allButOne(state, unit, 2) :: number
	t.ok(holds(glows(Rules.apply(state, 2, { cell = theirs, value = state.solution[theirs] }, 2)), unit))
end)

t.test("a repeated number is plain to see, so it costs nothing", function()
	local state = Rules.new(5, 1, { rounds = 9 })
	local unit = firstOpenUnit(state)
	local last = allButOne(state, unit, 1) :: number
	local repeated = 0
	for _, i in unit do
		if i ~= last then
			repeated = state.solution[i]
			break
		end
	end
	for _ = 1, 20 do
		Rules.apply(state, 1, { cell = last, value = repeated }, 1)
		Rules.apply(state, 1, { cell = last, value = 0 }, 1)
	end
	t.ok(holds(glows(Rules.apply(state, 1, { cell = last, value = state.solution[last] }, 1)), unit))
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
