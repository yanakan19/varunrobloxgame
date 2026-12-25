local Cpu = require("../../src/shared/Games/TankDuel/Cpu")
local Physics = require("../../src/shared/Games/TankDuel/Physics")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/TankDuel/Rules")
local t = require("./t")

local function shot(s, angle, power)
	return { shot = s.count + 1, angle = angle, power = power }
end

t.test("directions are unit vectors that mirror for the second tank", function()
	for d = 0, 89 do
		local x, y = Physics.direction(1, d)
		t.ok(math.abs(x * x + y * y - 1) < 1e-9)
		t.ok(math.abs(x - math.cos(math.rad(d))) < 1e-9 and math.abs(y - math.sin(math.rad(d))) < 1e-9)
		local ox = Physics.direction(2, d)
		t.eq(ox, -x)
	end
end)

t.test("the land follows the seed, keeps the tanks level and leaves room", function()
	for seed = 1, 200 do
		local heights, tanks = Physics.land(seed)
		t.eq(#heights, 101)
		t.eq({ Physics.land(seed) }, { heights, tanks })
		t.ok(tanks[1] < 25 and tanks[2] > 75)
		for _, x in tanks do
			t.eq(heights[x - 3], heights[x + 5])
		end
		for _, h in heights do
			t.ok(h > 5 and h < 60, "height " .. h)
		end
	end
	t.ok(Physics.land(1)[50] ~= Physics.land(2)[50])
end)

t.test("moves are checked", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(Rules.validate(s, 1, shot(s, 45, 60), 0))
	t.ok(not Rules.validate(s, 2, shot(s, 45, 60), 0), "out of turn")
	for _, bad in
		{ { 4, 50 }, { 90, 50 }, { 45.5, 50 }, { 45, 9 }, { 45, 101 }, { 0 / 0, 50 }, { 45, math.huge } }
	do
		t.ok(not Rules.validate(s, 1, shot(s, bad[1], bad[2]), 0))
	end
	t.ok(not Rules.validate(s, 1, { shot = 9, angle = 45, power = 50 }, 0), "stale")
	t.ok(Rules.validate(s, 1, Rules.timeout(s, 1), 0))
end)

t.test("the view has this turn's wind and nothing that tells the next", function()
	local s = Rules.new(5, 1)
	local view = Rules.view(s, 2)
	t.eq(view.seed, nil)
	t.eq(view.wind, s.wind)
	t.serialisable(view)
	local winds = {}
	for i = 1, 20 do
		Rules.apply(s, s.turn, Rules.timeout(s, s.turn), i)
		winds[s.wind] = true
		t.ok(math.abs(s.wind) <= Rules.WIND and s.wind == math.floor(s.wind))
	end
	local different = 0
	for _ in winds do
		different += 1
	end
	t.ok(different > 5, "the wind hardly changes")
end)

t.test("wind pushes the shell, and the same shot flies the same way", function()
	local s = Rules.new(3, 1)
	local calm = Physics.fly(s.heights, s.tanks, 1, 70, 50, 0)
	local blown = Physics.fly(s.heights, s.tanks, 1, 70, 50, 8)
	t.ok(blown.x > calm.x + 5)
	t.eq(Physics.fly(s.heights, s.tanks, 1, 70, 50, 0), calm)
	t.ok(calm.time < 8 and #calm.path < 300)
end)

t.test("damage goes by closeness", function()
	local s = Rules.new(3, 1)
	local mark = Physics.tank(s.heights, s.tanks[2])
	local function at(dx, tank)
		return Physics.damage(
			s.heights,
			s.tanks,
			{ path = {}, time = 1, x = mark.x + dx, y = mark.y, hit = "ground", tank = tank or 0 }
		)[2]
	end
	t.eq(at(0, 2), 50)
	t.ok(at(4) > at(6) and at(6) > at(8) and at(8) > 0)
	t.eq(at(9.5), 0)
end)

t.test("a crater lowers the land only around the burst, never below the floor", function()
	local s = Rules.new(3, 1)
	local before = table.clone(s.heights)
	Physics.crater(s.heights, 50, before[51])
	t.ok(s.heights[51] < before[51] - 4)
	t.eq(s.heights[58], before[58])
	for _ = 1, 40 do
		Physics.crater(s.heights, 50, s.heights[51])
	end
	t.ok(s.heights[51] >= Physics.FLOOR)
end)

t.test("a shot hurts, digs, keeps its path and hands over", function()
	local s = Rules.new(3, 1)
	local angle, power = Cpu.solve(s, 1, 0)
	local before = table.clone(s.heights)
	local events = Rules.apply(s, 1, shot(s, angle, power), 1)
	t.eq(events[1].kind, "shot")
	t.ok(s.hp[2] < 100, "the solved shot missed")
	t.eq(s.turn, 2)
	t.eq(Rules.view(s, 2).paths[1], events[1].path)
	local changed = false
	for i, h in s.heights do
		changed = changed or h ~= before[i]
	end
	t.ok(changed)
end)

t.test("out of health loses; the cap ends it with more health or a draw", function()
	local s = Rules.new(3, 1)
	s.hp[2] = 1
	local angle, power = Cpu.solve(s, 1, 0)
	Rules.apply(s, 1, shot(s, angle, power), 1)
	t.eq(Rules.result(s), { winner = 1, reason = "knockout", score = { s.hp[1], 0 } })
	t.eq(Rules.turn(s), 0)

	for _, case in { { 100, 100, 0 }, { 40, 60, 2 }, { 70, 60, 1 } } do
		local s2 = Rules.new(4, 2)
		s2.hp = { case[1], case[2] }
		for i = 1, Rules.CAP * 2 do
			t.eq(Rules.result(s2), nil)
			Rules.apply(s2, s2.turn, Rules.timeout(s2, s2.turn), i)
		end
		t.eq(Rules.result(s2).winner, case[3])
		t.eq(Rules.result(s2).reason, "limit")
	end
end)

t.test("best of three runs to the end", function()
	local result = t.playout(Rules, Cpu, { "hard", "easy" }, 9, 40000, { rounds = 3 })
	t.eq(result.reason, "rounds")
end)

-- A sensible person: a fair first guess, then more or less by where the last shell
-- fell, allowing roughly for a change of wind, with a shaky hand.
local function person(rng)
	local angle, power, lastWind, past = 45, nil, 0, nil
	local function bell()
		return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
	end
	return function(s, seat)
		local toward = if seat == 1 then 1 else -1
		local far = math.abs(s.tanks[3 - seat] - s.tanks[seat])
		if not power then
			power = math.sqrt(far * Physics.GRAVITY) / Physics.SPEED - toward * s.wind * 0.8 + bell() * 9
		elseif past then
			local short = far - (past.x - s.tanks[seat]) * toward
			power += math.clamp(short * 0.45, -15, 15) - toward * (s.wind - lastWind) * 0.8
			-- a hill in the way: aim higher
			if short > 30 and angle < 70 then
				angle += 10
			end
		end
		lastWind = s.wind
		local p = math.clamp(math.floor(power + bell() * 3 + 0.5), 10, 100)
		local action = { shot = s.count + 1, angle = angle, power = p }
		past = Physics.fly(s.heights, s.tanks, seat, angle, p, s.wind)
		return action
	end
end

t.test("easy, medium and hard win about 25, 50 and 75 percent against a sensible player", function()
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local won, games = 0, 300
		for seed = 1, games do
			local rng = Rng.new(seed * 17)
			local seat = 1 + seed % 2 -- the person's
			local human = person(rng)
			local s = Rules.new(seed * 101, 1 + (seed // 2) % 2)
			while not Rules.result(s) do
				local action
				if s.turn == seat then
					action = human(s, seat)
				else
					local _, chosen = Cpu.next(s, s.turn, level, rng, 0)
					action = chosen
				end
				t.ok(Rules.validate(s, s.turn, action, 0))
				Rules.apply(s, s.turn, action, 0)
			end
			local winner = Rules.result(s).winner
			won += if winner == 0 then 0.5 elseif winner ~= seat then 1 else 0
		end
		rates[level] = 100 * won / games
		print(`TankDuel CPU {level}: {math.floor(rates[level])}%`)
	end
	t.ok(rates.easy > 12 and rates.easy < 38, "easy " .. rates.easy)
	t.ok(rates.medium > 38 and rates.medium < 62, "medium " .. rates.medium)
	t.ok(rates.hard > 62 and rates.hard < 88, "hard " .. rates.hard)
end)

t.done()
