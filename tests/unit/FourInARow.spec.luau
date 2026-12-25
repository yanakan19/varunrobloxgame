local Cpu = require("../../src/shared/Games/FourInARow/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/FourInARow/Rules")
local t = require("./t")

local function play(state, columns)
	local events
	for _, column in columns do
		local seat = Rules.turn(state)
		t.ok(Rules.validate(state, seat, { column = column }, 0), "illegal " .. column)
		events = Rules.apply(state, seat, { column = column }, 0)
	end
	return events
end

local function cell(column: number, row: number): number
	return (row - 1) * 7 + column
end

-- A position from rows of text, top row first. "1", "2" or "."
local function board(rows: { string }, turn: number)
	local s = Rules.new(1, turn)
	for i, text in rows do
		for column = 1, 7 do
			s.cells[cell(column, 7 - i)] = tonumber(string.sub(text, column, column)) or 0
		end
	end
	return s
end

t.test("discs stack from the bottom and turns alternate", function()
	local s = Rules.new(1, 2)
	local events = play(s, { 4, 4 })
	t.eq(s.cells[cell(4, 1)], 2)
	t.eq(s.cells[cell(4, 2)], 1)
	t.eq(events[1].row, 2)
	t.eq(s.turn, 2)
	t.eq(s.last, cell(4, 2))
end)

t.test("wins across, up and both diagonals", function()
	local across = Rules.new(1, 1)
	local events = play(across, { 1, 1, 2, 2, 3, 3, 4 })
	t.eq(events[2].kind, "win")
	t.eq(events[2].lines, { { 1, 2, 3, 4 } })
	t.eq(Rules.result(across), { winner = 1, reason = "four" })

	local up = Rules.new(1, 1)
	play(up, { 7, 6, 7, 6, 7, 6, 7 })
	t.eq(up.lines, { { cell(7, 1), cell(7, 2), cell(7, 3), cell(7, 4) } })

	local rising = board({ ".......", ".......", ".......", "..12...", ".122...", "1222..." }, 1)
	play(rising, { 4 })
	t.eq(rising.lines, { { cell(1, 1), cell(2, 2), cell(3, 3), cell(4, 4) } })

	local falling = board({ ".......", ".......", ".......", "...21..", "...221.", "...2221" }, 1)
	play(falling, { 4 })
	t.eq(falling.lines, { { cell(4, 4), cell(5, 3), cell(6, 2), cell(7, 1) } })
end)

t.test("edges do not wrap, long and double lines are all reported", function()
	local wrap = board({ ".......", ".......", ".......", ".......", ".......", "111.222" }, 1)
	wrap.cells[cell(7, 1)], wrap.cells[cell(5, 1)], wrap.cells[cell(6, 1)] = 1, 0, 0
	t.eq(Rules.linesThrough(wrap.cells, cell(7, 1)), {})

	local five = board({ ".......", ".......", ".......", ".......", ".......", "11.11.." }, 1)
	play(five, { 3 })
	t.eq(five.lines, { { 1, 2, 3, 4, 5 } })

	local double = board({ ".......", ".......", ".......", "1......", "12.....", "111.222" }, 1)
	double.cells[cell(1, 4)] = 0
	double.cells[cell(2, 2)], double.cells[cell(3, 3)] = 1, 1
	double.cells[cell(4, 4)] = 0
	play(double, { 4 })
	t.ok(#double.lines == 1)
end)

t.test("a full board with no line is a draw", function()
	-- Pairs of columns alternate, which never lines up four.
	local s = board({ ".122112", "2211221", "1122112", "2211221", "1122112", "2211221" }, 1)
	s.cells[cell(1, 6)] = 0
	local events = play(s, { 1 })
	t.eq(events[2].kind, "draw")
	t.eq(Rules.result(s), { winner = 0, reason = "full" })
	t.ok(not Rules.validate(s, 2, { column = 1 }, 0))
end)

t.test("rejects bad moves", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(not Rules.validate(s, 2, { column = 1 }, 0), "out of turn")
	for _, column in { 0, 8, 1.5, "1", 0 / 0 } do
		t.ok(not Rules.validate(s, 1, { column = column }, 0))
	end
	play(s, { 1, 1, 1, 1, 1, 1 })
	t.ok(not Rules.validate(s, 1, { column = 1 }, 0), "full column")
end)

t.test("timeout plays a legal, repeatable column", function()
	local s = Rules.new(1, 1)
	local columns = {}
	while not s.done do
		local action = Rules.timeout(s, s.turn)
		t.eq(Rules.timeout(s, s.turn), action)
		t.ok(Rules.validate(s, s.turn, action, 0))
		columns[action.column] = true
		Rules.apply(s, s.turn, action, 0)
	end
	local used = 0
	for _ in columns do
		used += 1
	end
	t.ok(used >= 3, "looks too regular")
end)

t.test("state and view survive the network", function()
	local s = Rules.new(1, 1)
	t.serialisable(play(s, { 1, 1, 2, 2, 3, 3, 4 }))
	t.serialisable(Rules.view(s, 1))
end)

t.test("hard takes a win and blocks a loss", function()
	local rng = Rng.new(5)
	for seed = 1, 60 do
		-- Random positions, checked wherever an immediate win or block exists.
		local r = Rng.new(seed)
		local s = Rules.new(seed, 1)
		while not s.done do
			local seat = s.turn
			local wins, blocks = {}, {}
			for column = 1, 7 do
				local row = Rules.landing(s.cells, column)
				if row then
					for who, list in { [seat] = wins, [3 - seat] = blocks } do
						s.cells[cell(column, row)] = who
						if #Rules.linesThrough(s.cells, cell(column, row)) > 0 then
							list[column] = true
						end
						s.cells[cell(column, row)] = 0
					end
				end
			end
			if next(wins) or next(blocks) then
				local _, action = Cpu.next(s, seat, "hard", rng, 0)
				local wanted = if next(wins) then wins else blocks
				t.ok(wanted[action.column], "missed a " .. (if next(wins) then "win" else "block"))
			end
			local column = r:int(1, 7)
			if Rules.landing(s.cells, column) then
				Rules.apply(s, seat, { column = column }, 0)
			end
		end
	end
end)

t.test("each level beats the one below", function()
	local hard, medium = 0, 0
	for seed = 1, 20 do
		hard += if t.playout(Rules, Cpu, { "hard", "medium" }, seed).winner == 1 then 1 else 0
		medium += if t.playout(Rules, Cpu, { "medium", "easy" }, seed).winner == 1 then 1 else 0
	end
	print(`four in a row: hard beat medium {hard}/20, medium beat easy {medium}/20`)
	t.ok(hard >= 16, "hard won only " .. hard)
	t.ok(medium >= 17, "medium won only " .. medium)
end)

t.test("a hard move is cheap", function()
	local rng = Rng.new(2)
	local worst, total, count = 0, 0, 0
	for seed = 1, 3 do
		local s = Rules.new(seed, 1)
		while not s.done do
			local start = os.clock()
			local _, action = Cpu.next(s, s.turn, if s.turn == 1 then "hard" else "medium", rng, 0)
			if s.turn == 1 then
				local spent = os.clock() - start
				worst, total, count = math.max(worst, spent), total + spent, count + 1
			end
			Rules.apply(s, s.turn, action, 0)
		end
	end
	print(
		string.format("four in a row hard: mean %.0f ms, worst %.0f ms", total / count * 1000, worst * 1000)
	)
	t.ok(worst < 0.4, "too slow")
end)

t.done()
