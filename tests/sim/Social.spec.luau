--!nocheck
-- The Social tab: friends, and every state of the leaderboard.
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

	local function give(server, userId, xp, flairs)
		server:run(function()
			local Systems = game:GetService("ServerScriptService").Server.Systems
			local Profiles = require(Systems.Profiles)
			local Leaderboards = require(Systems.Leaderboards)
			local data = Profiles.data(userId)
			data.xp, data.peopleXp, data.flairs = xp, xp, flairs
			data.boards = {
				day = Leaderboards.day(),
				today = { xp = xp },
				week = Leaderboards.week(),
				thisWeek = { xp = xp },
			}
			Leaderboards.update(userId, data, { "xp" })
			Leaderboards.flush()
		end)
	end

	local function boot(size)
		local world = t.World.new()
		world:setFriends(1, 2)
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = size })
		local b = server:join({ UserId = 2, Name = "Alexandra the Extremely Long Named", viewport = size })
		world:advance(3)
		give(server, 1, 140, { "silver" })
		give(server, 2, 2140, { "gold", "fan:MiniGolf", "hotStreak" })
		world:advance(1)
		return world, server, a, b
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		t.test("friends and leaderboard on " .. case[1], function()
			local world, _, a = boot(case[2])
			tap(world, a, "Social", 2)
			t.ok(a:findText("Alexandra"), a:tree())
			t.ok(button(a, "Invite") and button(a, "InviteFriends"), a:tree())
			a:shot("social-friends-" .. case[1])

			if case[1] == "phone" then
				tap(world, a, "Leaderboard", 2)
			else
				t.ok(not button(a, "Leaderboard"), "both sides show at once")
				t.ok(button(a, "Friend") and button(a, "Board"), a:tree())
			end
			t.ok(a:findText("2,140"), a:tree())
			t.ok(a:findText("You"), a:tree())
			a:shot("social-board-" .. case[1])

			tap(world, a, "Everyone", 2)
			t.ok(a:findText("2,140"), a:tree())
			tap(world, a, "Board")
			tap(world, a, "Board_Chess", 2)
			t.ok(a:findText("Nobody here yet"), a:tree())
			t.ok(button(a, "MyRow"), "your own row is pinned\n" .. a:tree())
			a:shot("social-board-empty-" .. case[1])
		end)
	end

	for _, case in { { "phone", PHONE }, { "wide", WIDE } } do
		for _, theme in { "light", "dark" } do
			t.test(`pictures on, {case[1]} {theme}`, function()
				local world = t.World.new({ pictures = true })
				world:setFriends(1, 2)
				local server = world:startServer()
				local a = server:join({ UserId = 1, Name = "Robin", viewport = case[2] })
				server:join({ UserId = 2, Name = "Alexandra", viewport = case[2] })
				world:advance(3)
				give(server, 1, 140, { "silver" })
				give(server, 2, 2140, { "gold", "fan:MiniGolf", "hotStreak" })
				if theme == "dark" then
					tap(world, a, "Settings", 1)
					tap(world, a, "Dark")
				end
				tap(world, a, "Social", 2)
				local tab = a:find({ Name = "Social", ClassName = "TextButton" })
				t.ok(tab:FindFirstChild("Glyph", true), "the tab icon is a picture")
				a:shot(`pic-friends-{case[1]}-{theme}`)
				if case[1] == "phone" then
					tap(world, a, "Leaderboard", 2)
					a:shot(`pic-board-{case[1]}-{theme}`)
				end
			end)
		end
	end

	t.test("a reply is kept for a minute", function()
		local world, server, a = boot(PHONE)
		tap(world, a, "Social", 1)
		tap(world, a, "Leaderboard", 2)
		t.ok(a:findText("2,140"), a:tree())
		give(server, 2, 9000, {})
		tap(world, a, "Today", 2)
		tap(world, a, "This Week", 2)
		t.ok(a:findText("2,140"), "kept\n" .. a:tree())
		world:advance(61)
		tap(world, a, "Today", 2)
		tap(world, a, "This Week", 2)
		t.ok(a:findText("9,000"), "asked again\n" .. a:tree())
	end)

	t.test("a board that will not load can be tried again", function()
		local world, _, a = boot(PHONE)
		world.dataStoreFailure = function()
			return "down"
		end
		world.memoryStoreFailure = function()
			return "down"
		end
		tap(world, a, "Social", 1)
		tap(world, a, "Leaderboard", 1)
		tap(world, a, "Everyone", 30)
		t.ok(button(a, "Retry"), a:tree())
		world.dataStoreFailure, world.memoryStoreFailure = nil, nil
		tap(world, a, "Retry", 5)
		t.ok(a:findText("2,140"), a:tree())
	end)
end
