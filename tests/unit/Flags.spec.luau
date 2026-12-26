local Countries = require("../../src/shared/Games/Flags/Countries")
local Cpu = require("../../src/shared/Games/Flags/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/Flags/Rules")
local t = require("./t")

local function pick(s, seat, right, now)
	local round = s.rounds[s.round]
	local choice = if right then round.answer else round.answer % 4 + 1
	local action = { round = s.round, choice = choice }
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("country data is sound", function()
	t.ok(#Countries.list >= 70, "only " .. #Countries.list)
	local names, specs, ids = {}, {}, {}
	local function hex(c)
		t.ok(type(c) == "string" and string.match(c, "^#%x%x%x%x%x%x$"), "colour " .. tostring(c))
	end
	local function flatten(value): string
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
		local out = {}
		for _, k in keys do
			table.insert(out, tostring(k) .. ":" .. flatten(value[k]))
		end
		return "{" .. table.concat(out, ",") .. "}"
	end
	for _, country in Countries.list do
		t.ok(not ids[country.id] and not names[country.name], "duplicate " .. country.name)
		ids[country.id], names[country.name] = true, true
		t.ok(country.difficulty >= 1 and country.difficulty <= 3)
		local spec = country.spec
		local key = flatten(spec)
		t.ok(not specs[key], country.name .. " draws the same as " .. tostring(specs[key]))
		specs[key] = country.name
		t.ok(spec.w >= spec.h and spec.h > 0, "shape of " .. country.name)
		hex(spec.bg)
		t.serialisable(spec, country.name)
		for _, part in spec.parts do
			hex(part.c)
			for _, v in part.p or {} do
				t.ok(
					v == v and v > -0.01 and v < math.max(spec.w, spec.h) + 0.01,
					"point in " .. country.name
				)
			end
			if part.k == "rect" then
				t.ok(part.x >= 0 and part.y >= 0 and part.w > 0 and part.h > 0, country.name)
				t.ok(part.x + part.w <= spec.w + 0.001 and part.y + part.h <= spec.h + 0.001, country.name)
			end
		end
	end
end)

t.test("ten different flags, easy ones first, four different names", function()
	for seed = 1, 300 do
		local s = Rules.new(seed, 1)
		t.eq(#s.rounds, 10)
		local seen, last = {}, 1
		for i, round in s.rounds do
			t.ok(not seen[round.id], "flag twice")
			seen[round.id] = true
			local difficulty = Countries.byId[round.id].difficulty
			t.ok(difficulty >= last, "easier flag later")
			last = difficulty
			t.ok(i > 4 or difficulty == 1)
			t.eq(#round.choices, 4)
			t.eq(round.choices[round.answer], round.id)
			local names = {}
			for _, id in round.choices do
				t.ok(Countries.byId[id] and not names[id], "bad choices")
				names[id] = true
			end
			t.ok(not (names.nl and names.lu), "Netherlands beside Luxembourg")
		end
	end
end)

t.test("wrong names look like the flag", function()
	local rng = Rng.new(5)
	local function counts(answer, wanted)
		local hits = 0
		for _ = 1, 50 do
			for _, id in Rules.distractors(answer, rng) do
				hits += if table.find(wanted, id) then 1 else 0
			end
		end
		return hits
	end
	t.ok(counts("se", { "dk", "no", "fi", "is", "ch", "ua" }) > 50, "Sweden")
	t.ok(counts("ro", { "fr", "ml", "gn", "be", "cm", "sn", "am", "co", "md" }) > 50, "Romania")
end)

t.test("both picking reveals at once, with points for speed", function()
	local s = Rules.new(4, 1)
	local events = pick(s, 1, true, 0.2)
	t.eq(events, { { kind = "pick", seat = 1 } })
	t.eq(s.phase, "ask")
	events = pick(s, 2, true, 4.15)
	t.eq(events[2].kind, "reveal")
	t.eq(s.score, { 150, 125 })
	t.eq(s.marks[1], { true })
	t.eq(Rules.points(8), 100)
end)

t.test("the view hides the answer and the other pick until the reveal", function()
	local s = Rules.new(4, 1)
	local round = s.rounds[1]
	pick(s, 2, true, 1)
	local view = Rules.view(s, 1)
	t.eq(view.reveal, nil)
	t.eq(view.opponentPicked, true)
	t.eq(view.pick, 0)
	t.eq(view.score, { 0, 0 })
	t.eq(view.marks, {})
	t.eq(view.answer, nil)
	t.eq(view.rounds, 10)
	t.eq(view.picks, nil)
	t.ok(view.flag.name == nil and view.flag.id == nil, "the drawing names the country")
	t.serialisable(view)
	pick(s, 1, false, 2)
	view = Rules.view(s, 1)
	t.eq(view.reveal.answer, round.answer)
	t.eq(view.reveal.picks, { round.answer % 4 + 1, round.answer })
	t.serialisable(view)
end)

t.test("rounds move on by the clock, even if nobody ever answers", function()
	local s = Rules.new(8, 1)
	local now, reveals, rounds = 0, 0, 1
	while not Rules.result(s) do
		now += 0.2
		t.ok(now < 120, "never ended")
		for _, event in Rules.tick(s, now) do
			reveals += if event.kind == "reveal" then 1 else 0
			rounds += if event.kind == "round" then 1 else 0
		end
	end
	t.eq({ reveals, rounds }, { 10, 10 })
	t.eq(Rules.result(s), { winner = 0, reason = "rounds", score = { 0, 0 } })
	t.eq(Rules.tick(s, now + 10), {})
end)

t.test("one player alone waits eight seconds, then 1.5 s of reveal", function()
	local s = Rules.new(8, 1)
	pick(s, 1, true, 1)
	Rules.tick(s, 8)
	t.eq(s.phase, "ask")
	Rules.tick(s, 8.4)
	t.eq(s.phase, "reveal")
	Rules.tick(s, 9.8)
	t.eq(s.round, 1)
	Rules.tick(s, 10)
	t.eq(s.round, 2)
	t.eq(s.picks, { 0, 0 })
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { 0, 5, 1.5, 0 / 0, "1" } do
		t.ok(not Rules.validate(s, 1, { round = 1, choice = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, choice = 1 }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 1 }, 9), "too late")
	pick(s, 1, true, 1)
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 2 }, 1.5), "changed their mind")
end)

t.test("CPU levels are ordered", function()
	local right, speed = {}, {}
	for _, level in { "easy", "medium", "hard" } do
		local rng = Rng.new(11)
		local hits, waits, n = 0, 0, 0
		for seed = 1, 100 do
			local s = Rules.new(seed, 1)
			local wait, action = Cpu.next(s, 1, level, rng, 0)
			t.ok(Rules.validate(s, 1, action, wait))
			hits += if action.choice == s.rounds[1].answer then 1 else 0
			waits += wait
			n += 1
		end
		right[level], speed[level] = hits / n, waits / n
	end
	t.ok(right.easy < right.medium and right.medium < right.hard)
	t.ok(speed.easy > speed.medium and speed.medium > speed.hard)
	t.ok(right.easy > 0.38 and right.easy < 0.62, "easy " .. right.easy)
	t.ok(right.hard > 0.88)
end)

t.test("CPU matches finish and hard beats easy", function()
	local wins = 0
	for seed = 1, 20 do
		local result = t.playout(Rules, Cpu, { "hard", "easy" }, seed)
		wins += if result.winner == 1 then 1 else 0
	end
	t.ok(wins >= 18, "hard won " .. wins)
end)

t.test("solo: each answer ends its round, ten rounds, never seat 2", function()
	local s = Rules.new(4, 1, { solo = true })
	t.ok(not Rules.validate(s, 2, { round = 1, choice = 1 }, 1))
	t.eq(Rules.best(s, 1), nil)
	local now = 0
	for round = 1, 10 do
		now += 0.3
		local events = pick(s, 1, true, now)
		t.eq(events[#events].kind, "reveal")
		t.eq(Rules.view(s, 1).reveal.picks[2], 0)
		now += 1.6
		Rules.tick(s, now)
		t.ok(s.done == (round == 10))
	end
	t.eq(Rules.result(s), { winner = 1, reason = "rounds", score = { s.score[1], 0 } })
	t.eq(Rules.best(s, 1), s.score[1])
	t.eq(Rules.view(s, 1).solo, true)

	local idle = Rules.new(4, 1, { solo = true })
	Rules.tick(idle, 8.4)
	t.eq(idle.phase, "reveal")
	t.eq(Rules.view(idle, 1).score, { 0, 0 })
end)

t.done()
