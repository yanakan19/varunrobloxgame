local Cpu = require("../../src/shared/Games/FiveInARow/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/FiveInARow/Rules")
local t = require("./t")

local function cell(column: number, row: number): number
	return (row - 1) * 13 + column
end

local function with(seat: number, turn: number, points: { { number } })
	local s = Rules.new(1, turn)
	for _, p in points do
		s.board = Rules.place(s.board, cell(p[1], p[2]), seat)
	end
	return s
end

t.test("five or six in a line wins, edges do not wrap", function()
	local s = with(1, 1, { { 1, 1 }, { 2, 1 }, { 3, 1 }, { 5, 1 }, { 6, 1 } })
	local events = Rules.apply(s, 1, { cell = 4 }, 0)
	t.eq(events[2].lines, { { 1, 2, 3, 4, 5, 6 } })
	t.eq(Rules.result(s), { winner = 1, reason = "five" })
	local wrap = with(1, 1, { { 11, 1 }, { 12, 1 }, { 13, 1 }, { 1, 2 } })
	Rules.apply(wrap, 1, { cell = cell(2, 2) }, 0)
	t.ok(Rules.result(wrap) == nil)
end)

t.test("rejects bad moves, timeout is legal and data is serialisable", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(not Rules.validate(s, 2, { cell = 1 }, 0))
	t.ok(not Rules.validate(s, 1, { cell = 170 }, 0))
	t.serialisable(Rules.apply(s, 1, Rules.timeout(s, 1), 0))
	t.ok(not Rules.validate(s, 2, { cell = s.last }, 0), "occupied")
	t.ok(Rules.validate(s, 2, Rules.timeout(s, 2), 0))
	t.serialisable(Rules.view(s, 2))
end)

t.test("medium and hard take a win, block a four; hard blocks an open three", function()
	local rng = Rng.new(3)
	local four = { { 3, 7 }, { 4, 7 }, { 5, 7 }, { 6, 7 } }
	for _, level in { "medium", "hard" } do
		for _, owner in { 1, 2 } do
			local s = with(owner, 1, four)
			s.board = Rules.place(s.board, cell(2, 7), 3 - owner)
			local _, action = Cpu.next(s, 1, level, rng, 0)
			t.eq(action.cell, cell(7, 7), level)
		end
	end
	local three = with(2, 1, { { 5, 7 }, { 6, 7 }, { 7, 7 } })
	local _, action = Cpu.next(three, 1, "hard", rng, 0)
	local ok = false
	for _, column in { 3, 4, 8, 9 } do
		ok = ok or action.cell == cell(column, 7)
	end
	t.ok(ok, "open three left alone")
end)

t.test("medium beats easy, hard beats medium", function()
	local medium, hard = 0, 0
	for seed = 1, 10 do
		local seat = 1 + seed % 2
		local pair = if seat == 1 then { "medium", "easy" } else { "easy", "medium" }
		medium += if t.playout(Rules, Cpu, pair, seed).winner == seat then 1 else 0
	end
	for seed = 1, 4 do
		hard += if t.playout(Rules, Cpu, { "hard", "medium" }, seed).winner == 1 then 1 else 0
	end
	print(`five in a row: medium beat easy {medium}/10, hard beat medium {hard}/4`)
	t.ok(medium >= 8)
	t.ok(hard >= 2)
end)

t.done()
