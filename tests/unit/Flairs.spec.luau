--!strict
local t = require("./t")
local Flairs = require("../../src/shared/Flairs")
local Xp = require("../../src/shared/Xp")

local available = { "TicTacToe", "CupPong", "CupPongAim" }

local function xpFor(level: number): number
	local total = 0
	for each = 1, level - 1 do
		total += Xp.cost(each)
	end
	return total
end

t.test("nothing for nothing", function()
	local status = Flairs.status({}, available)
	for _, flair in Flairs.list do
		t.ok(not status[flair.id].unlocked, flair.id)
		t.ok(status[flair.id].have < status[flair.id].need, flair.id)
	end
end)

t.test("level medals", function()
	local status = Flairs.status({ xp = xpFor(20) }, available)
	t.ok(status.bronze.unlocked and status.silver.unlocked and status.gold.unlocked)
	t.ok(not status.platinum.unlocked)
	t.eq(status.platinum, { unlocked = false, have = 20, need = 35 })
end)

t.test("fans count people and CPU, variants with their game", function()
	local status = Flairs.status({
		games = { CupPong = { w = 10, l = 5, d = 0 } },
		cpu = { CupPongAim = { easy = { w = 10, l = 0, d = 0 } } },
	}, available)
	t.ok(status["fan:CupPong"].unlocked)
	t.eq(status["fan:TicTacToe"].have, 0)
	t.ok(Flairs.byId["fan:CupPongAim"] == nil)
end)

t.test("achievements, founder and supporter", function()
	local status = Flairs.status({
		total = { w = 100, l = 0, d = 0 },
		bestRun = 10,
		perfect21 = 10,
		founder = true,
		owned = { supporter = true },
		games = { TicTacToe = { w = 1, l = 0, d = 0 } },
		marks = { ["CupPongAim/practice"] = {} },
	}, available)
	for _, id in { "champion", "hotStreak", "cardAce", "founder", "supporter", "explorer" } do
		t.ok(status[id].unlocked, id)
	end
	local hard = {}
	for _, id in { "A", "B", "C", "D", "E" } do
		hard[id] = { hard = { w = 1, l = 0, d = 0 } }
	end
	t.ok(Flairs.status({ cpu = hard }, available).cpuCrusher.unlocked)
	t.ok(Flairs.status({ earned = { explorer = true } }, available).explorer.unlocked, "stays")
end)

t.test("a choice is up to three owned flairs, no gaps or repeats", function()
	local status = Flairs.status({ xp = xpFor(20), founder = true }, available)
	t.eq(Flairs.choice({}, status), {})
	t.eq(Flairs.choice({ "gold", "founder", "bronze" }, status), { "gold", "founder", "bronze" })
	for _, bad in
		{
			"gold",
			{ "gold", "gold" },
			{ "legend" },
			{ "nothing" },
			{ "gold", "founder", "bronze", "silver" },
			{ [2] = "gold" },
			{ a = "gold" },
			{ 1 },
		} :: { any }
	do
		t.ok(Flairs.choice(bad, status) == nil)
	end
end)

t.done()
