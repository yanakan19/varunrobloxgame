local Cpu = require("../../src/shared/Games/PenaltyShootout/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/PenaltyShootout/Rules")
local t = require("./t")

local function pick(s, spot)
	return { kick = s.kick, spot = spot }
end

-- Takes one kick with the outcome asked for and moves on.
local function take(s, goal, now)
	local shooter = s.shooter
	Rules.apply(s, shooter, pick(s, 1), now)
	local events = Rules.apply(s, 3 - shooter, pick(s, if goal then 2 else 1), now)
	t.eq(events[1].record.outcome, if goal then "goal" else "save")
	Rules.tick(s, now + Rules.SHOW + 0.1)
	return now + Rules.SHOW + 0.1
end

t.test("the same spot is a save, any other a goal", function()
	for spot = 1, 5 do
		for dive = 1, 5 do
			local s = Rules.new(1, 1)
			Rules.apply(s, 1, pick(s, spot), 0)
			local record = Rules.apply(s, 2, pick(s, dive), 0)[1].record
			t.eq(record, {
				shooter = 1,
				spot = spot,
				dive = dive,
				outcome = if spot == dive then "save" else "goal",
			})
		end
	end
end)

t.test("no choice shows in the other's view or events before both are in", function()
	for _, seat in { 1, 2 } do
		local s = Rules.new(1, 1)
		local other = 3 - seat
		local before = Rules.view(s, other)
		t.ok(Rules.validate(s, seat, pick(s, 4), 1))
		t.eq(Rules.apply(s, seat, pick(s, 4), 1), {})
		t.eq(Rules.view(s, other), before)
		t.eq(Rules.view(s, seat).mine, 4)
		t.eq(Rules.view(s, seat).seed, nil)
		t.ok(not Rules.validate(s, seat, pick(s, 2), 1), "twice")
		local events = Rules.apply(s, other, pick(s, 3), 2)
		t.eq(events[1].kind, "kick")
		t.eq(Rules.view(s, 1).history, Rules.view(s, 2).history)
	end
end)

t.test("time out: the server picks a spot at random", function()
	local seen = {}
	for seed = 1, 200 do
		local s = Rules.new(seed, 2)
		t.eq(Rules.tick(s, Rules.DECIDE), {})
		local record = Rules.tick(s, Rules.DECIDE + 1)[1].record
		t.eq(record.shooter, 2)
		seen[record.spot] = true
		seen[5 + record.dive] = true
	end
	for i = 1, 10 do
		t.ok(seen[i], "a spot never comes up")
	end
	-- only the one who was late is picked for
	local s = Rules.new(1, 1)
	Rules.apply(s, 1, pick(s, 3), 1)
	local record = Rules.tick(s, Rules.DECIDE + 1)[1].record
	t.eq(record.spot, 3)
	t.ok(not Rules.validate(s, 2, pick(s, 1), Rules.DECIDE + 1), "while it is shown")
	Rules.tick(s, Rules.DECIDE + 1.1 + Rules.SHOW)
	t.eq({ s.kick, s.shooter, s.phase }, { 2, 2, "aim" })
	t.ok(not Rules.validate(s, 1, { kick = 1, spot = 1 }, 14), "an old kick")
end)

t.test("ends early once it cannot be caught", function()
	local s = Rules.new(1, 1)
	local now = 0
	for i = 1, 6 do
		now = take(s, i % 2 == 1, now)
	end
	t.eq(Rules.result(s), { winner = 1, reason = "penalties", score = { 3, 0 } })
end)

t.test("sudden death in pairs after any number of shots, a draw after ten pairs", function()
	for _, shots in { 3, 5, 10 } do
		local s = Rules.new(1, 1, { rounds = shots })
		local now = 0
		for _ = 1, 2 * (shots + 10) - 1 do
			now = take(s, true, now)
			t.eq(Rules.result(s), nil)
		end
		take(s, true, now)
		t.eq(Rules.result(s), { winner = 0, reason = "all square", score = { shots + 10, shots + 10 } })
	end

	local s, now = Rules.new(1, 1), 0
	for _ = 1, 10 do
		now = take(s, true, now)
	end
	now = take(s, true, now)
	t.eq(Rules.result(s), nil, "the other still has theirs to come")
	take(s, false, now)
	t.eq(Rules.result(s), { winner = 1, reason = "sudden death", score = { 6, 5 } })
end)

t.test("the number of shots comes from the options", function()
	for _, shots in { 3, 5, 10 } do
		t.eq(Rules.new(1, 1, { rounds = shots }).shots, shots)
	end
	t.eq(Rules.new(1, 1, { rounds = 99 }).shots, 5)
end)

t.test("bad input is refused", function()
	local s = Rules.new(1, 1)
	t.rejectsHostile(Rules, s, 1)
	t.rejectsHostile(Rules, s, 2)
	for _, bad in { 0, 6, -1, 1.5, 0 / 0, math.huge, "1", {}, true } do
		t.ok(not Rules.validate(s, 1, { kick = 1, spot = bad }, 0))
	end
	t.ok(not Rules.validate(s, 3, pick(s, 1), 0))
	-- extra fields are dropped, not passed on
	Rules.apply(s, 1, { kick = 1, spot = 2, junk = {} }, 0)
	t.eq(s.picks[1], 2)
end)

t.test("the cpu never looks at the other choice or the seed", function()
	for _, level in { "easy", "medium", "hard" } do
		for seed = 1, 20 do
			local a, b = Rules.new(seed, 1), Rules.new(seed + 500, 1)
			a.picks[1], b.picks[1] = 1, 4
			local _, one = Cpu.next(a, 2, level, Rng.new(seed), 0)
			local _, two = Cpu.next(b, 2, level, Rng.new(seed), 0)
			t.eq(one, two)
			t.ok(Rules.validate(a, 2, one, 0))
		end
	end
end)

-- Three kinds of player, always seat 1.
local PLAYERS = {
	-- picks any spot
	random = function(rng)
		return function()
			return rng:int(1, 5)
		end
	end,
	-- has favourites, the same for kicking and diving
	habits = function(rng)
		local order = { 1, 2, 3, 4, 5 }
		for i = 5, 2, -1 do
			local j = rng:int(1, i)
			order[i], order[j] = order[j], order[i]
		end
		return function()
			local roll = rng:float()
			for i, share in { 0.4, 0.7, 0.85, 0.95, 1 } do
				if roll < share then
					return order[i]
				end
			end
			return order[5]
		end
	end,
	-- watches what the computer last did: kicks away from it, dives to it
	watchful = function(rng)
		return function(s)
			local shooting = s.shooter == 1
			local last
			for _, kick in s.history do
				if (kick.shooter == 1) == shooting then
					last = if shooting then kick.dive else kick.spot
				end
			end
			if not last or rng:float() < 0.3 then
				return rng:int(1, 5)
			end
			if not shooting then
				return last
			end
			return (last - 1 + rng:int(1, 4)) % 5 + 1
		end
	end,
}

t.test("cpu levels against a random player, one with habits and a watchful one", function()
	local rates = {}
	for _, who in { "random", "habits", "watchful" } do
		for _, level in { "easy", "medium", "hard" } do
			local rng = Rng.new(21)
			local wins, games = 0, 4000
			for game = 1, games do
				local s = Rules.new(game, 1 + game % 2)
				local player = PLAYERS[who](rng)
				local now = 0
				while not s.done do
					local _, theirs = Cpu.next(s, 2, level, rng, now)
					local mine = pick(s, player(s))
					t.ok(Rules.validate(s, 1, mine, now))
					Rules.apply(s, 1, mine, now)
					t.ok(Rules.validate(s, 2, theirs, now), level .. " chose badly")
					Rules.apply(s, 2, theirs, now)
					now += Rules.SHOW + 0.1
					Rules.tick(s, now)
				end
				local winner = (Rules.result(s) :: any).winner
				wins += if winner == 2 then 1 elseif winner == 0 then 0.5 else 0
			end
			rates[who .. level] = wins / games
			print(`Penalty CPU {level} v {who}: {math.floor(100 * wins / games + 0.5)}%`)
		end
	end
	for _, level in { "easy", "medium", "hard" } do
		t.ok(math.abs(rates["random" .. level] - 0.5) < 0.04, "nothing beats chance")
	end
	t.ok(rates.habitseasy < 0.35 and rates.habitshard > 0.68)
	t.ok(math.abs(rates.habitsmedium - 0.5) < 0.04)
	t.ok(rates.watchfuleasy < 0.35 and math.abs(rates.watchfulmedium - 0.5) < 0.04)
end)

t.done()
