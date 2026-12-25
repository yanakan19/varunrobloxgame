local Cpu = require("../../src/shared/Games/Filler/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Filler/Rules")
local t = require("./t")

t.test("a fair start: corners differ and only the second mover has two tiles", function()
	for seed = 1, 500 do
		local first = 1 + seed % 2
		local s = Rules.new(seed, first)
		for cell = 1, Rules.CELLS do
			t.ok(s.cells[cell] >= 1 and s.cells[cell] <= 6)
			for _, other in Rules.NEIGHBOURS[cell] do
				-- Free tiles never match each other, so one pick takes one layer.
				if s.owner[cell] == 0 and s.owner[other] == 0 then
					t.ok(s.cells[cell] ~= s.cells[other], "neighbours match, seed " .. seed)
				end
			end
		end
		t.ok(s.colour[1] ~= s.colour[2])
		local score = Rules.view(s, 1).score
		t.eq({ score[first], score[3 - first] }, { 1, 2 })
		local best = 0
		for c = 1, 6 do
			if c ~= s.colour[1] and c ~= s.colour[2] then
				best = math.max(best, #Rules.gains(s.cells, s.owner, first, c))
			end
		end
		t.ok(best >= 2, "the opener cannot take two")
	end
end)

t.test("turning the board round swaps the two corners", function()
	t.eq(57 - Rules.HOME[1], Rules.HOME[2])
end)

t.test("a pick recolours my area and absorbs what touches it", function()
	local s = Rules.new(3, 1)
	-- A neighbour of seat 1's corner that the opponent's colour does not block.
	local target = if s.cells[41] ~= s.colour[2] then 41 else 50
	local colour = s.cells[target]
	local events = Rules.apply(s, 1, { colour = colour }, 0)
	t.eq(events[1].kind, "pick")
	t.ok(table.find(events[1].gained, target))
	t.eq(s.owner[target], 1)
	t.eq(s.cells[49], colour)
	t.eq(s.turn, 2)
	t.eq(Rules.view(s, 1).score[1], 1 + #events[1].gained)
end)

t.test("rejects hostile input, either current colour and the wrong turn", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { 0, 7, 1.5, 0 / 0, "1", s.colour[1], s.colour[2] } do
		t.ok(not Rules.validate(s, 1, { colour = bad }, 0), "accepted " .. tostring(bad))
	end
	for colour = 1, 6 do
		t.ok(not Rules.validate(s, 2, { colour = colour }, 0), "not their turn")
	end
	t.ok(Rules.validate(s, 1, Rules.timeout(s, 1), 0))
end)

t.test("picking nothing forever ends the game", function()
	local s = Rules.new(5, 1)
	local turns = 0
	while not Rules.result(s) do
		turns += 1
		t.ok(turns <= 90, "never ended")
		local seat = s.turn
		local pick
		for c = 1, 6 do
			if c ~= s.colour[1] and c ~= s.colour[2] then
				if not pick or #Rules.gains(s.cells, s.owner, seat, c) == 0 then
					pick = c
				end
			end
		end
		Rules.apply(s, seat, { colour = pick }, 0)
	end
	t.serialisable(Rules.view(s, 2))
end)

local function series(a: string, b: string, games: number): (number, number, number)
	local wins, losses, draws = 0, 0, 0
	local rng = Rng.new(77)
	for seed = 1, games do
		-- Swap who opens, and which corner each level has.
		local swap = seed % 4 >= 2
		local levels = if swap then { b, a } else { a, b }
		local s = Rules.new(seed, 1 + seed % 2)
		while not Rules.result(s) do
			local _, action = Cpu.next(s, s.turn, levels[s.turn], rng, 0)
			t.ok(Rules.validate(s, s.turn, action, 0), "illegal CPU move")
			Rules.apply(s, s.turn, action, 0)
		end
		local winner = Rules.result(s).winner
		if winner == 0 then
			draws += 1
		elseif (winner == 1) ~= swap then
			wins += 1
		else
			losses += 1
		end
	end
	return wins, losses, draws
end

t.test("CPU levels are clearly different", function()
	local w, l, d = series("medium", "easy", 120)
	print(`medium v easy: {w}-{l}-{d}`)
	t.ok(w > l * 2, "medium too weak")
	w, l, d = series("hard", "medium", 120)
	print(`hard v medium: {w}-{l}-{d}`)
	t.ok(w > l * 1.5, "hard too weak")
end)

t.test("moving first is not a big edge", function()
	local first, second, draws = 0, 0, 0
	for _, level in { "medium", "hard" } do
		local rng = Rng.new(5)
		for seed = 1, if level == "hard" then 200 else 600 do
			local opener = 1 + seed % 2
			local s = Rules.new(seed + 1000, opener)
			while not Rules.result(s) do
				local _, action = Cpu.next(s, s.turn, level, rng, 0)
				Rules.apply(s, s.turn, action, 0)
			end
			local winner = Rules.result(s).winner
			if winner == 0 then
				draws += 1
			elseif winner == opener then
				first += 1
			else
				second += 1
			end
		end
		print(`{level}: first mover {first}, second {second}, draws {draws}`)
	end
	t.ok(math.abs(first - second) / (first + second) < 0.2, "first mover edge")
end)

t.done()
