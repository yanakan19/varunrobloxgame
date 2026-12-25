local Categories = require("../../src/shared/Games/NameThemAll/Categories")
local Cpu = require("../../src/shared/Games/NameThemAll/Cpu")
local Rules = require("../../src/shared/Games/NameThemAll/Rules")
local t = require("./t")

local function index(name: string): number
	for i = 1, Categories.count do
		if Categories.get(i).name == name then
			return i
		end
	end
	error("no category " .. name)
end

local function named(category: string, text: string): string?
	local c = Categories.get(index(category))
	local member = Categories.find(c, text)
	return if member then c.names[member] else nil
end

t.test("at least 25 categories, every name leading to itself", function()
	t.ok(Categories.count >= 25)
	for i = 1, Categories.count do
		local c = Categories.get(i)
		t.ok(#c.names >= 8, c.name)
		for member, name in c.names do
			t.eq(Categories.find(c, name), member, c.name .. ": " .. name)
			t.ok(string.match(name, "^[%a '%.%-]+$") and #name <= 40, "cannot be sent: " .. name)
		end
	end
end)

t.test("the closed lists are complete", function()
	for name, count in
		{
			["US states"] = 50,
			["Countries in Africa"] = 54,
			["Countries in South America"] = 12,
			["Countries in North America"] = 23,
			["Canadian provinces and territories"] = 13,
			["Planets"] = 8,
			["Star signs"] = 12,
			["Greek letters"] = 24,
			["Chemical elements"] = 118,
		}
	do
		t.eq(#Categories.get(index(name)).names, count, name)
	end
end)

t.test("plurals, spaces, other names and small slips", function()
	t.eq(named("US states", "newyork"), "New York")
	t.eq(named("US states", " New  York "), "New York")
	t.eq(named("Fruits", "strawberries"), "Strawberry")
	t.eq(named("Fruits", "mangoes"), "Mango")
	t.eq(named("Farm animals", "geese"), "Goose")
	t.eq(named("Farm animals", "calves"), "Calf")
	t.eq(named("Colours", "gray"), "Grey")
	t.eq(named("Countries in Africa", "cotedivoire"), "Ivory Coast")
	t.eq(named("Countries in Africa", "niger"), "Niger")
	t.eq(named("Countries in Africa", "nigeria"), "Nigeria")
	t.eq(named("Fruits", "pinapple"), "Pineapple")
	t.eq(named("Fruits", "bananna"), "Banana")
	t.eq(named("US states", "misisipi"), nil)
	t.eq(named("US states", "tennesse"), "Tennessee")
	t.eq(named("Countries in Europe", "ixeland"), nil, "two are that near")
	t.eq(named("Countries in Europe", "iceland"), "Iceland")
	t.eq(named("Planets", "venu"), nil)
	t.eq(named("Planets", "pluto"), nil)
	t.eq(named("Fruits", "carrot"), nil)
	t.eq(named("Fruits", ""), nil)
end)

t.test("a point for each, once", function()
	local s = Rules.new(0, 1)
	t.eq(Rules.view(s, 1).category, "US states")
	local function say(seat, word)
		t.ok(Rules.validate(s, seat, { word = word }, 1), "refused " .. word)
		return Rules.apply(s, seat, { word = word }, 1)[1]
	end
	t.eq(say(1, "texas").kind, "found")
	t.eq(say(1, "Texas").kind, "already")
	t.eq(say(1, "narnia").kind, "unknown")
	t.eq(say(2, "texas").kind, "found")
	t.eq(say(2, "ohio").only, 2)
	t.eq(s.score, { 1, 2 })
end)

t.test("nothing of theirs or of the list shows until time is up", function()
	local s = Rules.new(0, 1)
	Rules.apply(s, 2, { word = "ohio" }, 1)
	local view = Rules.view(s, 1)
	t.eq(view, { category = "US states", found = {}, score = { 0, 1 }, theirCount = 1, done = false })
	Rules.finish(s, 60)
	view = Rules.view(s, 1)
	t.eq(view.theirs, { "Ohio" })
	t.eq(#view.missed, 6)
	t.ok(not table.find(view.missed, "Ohio"))
	t.eq(Rules.result(s).winner, 2)
	t.serialisable(view)
end)

t.test("rejects hostile and late input", function()
	local s = Rules.new(3, 1)
	t.rejectsHostile(Rules, s, 1)
	for _, bad in { "", "   ", "12", "a1", string.rep("a", 41), 5, {}, 0 / 0 } do
		t.ok(not Rules.validate(s, 1, { word = bad }, 1), "accepted " .. tostring(bad))
	end
	t.ok(not Rules.validate(s, 1, { word = "ohio" }, 61), "too late")
end)

t.test("rounds do not repeat a category", function()
	local s = Rules.new(12, 1, { rounds = 5 })
	local seen, now = {}, 0
	for round = 1, 5 do
		local title = Rules.view(s, 1).category
		t.ok(not seen[title], "asked twice: " .. title)
		seen[title] = true
		if round < 5 then
			now = Rules.clock(s)
			local word = Categories.get(s.category).names[1]
			Rules.apply(s, 1 + round % 2, { word = word }, now - 1)
			Rules.finish(s, now)
			if Rules.result(s) then
				break
			end
			now += 3
			Rules.tick(s, now)
		end
	end
end)

t.test("practice keeps a best", function()
	local s = Rules.new(0, 1, { solo = true })
	Rules.apply(s, 1, { word = "utah" }, 1)
	t.ok(not Rules.validate(s, 2, { word = "utah" }, 1))
	Rules.finish(s, 60)
	t.eq(Rules.result(s).winner, 1)
	t.eq(Rules.best(s, 1), 1)
end)

t.test("CPU wins about a quarter, a half and three quarters", function()
	-- A sensible person: thinks of a part of the list, 2.5 to 6 s an answer and
	-- slower as they run dry.
	local person = {}
	function person.next(state, seat, rng, _now)
		local names = Categories.get(state.category).names
		local knows = math.min(#names, 6 + #names // 3, 28)
		local count = #state.found[seat]
		if state.done or count >= knows then
			return 1, nil
		end
		local word
		repeat
			word = names[rng:int(1, #names)]
		until not table.find(state.found[seat], word)
		return rng:range(2.5, 5.5) * (1 + (count / knows) ^ 2), { word = word }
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
