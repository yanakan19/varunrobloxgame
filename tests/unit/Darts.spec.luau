local Cpu = require("../../src/shared/Games/Darts/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Darts/Rules")
local t = require("./t")

-- A dart that lands on (number, mult), whatever the ring is doing.
local function at(s, number, mult, now)
	local x, y = Rules.spot(number, mult)
	local sx, sy = Rules.sway(s.sway, now)
	return { dart = s.count + 1, x = x - sx, y = y - sy, at = now }
end

local function throw(s, seat, number, mult, now)
	local action = at(s, number, mult, now)
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("the board: numbers in order, doubles, trebles, both bulls, off the board", function()
	t.eq({ Rules.hit(0, 0) }, { 25, 2, 50 })
	t.eq({ Rules.hit(0, 0.09) }, { 25, 1, 25 })
	t.eq({ Rules.hit(0, 0.61) }, { 20, 3, 60 })
	t.eq({ Rules.hit(0, 0.97) }, { 20, 2, 40 })
	t.eq({ Rules.hit(0, -0.8) }, { 3, 1, 3 })
	t.eq({ Rules.hit(0.8, 0) }, { 6, 1, 6 })
	t.eq({ Rules.hit(-0.8, 0) }, { 11, 1, 11 })
	t.eq({ Rules.hit(0, 1.01) }, { 0, 0, 0 })
	for _, number in Rules.NUMBERS do
		for mult = 1, 3 do
			t.eq({ Rules.hit(Rules.spot(number, mult)) }, { number, mult, number * mult })
		end
	end
end)

t.test("the sway stays small, moves smoothly and follows the seed", function()
	local a, b = Rules.new(1, 1), Rules.new(2, 1)
	t.ok(Rules.sway(a.sway, 3) ~= Rules.sway(b.sway, 3))
	local px, py = Rules.sway(a.sway, 0)
	for i = 1, 3000 do
		local x, y = Rules.sway(a.sway, i / 100)
		t.ok(math.abs(x) <= 0.15001 and math.abs(y) <= 0.14001)
		t.ok(math.abs(x - px) < 0.008 and math.abs(y - py) < 0.008, "a jump")
		px, py = x, y
	end
end)

t.test("three darts a turn come off what is left", function()
	local s = Rules.new(1, 1)
	throw(s, 1, 20, 3, 1)
	throw(s, 1, 20, 1, 2)
	t.eq({ s.left[1], s.turn, #s.darts }, { 221, 1, 2 })
	throw(s, 1, 5, 2, 3)
	t.eq({ s.left[1], s.turn, #s.darts, #s.last, s.lastBy }, { 211, 2, 0, 3, 1 })
end)

t.test("below zero gives the turn back; exactly zero wins", function()
	local s = Rules.new(1, 1)
	s.left[1], s.from = 40, 40
	throw(s, 1, 10, 1, 1)
	local events = throw(s, 1, 20, 2, 2)
	t.ok(events[1].bust)
	t.eq({ s.left[1], s.turn }, { 40, 2 })
	throw(s, 2, 1, 1, 3)
	throw(s, 2, 1, 1, 4)
	throw(s, 2, 1, 1, 5)
	throw(s, 1, 20, 1, 6)
	throw(s, 1, 20, 1, 7)
	t.eq(Rules.result(s), { winner = 1, reason = "zero", score = { 0, 298 } })
	t.eq(Rules.turn(s), 0)
end)

t.test("one is not a bust: no double needed", function()
	local s = Rules.new(1, 1)
	s.left[1], s.from = 2, 2
	throw(s, 1, 1, 1, 1)
	t.eq(s.left[1], 1)
	throw(s, 1, 1, 1, 2)
	t.eq(s.winner, 1)
end)

t.test("fifteen turns each, then the lower score wins and level is a draw", function()
	for _, case in { { 100, 101, 1 }, { 101, 100, 2 }, { 100, 100, 0 } } do
		local s = Rules.new(1, 1)
		s.turns, s.left = { 14, 14 }, { case[1], case[2] }
		Rules.apply(s, 1, Rules.timeout(s, 1), 1)
		t.eq(Rules.result(s), nil)
		Rules.apply(s, 2, Rules.timeout(s, 2), 2)
		t.eq(Rules.result(s), { winner = case[3], reason = "limit", score = { case[1], case[2] } })
	end
end)

t.test("the turn clock runs on between darts and restarts for the next player", function()
	local s = Rules.new(1, 1)
	local function deadline(events, now)
		return now + Rules.turnSeconds + events[1].pause
	end
	local first = deadline(throw(s, 1, 1, 1, 10), 10)
	t.ok(math.abs(first - (25 + Rules.FLY)) < 1e-9)
	local second = deadline(throw(s, 1, 1, 1, 20), 20)
	t.ok(math.abs(second - (first + Rules.FLY)) < 1e-9)
	local third = deadline(throw(s, 1, 1, 1, 22), 22)
	t.ok(math.abs(third - (22 + Rules.FLY + Rules.HANDOVER + 25)) < 1e-9)
end)

t.test("a throw is checked: turn, order, numbers and time", function()
	local s = Rules.new(1, 1)
	local good = { dart = 1, x = 0, y = 0, at = 10 }
	t.ok(Rules.validate(s, 1, good, 10.3))
	t.ok(not Rules.validate(s, 2, good, 10.3), "not their turn")
	t.ok(not Rules.validate(s, 1, good, 11), "too old")
	t.ok(not Rules.validate(s, 1, good, 9), "from the future")
	for _, bad in { 0 / 0, math.huge, 1.4, -1.4, "0" } do
		t.ok(not Rules.validate(s, 1, { dart = 1, x = bad, y = 0 }, 10))
		t.ok(not Rules.validate(s, 1, { dart = 1, x = 0, y = bad }, 10))
		t.ok(not Rules.validate(s, 1, { dart = 1, x = 0, y = 0, at = bad }, 10))
	end
	for _, bad in { {}, { dart = 2, x = 0, y = 0 }, { dart = 1, pass = "yes" }, "x", 3 } do
		t.ok(not Rules.validate(s, 1, bad, 10))
	end
	Rules.apply(s, 1, good, 10.3)
	t.ok(not Rules.validate(s, 1, good, 10.3), "the same dart twice")
	t.ok(not Rules.validate(s, 1, { dart = 2, x = 0, y = 0, at = 9.9 }, 10.3), "before the last")
end)

t.test("finishes are suggested only when one dart can do it", function()
	for left = 1, 301 do
		local number, mult = Rules.finisher(left)
		if number then
			t.eq(number * mult, left)
		else
			for n = 1, 20 do
				t.ok(n ~= left and n * 2 ~= left and n * 3 ~= left, tostring(left))
			end
		end
	end
end)

t.test("best of three legs: the starter alternates and it ends", function()
	local s = Rules.new(3, 1, { rounds = 3 })
	t.eq(s.series.total, 3)
	s.left[1], s.from = 20, 20
	throw(s, 1, 20, 1, 1)
	t.eq(Rules.result(s), nil)
	Rules.tick(s, 10)
	t.eq({ s.turn, s.left[1], s.series.round }, { 2, 301, 2 })
end)

-- A sensible player: the right bed, the ring allowed for, and a middling arm.
t.test("CPU levels beat a sensible player about 1, 2 and 3 times in 4", function()
	local function bell(rng)
		return (rng:float() + rng:float() + rng:float() + rng:float() - 2) * 1.732
	end
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local rng, wins, games = Rng.new(7), 0, 1000
		for g = 1, games do
			local s, now = Rules.new(g, 1 + g % 2), 0
			while not s.done do
				local seat = Rules.turn(s)
				local action
				if seat == 1 then
					now += 1.5
					action = at(s, Cpu.target(s.left[1]), select(2, Cpu.target(s.left[1])), now)
					action.x = math.clamp(action.x + bell(rng) * 0.16, -1.3, 1.3)
					action.y = math.clamp(action.y + bell(rng) * 0.16, -1.3, 1.3)
				else
					local wait
					wait, action = Cpu.next(s, 2, level, rng, now)
					now += wait
				end
				t.ok(Rules.validate(s, seat, action, now), "illegal")
				Rules.apply(s, seat, action, now)
			end
			wins += if s.winner == 2 then 1 elseif s.winner == 0 then 0.5 else 0
		end
		rates[level] = wins / games
		print(`darts cpu {level}: {rates[level]}`)
	end
	t.ok(rates.easy > 0.18 and rates.easy < 0.35, "easy " .. rates.easy)
	t.ok(rates.medium > 0.4 and rates.medium < 0.6, "medium " .. rates.medium)
	t.ok(rates.hard > 0.65 and rates.hard < 0.85, "hard " .. rates.hard)
end)

t.done()
