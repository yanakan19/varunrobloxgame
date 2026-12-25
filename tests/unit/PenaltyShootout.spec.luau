local Cpu = require("../../src/shared/Games/PenaltyShootout/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/PenaltyShootout/Rules")
local t = require("./t")

local function shoot(s, x, y, power)
	return { kick = s.kick, x = x, y = y, power = power or 0.6 }
end

local function dive(s, x, y, early)
	return { kick = s.kick, x = x, y = y, early = early or 0.5 }
end

-- Takes one kick with the outcome asked for and moves on.
local function take(s, goal, now)
	local shooter = s.shooter
	Rules.apply(s, shooter, shoot(s, 0.75, 0.3), now)
	local events = Rules.apply(s, 3 - shooter, dive(s, if goal then -0.8 else 0.75, 0.3, 1), now)
	t.eq(events[1].record.outcome, if goal then "goal" else "save")
	Rules.tick(s, now + Rules.SHOW + 0.1)
	return now + Rules.SHOW + 0.1
end

t.test("hard near the edges misses, the middle never does", function()
	t.eq({ Rules.landing(0.9, 0.9, 0.6) }, { 0.9, 0.9 })
	t.ok(Rules.missed(Rules.landing(0.9, 0.3, 1)))
	t.ok(Rules.missed(Rules.landing(0, 0.9, 1)))
	t.ok(not Rules.missed(Rules.landing(0.6, 0.6, 1)))
	for x = -10, 10 do
		for y = 0, 10 do
			t.ok(not Rules.missed(Rules.landing(x / 10, y / 10, Rules.CALM)))
		end
	end
end)

t.test("reach: smaller far out, early goes further, late follows a soft shot", function()
	t.ok(Rules.reach(1, 1) < Rules.reach(0, 0.35))
	local far = Rules.stretch(1, 0.9, 1)
	local short = Rules.stretch(1, 0.9, 0)
	t.ok(far > short)
	local function outcome(x, power, early)
		return Rules.resolve(1, { x = x, y = 0.25, power = power }, { x = 0, y = 0.35, early = early }).outcome
	end
	t.eq(outcome(0.55, 0.2, 0), "save", "a soft shot is read")
	t.eq(outcome(0.55, 0.9, 0), "goal", "a hard one is not")
	local corner = { x = 0.8, y = 0.3, power = 0.6 }
	t.eq(Rules.resolve(1, corner, { x = 0.8, y = 0.3, early = 1 }).outcome, "save")
	t.eq(Rules.resolve(1, corner, { x = 0.8, y = 0.3, early = 0 }).outcome, "goal")
end)

t.test("no choice shows in the other's view or events before both are in", function()
	for _, first in { "shooter", "keeper" } do
		local s = Rules.new(1, 1)
		local seat = if first == "shooter" then 1 else 2
		local other = 3 - seat
		local before = Rules.view(s, other)
		local action = if seat == 1 then shoot(s, 0.8, 0.5, 0.9) else dive(s, -0.8, 0.5, 0.9)
		t.ok(Rules.validate(s, seat, action, 1))
		t.eq(Rules.apply(s, seat, action, 1), {})
		t.eq(Rules.view(s, other), before)
		t.eq(Rules.view(s, seat).mine.x, action.x)
		t.ok(not Rules.validate(s, seat, action, 1), "twice")
		local reply = if seat == 1 then dive(s, 0, 0.3) else shoot(s, 0, 0.3)
		local events = Rules.apply(s, other, reply, 2)
		t.eq(events[1].kind, "kick")
		t.eq(Rules.view(s, 1).history, Rules.view(s, 2).history)
	end
end)

t.test("time out: a soft shot to the middle and a keeper who stays", function()
	local s = Rules.new(1, 2)
	t.eq(Rules.tick(s, Rules.DECIDE), {})
	local record = Rules.tick(s, Rules.DECIDE + 1)[1].record
	t.eq(record.shooter, 2)
	t.eq({ record.shot.x, record.shot.power, record.dive.early }, { 0, 0.2, 0 })
	t.eq(record.outcome, "save")
	t.ok(not Rules.validate(s, 1, dive(s, 0, 0.3), Rules.DECIDE + 1), "while it is shown")
	Rules.tick(s, Rules.DECIDE + 1.1 + Rules.SHOW)
	t.eq({ s.kick, s.shooter, s.phase }, { 2, 1, "aim" })
	t.ok(not Rules.validate(s, 1, { kick = 1, x = 0, y = 0, power = 0 }, 14), "an old kick")
end)

t.test("ends early once it cannot be caught", function()
	local s = Rules.new(1, 1)
	local now = 0
	for i = 1, 6 do
		now = take(s, i % 2 == 1, now)
	end
	t.eq(Rules.result(s), { winner = 1, reason = "penalties", score = { 3, 0 } })
end)

t.test("sudden death in pairs, a draw at ten each", function()
	local s = Rules.new(1, 1)
	local now = 0
	for _ = 1, 19 do
		now = take(s, true, now)
		t.eq(Rules.result(s), nil)
	end
	now = take(s, true, now)
	t.eq(Rules.result(s), { winner = 0, reason = "all square", score = { 10, 10 } })

	s, now = Rules.new(1, 1), 0
	for _ = 1, 10 do
		now = take(s, true, now)
	end
	now = take(s, true, now)
	t.eq(Rules.result(s), nil, "the other still has theirs to come")
	now = take(s, false, now)
	t.eq(Rules.result(s), { winner = 1, reason = "sudden death", score = { 6, 5 } })
end)

t.test("the number of shots comes from the options", function()
	for _, shots in { 3, 5, 10 } do
		t.eq(Rules.new(1, 1, { rounds = shots }).shots, shots)
	end
	t.eq(Rules.new(1, 1, { rounds = 99 }).shots, 5)
end)

t.test("bad input is refused", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.rejectsHostile(Rules, s, 2)
	for _, bad in { 0 / 0, math.huge, 1.5, "1" } do
		t.ok(not Rules.validate(s, 1, { kick = 1, x = bad, y = 0, power = 0 }, 0))
		t.ok(not Rules.validate(s, 1, { kick = 1, x = 0, y = 0, power = bad }, 0))
		t.ok(not Rules.validate(s, 2, { kick = 1, x = 0, y = bad, early = 0 }, 0))
	end
	t.ok(not Rules.validate(s, 2, { kick = 1, x = 0, y = 0, power = 0 }, 0), "a keeper needs early")
	-- extra fields are dropped, not passed on
	Rules.apply(s, 1, { kick = 1, x = 0, y = 0, power = 0, junk = {} }, 0)
	t.eq(s.picks[1].junk, nil)
end)

t.test("the cpu never looks at the other choice", function()
	for _, level in { "easy", "medium", "hard" } do
		for seed = 1, 20 do
			local a, b = Rules.new(seed, 1), Rules.new(seed, 1)
			a.picks[1] = shoot(a, 0.9, 0.9)
			b.picks[1] = shoot(b, -0.9, 0.1)
			local _, one = Cpu.next(a, 2, level, Rng.new(seed), 0)
			local _, two = Cpu.next(b, 2, level, Rng.new(seed), 0)
			t.eq(one, two)
			t.ok(Rules.validate(a, 2, one, 0))
		end
	end
end)

-- A sensible person: corners at a fair pace, dives to a side, never clever.
local function sensible(rng, s, shooting)
	local side = if rng:float() < 0.5 then -1 else 1
	if shooting then
		local x = if rng:float() < 0.1 then 0 else side * rng:range(0.45, 0.85)
		return shoot(s, x, rng:range(0.1, 0.7), rng:range(0.45, 0.8))
	end
	local x = if rng:float() < 0.2 then 0 else side * rng:range(0.4, 0.8)
	return dive(s, x, rng:range(0.2, 0.6), rng:range(0.3, 0.9))
end

t.test("cpu levels win about a quarter, half and three quarters", function()
	for level, wanted in { easy = 0.25, medium = 0.5, hard = 0.75 } do
		local rng = Rng.new(21)
		local wins, games = 0, 300
		for game = 1, games do
			local s = Rules.new(game, 1 + game % 2)
			local now = 0
			while not s.done do
				local mine = sensible(rng, s, s.shooter == 1)
				local _, theirs = Cpu.next(s, 2, level, rng, now)
				if Rules.validate(s, 1, mine, now) then
					Rules.apply(s, 1, mine, now)
					t.ok(Rules.validate(s, 2, theirs, now), level .. " chose badly")
					Rules.apply(s, 2, theirs, now)
				end
				now += Rules.SHOW + 0.1
				Rules.tick(s, now)
			end
			local winner = (Rules.result(s) :: any).winner
			wins += if winner == 2 then 1 elseif winner == 0 then 0.5 else 0
		end
		print(`{level}: {string.format("%.2f", wins / games)}`)
		t.ok(math.abs(wins / games - wanted) < 0.1, `{level} won {wins / games}`)
	end
end)

t.done()
