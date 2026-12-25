local Countries = require("../../src/shared/Games/Capitals/Countries")
local Cpu = require("../../src/shared/Games/Capitals/Cpu")
local Rules = require("../../src/shared/Games/Capitals/Rules")
local t = require("./t")

local function pick(s, seat, right, now)
	local round = s.rounds[s.round]
	local choice = if right then round.answer else round.answer % 4 + 1
	local action = { round = s.round, choice = choice }
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("country data is sound, at least 150, none with a disputed capital", function()
	t.ok(#Countries.list >= 150, "count " .. #Countries.list)
	local names, capitals = {}, {}
	for _, c in Countries.list do
		t.ok(not names[c.name] and not capitals[c.capital], "duplicate " .. c.name)
		names[c.name], capitals[c.capital] = true, true
		t.ok(not string.find(c.capital, c.name, 1, true), "gives itself away: " .. c.name)
		t.ok(c.difficulty == 1 or c.difficulty == 2 or c.difficulty == 3, c.name)
	end
	for _, name in { "Israel", "Palestine", "South Africa", "Bolivia", "Sri Lanka", "Ivory Coast" } do
		t.ok(not names[name], name)
	end
end)

t.test("easy first, no repeats, four capitals from the same region", function()
	for seed = 1, 600 do
		local options = { rounds = ({ 5, 10, 15 })[seed % 3 + 1] }
		local s = Rules.new(seed, 1, options)
		t.eq(#s.rounds, options.rounds)
		local seen, last = {}, 1
		for _, round in s.rounds do
			local answer = Countries.byName[round.id]
			t.ok(not seen[round.id], "asked twice")
			seen[round.id] = true
			t.ok(answer.difficulty >= last, "easier country later")
			last = answer.difficulty
			t.eq(#round.choices, 4)
			t.eq(round.choices[round.answer], round.id)
			local names = {}
			for _, name in round.choices do
				t.ok(Countries.byName[name] and not names[name], "bad choices")
				names[name] = true
				t.eq(Countries.byName[name].region, answer.region)
			end
		end
	end
end)

t.test("the view sends a name and four capitals, the answer only at the reveal", function()
	local s = Rules.new(4, 1)
	local round = s.rounds[1]
	pick(s, 2, true, 1)
	local view = Rules.view(s, 1)
	t.eq(view.reveal, nil)
	t.eq(view.answer, nil)
	t.eq(view.id, nil)
	t.eq(view.score, { 0, 0 })
	t.eq(view.country, round.id)
	t.eq(view.choices[round.answer], Countries.byName[round.id].capital)
	t.eq(view.opponentPicked, true)
	t.serialisable(view)
	pick(s, 1, false, 2)
	t.eq(Rules.view(s, 1).reveal.answer, round.answer)
	t.eq(Rules.view(s, 2).score, { 0, 145 })
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { 0, 5, 1.5, 0 / 0, math.huge, "1" } do
		t.ok(not Rules.validate(s, 1, { round = 1, choice = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, choice = 1 }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 1 }, 9), "too late")
end)

t.test("practice keeps a best", function()
	local s = Rules.new(4, 1, { solo = true })
	local now = 0
	for _ = 1, 10 do
		now += 0.3
		pick(s, 1, true, now)
		now += 1.6
		Rules.tick(s, now)
	end
	t.eq(Rules.result(s).winner, 1)
	t.eq(Rules.best(s, 1), s.score[1])
end)

t.test("CPU wins about a quarter, a half and three quarters", function()
	-- A sensible person: knows the famous ones, less the further on; 2 to 5 s.
	local person = {}
	function person.next(state, seat, rng, now)
		if state.done or state.phase ~= "ask" or state.picks[seat] ~= 0 then
			return 0.2, nil
		end
		local round = state.rounds[state.round]
		local accuracy = ({ 0.93, 0.72, 0.48 })[Countries.byName[round.id].difficulty]
		local choice = if rng:chance(accuracy) then round.answer else round.answer % 4 + 1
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
		for seed = 1, 1000 do
			local result = t.playout(Rules, both, { level, "person" }, seed)
			wins += if result.winner == 1 then 1 elseif result.winner == 0 then 0.5 else 0
		end
		rates[level] = wins / 1000
		print(`    CPU {level}: {math.floor(rates[level] * 100 + 0.5)}%`)
	end
	t.ok(rates.easy > 0.17 and rates.easy < 0.33, "easy " .. rates.easy)
	t.ok(rates.medium > 0.4 and rates.medium < 0.6, "medium " .. rates.medium)
	t.ok(rates.hard > 0.67 and rates.hard < 0.83, "hard " .. rates.hard)
end)

t.done()
