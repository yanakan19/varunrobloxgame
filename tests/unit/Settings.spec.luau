--!strict
local t = require("./t")
local Settings = require("../../src/shared/Settings")

local function isGame(id: string): boolean
	return id == "Chess"
end

t.test("accepts any part, and an echo of the whole", function()
	local settings = Settings.defaults()
	local change = Settings.check({ theme = "device", invites = "friends", seen = "Chess" }, isGame)
	Settings.apply(settings, change :: any)
	t.eq(settings.theme, "device")
	t.eq(settings.howToSeen, { Chess = true })
	t.ok(Settings.check(settings, isGame) ~= nil)
	Settings.apply(settings, Settings.check({ clearSeen = true }, isGame) :: any)
	t.eq(settings.howToSeen, {})
end)

t.test("refuses anything else", function()
	for _, bad in
		{
			{},
			{ theme = "blue" },
			{ sound = 1 },
			{ invites = true },
			{ seen = "Nope" },
			{ clearSeen = false },
			{ whatsNew = string.rep("x", 40) },
			{ xp = 100 },
			{ "dark" },
		} :: { any }
	do
		t.ok(Settings.check(bad, isGame) == nil)
	end
end)

t.test("rounds", function()
	t.eq({ Settings.round("MiniGolf", 9) }, { true, 9 })
	t.ok(select(2, Settings.round("MiniGolf", 3)) == nil, "the usual is nil")
	t.ok(Settings.round("MiniGolf", nil))
	for _, bad in { 4, "3", 0 / 0, {} } :: { any } do
		t.ok(not Settings.round("MiniGolf", bad))
	end
	t.ok(not Settings.round("ColourSort", 3))
	t.eq({ Settings.round("UltimateTicTacToe", 3) }, { true, 3 })
	t.ok(not Settings.round("UltimateTicTacToe", 5))
	for id, each in Settings.rounds do
		t.ok(table.find(each.choices, each.usual) ~= nil, id)
	end
end)

t.done()
