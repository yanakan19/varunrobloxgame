local Art = require("../../src/client/Games/CountryShapesArt")
local Countries = require("../../src/shared/Games/CountryShapes/Countries")
local Cpu = require("../../src/shared/Games/CountryShapes/Cpu")
local Rng = require("../../src/shared/Rng")
local Rules = require("../../src/shared/Games/CountryShapes/Rules")
local t = require("./t")

local function pick(s, seat, right, now)
	local round = s.rounds[s.round]
	local choice = if right then round.answer else round.answer % 4 + 1
	local action = { round = s.round, choice = choice }
	t.ok(Rules.validate(s, seat, action, now), "refused")
	return Rules.apply(s, seat, action, now)
end

t.test("country data is sound and every outline has its bars", function()
	t.ok(#Countries.list >= 100 and #Countries.list <= 128, "count " .. #Countries.list)
	t.eq(#Art.bars, #Countries.list)
	local names, ids, cells = {}, {}, {}
	for _, c in Countries.list do
		t.ok(not ids[c.id] and not names[c.name] and not cells[c.cell], "duplicate " .. c.name)
		ids[c.id], names[c.name], cells[c.cell] = true, true, true
		t.ok(c.cell >= 1 and c.cell <= #Countries.list and c.area > 0, c.name)
		local bars = Art.bars[c.cell]
		t.ok(#bars % 4 == 0 and #bars >= 4 and #bars <= 60 * 4, "bars of " .. c.name)
		for i = 1, #bars, 4 do
			local v = {}
			for k = 0, 3 do
				local code = string.byte(bars, i + k)
				v[k + 1] = if code > 92 then code - 36 else code - 35
			end
			t.ok(v[1] >= 0 and v[2] >= 0 and v[3] > 0 and v[4] > 0, c.name)
			t.ok(v[1] + v[3] <= Art.grid and v[2] + v[4] <= Art.grid, "off the grid " .. c.name)
		end
	end
end)

t.test("easy first, no repeats, wrong names from the same region and near in size", function()
	for seed = 1, 300 do
		local options = { rounds = ({ 5, 10, 15 })[seed % 3 + 1] }
		local s = Rules.new(seed, 1, options)
		t.eq(#s.rounds, options.rounds)
		local seen, last = {}, 1
		for _, round in s.rounds do
			local answer = Countries.byId[round.id]
			t.ok(not seen[round.id], "asked twice")
			seen[round.id] = true
			t.ok(answer.difficulty >= last, "easier country later")
			last = answer.difficulty
			t.eq(#round.choices, 4)
			t.eq(round.choices[round.answer], round.id)
			local names = {}
			for _, id in round.choices do
				t.ok(Countries.byId[id] and not names[id], "bad choices")
				names[id] = true
				t.eq(Countries.byId[id].region, answer.region)
			end
		end
	end
	local rng = Rng.new(3)
	for _ = 1, 50 do
		for _, id in Rules.distractors("ru", rng) do
			t.ok(Countries.byId[id].area > 200, "a small country beside Russia: " .. id)
		end
	end
end)

t.test("the view sends a cell and four names, the answer only at the reveal", function()
	local s = Rules.new(4, 1)
	local round = s.rounds[1]
	pick(s, 2, true, 1)
	local view = Rules.view(s, 1)
	t.eq(view.reveal, nil)
	t.eq(view.flag, nil)
	t.eq(view.answer, nil)
	t.eq(view.id, nil)
	t.eq(view.score, { 0, 0 })
	t.eq(view.shape, Countries.byId[round.id].cell)
	t.eq(#view.choices, 4)
	local last = 0
	for _, sheet in view.sheets do
		t.ok(sheet > last and sheet <= 8, "sheets out of order")
		last = sheet
	end
	for _, one in s.rounds do
		t.ok(table.find(view.sheets, (Countries.byId[one.id].cell - 1) // 16 + 1), "a sheet is missing")
	end
	t.serialisable(view)
	pick(s, 1, false, 2)
	t.eq(Rules.view(s, 1).reveal.answer, round.answer)
	t.eq(Rules.view(s, 2).score, { 0, 145 })
end)

t.test("rejects hostile and stale input", function()
	local s = Rules.new(2, 1)
	t.rejectsHostile(Rules, s, 1)
	t.ok(not Rules.validate(s, 1, { round = 2, choice = 1 }, 1), "future round")
	t.ok(not Rules.validate(s, 1, { round = 1, choice = 1 }, 9), "too late")
end)

t.test("CPU matches finish, hard beats easy, practice keeps a best", function()
	local wins = 0
	for seed = 1, 20 do
		local result = t.playout(Rules, Cpu, { "hard", "easy" }, seed)
		wins += if result.winner == 1 then 1 else 0
	end
	t.ok(wins >= 18, "hard won " .. wins)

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

t.done()
