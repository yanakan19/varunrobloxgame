--!strict
local t = require("./t")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/MapPin/Rules")
local Cpu = require("../../src/shared/Games/MapPin/Cpu")
local Places = require("../../src/shared/Games/MapPin/Places")

t.test("places are on the map, plentiful and not doubled", function()
	local seen: { [string]: boolean } = {}
	local count = 0
	for _, tier in Places do
		for _, place in tier do
			count += 1
			t.ok(not seen[place.name], "twice: " .. place.name)
			seen[place.name] = true
			t.ok(place.lat >= -90 and place.lat <= 90 and place.lon >= -180 and place.lon <= 180, place.name)
		end
		t.ok(#tier >= 20)
	end
	t.ok(count >= 200, "only " .. count)
end)

t.test("distance and points", function()
	t.ok(math.abs(Rules.distance(51.51, -0.13, 48.86, 2.35) - 344) < 5, "London to Paris")
	t.ok(math.abs(Rules.distance(0, 179, 0, -179) - 222) < 3, "over the date line")
	t.ok(math.abs(Rules.distance(90, 0, -90, 0) - 20015) < 5)
	t.eq(Rules.points(0), 1000)
	t.eq(Rules.points(100), 1000)
	t.ok(Rules.points(8000) < 10 and Rules.points(20000) == 0)
	local before = 1000
	for km = 0, 9000, 50 do
		local points = Rules.points(km)
		t.ok(points <= before and before - points < 40, "not smooth at " .. km)
		before = points
	end
end)

t.test("matches: easy first, no repeats, three, five or ten", function()
	for seed = 1, 200 do
		for _, rounds in Rules.CHOICES do
			local state = Rules.new(seed, 1, { rounds = rounds })
			t.eq(#state.places, rounds)
			local seen, last = {}, 0
			for _, place in state.places do
				t.ok(not seen[place.name])
				seen[place.name] = true
				local tier = 0
				for i, list in Places do
					tier = if table.find(list, place) then i else tier
				end
				t.ok(tier >= last)
				last = tier
			end
		end
	end
	t.eq(#Rules.new(1, 1).places, 5)
end)

t.test("nothing is told before both have locked", function()
	local state = Rules.new(3, 1)
	local action = { round = 1, lat = 10, lon = 20 }
	t.ok(Rules.validate(state, 1, action, 2))
	Rules.apply(state, 1, action, 2)
	local theirs = Rules.view(state, 2)
	t.eq(theirs.reveal, nil)
	t.eq(theirs.pin, false)
	t.eq(theirs.score, { 0, 0 })
	t.eq(theirs.opponentLocked, true)
	-- nothing in the view but the name says where the place or their pin is
	local function walk(value: any)
		if type(value) == "table" then
			for key, each in value do
				t.ok(key ~= "lat" and key ~= "lon" and key ~= "km", "leak " .. tostring(key))
				walk(each)
			end
		end
	end
	walk(theirs)
	t.ok(not Rules.validate(state, 1, action, 3), "locked once")
	local events = Rules.apply(state, 2, { round = 1, lat = 0, lon = 0 }, 4)
	t.eq(events[#events].kind, "reveal")
	t.eq(Rules.view(state, 1).reveal.lat, state.places[1].lat)
end)

t.test("bad actions", function()
	local state = Rules.new(1, 1)
	for _, bad in
		{
			5,
			{},
			{ round = 2, lat = 0, lon = 0 },
			{ round = 1, lat = 91, lon = 0 },
			{ round = 1, lat = 0, lon = 181 },
			{ round = 1, lat = 0 / 0, lon = 0 },
			{ round = 1, lat = "1", lon = 0 },
		} :: { any }
	do
		t.ok(not Rules.validate(state, 1, bad, 1))
	end
	t.ok(not Rules.validate(state, 1, { round = 1, lat = 0, lon = 0 }, 16))
	t.eq(Rules.tick(state, 15), {})
	t.eq(Rules.tick(state, 15.6)[1].kind, "reveal")
	t.eq(state.gains, { 0, 0 })
end)

t.test("a match ends, and practice keeps a best", function()
	local state = Rules.new(9, 1, { solo = true })
	local now = 0
	for round = 1, 5 do
		local place = state.places[round]
		Rules.apply(state, 1, { round = round, lat = place.lat, lon = place.lon }, now + 1)
		now += 1 + Rules.REVEAL + 0.1
		Rules.tick(state, now)
	end
	t.eq(Rules.result(state), { winner = 1, reason = "closest", score = { 5000, 0 } })
	t.eq(Rules.best(state, 1), 5000)
end)

t.test("levels win about 25, 50 and 75 percent against a sensible player", function()
	local rng = Rng.new(11)
	for level, target in { easy = 0.25, medium = 0.5, hard = 0.75 } do
		local won, games = 0, 4000
		for game = 1, games do
			local state = Rules.new(game, 1)
			local mine, theirs = 0, 0
			for round = 1, 5 do
				state.round, state.phase, state.pins = round, "ask", { false, false }
				local place = state.places[round]
				local _, action = Cpu.next(state, 2, level, rng, 0)
				local person = Cpu.throw(place, Cpu.scale(place.name), rng)
				mine += Rules.points(Rules.distance(action.lat, action.lon, place.lat, place.lon))
				theirs += Rules.points(Rules.distance(person.lat, person.lon, place.lat, place.lon))
			end
			won += if mine > theirs then 1 elseif mine == theirs then 0.5 else 0
		end
		local rate = won / games
		print(`CPU {level}: {math.floor(rate * 1000 + 0.5) / 10}%`)
		t.ok(math.abs(rate - target) < 0.07, `{level} {rate}`)
	end
end)

t.done()
