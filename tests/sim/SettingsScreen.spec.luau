--!nocheck
-- Settings does what it says and is saved; What's New opens by itself only after
-- an update, and only for someone who has played.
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

	local function saved(server)
		local out
		server:run(function()
			out = require(game:GetService("ServerScriptService").Server.Systems.Profiles).data(1).settings
		end)
		return out
	end

	local function module(c, folder, name)
		local out
		c:run(function()
			local from = game:GetService("Players").LocalPlayer.PlayerScripts
			for _, found in from:GetDescendants() do
				if found.Name == name and found.Parent.Name == folder then
					out = require(found)
				end
			end
		end)
		return out
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		t.test("settings on " .. case[1], function()
			local world = t.World.new()
			local server = world:startServer()
			local c = server:join({ UserId = 1, Name = "Robin", viewport = case[2] })
			world:advance(3)
			t.ok(not c:findText("First release"), "nothing to catch up on for someone new")
			tap(world, c, "Settings", 1)
			c:shot("settings-light-" .. case[1])

			tap(world, c, "Dark")
			t.eq(saved(server).theme, "dark")
			t.eq(module(c, "Ui", "Theme").name, "dark")
			c:shot("settings-dark-" .. case[1])
			tap(world, c, "Sound")
			t.eq(saved(server).sound, false)
			t.eq(module(c, "Ui", "Sound").enabled, false)
			tap(world, c, "Vibration")
			t.eq(saved(server).haptics, false)
			tap(world, c, "Less movement")
			t.eq(saved(server).lessMovement, true)
			t.eq(module(c, "Ui", "Motion").less, true)
			tap(world, c, "Colour-blind symbols")
			t.eq(saved(server).colourBlind, true)
			tap(world, c, "Nobody")
			t.eq(saved(server).invites, "nobody")
			tap(world, c, "Show me on leaderboards")
			t.eq(saved(server).leaderboards, false)
			tap(world, c, "Quick messages from opponents")
			t.eq(saved(server).quickMessages, false)
			saved(server).howToSeen.Chess = true
			tap(world, c, "ShowAgain")
			t.eq(saved(server).howToSeen, {})
			tap(world, c, "WhatsNew", 1)
			t.ok(c:findText("First release"), c:tree())
			c:shot("whats-new-" .. case[1])
			tap(world, c, "Close", 1)
			t.ok(not c:findText("First release"))
		end)
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		for _, theme in { "light", "dark" } do
			t.test(`pictures on, {case[1]} {theme}`, function()
				local world = t.World.new({ pictures = true })
				local server = world:startServer()
				local c = server:join({ UserId = 1, Name = "Robin", viewport = case[2] })
				world:advance(3)
				tap(world, c, "Settings", 1)
				if theme == "dark" then
					tap(world, c, "Dark")
				end
				c:shot(`pic-settings-{case[1]}-{theme}`)
				tap(world, c, "WhatsNew", 1)
				c:shot(`pic-news-{case[1]}-{theme}`)
				tap(world, c, "Close", 1)
				tap(world, c, "Play", 1)
				c:shot(`pic-home-{case[1]}-{theme}`)
			end)
		end
	end

	t.test("what's new opens once for someone who has played", function()
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		world:advance(3)
		server:run(function()
			local Profiles = require(game:GetService("ServerScriptService").Server.Systems.Profiles)
			local data = Profiles.data(1)
			data.xp, data.settings.whatsNew = 100, "0.9"
		end)
		local newest = server:run(function()
			return require(game:GetService("ReplicatedStorage").Shared.Versions)[1]
		end)
		c:leave()
		world:advance(10)
		c = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		world:advance(5)
		t.ok(c:findText(newest.title), c:tree())
		tap(world, c, "Close", 1)
		t.eq(saved(server).whatsNew, newest.version)
		c:leave()
		world:advance(10)
		c = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		world:advance(5)
		t.ok(not c:findText(newest.title), "only once")
	end)
end
