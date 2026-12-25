local Cpu = require("../../src/shared/Games/SeaBattle/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/SeaBattle/Rules")
local t = require("./t")

-- Every other row, from the left edge; the two small ones share the bottom one.
local ROWS = {
	{ c = 1, v = false },
	{ c = 17, v = false },
	{ c = 33, v = false },
	{ c = 49, v = false },
	{ c = 52, v = false },
}
-- The same, against the right edge.
local RIGHT = {
	{ c = 5, v = false },
	{ c = 22, v = false },
	{ c = 38, v = false },
	{ c = 55, v = false },
	{ c = 52, v = false },
}

local function started(first)
	local s = Rules.new(7, first or 1)
	Rules.apply(s, 1, { ships = ROWS }, 1)
	Rules.apply(s, 2, { ships = RIGHT }, 2)
	return s
end

local function fire(s, cell)
	local seat = Rules.turn(s)
	t.ok(Rules.validate(s, seat, { cell = cell }, 3), "illegal " .. cell)
	local events = Rules.apply(s, seat, { cell = cell }, 3)
	t.serialisable(events)
	return events[1]
end

local function touching(ships): boolean
	local owner = {}
	for i, ship in ships do
		for _, cell in Rules.cells(ship.c, ship.v, Rules.FLEET[i]) do
			if owner[cell] then
				return true
			end
			owner[cell] = i
		end
	end
	for cell, i in owner do
		for _, other in Rules.around({ cell }) do
			if owner[other] and owner[other] ~= i then
				return true
			end
		end
	end
	return false
end

t.test("20,000 random layouts are legal, never touch and come quickly", function()
	local s = Rules.new(1, 1)
	local started_, slowest = os.clock(), 0
	for seed = 1, 20000 do
		local before = os.clock()
		local ships = Rules.random(Rng.new(seed))
		slowest = math.max(slowest, os.clock() - before)
		t.ok(#ships == 5 and not touching(ships), "seed " .. seed)
		t.ok(Rules.validate(s, 1, { ships = ships }, 0))
	end
	local mean = (os.clock() - started_) / 20000
	print(`fleet: {mean * 1000} ms on average, slowest {slowest * 1000} ms`)
	t.ok(mean < 0.005 and slowest < 0.1)
end)

t.test("ships may not touch, not even at a corner", function()
	local s = Rules.new(1, 1)
	local function refused(c, v)
		local ships = {}
		for i, ship in ROWS do
			ships[i] = table.clone(ship)
		end
		ships[2] = { c = c, v = v }
		t.ok(not Rules.validate(s, 1, { ships = ships }, 0), "accepted " .. c)
	end
	refused(9, false) -- side by side
	refused(13, false) -- corner to corner
	refused(5, false) -- end to end
	-- Rules.fits says the same for a fleet half laid.
	t.ok(not Rules.fits({ ROWS[1] }, 2, 13, false))
	t.ok(Rules.fits({ ROWS[1] }, 2, 14, false))
end)

t.test("sinking clears the squares around it, at corners and edges", function()
	local s = started(1)
	fire(s, 14) -- a miss beside the first ship, already marked
	fire(s, 64)
	s.turn = 1
	fire(s, 5)
	fire(s, 6)
	fire(s, 7)
	local e = fire(s, 8)
	-- row 1 at the right edge: the square left of it, and the row below it
	table.sort(e.smoke)
	t.eq(e.smoke, { 4, 12, 13, 15, 16 })
	for _, cell in e.smoke do
		t.eq(s.shots[1][cell], 3)
		t.ok(not Rules.validate(s, 1, { cell = cell }, 3), "fired into smoke")
	end
	t.eq(s.shots[1][14], 1, "a miss stays a miss")
	t.eq(Rules.turn(s), 1, "smoke used up the turn")
	t.eq(Rules.view(s, 2).shots[1][12], 3, "both see the smoke")
	for _ = 1, 100 do
		t.eq(s.shots[1][Rules.timeout(s, 1).cell], 0)
	end
	t.eq(#Rules.around({ 1 }), 3)
	t.eq(#Rules.around({ 64 }), 3)
	t.eq(#Rules.around({ 28 }), 8)
	t.eq(#Rules.around({ 25, 26 }), 7) -- no wrap across the left edge
end)

t.test("both place at once, then `first` fires", function()
	local s = Rules.new(7, 2)
	t.eq(Rules.turn(s), 0)
	Rules.apply(s, 1, { ships = ROWS }, 1)
	t.eq(Rules.turn(s), 0)
	t.ok(not Rules.validate(s, 1, { ships = ROWS }, 1), "placed twice")
	t.ok(not Rules.validate(s, 1, { cell = 1 }, 1), "fired during placement")
	local events = Rules.apply(s, 2, { ships = RIGHT }, 2)
	t.eq(events[2].kind, "begin")
	t.eq(Rules.turn(s), 2)
end)

t.test("after 45 seconds the dealt layout is used", function()
	local s = Rules.new(7, 1)
	local dealt = Rules.view(s, 2)
	t.eq(dealt.mine, nil)
	Rules.apply(s, 1, { ships = ROWS }, 1)
	t.eq(Rules.tick(s, 45.5), {})
	t.eq(Rules.tick(s, 46)[1].kind, "begin")
	t.eq(Rules.turn(s), 1)
	t.eq(Rules.view(s, 1).mine, ROWS)
	t.ok(Rules.validate(Rules.new(1, 1), 2, { ships = Rules.view(s, 2).mine }, 0))
end)

t.test("a hit fires again, a miss passes, sinking shows the ship", function()
	local s = started(1)
	local e = fire(s, 5)
	t.ok(e.hit and not e.sunk)
	t.eq(Rules.turn(s), 1)
	fire(s, 6)
	fire(s, 7)
	e = fire(s, 8)
	t.eq(e.sunk, { i = 1, c = 5, v = false })
	t.eq(Rules.view(s, 1).score, { 1, 0 })
	e = fire(s, 1)
	t.ok(not e.hit)
	t.eq(Rules.turn(s), 2)
	t.ok(not Rules.validate(s, 1, { cell = 2 }, 0), "out of turn")
	t.ok(not Rules.validate(s, 2, { cell = 0 }, 0))
end)

t.test("sinking the fleet wins", function()
	local s = started(1)
	for i, ship in RIGHT do
		for _, cell in Rules.cells(ship.c, ship.v, Rules.FLEET[i]) do
			t.eq(s.shots[1][cell], 0, "smoke on a ship")
			fire(s, cell)
		end
	end
	t.eq(Rules.result(s), { winner = 1, reason = "fleet", score = { 5, 0 } })
	t.eq(Rules.view(s, 1).theirs, RIGHT)
	t.ok(not Rules.validate(s, 1, { cell = 64 }, 0), "fired after the end")
end)

t.test("a shot taken by the clock is an untried square", function()
	local s = started(1)
	for _ = 1, 100 do
		if Rules.result(s) then
			break
		end
		local seat = Rules.turn(s)
		local action = Rules.timeout(s, seat)
		t.ok(Rules.validate(s, seat, action, 0))
		Rules.apply(s, seat, action, 0)
	end
end)

t.test("rejects bad input", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	local function bad(change)
		local ships = {}
		for i, ship in ROWS do
			ships[i] = table.clone(ship)
		end
		change(ships)
		t.ok(not Rules.validate(s, 1, { ships = ships }, 0))
	end
	bad(function(f)
		f[5] = nil
	end)
	bad(function(f)
		f[6] = f[5]
	end)
	bad(function(f)
		f[2].c = 1
	end) -- overlap
	bad(function(f)
		f[1].c = 6
	end) -- off the edge
	bad(function(f)
		f[1] = { c = 64, v = true }
	end)
	bad(function(f)
		f[1].c = 0 / 0
	end)
	bad(function(f)
		f[1].c = 1.5
	end)
	bad(function(f)
		f[1].v = "yes"
	end)
	bad(function(f)
		f[3] = 4
	end)
	t.ok(not Rules.validate(s, 1, { ships = "x" }, 0))
	t.rejectsHostile(Rules, started(1), 1)
end)

-- Every number and table anywhere in what seat 1 is sent, checked against the rule
-- that nothing may depend on where seat 2's ships are until they are found.
local function dump(value)
	if type(value) ~= "table" then
		return tostring(value)
	end
	local keys = {}
	for k in value do
		table.insert(keys, k)
	end
	table.sort(keys, function(a, b)
		return tostring(a) < tostring(b)
	end)
	local parts = {}
	for _, k in keys do
		table.insert(parts, tostring(k) .. "=" .. dump(value[k]))
	end
	return "{" .. table.concat(parts, ",") .. "}"
end

t.test("seat 1 cannot tell anything about ships it has not found", function()
	-- Two games that differ only in seat 2's dealt and chosen layouts.
	local a, b = Rules.new(5, 1), Rules.new(5, 1)
	b.ships[2] = Rules.random(Rng.new(99))
	t.eq(dump(Rules.view(a, 1)), dump(Rules.view(b, 1)), "placement")
	local ea = Rules.apply(a, 2, { ships = RIGHT }, 1)
	local eb = Rules.apply(b, 2, { ships = ROWS }, 1)
	t.eq(dump(ea), dump(eb))
	t.eq(dump(Rules.view(a, 1)), dump(Rules.view(b, 1)), "opponent ready")
	Rules.apply(a, 1, { ships = ROWS }, 2)
	Rules.apply(b, 1, { ships = ROWS }, 2)
	t.eq(dump(Rules.view(a, 1)), dump(Rules.view(b, 1)), "battle begins")
	-- A square that is water in both.
	local ma = Rules.apply(a, 1, { cell = 64 }, 3)
	local mb = Rules.apply(b, 1, { cell = 64 }, 3)
	t.eq(dump(ma), dump(mb))
	t.eq(dump(Rules.view(a, 1)), dump(Rules.view(b, 1)), "after a miss")
	t.eq(Rules.view(a, 1).theirs, nil)
	-- A hit that sinks nothing gives no ship away.
	Rules.apply(a, 2, { cell = 64 }, 4)
	local hit = Rules.apply(a, 1, { cell = 5 }, 5)[1]
	t.eq(hit.sunk, nil)
	t.eq(Rules.view(a, 1).sunk[2], {})
end)

t.test("the CPU aims from the view alone", function()
	for _, level in { "easy", "medium", "hard" } do
		local a, b = started(2), started(2)
		b.ships[1] = Rules.random(Rng.new(4))
		local _, x = Cpu.next(a, 2, level, Rng.new(1), 3)
		local _, y = Cpu.next(b, 2, level, Rng.new(1), 3)
		t.eq(x, y, level)
	end
end)

-- Shots needed to sink a random fleet, averaged.
local function shotsToClear(level, games)
	local total = 0
	for seed = 1, games do
		local rng = Rng.new(seed * 13)
		local s = Rules.new(seed, 1)
		Rules.apply(s, 1, { ships = Rules.random(rng) }, 0)
		Rules.apply(s, 2, { ships = Rules.random(rng) }, 0)
		local shots = 0
		while s.phase == "fire" do
			s.turn = 1
			local _, action = Cpu.next(s, 1, level, rng, 1)
			t.ok(Rules.validate(s, 1, action, 1))
			Rules.apply(s, 1, action, 1)
			shots += 1
		end
		total += shots
	end
	return total / games
end

t.test("stronger levels need fewer shots", function()
	local easy, medium, hard =
		shotsToClear("easy", 200), shotsToClear("medium", 200), shotsToClear("hard", 200)
	print(`shots to clear: easy {easy}, medium {medium}, hard {hard}`)
	t.ok(easy > medium + 10 and medium > hard + 2.5)
end)

t.test("stronger levels win", function()
	for _, pair in { { "hard", "medium" }, { "medium", "easy" }, { "hard", "easy" } } do
		local wins, games = 0, 100
		for seed = 1, games do
			-- Sides swap so that going first evens out.
			local seats = if seed % 4 < 2 then { pair[1], pair[2] } else { pair[2], pair[1] }
			local r = t.playout(Rules, Cpu, seats, seed)
			wins += if seats[r.winner] == pair[1] then 1 else 0
		end
		print(`{pair[1]} beat {pair[2]} {wins}/{games}`)
		t.ok(wins >= 62, "too close")
	end
end)

t.done()
