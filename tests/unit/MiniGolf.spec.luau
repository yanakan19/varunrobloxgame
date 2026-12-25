local Cpu = require("../../src/shared/Games/MiniGolf/Cpu")
local Holes = require("../../src/shared/Games/MiniGolf/Holes")
local Physics = require("../../src/shared/Games/MiniGolf/Physics")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/MiniGolf/Rules")
local t = require("./t")

local function covered(rects, x, y, pad)
	for _, r in rects do
		if x > r.x - pad and x < r.x + r.w + pad and y > r.y - pad and y < r.y + r.h + pad then
			return true
		end
	end
	return false
end

t.test("holes are well formed", function()
	t.ok(#Holes.list >= 12 and #Holes.list <= 16)
	for _, hole in Holes.list do
		for _, p in { hole.tee, hole.cup } do
			t.ok(not covered(hole.walls, p.x, p.y, 4), hole.name .. " tee or cup by a wall")
			t.ok(not covered(hole.water, p.x, p.y, 4), hole.name .. " tee or cup by water")
			t.ok(not covered(hole.sand, p.x, p.y, 0), hole.name .. " tee or cup in sand")
		end
	end
	t.eq(Holes.course(5), Holes.course(5))
	local seen = {}
	for seed = 1, 300 do
		for tier, pick in Holes.course(seed) do
			t.eq(Holes.list[pick.id].tier, tier)
			seen[pick.id] = true
		end
	end
	for id in Holes.list do
		t.ok(seen[id], "never picked: " .. id)
	end
end)

t.test("the same stroke gives the same flight, mirrored too", function()
	for id, hole in Holes.list do
		local rng = Rng.new(id)
		for _ = 1, 30 do
			local x, y, p = rng:range(-1, 1), rng:range(-1, -0.1), rng:float()
			local a = Physics.simulate(hole, hole.tee.x, hole.tee.y, x, y, p, true)
			local b = Physics.simulate(hole, hole.tee.x, hole.tee.y, x, y, p)
			t.eq({ a.x, a.y, a.time, a.outcome }, { b.x, b.y, b.time, b.outcome })
			t.ok(a.time <= 6.0001, "stroke too long")
			local other = Holes.get(id, true)
			local c = Physics.simulate(other, other.tee.x, other.tee.y, -x, y, p)
			t.eq(c.outcome, a.outcome, hole.name .. " mirror differs")
			t.ok(math.abs(c.x - (100 - a.x)) < 0.5, hole.name .. " mirror drifts")
		end
	end
end)

t.test("nothing tunnels at full power", function()
	for _, hole in Holes.list do
		for i = 1, 90 do
			local angle = i / 90 * 2 * math.pi
			local f =
				Physics.simulate(hole, hole.tee.x, hole.tee.y, math.cos(angle), math.sin(angle), 1, true)
			local path = f.path :: { number }
			for at = 1, #path - 2, 2 do
				local x, y = path[at], path[at + 1]
				t.ok(x >= 2 and x <= 98 and y >= 2 and y <= 138, hole.name .. " left the course")
				t.ok(not covered(hole.walls, x, y, 0), hole.name .. " inside a wall")
			end
		end
	end
end)

t.test("no straight hole in one except on easy holes", function()
	for _, hole in Holes.list do
		if hole.tier > 1 then
			local x, y = hole.cup.x - hole.tee.x, hole.cup.y - hole.tee.y
			for p = 0, 200 do
				local f = Physics.simulate(hole, hole.tee.x, hole.tee.y, x, y, p / 200)
				t.ok(f.outcome ~= "sunk", `{hole.name}: straight at power {p / 200}`)
			end
		end
	end
end)

-- Beam search over strokes: the fewest it finds, or nil within `limit`.
local function solve(hole, limit)
	local places = { { x = hole.tee.x, y = hole.tee.y } }
	for depth = 1, limit do
		local found = {}
		for _, from in places do
			for i = 0, 71 do
				local angle = i / 72 * 2 * math.pi
				local x, y = math.cos(angle), math.sin(angle)
				for p = 1, 16 do
					local f = Physics.simulate(hole, from.x, from.y, x, y, p / 16)
					if f.outcome == "sunk" then
						return depth
					elseif f.outcome == "rest" then
						table.insert(found, { x = f.x, y = f.y, rating = Cpu.rate(hole, f) })
					end
				end
			end
		end
		table.sort(found, function(a, b)
			return a.rating < b.rating
		end)
		places = {}
		for _, place in found do
			local apart = true
			for _, other in places do
				apart = apart and math.abs(place.x - other.x) + math.abs(place.y - other.y) > 6
			end
			if apart then
				table.insert(places, place)
				if #places >= 6 then
					break
				end
			end
		end
	end
	return nil
end

t.test("every hole can be done in par", function()
	for _, hole in Holes.list do
		local n = solve(hole, hole.par)
		t.ok(n, `{hole.name}: no solution in {hole.par}`)
	end
end)

local function shot(x, y, power)
	local length = math.sqrt(x * x + y * y)
	return { x = x / length, y = y / length, power = power }
end

t.test("validate", function()
	local s = Rules.new(3, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in
		{
			{ x = 1, y = 1, power = 0.5 },
			{ x = 0, y = 0, power = 0.5 },
			{ x = 0, y = -1, power = 1.1 },
			{ x = 0, y = -1, power = 0 / 0 },
			{ x = 0 / 0, y = -1, power = 1 },
			{ x = 0, y = -1 },
		}
	do
		t.ok(not Rules.validate(s, 1, bad, 1))
	end
	local a = shot(0, -1, 0.5)
	t.ok(Rules.validate(s, 1, a, 1))
	t.ok(not Rules.validate(s, 1, a, 181))
	Rules.apply(s, 1, a, 1)
	t.ok(not Rules.validate(s, 1, a, 1.2), "struck a rolling ball")
	t.ok(Rules.validate(s, 2, a, 1.2), "the other seat is free")
	t.ok(Rules.validate(s, 1, a, s.restAt[1]))
	t.ok(not Rules.validate(Rules.new(3, 1, { solo = true }), 2, a, 1))
end)

t.test("stroke limit, time up, scores and best", function()
	local s = Rules.new(3, 1)
	local now = 0
	for i = 1, 7 do
		-- a tap that goes nowhere
		local events = Rules.apply(s, 1, shot(0, 1, 0), now)
		t.serialisable(events)
		t.eq(events[1].complete, i == 7)
		now += 2
	end
	t.eq(s.cards[1], { 8 })
	t.eq(s.hole[1], 2)
	t.eq(Rules.view(s, 1).score, { 8, 0 })
	t.ok(not Rules.result(s))
	Rules.apply(s, 2, shot(0, 1, 0), now)
	Rules.finish(s, 180)
	t.serialisable(Rules.view(s, 2))
	t.eq(s.cards[1], { 8, 8, 8 })
	t.eq(Rules.result(s), { winner = 0, reason = "strokes", score = { 24, 24 } })
	t.eq(Rules.best(s, 1), nil)
end)

t.test("ties go to the clearly faster", function()
	local s = Rules.new(3, 1)
	s.cards = { { 3, 3, 3 }, { 3, 3, 3 } }
	s.holed = { 3, 3 }
	s.doneAt = { 60, 63 }
	t.eq((Rules.result(s) :: any).winner, 0)
	s.doneAt = { 70, 63 }
	t.eq((Rules.result(s) :: any).winner, 2)
	s.cards[2] = { 3, 3, 4 }
	t.eq((Rules.result(s) :: any).winner, 1)
	t.eq(Rules.best(s, 1), 9)
end)

t.test("solo ends when seat 1 is done", function()
	local s = Rules.new(9, 1, { solo = true })
	local rng = Rng.new(1)
	local now = 0
	for _ = 1, 30 do
		if Rules.result(s) then
			break
		end
		local wait, action = Cpu.next(s, 1, "hard", rng, now)
		now += wait
		t.ok(Rules.validate(s, 1, action, now))
		Rules.apply(s, 1, action, now)
	end
	local result = Rules.result(s) :: any
	t.ok(result, "solo never ended")
	t.eq(Rules.view(s, 1).solo, true)
	t.ok(Rules.best(s, 1))
end)

t.test("the levels are clearly different", function()
	for _, pair in { { "medium", "easy" }, { "hard", "medium" } } do
		local wins = 0
		for seed = 1, 30 do
			local result = t.playout(Rules, Cpu, pair, seed)
			if result.winner == 1 then
				wins += 1
			end
		end
		t.ok(wins >= 18, `{pair[1]} beat {pair[2]} only {wins} of 30`)
	end
end)

t.done()
