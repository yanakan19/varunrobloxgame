local Cpu = require("../../src/shared/Games/Archery/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Archery/Rules")
local t = require("./t")

local function shot(s, x, y, now)
	local sx, sy = Rules.sway(s.sway, now)
	local seat = s.turn
	local wind = s.wind[#s.shots[seat] + 1]
	local action = {
		arrow = #s.shots[1] + #s.shots[2] + 1,
		x = x - sx - wind * Rules.PUSH,
		y = y - sy,
		at = now,
	}
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("rings score ten to one, a line takes the higher, off is nothing", function()
	t.eq(Rules.points(0, 0), 10)
	t.eq(Rules.points(0.1, 0), 10)
	t.eq(Rules.points(0.101, 0), 9)
	t.eq(Rules.points(0, -0.55), 5)
	t.eq(Rules.points(1, 0), 1)
	t.eq(Rules.points(1.001, 0), 0)
end)

t.test("the sway stays small, moves smoothly and follows the seed", function()
	local a, b = Rules.new(1, 1), Rules.new(2, 1)
	t.ok(Rules.sway(a.sway, 3) ~= Rules.sway(b.sway, 3))
	local px, py = Rules.sway(a.sway, 0)
	for i = 1, 3000 do
		local x, y = Rules.sway(a.sway, i / 100)
		t.ok(math.abs(x) <= 0.10501 and math.abs(y) <= 0.10001)
		t.ok(math.abs(x - px) < 0.006 and math.abs(y - py) < 0.006, "a jump")
		px, py = x, y
	end
end)

t.test("wind pushes sideways, harder for a steady sight", function()
	local s = Rules.new(3, 1)
	local x, y = Rules.land(s.sway, 4, 0, 0, 2, true)
	t.ok(math.abs(x - 4 * Rules.PUSH * Rules.STEADY) < 1e-9)
	t.eq(y, 0)
	local sx, sy = Rules.sway(s.sway, 2)
	x, y = Rules.land(s.sway, -4, 0, 0, 2)
	t.ok(math.abs(x - (sx - 4 * Rules.PUSH)) < 1e-9 and math.abs(y - sy) < 1e-9)
end)

t.test("three arrows a turn, nine each, the same wind for both", function()
	local s = Rules.new(1, 2)
	t.eq(#s.wind, 9)
	local winds = { {}, {} }
	local now = 0
	while not Rules.result(s) do
		now += 2
		local seat = s.turn
		table.insert(winds[seat], Rules.view(s, seat).wind)
		local events = shot(s, if seat == 1 then 0 else 0.95, 0, now)
		t.eq(events[1].points, if seat == 1 then 10 else 1)
		t.eq(s.turn, if #s.shots[seat] % 3 == 0 then 3 - seat else seat)
	end
	t.eq(winds[1], winds[2])
	t.eq(Rules.result(s), { winner = 1, reason = "arrows", score = { 90, 9 } })
	t.eq(Rules.best(s, 1), 90)
	t.eq(Rules.turn(s), 0)
end)

t.test("level on points goes to the tens", function()
	local s = Rules.new(1, 1)
	for i = 1, 9 do
		s.shots[1][i] = { x = 0, y = 0, points = if i == 1 then 10 elseif i == 2 then 8 else 9 }
		s.shots[2][i] = { x = 0, y = 0, points = 9 }
	end
	t.eq(Rules.result(s), { winner = 1, reason = "tens", score = { 81, 81 } })
	s.shots[1] = table.clone(s.shots[2])
	t.eq(Rules.result(s), { winner = 0, reason = "level", score = { 81, 81 } })
end)

t.test("length: three, five or ten turns; practice is always three, alone", function()
	t.eq(Rules.new(1, 1).ends, 3)
	t.eq(Rules.new(1, 1, { rounds = 10 }).ends, 10)
	t.eq(Rules.new(1, 1, { rounds = 4 }).ends, 3)
	local s = Rules.new(1, 2, { solo = true, rounds = 10 })
	t.eq({ s.ends, s.turn }, { 3, 1 })
	for i = 1, 9 do
		t.ok(not Rules.result(s))
		shot(s, 0, 0, i * 2)
		t.ok(Rules.turn(s) == 1 or i == 9)
	end
	t.eq(Rules.result(s), { winner = 1, reason = "arrows", score = { 90, 0 } })
	t.ok(Rules.view(s, 1).solo)
end)

t.test("hostile and late actions are refused; a timeout loses one arrow", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	local good = { arrow = 1, x = 0, y = 0, at = 10 }
	t.ok(Rules.validate(s, 1, good, 10.5))
	t.ok(not Rules.validate(s, 2, good, 10.5))
	for _, bad in
		{
			{ arrow = 2, x = 0, y = 0 },
			{ arrow = 1, x = 0 / 0, y = 0 },
			{ arrow = 1, x = 0, y = 1e9 },
			{ arrow = 1, x = "0", y = 0 },
			{ arrow = 1, x = 0, y = 0, at = 8 },
			{ arrow = 1, x = 0, y = 0, at = 12 },
			{ arrow = 1, x = 0, y = 0, steady = 1 },
			{ arrow = 1, pass = false },
		} :: { any }
	do
		t.ok(not Rules.validate(s, 1, bad, 10))
	end
	Rules.apply(s, 1, Rules.timeout(s, 1), 20)
	t.eq({ #s.shots[1], s.turn, s.shots[1][1].points }, { 1, 1, 0 })
end)

t.test("the view tells only the wind of the arrow about to fly", function()
	local s = Rules.new(5, 1)
	local view = Rules.view(s, 2)
	t.serialisable(view)
	t.eq(view.wind, s.wind[1])
end)

-- A sensible person: allows for the wind, not quite rightly, lets the sight wander
-- a little and misses by about a ring and a half.
local function person(s, seat, rng, now)
	local function bell()
		return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
	end
	local wind = s.wind[#s.shots[seat] + 1]
	local sx, sy = Rules.sway(s.sway, now)
	-- reacting a fifth of a second late to where the sight is
	local lx, ly = Rules.sway(s.sway, now - 0.2)
	return {
		arrow = #s.shots[1] + #s.shots[2] + 1,
		x = -wind * Rules.PUSH * (1 + 0.3 * bell()) - lx + bell() * 0.14,
		y = -ly + bell() * 0.14,
		at = now,
	},
		sx,
		sy
end

t.test("easy, medium and hard against a sensible person", function()
	for level, range in { easy = { 0.12, 0.38 }, medium = { 0.38, 0.62 }, hard = { 0.62, 0.88 } } do
		local rng = Rng.new(11)
		local won = 0
		local matches = 200
		for i = 1, matches do
			local s = Rules.new(i, 1 + i % 2)
			local now = 0
			while not Rules.result(s) do
				local seat = s.turn
				local action
				if seat == 1 then
					now += 2
					action = person(s, seat, rng, now)
				else
					local wait
					wait, action = Cpu.next(s, seat, level, rng, now)
					now += wait
				end
				t.ok(Rules.validate(s, seat, action, now), "refused")
				Rules.apply(s, seat, action, now)
			end
			local winner = Rules.result(s).winner
			won += if winner == 2 then 1 elseif winner == 0 then 0.5 else 0
		end
		print(`{level}: the computer wins {won / matches}`)
		t.ok(won / matches >= range[1] and won / matches <= range[2], level .. " " .. won / matches)
	end
end)

t.done()
