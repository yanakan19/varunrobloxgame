local Cpu = require("../../src/shared/Games/DotsAndBoxes/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/DotsAndBoxes/Rules")
local t = require("./t")

local function play(state, lines)
	local events
	for _, line in lines do
		local seat = Rules.turn(state)
		t.ok(Rules.validate(state, seat, { line = line }, 0), "illegal " .. line)
		events = Rules.apply(state, seat, { line = line }, 0)
	end
	return events
end

-- Box 1 is top 1, bottom 6, left 31, right 32. Box 2 is top 2, bottom 7, right 33.

t.test("numbering: every inner line touches two boxes, every edge line one", function()
	local shared = 0
	for line = 1, 60 do
		local count = #Rules.lineBoxes[line]
		t.ok(count == 1 or count == 2)
		shared += if count == 2 then 1 else 0
	end
	t.eq(shared, 40)
	t.eq(Rules.boxLines[1], { 1, 6, 31, 32 })
	t.eq(Rules.boxLines[25], { 25, 30, 59, 60 })
end)

t.test("closing a box claims it and keeps the turn", function()
	local s = Rules.new(1, 1)
	local events = play(s, { 1, 6, 31 })
	t.eq(s.turn, 2)
	events = play(s, { 32 })
	t.eq(events[2].kind, "box")
	t.eq(events[2].boxes, { 1 })
	t.eq(s.boxes[1], 2)
	t.eq(s.score, { 0, 1 })
	t.eq(s.turn, 2)
end)

t.test("one line can close two boxes", function()
	local s = Rules.new(1, 1)
	local events = play(s, { 1, 6, 31, 2, 7, 33, 32 })
	t.eq(events[2].boxes, { 1, 2 })
	t.eq(s.score, { 2, 0 })
	t.eq(s.turn, 1)
end)

t.test("the match ends only when every box is taken", function()
	local s = Rules.new(1, 1)
	local moves = 0
	while not s.done do
		t.eq(Rules.result(s), nil)
		local action = Rules.timeout(s, s.turn)
		t.eq(Rules.timeout(s, s.turn), action)
		play(s, { action.line })
		moves += 1
	end
	t.eq(s.score[1] + s.score[2], 25)
	local result = Rules.result(s)
	t.eq(result.score, s.score)
	t.eq(result.winner, if s.score[1] > s.score[2] then 1 else 2)
	t.ok(not Rules.validate(s, s.turn, { line = 1 }, 0))
	t.ok(moves <= 60)
end)

t.test("rejects bad moves", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(not Rules.validate(s, 2, { line = 1 }, 0), "out of turn")
	for _, line in { 0, 61, 1.5, "1", 0 / 0, math.huge } do
		t.ok(not Rules.validate(s, 1, { line = line }, 0))
	end
	play(s, { 1 })
	t.ok(not Rules.validate(s, 2, { line = 1 }, 0), "drawn line")
end)

t.test("state, view and events survive the network", function()
	local s = Rules.new(1, 1)
	t.serialisable(play(s, { 1, 6, 31, 32 }))
	t.serialisable(Rules.view(s, 2))
end)

-- Draws every line except those in `open`, with the given boxes already owned.
local function position(open: { number }, turn: number)
	local s = Rules.new(1, turn)
	for line = 1, 60 do
		s.lines[line] = if table.find(open, line) then 0 else 1
	end
	for box = 1, 25 do
		if Rules.sides(s.lines, box) == 4 then
			s.boxes[box] = 1
		end
	end
	return s
end

t.test("hard declines the last two of a chain to keep control", function()
	-- Top row is a chain with box 1 free; rows 3 and 5 are untouched long chains.
	local open = { 32, 33, 34, 35, 36 }
	for _, row in { 2, 4 } do
		for column = 0, 5 do
			table.insert(open, 31 + row * 6 + column)
		end
	end
	local s = position(open, 1) -- the left edge is drawn, so box 1 is free
	local rng = Rng.new(1)
	for _ = 1, 3 do
		local _, action = Cpu.next(s, 1, "hard", rng, 0)
		Rules.apply(s, 1, action, 0)
		t.eq(s.turn, 1, "takes the first three")
	end
	local _, action = Cpu.next(s, 1, "hard", rng, 0)
	Rules.apply(s, 1, action, 0)
	t.eq(s.turn, 2, "hands over the last two")
	t.eq(action.line, 36)
end)

t.test("hard declines an opened loop as two pairs", function()
	-- Boxes 1, 2, 7, 6 form a ring whose top side between 1 and 2 was just drawn.
	local open = { 6, 7, 38 }
	for _, row in { 2, 4 } do
		for column = 0, 5 do
			table.insert(open, 31 + row * 6 + column)
		end
	end
	local s = position(open, 1)
	local _, action = Cpu.next(s, 1, "hard", Rng.new(1), 0)
	t.eq(action.line, 38)
end)

t.test("each level beats the one below", function()
	local hard, medium = 0, 0
	for seed = 1, 20 do
		hard += if t.playout(Rules, Cpu, { "hard", "medium" }, seed).winner == 1 then 1 else 0
		medium += if t.playout(Rules, Cpu, { "medium", "easy" }, seed).winner == 1 then 1 else 0
	end
	local far = 0
	for seed = 101, 300 do
		far += if t.playout(Rules, Cpu, { "hard", "medium" }, seed).winner == 1 then 1 else 0
	end
	print(`dots: hard beat medium {hard}/20 ({far}/200 more), medium beat easy {medium}/20`)
	t.ok(hard >= 16, "hard won only " .. hard)
	t.ok(medium >= 17, "medium won only " .. medium)
end)

t.test("a hard move is cheap", function()
	local rng = Rng.new(2)
	local worst = 0
	for seed = 1, 20 do
		local s = Rules.new(seed, 1)
		while not s.done do
			local start = os.clock()
			local _, action = Cpu.next(s, s.turn, if s.turn == 1 then "hard" else "medium", rng, 0)
			if s.turn == 1 then
				worst = math.max(worst, os.clock() - start)
			end
			Rules.apply(s, s.turn, action, 0)
		end
	end
	print(string.format("dots hard: worst %.0f ms", worst * 1000))
	t.ok(worst < 0.4, "too slow")
end)

t.done()
