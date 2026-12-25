--!nocheck
-- The party lobby's screens (docs/UI-PLAN.md section 13): two real clients, phone and PC.
local PHONE = Vector2.new(390, 844)
local PC = Vector2.new(1440, 810)

return function(t)
	local function button(c, name)
		return c:find({ Name = name, ClassName = "TextButton" })
			or c:find({ Text = name, ClassName = "TextButton" })
	end

	local function tap(world, c, name, settle)
		if c:find({ Name = "HowTo" }) then
			c:key(Enum.KeyCode.Escape)
			world:advance(0.5)
		end
		local found = button(c, name)
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.7)
	end

	local function seen(world, c, text)
		t.ok(c:findText(text), "no text '" .. text .. "'\n" .. c:tree())
	end

	local function theme(world, c, name)
		c:run(function()
			local found = game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChild("Theme", true)
			require(found).set(name)
		end)
		world:advance(0.3)
	end

	local function boot(size, across, name)
		local world = t.World.new()
		world:setFriends(1, 2)
		local one = world:startServer()
		local two = if across then world:startServer() else one
		local a = one:join({ UserId = 1, Name = "Robin", viewport = size })
		local b = two:join({ UserId = 2, Name = name or "Sam", viewport = size })
		world:advance(3)
		return world, a, b, one, two
	end

	local function codeOf(c)
		return c:find({ Name = "RoomCode" }).Text
	end

	local function joinByCode(world, b, code)
		tap(world, b, "JoinCode", 1)
		local box = b:find({ Name = "CodeInput" })
		b:type(box, code, true)
		world:advance(1)
		if not b:find({ Name = "Lobby" }) and b:find({ Name = "Join", ClassName = "TextButton" }) then
			tap(world, b, "Join", 1)
		end
		world:advance(5)
	end

	local function together(size, across)
		local world, a, b = boot(size, across)
		tap(world, a, "CreateLobby", 1.5)
		joinByCode(world, b, codeOf(a))
		t.ok(a:findText("Remove Sam"), a:tree())
		return world, a, b
	end

	-- Two quick games, in a known order.
	local function start(world, a, b)
		a:run(function()
			game:GetService("ReplicatedStorage").Remotes.Call:InvokeServer(
				"LobbySet",
				{ picks = { "TicTacToe", "FourInARow" }, order = "picked", length = "short" }
			)
		end)
		world:advance(0.5)
		tap(world, a, "LobbyReady", 0.5)
		tap(world, b, "LobbyReady", 5)
		for _, c in { a, b } do
			if c:find({ Name = "HowTo" }) then
				c:key(Enum.KeyCode.Escape)
				world:advance(4)
			end
		end
		t.ok(a:find({ Name = "LobbyBar" }), "in the match\n" .. a:tree())
	end

	for _, case in { { "phone", PHONE }, { "pc", PC } } do
		for _, look in { "light", "dark" } do
			local tag = `lobby-{case[1]}-{look}`
			t.test(`every state, {case[1]} {look}`, function()
				local world, a, b = boot(case[2], false, "Alexandra")
				theme(world, a, look)
				theme(world, b, look)
				a:shot(tag .. "-0-home")
				tap(world, a, "CreateLobby", 2)
				seen(world, a, "Lobby code")
				t.ok(button(a, "InviteMore"), "Invite Friends on top")
				t.ok(button(a, "Warmup"), "warm up while alone")
				t.eq(#codeOf(a), 5)
				a:shot(tag .. "-1-alone")
				joinByCode(world, b, codeOf(a))
				seen(world, a, "Alexandra")
				seen(world, a, "Not ready")
				t.ok(not button(a, "Warmup"))
				t.ok(not button(b, "Kick") and not button(b, "ChooseGames"), "only the host")
				seen(world, b, "Robin chooses the games")
				a:shot(tag .. "-2-together")
				b:shot(tag .. "-3-friend")

				tap(world, a, "ChooseGames", 1.5)
				a:shot(tag .. "-4-picker")
				tap(world, a, "Surprise", 1.5)
				seen(world, a, "Done · 6 games")
				tap(world, a, "Done", 1)

				tap(world, a, "One Game", 1)
				t.ok(b:find({ Name = "Game", ClassName = "Frame" }), "the friend sees it\n" .. b:tree())
				tap(world, a, "ChangeGame", 1)
				tap(world, a, "Chess", 1)
				seen(world, b, "Chess")
				tap(world, a, "Game Mix", 1)
				a:shot(tag .. "-5-mix")

				tap(world, b, "Emoji5", 0.3)
				t.ok(a:find({ Name = "Reaction" }), "quick messages work here")

				start(world, a, b)
				seen(world, a, "Game 1 of 2 · 0 : 0")
				a:shot(tag .. "-6-match")
				tap(world, a, "Leave", 1)
				for _, name in { "Stay", "LeaveGame", "LeaveLobby" } do
					t.ok(button(a, name), name .. "\n" .. a:tree())
				end
				a:shot(tag .. "-7-leave")
				tap(world, a, "Stay", 0.8)
				tap(world, a, "Skip", 1)
				seen(world, b, "Skip too?")
				tap(world, b, "Skip", 2)
				seen(world, a, "Game skipped")
				seen(world, a, "Next: Four in a Row · Game 2 of 2")
				seen(world, a, "Next game in")
				t.ok(button(a, "Pause") and button(a, "EndMix"))
				t.ok(button(b, "Pause") and not button(b, "EndMix"))
				a:shot(tag .. "-8-between")
				tap(world, b, "Pause", 1)
				seen(world, a, "Paused")
				a:shot(tag .. "-9-paused")
				tap(world, a, "LobbyReady", 0.5)
				seen(world, b, "Ready")
				tap(world, b, "LobbyReady", 5)
				seen(world, a, "Game 2 of 2")

				tap(world, b, "Leave", 1)
				tap(world, b, "LeaveGame", 4)
				seen(world, a, "Alexandra forfeited. You win!")
				seen(world, b, "You forfeited")
				seen(world, a, "You 1 : 0 Alexandra")
				seen(world, a, "You win the lobby!")
				a:shot(tag .. "-10-final")
				b:shot(tag .. "-11-final-lost")
				tap(world, a, "LobbyReady", 0.7)
				seen(world, a, "Waiting for Alexandra")
				tap(world, b, "Choose", 1)
				t.ok(button(a, "ChooseGames"), "back to choosing")

				start(world, a, b)
				tap(world, b, "Leave", 1)
				tap(world, b, "LeaveLobby", 2)
				seen(world, a, "Alexandra forfeited. You win!")
				seen(world, a, "Alexandra left the lobby")
				t.ok(button(b, "CreateLobby"), "they are home\n" .. b:tree())
				a:shot(tag .. "-12-left")
			end)
		end
	end

	t.test("lost connection is counted down, across servers", function()
		local world, a, b = together(PHONE, true)
		start(world, a, b)
		b:leave()
		world:advance(2)
		seen(world, a, "Sam lost connection. 0:2")
		a:shot("lobby-phone-13-lost")
		world:advance(31, { dt = 0.5 })
		seen(world, a, "Sam lost connection. You win!")
		seen(world, a, "Keeping their place")
		world:advance(30, { dt = 0.5 })
		seen(world, a, "Sam lost connection")
		t.ok(button(a, "Warmup"), a:tree())
	end)

	t.test("going back asks, and so do Quick Match and another invite", function()
		local world, a, b, one = boot(PHONE)
		local c = one:join({ UserId = 3, Name = "Cat", viewport = PHONE })
		world:advance(3)
		tap(world, a, "CreateLobby", 1.5)
		a:key(Enum.KeyCode.Escape)
		world:advance(0.8)
		t.ok(button(a, "Stay") and button(a, "Confirm"), a:tree())
		tap(world, a, "Stay", 1)
		t.ok(a:find({ Name = "RoomCode" }))

		c:run(function()
			local call = game:GetService("ReplicatedStorage").Remotes.Call
			call:InvokeServer("RoomCreate", { gameId = "TicTacToe" })
			call:InvokeServer("RoomInvite", { userId = 1 })
		end)
		world:advance(1.5)
		tap(world, a, "Accept", 1)
		t.ok(button(a, "Confirm"), "asks first\n" .. a:tree())
		tap(world, a, "Confirm", 6)
		t.ok(not a:find({ Name = "LobbyBar" }))
		t.ok(a:find({ Name = "Cue" }), "in Cat's match\n" .. a:tree())
		t.ok(b)
	end)

	t.test("warm up from the lobby, and the friend arriving ends it", function()
		local world, a, b = boot(PHONE)
		tap(world, a, "CreateLobby", 1.5)
		local code = codeOf(a)
		tap(world, a, "Warmup", 2)
		seen(world, a, "Lobby " .. code)
		joinByCode(world, b, code)
		t.ok(button(a, "LobbyReady"), "back in the lobby\n" .. a:tree())
	end)

	t.test("the host removes the other", function()
		local world, a, b = together(PHONE)
		local before = codeOf(a)
		tap(world, a, "Kick", 1)
		tap(world, a, "Confirm", 1.5)
		t.ok(codeOf(a) ~= before)
		t.ok(button(b, "CreateLobby"), b:tree())
	end)

	t.test("a level lobby is a draw, and Leave Lobby asks", function()
		local world, a, b = together(PHONE)
		start(world, a, b)
		tap(world, a, "Skip", 0.7)
		tap(world, b, "Skip", 2)
		tap(world, a, "EndMix", 1)
		seen(world, a, "It's a draw")
		tap(world, b, "LeaveLobby", 1)
		tap(world, b, "Confirm", 1.5)
		seen(world, a, "Sam left the lobby")
	end)

	t.test("picking by tapping is seen live; fewer than 2 cannot finish", function()
		local world, a, b = together(PHONE)
		local function theirs()
			local picks = b:find({ Name = "Picks" })
			local n = 0
			for _, child in picks:GetChildren() do
				if child:IsA("Frame") then
					n += 1
				end
			end
			return n
		end
		local function tile(id)
			local found = a:find({ Name = "LobbyPicker" }):FindFirstChild(id, true)
			a:reveal(found)
			a:tap(found)
			world:advance(0.8)
		end
		a:run(function()
			game:GetService("ReplicatedStorage").Remotes.Call
				:InvokeServer("LobbySet", { picks = { "Chess", "Filler" } })
		end)
		world:advance(1)
		t.eq(theirs(), 2)
		tap(world, a, "ChooseGames", 1.5)
		tile("TicTacToe")
		t.eq(theirs(), 3)
		tile("Chess")
		t.eq(theirs(), 2)
		tile("Filler")
		seen(world, a, "Pick at least 2 games")
		tile("FourInARow")
		seen(world, a, "Done · 2 games")
		tap(world, a, "Done", 1)
		t.eq(theirs(), 2)
	end)

	t.test("friends are asked for once, however often the lobby redraws", function()
		local world, a, _, one = boot(PHONE)
		tap(world, a, "CreateLobby", 1.5)
		seen(world, a, "Sam")
		local c = one:join({ UserId = 3, Name = "Zed", viewport = PHONE })
		world:setFriends(1, 3)
		world:advance(2)
		for _, name in { "One Game", "Game Mix" } do
			tap(world, a, name, 1)
		end
		t.ok(not a:findText("Zed"), "not asked again\n" .. a:tree())
		seen(world, a, "Sam")
		t.ok(c)
	end)

	t.test("accepting an invite elsewhere that fails keeps your lobby", function()
		local world, a, b = boot(PHONE, true)
		tap(world, a, "CreateLobby", 1.5)
		local code = codeOf(a)
		world.teleportHook = function()
			return { result = Enum.TeleportResult.Failure }
		end
		b:run(function()
			local call = game:GetService("ReplicatedStorage").Remotes.Call
			call:InvokeServer("LobbyCreate")
			call:InvokeServer("RoomInvite", { userId = 1 })
		end)
		world:advance(2)
		tap(world, a, "Accept", 1)
		tap(world, a, "Confirm", 20)
		t.ok(a:find({ Name = "RoomCode" }), "still in the lobby\n" .. a:tree())
		t.eq(codeOf(a), code)
	end)
end
