local Cpu = require("../../src/shared/Games/Knockout/Cpu")
local Physics = require("../../src/shared/Games/Knockout/Physics")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Knockout/Rules")
local t = require("./t")

local function still()
	return { { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 }, { x = 0, y = 0 } }
end

local function action(s, moves)
	return { volley = s.volley, moves = moves or still() }
end

local function both(s, one, two, now)
	Rules.apply(s, 1, action(s, one), now)
	return Rules.apply(s, 2, action(s, two), now)
end

local function finishShow(s)
	return Rules.tick(s, s.phaseAt + s.showFor + 0.01)
end

t.test("a full power move slides REACH, half as far at half", function()
	for _, power in { 1, 0.5 } do
		local sim =
			Physics.run(Physics.start({ { x = -40, y = 0, out = false } }, { { x = power, y = 0 } }, 100))
		t.ok(math.abs(sim.bodies[1].x - (-40 + Physics.REACH * power)) < 1)
	end
end)

t.test("a head-on hit passes the push on, and off the edge is out", function()
	local pucks = { { x = 0, y = 0, out = false }, { x = 40, y = 0, out = false } }
	local sim = Physics.run(Physics.start(pucks, { { x = 1, y = 0 } }, 50))
	t.ok(not sim.bodies[2].on, "the one hit goes over")
	t.ok(sim.bodies[1].on)
	t.ok(sim.bodies[1].x < 40, "the striker stops short")
end)

t.test("the start is the same turned round", function()
	local s = Rules.new(1, 1)
	for i = 1, 4 do
		t.eq({ s.pucks[i].x, s.pucks[i].y }, { -s.pucks[4 + i].x, -s.pucks[4 + i].y })
	end
end)

t.test("nothing of a choice shows before both are in", function()
	local s = Rules.new(1, 1)
	local before = Rules.view(s, 2)
	local moves = still()
	moves[1] = { x = 0.123, y = 0.5 }
	t.eq(Rules.apply(s, 1, action(s, moves), 1), {})
	t.eq(Rules.view(s, 2), before)
	t.eq(Rules.view(s, 1).mine[1].x, 0.123)
	t.ok(not Rules.validate(s, 1, action(s), 1), "twice")
	local events = Rules.apply(s, 2, action(s), 2)
	t.eq(events[1].kind, "volley")
	t.eq(Rules.view(s, 1).last, Rules.view(s, 2).last)
	t.eq(Rules.view(s, 1).mine, nil)
end)

t.test("the platform shrinks and pucks left outside fall; score waits for the replay", function()
	local s = Rules.new(1, 1)
	s.pucks[1].x = 47
	both(s, nil, nil, 1)
	t.ok(s.pucks[1].out)
	t.eq(Rules.view(s, 1).score, { 4, 4 }, "not yet told")
	t.ok(not Rules.validate(s, 1, action(s), 2), "while it plays")
	finishShow(s)
	t.eq(s.score, { 3, 4 })
	t.eq({ s.volley, s.half, s.phase }, { 2, 45, "aim" })
end)

t.test("out of time: the pucks stay where they are", function()
	local s = Rules.new(1, 1)
	t.eq(Rules.tick(s, Rules.DECIDE), {})
	local events = Rules.tick(s, Rules.DECIDE + 1)
	t.eq(events[1].kind, "volley")
	t.eq(Rules.left(s.pucks, 1), 4)
end)

t.test("knockout, both off, and the last volley", function()
	local s = Rules.new(1, 1)
	for i = 5, 8 do
		s.pucks[i].out = true
	end
	both(s, nil, nil, 1)
	t.eq(Rules.result(s), nil, "the replay first")
	finishShow(s)
	t.eq(Rules.result(s), { winner = 1, reason = "pushed off", score = { 4, 0 } })

	s = Rules.new(1, 1)
	for i = 1, 8 do
		s.pucks[i].x = if i % 2 == 0 then 49 else -49
	end
	both(s, nil, nil, 1)
	finishShow(s)
	t.eq(Rules.result(s), { winner = 0, reason = "all off", score = { 0, 0 } })

	s = Rules.new(1, 1)
	local now = 0
	while not Rules.result(s) do
		both(s, nil, nil, now)
		finishShow(s)
		now += 10
		t.ok(s.volley <= Rules.VOLLEYS)
	end
	t.eq(Rules.result(s).winner, 0, "nobody moved and the start fits the smallest ice")
end)

t.test("bad input is refused", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.rejectsHostile(Rules, s, 2)
	for _, bad in { 0 / 0, math.huge, 1.5, "1", {} } do
		local moves = still()
		moves[3] = { x = bad, y = 0 }
		t.ok(not Rules.validate(s, 1, action(s, moves), 0))
	end
	local moves = still()
	moves[3] = { x = 1, y = 1 }
	t.ok(not Rules.validate(s, 1, action(s, moves), 0), "too long")
	t.ok(not Rules.validate(s, 1, { volley = 1, moves = { moves[1] } }, 0), "four of them")
	t.ok(not Rules.validate(s, 1, { volley = 2, moves = still() }, 0), "another volley")
	t.ok(not Rules.validate(s, 1, action(s), Rules.DECIDE + 1), "too late")
end)

t.test("the cpu never looks at the other choice", function()
	for _, level in { "easy", "medium", "hard" } do
		local a, b = Rules.new(3, 1), Rules.new(3, 1)
		local full = still()
		full[1] = { x = 0, y = 1 }
		a.picks[1] = { moves = full }
		local _, one = Cpu.next(a, 2, level, Rng.new(9), 0)
		local _, two = Cpu.next(b, 2, level, Rng.new(9), 0)
		t.eq(one, two)
		t.ok(Rules.validate(b, 2, one, 0))
	end
end)

-- A sensible person: each puck goes for one of theirs at about the right strength,
-- or comes in from an edge that is about to go.
local function sensible(rng, s, seat)
	local moves = still()
	local nextHalf = Rules.halfFor(s.volley + 1)
	for i = 1, 4 do
		local own = s.pucks[(seat - 1) * 4 + i]
		local aim, near = nil, math.huge
		for j = 1, 4 do
			local them = s.pucks[(2 - seat) * 4 + j]
			local d = (them.x - own.x) ^ 2 + (them.y - own.y) ^ 2
			if not them.out and d < near then
				aim, near = them, d
			end
		end
		local x, y, power
		if not aim or math.max(math.abs(own.x), math.abs(own.y)) > nextHalf - 3 then
			x, y = -own.x, -own.y
			power = math.sqrt(x * x + y * y) * 0.6 / Physics.REACH
		else
			x, y = aim.x - own.x, aim.y - own.y
			power = (math.sqrt(near) + rng:range(0, 25)) / Physics.REACH
		end
		local side = rng:range(-0.15, 0.15)
		x, y = x - y * side, y + x * side
		local length = math.sqrt(x * x + y * y)
		power = math.min(power, 0.99)
		if length > 0 then
			moves[i] = { x = x / length * power, y = y / length * power }
		end
	end
	return action(s, moves)
end

local function rate(level, matches)
	local won, volleys = 0, 0
	for seed = 1, matches do
		local rng = Rng.new(seed * 7 + 1)
		local mine = Rng.new(seed * 13 + 5)
		local s = Rules.new(seed, 1)
		local cpu = 1 + seed % 2
		local now = 0
		while not Rules.result(s) do
			local _, chosen = Cpu.next(s, cpu, level, rng, now)
			local other = sensible(mine, s, 3 - cpu)
			Rules.apply(s, cpu, chosen, now)
			Rules.apply(s, 3 - cpu, other, now)
			finishShow(s)
			volleys += 1
			now += 10
		end
		local winner = Rules.result(s).winner
		won += if winner == cpu then 1 elseif winner == 0 then 0.5 else 0
	end
	return won / matches, volleys / matches
end

t.test("cpu levels win about a quarter, half and three quarters", function()
	local matches = 40
	for i, level in { "easy", "medium", "hard" } do
		local wanted = i / 4
		local got, volleys = rate(level, matches)
		print(`{level}: {got} ({volleys} volleys)`)
		t.ok(math.abs(got - wanted) < 0.13, `{level} won {got}`)
	end
end)
t.done()
