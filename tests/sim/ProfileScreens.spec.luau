--!nocheck
-- Profile, the Levels popup and Personalise.
local PHONE = Vector2.new(390, 844)
local WIDE = Vector2.new(1440, 810)

return function(t)
	local function button(c, name)
		return c:find({ Name = name, ClassName = "TextButton" })
	end

	local function tap(world, c, name, settle)
		local found = button(c, name)
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.6)
	end

	local function boot(size, pictures)
		local world = t.World.new({ pictures = pictures })
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = size })
		world:advance(3)
		local out = {}
		server:run(function()
			local Profiles = require(game:GetService("ServerScriptService").Server.Systems.Profiles)
			local data = Profiles.data(1)
			data.xp = 2000
			data.total = { w = 34, l = 21, d = 1 }
			data.played = 56
			data.games = {
				MiniGolf = { w = 12, l = 7, d = 0, streak = 0, bestStreak = 4 },
				Chess = { w = 22, l = 14, d = 1, streak = 0, bestStreak = 3 },
			}
			data.cpu = { MiniGolf = { easy = { w = 5, l = 2, d = 0 } } }
			data.history = {
				{ game = "MiniGolf", opponentId = 7, opponent = "Sam", outcome = "win", at = os.time() },
				{
					game = "Chess",
					opponentId = 0,
					opponent = "CPU",
					outcome = "loss",
					at = os.time(),
					level = "easy",
				},
			}
			data.marks =
				{ ["Anagrams/practice"] = { all = 1500, today = 900, day = math.floor(os.time() / 86400) } }
			out.data = data
		end)
		tap(world, c, "Profile", 2)
		return world, server, c, out
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		t.test("profile and levels on " .. case[1], function()
			local world, _, c = boot(case[2])
			t.eq(c:find({ Name = "Total" }).Text, "63", c:tree())
			t.ok(c:findText("61%"), c:tree())
			t.ok(c:findText("People 12 - 7 · CPU 5 - 2"), c:tree())
			t.ok(c:find({ Name = "PracticeHead" }), c:tree())
			c:shot("profile-" .. case[1])
			if case[1] == "phone" then
				tap(world, c, "Recent")
			end
			t.ok(c:findText("Won against Sam"), c:tree())

			tap(world, c, "Levels", 1)
			t.ok(c:findText("YOU ARE HERE"), c:tree())
			c:shot("levels-" .. case[1])
			local list = c:find({ Name = "LevelList" })
			local built = 0
			for _, child in list:GetChildren() do
				built += 1
			end
			t.ok(built < 20, "only the rows in view: " .. built)
			list.CanvasPosition = Vector2.new(0, 3900)
			world:advance(0.2)
			t.ok(c:find({ Name = "Level100" }), c:tree())
			tap(world, c, "Close", 1)
			t.ok(not c:find({ Name = "LevelList" }))
		end)

		t.test("personalise on " .. case[1], function()
			local world, _, c, out = boot(case[2])
			tap(world, c, "Personalise", 2)
			t.ok(button(c, "Flair_silver"), c:tree())
			tap(world, c, "Flair_bronze")
			tap(world, c, "Flair_silver")
			t.eq(out.data.flairs, { "bronze", "silver" })
			-- A later place never leaves a gap.
			tap(world, c, "Place3")
			tap(world, c, "Flair_fan:MiniGolf")
			t.ok(#out.data.flairs <= 3)
			c:shot("personalise-" .. case[1])
			local had = #out.data.flairs
			tap(world, c, "Clear")
			t.eq(#out.data.flairs, had - 1)
			tap(world, c, "Flair_legend")
			t.eq(#out.data.flairs, had - 1, "a locked flair is not chosen")
			t.ok(c:findText("Reach level 100"), c:tree())
			tap(world, c, "Back", 1)
			t.ok(button(c, "Levels"), c:tree())
		end)
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		for _, theme in { "light", "dark" } do
			t.test(`pictures on, {case[1]} {theme}`, function()
				local world, _, c = boot(case[2], true)
				if theme == "dark" then
					tap(world, c, "Settings", 1)
					tap(world, c, "Dark")
					tap(world, c, "Profile", 2)
				end
				local tag = `{case[1]}-{theme}`
				c:shot("pic-profile-" .. tag)
				tap(world, c, "Levels", 1)
				c:shot("pic-levels-" .. tag)
				tap(world, c, "Close", 1)
				tap(world, c, "Personalise", 2)
				tap(world, c, "Flair_silver")
				t.ok(c:find({ Name = "Back" }):FindFirstChild("Glyph"), "the arrow is a picture")
				c:shot("pic-personalise-" .. tag)
			end)
		end
	end

	t.test("levels fades with less movement", function()
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = PHONE, reducedMotion = true })
		world:advance(3)
		tap(world, c, "Profile", 2)
		tap(world, c, "Levels", 1)
		t.ok(c:findText("YOU ARE HERE"), c:tree())
	end)
end
