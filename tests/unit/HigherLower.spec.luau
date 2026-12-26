local Cpu = require("../../src/shared/Games/HigherLower/Cpu")
local Items = require("../../src/shared/Games/HigherLower/Items")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/HigherLower/Rules")
local t = require("./t")

local function pick(s, seat, right, now)
	local round = s.rounds[s.round]
	local choice = if right then round.answer else 3 - round.answer
	local action = { round = s.round, choice = choice }
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("the figures are sound", function()
	local total = 0
	for _, category in Items do
		local names = {}
		for _, item in category.items do
			t.ok(not names[item.name], "twice: " .. item.name)
			names[item.name] = true
			t.ok(Rules.size(category, item.value) > 0, item.name)
			total += 1
		end
	end
	t.ok(total >= 150, "only " .. total)
end)

t.test("numbers are written with their units", function()
	local by = {}
	for _, category in Items do
		by[category.id] = category
	end
	t.eq(Rules.text(by.population, 1451), "1,451 million")
	t.eq(Rules.text(by.population, 0.39), "0.39 million")
	t.eq(Rules.text(by.area, 9985), "9,985,000 km²")
	t.eq(Rules.text(by.mountains, 8849), "8,849 m")
	t.eq(Rules.text(by.years, -2560), "2560 BC")
	t.eq(Rules.text(by.years, 1889), "1889")
	t.eq(Rules.text(by.diameters, 1391000), "1,391,000 km")
end)

t.test("fair runs: one category each, chained, no repeats, both ways, easier first", function()
	local ups, all = 0, 0
	local early, late = 0, 0
	for _, total in { 5, 10, 15 } do
		for seed = 1, 400 do
			local s = Rules.new(seed, 1, { rounds = total })
			t.eq(#s.rounds, total)
			local seen, categories, last = {}, {}, nil
			for i, round in s.rounds do
				local category = Items[round.category]
				if not last or last.category ~= round.category then
					t.ok(not categories[round.category], "category came back")
					categories[round.category] = true
					seen = { [round.from.name] = true }
				else
					t.eq(round.from.name, last.to.name)
				end
				t.ok(not seen[round.to.name], "item twice")
				seen[round.to.name] = true
				t.ok(table.find(category.items, round.from) and table.find(category.items, round.to))
				local ratio = Rules.ratio(category, round.from.value, round.to.value)
				t.ok(ratio >= Rules.FAIR, "too close: " .. round.from.name .. " / " .. round.to.name)
				t.ok(round.from.value ~= round.to.value)
				if category.unit == "year" then
					t.ok(math.abs(round.from.value - round.to.value) >= Rules.YEARS)
				end
				t.eq(round.answer, if round.to.value > round.from.value then 1 else 2)
				ups += if round.answer == 1 then 1 else 0
				all += 1
				if i == 1 then
					early += math.min(ratio, 8)
				elseif i == total then
					late += math.min(ratio, 8)
				end
				last = round
			end
		end
	end
	t.ok(early > late * 1.5, `gaps do not narrow: {early} {late}`)
	t.ok(ups / all > 0.4 and ups / all < 0.6, "higher " .. ups / all)
end)

t.test("the hidden number is never in the view before the reveal", function()
	for seed = 1, 100 do
		local s = Rules.new(seed, 1)
		pick(s, 2, true, 1)
		local view = Rules.view(s, 1)
		local round = s.rounds[1]
		t.eq(view.reveal, nil)
		t.eq(view.to, { name = round.to.name })
		t.eq(view.from.text, Rules.text(Items[round.category], round.from.value))
		t.eq(view.pick, 0)
		t.eq(view.opponentPicked, true)
		t.eq(view.score, { 0, 0 })
		t.eq(view.rounds, 10)
		t.eq(view.answer, nil)
		t.serialisable(view)
		pick(s, 1, false, 2)
		view = Rules.view(s, 1)
		t.eq(view.reveal.text, Rules.text(Items[round.category], round.to.value))
		t.eq(view.reveal.picks, { 3 - round.answer, round.answer })
		t.serialisable(view)
	end
end)

t.test("points for speed, ten seconds, then the next", function()
	local s = Rules.new(4, 1)
	pick(s, 1, true, 0.2)
	t.eq(s.phase, "ask")
	pick(s, 2, true, 5.15)
	t.eq(s.score, { 150, 125 })
	t.eq(Rules.points(10), 100)
	Rules.tick(s, 7)
	t.eq(s.round, 1)
	Rules.tick(s, 7.2)
	t.eq(s.round, 2)
	Rules.tick(s, 17)
	t.eq(s.phase, "ask")
	Rules.tick(s, 17.6)
	t.eq(s.phase, "reveal")
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { 0, 3, 1.5, 0 / 0, math.huge, "1" } do
		t.ok(not Rules.validate(s, 1, { round = 1, choice = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, choice = 1 }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 1 }, 11), "too late")
	pick(s, 1, true, 1)
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 2 }, 1.5), "changed their mind")
end)

t.test("solo keeps a best for the usual length", function()
	local s = Rules.new(4, 1, { solo = true })
	t.ok(not Rules.validate(s, 2, { round = 1, choice = 1 }, 1))
	local now = 0
	for round = 1, 10 do
		now += 0.3
		local events = pick(s, 1, true, now)
		t.eq(events[#events].kind, "reveal")
		now += 2.1
		Rules.tick(s, now)
		t.ok(s.done == (round == 10))
	end
	t.eq(Rules.result(s), { winner = 1, reason = "rounds", score = { s.score[1], 0 } })
	t.eq(Rules.best(s, 1), s.score[1])
	t.eq(Rules.view(s, 1).solo, true)
end)

t.test("CPU wins about a quarter, a half and three quarters", function()
	-- A sensible person: knows the wide gaps, unsure of the close ones, 2 to 5 s.
	local person = {}
	function person.next(state, seat, rng, now)
		if state.done or state.phase ~= "ask" or state.picks[seat] ~= 0 then
			return 0.2, nil
		end
		local round = state.rounds[state.round]
		local ratio = Rules.ratio(Items[round.category], round.from.value, round.to.value)
		local accuracy = if ratio >= 2 then 0.9 elseif ratio >= 1.45 then 0.78 else 0.66
		local choice = if rng:chance(accuracy) then round.answer else 3 - round.answer
		local wait = rng:range(2, 5) - (now - state.phaseAt)
		return math.max(0.1, wait), { round = state.round, choice = choice }
	end
	local rates = {}
	for _, level in { "easy", "medium", "hard" } do
		local both = {
			next = function(state, seat, who, rng, now)
				if who == "person" then
					return person.next(state, seat, rng, now)
				end
				return Cpu.next(state, seat, who, rng, now)
			end,
		}
		local wins = 0
		for seed = 1, 600 do
			local result = t.playout(Rules, both, { level, "person" }, seed)
			wins += if result.winner == 1 then 1 elseif result.winner == 0 then 0.5 else 0
		end
		rates[level] = wins / 600
		print(`    CPU {level}: {math.floor(rates[level] * 100 + 0.5)}%`)
	end
	t.ok(rates.easy > 0.17 and rates.easy < 0.33, "easy " .. rates.easy)
	t.ok(rates.medium > 0.4 and rates.medium < 0.6, "medium " .. rates.medium)
	t.ok(rates.hard > 0.67 and rates.hard < 0.83, "hard " .. rates.hard)
end)

t.done()
