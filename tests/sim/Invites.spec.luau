--!nocheck
-- Invites in a match and on the end screen, the opponent-left box and the XP bar.
local PHONE = Vector2.new(390, 844)
local SMALL = Vector2.new(320, 568)
local WIDE = Vector2.new(1440, 810)

return function(t)
	local function tap(world, c, name, settle)
		local found = c:find({ Name = name, ClassName = "TextButton" })
			or c:find({ Text = name, ClassName = "TextButton" })
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.6)
	end

	local function boot(size, theme)
		local world = t.World.new()
		local server = world:startServer()
		local players = {}
		for id, name in { "Robin", "Alexandra", "Christopher", "Dee" } do
			local c = server:join({ UserId = id, Name = name, viewport = size })
			players[id] = c
		end
		world:advance(3)
		if theme then
			for _, c in players do
				tap(world, c, "Settings", 1)
				tap(world, c, theme)
				tap(world, c, "Play", 1)
			end
		end
		return world, server, table.unpack(players)
	end

	local function call(world, c, op, payload)
		local out
		c:run(function()
			out = game:GetService("ReplicatedStorage").Remotes.Call:InvokeServer(op, payload or {})
		end)
		world:advance(0.5)
		return out
	end

	-- `host` makes a room and asks `guest`.
	local function ask(world, host, guest)
		if not call(world, host, "RoomCreate", { gameId = "TicTacToe" }).ok then
			error("no room")
		end
		local reply = call(world, host, "RoomInvite", { userId = guest })
		t.ok(reply.ok, reply.err)
		world:advance(0.5)
	end

	-- Two people into a running match.
	local function playing(world, a, b)
		local room = call(world, a, "RoomCreate", { gameId = "TicTacToe" }).data
		call(world, b, "RoomJoin", { code = room.code })
		world:advance(6)
		for _, c in { a, b } do
			local ok = c:find({ Text = "Got it", ClassName = "TextButton" })
			if ok then
				c:tap(ok)
			end
		end
		world:advance(5)
		t.ok(a:find({ Name = "Cue" }), a:tree())
	end

	local function overlaps(x, y)
		local a, b = x.AbsolutePosition, y.AbsolutePosition
		local ae, be = a + x.AbsoluteSize, b + y.AbsoluteSize
		return a.X < be.X and b.X < ae.X and a.Y < be.Y and b.Y < ae.Y
	end

	local function clear(c)
		local strip = c:find({ Name = "InviteStrip" })
		t.ok(strip, "no strip\n" .. c:tree())
		for _, name in { "GameArea", "Status", "Leave", "Help", "You" } do
			local other = c:find({ Name = name })
			if other then
				t.ok(not overlaps(strip, other), "the strip covers " .. name)
			end
		end
		for _, name in { "InviteAccept", "InviteLater" } do
			local button = c:find({ Name = name })
			t.ok(button.AbsoluteSize.X >= 44 and button.AbsoluteSize.Y >= 44, name .. " is small")
		end
	end

	for _, case in { { "small", SMALL, "Light" }, { "phone", PHONE, "Dark" }, { "wide", WIDE, "Light" } } do
		local tag, size = case[1], case[2]
		t.test("mid-match, then on the end screen, " .. tag, function()
			local world, _, a, b, c = boot(size, case[3])
			playing(world, a, b)
			ask(world, c, 1)
			clear(a)
			a:shot(tag .. "-invite-strip")
			tap(world, a, "InviteAccept", 1)
			t.ok(a:findText("It counts as a loss, and Alexandra wins."), a:tree())
			a:shot(tag .. "-invite-warning")
			tap(world, a, "Stay", 1)
			t.ok(a:find({ Name = "InviteStrip" }), "still waiting")
			tap(world, a, "InviteLater", 1)
			t.ok(not a:find({ Name = "InviteStrip" }), "put off")
			t.ok(not a:find({ Name = "InviteBanner" }))

			-- The game ends: the banner comes, clear of the result.
			tap(world, b, "Leave", 1)
			tap(world, b, "Confirm", 3)
			local banner = a:find({ Name = "InviteBanner" })
			t.ok(banner, a:tree())
			local panel = a:find({ Name = "Result" }):FindFirstChild("Panel")
			t.ok(not overlaps(banner, panel), "over the result")
			t.ok(a:findText("Alexandra has left"), a:tree())
			t.ok(not a:find({ Name = "Rematch" }), "no rematch")
			t.ok(not a:find({ Name = "ChangeGame" }))
			a:shot(tag .. "-end-invite")
			tap(world, a, "Decline", 1.5)
			t.ok(not a:find({ Name = "InviteBanner" }))
			a:shot(tag .. "-opponent-left")
		end)
	end

	t.test("accepting mid-match forfeits and joins; two invites wait their turn", function()
		local world, _, a, b, c, d = boot(PHONE)
		playing(world, a, b)
		ask(world, c, 1)
		ask(world, d, 1)
		t.ok(a:findText("Christopher"), a:tree())
		tap(world, a, "InviteLater", 1)
		t.ok(a:findText("Dee"), "the next one\n" .. a:tree())
		tap(world, a, "InviteAccept", 1)
		tap(world, a, "Confirm", 6)
		t.ok(b:findText("Robin left"), b:tree())
		t.eq(call(world, d, "RoomGame", { gameId = "Chess" }).ok, false, "playing them")
		t.ok(a:find({ Name = "Cue" }), "in the new match\n" .. a:tree())
		t.ok(not a:find({ Name = "InviteStrip" }), "the one put off stays put off")
	end)

	t.test("the inviter leaving or the room filling keeps you in your game", function()
		local world, _, a, b, c, d = boot(PHONE)
		playing(world, a, b)
		ask(world, c, 1)
		tap(world, a, "InviteAccept", 1)
		call(world, c, "RoomLeave")
		world:advance(0.5)
		t.ok(a:findText("Christopher's invite is no longer open."), a:tree())
		t.ok(not a:find({ Name = "Confirm" }), "the question has gone")
		t.ok(not a:find({ Name = "InviteStrip" }))
		world:advance(4)
		ask(world, d, 1)
		local code = call(world, d, "RoomCreate", { gameId = "TicTacToe" }).data.code
		t.ok(not a:find({ Name = "InviteStrip" }), "that room went")
		world:advance(11)
		call(world, d, "RoomInvite", { userId = 1 })
		world:advance(1)
		t.ok(a:find({ Name = "InviteStrip" }), a:tree())
		call(world, c, "RoomJoin", { code = code })
		world:advance(1)
		t.ok(a:findText("Dee's invite is no longer open."), a:tree())
		t.ok(a:find({ Name = "Cue" }), "still playing")
		t.eq(call(world, b, "Rematch").ok, false, "their match goes on")
	end)

	t.test("against the CPU and in practice only the game ends", function()
		local world, _, a, _, c, d = boot(PHONE)
		tap(world, a, "TicTacToe")
		tap(world, a, "Medium", 6)
		local got = a:find({ Text = "Got it", ClassName = "TextButton" })
		if got then
			a:tap(got)
		end
		world:advance(4)
		ask(world, c, 1)
		tap(world, a, "InviteAccept", 1)
		t.ok(a:findText("This game ends."), a:tree())
		t.ok(not a:findText("loss"))
		tap(world, a, "Stay", 1)
		tap(world, a, "InviteAccept", 1)
		tap(world, a, "Confirm", 6)
		t.ok(a:find({ Name = "Cue" }) and a:findText("Christopher"), a:tree())
		t.ok(d)
	end)

	for _, stage in { "setup", "game" } do
		t.test("in a party lobby, " .. stage, function()
			local world, _, a, b, c = boot(PHONE)
			local room = call(world, a, "LobbyCreate").data
			if stage == "game" then
				call(world, b, "RoomJoin", { code = room.code })
				call(world, a, "LobbyReady", { on = true })
				call(world, b, "LobbyReady", { on = true })
				world:advance(8)
				for _, each in { a, b } do
					local got = each:find({ Text = "Got it", ClassName = "TextButton" })
					if got then
						each:tap(got)
					end
				end
				world:advance(4)
			end
			ask(world, c, 1)
			if stage == "game" then
				clear(a)
				a:shot("lobby-invite-strip")
				tap(world, a, "InviteAccept", 1)
				t.ok(a:findText("counts as a loss"), a:tree())
				t.ok(a:findText("leave your lobby"), a:tree())
			else
				t.ok(a:find({ Name = "InviteBanner" }), a:tree())
				a:shot("lobby-invite-banner")
				tap(world, a, "Accept", 1)
				t.ok(a:findText("Leave the lobby?"), a:tree())
			end
			tap(world, a, "Confirm", 6)
			t.ok(a:find({ Name = "Cue" }) and a:findText("Christopher"), a:tree())
		end)
	end

	t.test("the XP bar slides up and the total counts, then holds still", function()
		local world, server, a, b = boot(PHONE)
		server:run(function()
			local Profiles = require(game:GetService("ServerScriptService").Server.Systems.Profiles)
			Profiles.data(1).xp = 40
		end)
		playing(world, a, b)
		world:advance(20, { dt = 0.5 })
		tap(world, b, "Leave", 0.5)
		tap(world, b, "Confirm", 1.2)
		local gained = a:find({ Name = "Gained" })
		t.ok(gained, a:tree())
		a:shot("xp-moving")
		world:advance(1.5)
		t.eq(a:find({ Name = "TotalXp" }).Text, "Total 95 XP", a:tree())
		t.eq(a:find({ Name = "Level" }).Text, "Level 2 reached", a:tree())
		a:shot("xp-done")
	end)
end
