local Cpu = require("../../src/shared/Games/OddOneOut/Cpu")
local Rules = require("../../src/shared/Games/OddOneOut/Rules")
local t = require("./t")

local function pick(s, seat, right, now)
	local round = s.rounds[s.round]
	local choice = if right then round.answer else round.answer % 4 + 1
	local action = { round = s.round, choice = choice }
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("at least 200 sound questions", function()
	local seen, count = {}, 0
	for difficulty = 1, 3 do
		for _, puzzle in Rules.puzzles[difficulty] do
			count += 1
			t.eq(#puzzle.words, 4)
			local words = {}
			for _, word in puzzle.words do
				t.ok(string.match(word, "^%u%l+$") and #word <= 11 and not words[word], word)
				words[word] = true
			end
			t.ok(#puzzle.why <= 36, puzzle.why)
			local odd = "%f[%a]" .. string.lower(puzzle.words[4]) .. "%f[%A]"
			t.ok(not string.find(string.lower(puzzle.why), odd), puzzle.why)
			local key = table.clone(puzzle.words)
			table.sort(key)
			local joined = table.concat(key, " ")
			t.ok(not seen[joined], "asked twice " .. joined)
			seen[joined] = true
		end
	end
	t.ok(count >= 200, "count " .. count)
end)

t.test("easy first, no repeats, shuffled, ten seconds each", function()
	local places = { 0, 0, 0, 0 }
	for seed = 1, 600 do
		local options = { rounds = ({ 5, 10, 15 })[seed % 3 + 1] }
		local s = Rules.new(seed, 1, options)
		t.eq(#s.rounds, options.rounds)
		local seen, last = {}, 1
		for _, round in s.rounds do
			local words = table.clone(round.choices)
			table.sort(words)
			local key = table.concat(words, " ")
			t.ok(not seen[key], "asked twice")
			seen[key] = true
			local found
			for difficulty = 1, 3 do
				for _, puzzle in Rules.puzzles[difficulty] do
					if puzzle.why == round.id and puzzle.words[4] == round.choices[round.answer] then
						local all = table.clone(puzzle.words)
						table.sort(all)
						if table.concat(all, " ") == key then
							found = difficulty
						end
					end
				end
			end
			t.ok(found and found >= last, "wrong answer or easier question later")
			last = found
			places[round.answer] += 1
		end
	end
	for _, n in places do
		t.ok(n > 1200, "not shuffled " .. n)
	end
	local s = Rules.new(1, 1)
	t.ok(Rules.validate(s, 1, { round = 1, choice = 1 }, 9.9), "ten seconds")
	t.eq(#Rules.tick(s, 9.9), 0)
	t.eq(#Rules.tick(s, 10.4), 1)
end)

t.test("neither the odd one nor the reason is sent before the reveal", function()
	local s = Rules.new(4, 1)
	local round = s.rounds[1]
	pick(s, 2, true, 1)
	local view = Rules.view(s, 1)
	t.eq(view.reveal, nil)
	t.eq(view.why, nil)
	t.eq(view.answer, nil)
	t.eq(view.score, { 0, 0 })
	t.eq(view.choices, round.choices)
	t.eq(view.opponentPicked, true)
	for key, value in view do
		t.ok(value ~= round.id, key)
	end
	t.serialisable(view)
	pick(s, 1, false, 2)
	t.eq(Rules.view(s, 1).reveal.answer, round.answer)
	t.eq(Rules.view(s, 1).reveal.why, round.id)
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { 0, 5, 1.5, 0 / 0, math.huge, "1" } do
		t.ok(not Rules.validate(s, 1, { round = 1, choice = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(not Rules.validate(s, 1, { round = 2, choice = 1 }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 1 }, 11), "too late")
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
	-- A sensible person: nearly all the easy ones, fewer of the hard; 2.5 to 6 s.
	local person = {}
	function person.next(state, seat, rng, now)
		if state.done or state.phase ~= "ask" or state.picks[seat] ~= 0 then
			return 0.2, nil
		end
		local round = state.rounds[state.round]
		local accuracy = (if state.round <= 4 then 0.96 elseif state.round <= 7 then 0.86 else 0.72)
		local choice = if rng:chance(accuracy) then round.answer else round.answer % 4 + 1
		local wait = rng:range(2.5, 6) - (now - state.phaseAt)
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
