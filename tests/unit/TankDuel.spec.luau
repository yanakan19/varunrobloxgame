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

local function hit(heights, tanks, block, seat, wind)
	for _, angle in { 65, 55, 70, 45, 75, 60, 50, 80, 40, 85, 35, 30 } do
		for power = 20, 100 do
			local f = Physics.fly(heights, tanks, seat, angle, power, wind, block)
			if f.tank == 3 - seat then
				return true
			end
		end
	end
	return false
end

t.test("the land follows the seed: two flat sides and an obstacle between", function()
	local kinds, levels = {}, {}
	for seed = 1, 300 do
		local heights, tanks, block = Physics.land(seed)
		t.eq(#heights, 101)
		t.eq({ Physics.land(seed) }, { heights, tanks, block })
		t.ok(tanks[1] < 25 and tanks[2] > 75)
		kinds[block.kind] = true
		levels[math.sign(heights[tanks[1] + 1] - heights[tanks[2] + 1])] = true
		for _, x in tanks do
			-- flat under each tank, which is 10 wide, and well clear of the obstacle
			for d = -5, 5 do
				t.eq(heights[x + d + 1], heights[x + 1])
			end
			t.ok(math.abs(x - block.x) - block.half - 5 > 5, "a tank touches the obstacle")
		end
		t.ok(block.top >= math.max(heights[tanks[1] + 1], heights[tanks[2] + 1]) + 13)
	end
	t.ok(kinds.tower and kinds.windmill and kinds.rocks)
	t.ok(levels[-1] and levels[1], "either side can be the higher one")
end)

t.test("both tanks can hit each other over the obstacle in every wind", function()
	for seed = 1, 100 do
		local heights, tanks, block = Physics.land(seed * 7)
		for wind = -Rules.WIND, Rules.WIND do
			for seat = 1, 2 do
				t.ok(hit(heights, tanks, block, seat, wind), `seed {seed * 7} wind {wind} seat {seat}`)
			end
		end
	end
end)

t.test("turns go first, second, second, first; equal computers win as often either way", function()
	local s = Rules.new(3, 2)
	local order = {}
	for _ = 1, 8 do
		table.insert(order, s.turn)
		Rules.apply(s, s.turn, Rules.timeout(s, s.turn), 0)
	end
	t.eq(order, { 2, 1, 1, 2, 2, 1, 1, 2 })
	local won, games = 0, 300
	for seed = 1, games do
		local rng = Rng.new(seed * 31)
		local first = 1 + seed % 2
		local match = Rules.new(seed * 977, first)
		while not Rules.result(match) do
			local _, action = Cpu.next(match, match.turn, "medium", rng, 0)
			Rules.apply(match, match.turn, action, 0)
		end
		local winner = (Rules.result(match) :: any).winner
		won += if winner == first then 1 elseif winner == 0 then 0.5 else 0
	end
	print(`TankDuel first player wins {math.floor(100 * won / games)}%`)
	t.ok(math.abs(won / games - 0.5) < 0.08, "first wins " .. won / games)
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
	local function fly(wind)
		return Physics.fly(s.heights, s.tanks, 1, 75, 55, wind, s.block)
	end
	local calm = fly(0)
	t.ok(fly(8).x > calm.x + 5)
	t.eq(fly(0), calm)
	t.ok(calm.time <= 10 and #calm.path < 320)
end)

t.test("a shell that hits the obstacle bursts on it", function()
	local s = Rules.new(3, 1)
	local f = Physics.fly(s.heights, s.tanks, 1, 25, 70, s.wind, s.block)
	t.eq(f.hit, "block")
	t.ok(math.abs(f.x - (s.block.x - s.block.half)) < 1.5 and f.y <= s.block.top, `{f.x} {f.y}`)
	local events = Rules.apply(s, 1, shot(s, 25, 70), 1)
	t.eq({ events[1].hit, events[1].x, events[1].y }, { "block", f.x, f.y })
	t.eq(s.hp, { 3, 3 })
	t.eq(Rules.view(s, 2).block, s.block)
end)

t.test("a hit or a close burst costs one life, your own shell included", function()
	local s = Rules.new(3, 1)
	local function at(seat, dx, tank)
		local mark = Physics.tank(s.heights, s.tanks[seat])
		local flight = { path = {}, time = 1, x = mark.x + dx, y = mark.y, hit = "ground", tank = tank or 0 }
		return Physics.damage(s.heights, s.tanks, flight)[seat]
	end
	for seat = 1, 2 do
		t.eq({ at(seat, 0, seat), at(seat, 6), at(seat, 7) }, { 1, 1, 0 })
	end
end)

t.test("a shot takes a life, keeps its path and the land stays whole", function()
	local s = Rules.new(3, 1)
	local angle, power = Cpu.solve(s, 1, 0)
	local before = table.clone(s.heights)
	local events = Rules.apply(s, 1, shot(s, angle, power), 1)
	t.eq(events[1].kind, "shot")
	t.eq(s.hp, { 3, 2 }, "the solved shot missed")
	t.eq(s.turn, 2)
	t.eq(Rules.view(s, 2).paths[1], events[1].path)
	t.eq(s.heights, before)
end)

t.test("the last life ends it at once; the cap ends it with more lives or a draw", function()
	local s = Rules.new(3, 1)
	s.hp[2] = 1
	local angle, power = Cpu.solve(s, 1, 0)
	Rules.apply(s, 1, shot(s, angle, power), 1)
	t.eq(Rules.result(s), { winner = 1, reason = "knockout", score = { 3, 0 } })
	t.eq(Rules.turn(s), 0)

	for _, case in { { 3, 3, 0 }, { 1, 2, 2 }, { 3, 2, 1 } } do
		local s2 = Rules.new(4, 2)
		s2.hp = { case[1], case[2] }
		for i = 1, Rules.CAP * 2 do
			t.eq(Rules.result(s2), nil)
			Rules.apply(s2, s2.turn, Rules.timeout(s2, s2.turn), i)
		end
		t.eq(s2.turns, { Rules.CAP, Rules.CAP })
		t.eq(Rules.result(s2).winner, case[3])
		t.eq(Rules.result(s2).reason, "limit")
	end
end)

t.test("best of three runs to the end", function()
	local result = t.playout(Rules, Cpu, { "hard", "easy" }, 9, 40000, { rounds = 3 })
	t.eq(result.reason, "rounds")
end)

-- A sensible person: a fair first guess, then more or less by where the last shell
-- fell, higher when it struck the obstacle, allowing roughly for a change of wind,
-- with a shaky hand.
local function person(rng)
	local angle, power, lastWind, past = 60, nil, 0, nil
	local function bell()
		return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
	end
	return function(s, seat)
		local toward = if seat == 1 then 1 else -1
		local far = math.abs(s.tanks[3 - seat] - s.tanks[seat])
		if not power then
			power = math.sqrt(far * Physics.GRAVITY / 0.87) / Physics.SPEED
				- toward * s.wind * 0.7
				+ bell() * 8
		elseif past then
			local short = far - (past.x - s.tanks[seat]) * toward
			power -= toward * (s.wind - lastWind) * 0.7
			if past.hit == "block" then
				angle = math.min(75, angle + 8)
				power += 4
			else
				power += math.clamp(short * 0.4, -14, 14)
			end
		end
		lastWind = s.wind
		local p = math.clamp(math.floor(power + bell() * 2.5 + 0.5), 10, 100)
		local action = { shot = s.count + 1, angle = angle, power = p }
		past = Physics.fly(s.heights, s.tanks, seat, angle, p, s.wind, s.block)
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
