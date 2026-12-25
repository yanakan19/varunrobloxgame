--!nocheck
-- The whole client app against the real server: every screen, both themes, phone and wide.
local PHONE = Vector2.new(390, 844)
local WIDE = Vector2.new(1280, 800)

return function(t)
	local function boot(viewport, players)
		local world = t.World.new()
		local server = world:startServer()
		local clients = {}
		for i, name in players or { "Robin" } do
			clients[i] = server:join({ UserId = i, Name = name, viewport = viewport or PHONE })
		end
		world:advance(3)
		return world, server, table.unpack(clients)
	end

	local function button(c, name)
		return c:find({ Name = name, ClassName = "TextButton" })
	end

	local function textButton(c, text)
		return c:find({ Text = text, ClassName = "TextButton" })
	end

	-- How to Play opens by itself the first time a game is played.
	local function clearHowTo(world, c)
		if c:find({ Name = "HowTo" }) then
			c:key(Enum.KeyCode.Escape)
			world:advance(0.5)
		end
	end

	local function tap(world, c, name, settle)
		clearHowTo(world, c)
		local found = button(c, name) or textButton(c, name)
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.6)
	end

	local function seen(c, text)
		return c:findText(text) ~= nil
	end

	local function waitFor(world, c, text, seconds)
		for _ = 1, (seconds or 10) * 10 do
			if seen(c, text) then
				return
			end
			world:advance(0.1)
		end
		error("never saw " .. text .. "\n" .. c:tree(), 2)
	end

	-- Taps the first empty Tic-Tac-Toe square if it is this player's turn.
	local function playCell(c, preferLast)
		local cue = c:find({ Name = "Cue" })
		if not cue or cue.Text ~= "Your turn" or c:find({ Name = "Title" }) then
			return false
		end
		local from, to, step = 1, 9, 1
		if preferLast then
			from, to, step = 9, 1, -1
		end
		for i = from, to, step do
			local cell = button(c, "Cell" .. i)
			if cell and not cell:FindFirstChildOfClass("Frame") then
				c:tap(cell)
				return true
			end
		end
		return false
	end

	local function over(c)
		return c:find({ Name = "Title" }) ~= nil
	end

	local function finishTicTacToe(world, ...)
		local players = { ... }
		for _ = 1, 600 do
			if over(players[1]) then
				world:advance(1.5)
				return
			end
			for i, c in players do
				clearHowTo(world, c)
				playCell(c, i == 2)
			end
			world:advance(0.3)
		end
		error("match never ended\n" .. players[1]:tree(), 2)
	end

	local function setTheme(world, c, name)
		tap(world, c, "Settings")
		local scroll
		for _, s in c:findAll({ ClassName = "ScrollingFrame" }) do
			scroll = s
		end
		scroll.CanvasPosition = Vector2.new(0, 4000)
		world:advance(0.3)
		tap(world, c, name)
		tap(world, c, "Play")
	end

	-- One walk through every solo screen.
	local function tour(viewport, tag, theme)
		local world, _, a = boot(viewport)
		if theme == "Light" then
			setTheme(world, a, "Light")
		else
			setTheme(world, a, "Dark")
		end
		a:shot(tag .. "-01-play")
		tap(world, a, "FourInARow")
		a:shot(tag .. "-02-game-sheet")
		a:key(Enum.KeyCode.Escape)
		world:advance(0.6)
		t.ok(not seen(a, "Play a Friend"), "escape closes the sheet")

		tap(world, a, "QuickMatch")
		a:shot(tag .. "-03-quick-picker")
		tap(world, a, "Find a match", 2)
		t.ok(seen(a, "Looking for someone"))
		a:shot(tag .. "-04-searching")
		world:advance(21)
		t.ok(seen(a, "Nobody yet"), "offers the CPU after 20s")
		a:shot(tag .. "-05-searching-offer")
		tap(world, a, "Warmup", 1)
		world:advance(3)
		t.ok(seen(a, "Searching "), "warm-up shows the search is still on")
		a:shot(tag .. "-06-warmup")
		tap(world, a, "Leave")
		tap(world, a, "Confirm", 1)
		t.ok(seen(a, "Looking for someone"), "back to searching")
		tap(world, a, "Cancel", 1)
		tap(world, a, "Back", 1) -- from the picker

		tap(world, a, "JoinCode", 1)
		a:shot(tag .. "-07-join")
		local input = a:find({ Name = "CodeInput" })
		a:type(input, "zz9")
		world:advance(0.3)
		a:shot(tag .. "-08-join-typing")
		a:type(input, "q9")
		world:advance(1.5)
		t.eq(input.Text, "", "a wrong code clears the boxes")
		a:shot(tag .. "-09-join-wrong")
		tap(world, a, "Back")

		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		t.ok(seen(a, "Room code"))
		a:shot(tag .. "-10-room")
		tap(world, a, "RoomAction", 1)
		world:advance(3)
		a:shot(tag .. "-11-match")
		tap(world, a, "Leave")
		a:shot(tag .. "-12-leave-confirm")
		tap(world, a, "Confirm", 1)
		t.ok(seen(a, "Room code"), "warm-up returns to the room")
		tap(world, a, "Back", 1)

		tap(world, a, "TicTacToe")
		tap(world, a, "Easy", 1)
		world:advance(3)
		finishTicTacToe(world, a)
		a:shot(tag .. "-13-result-cpu")
		tap(world, a, "ResultLeave", 1)
		tap(world, a, "Social", 1)
		a:shot(tag .. "-14-friends-empty")
		tap(world, a, "Profile", 1)
		a:shot(tag .. "-15-profile")
		return world, a
	end

	t.test("tour phone light", function()
		tour(PHONE, "phone-light", "Light")
	end)
	t.test("tour phone dark", function()
		tour(PHONE, "phone-dark", "Dark")
	end)
	t.test("tour wide light", function()
		tour(WIDE, "wide-light", "Light")
	end)
	t.test("tour wide dark", function()
		tour(WIDE, "wide-dark", "Dark")
	end)

	local function friends(viewport, tag, theme)
		local world = t.World.new()
		world:setFriends(1, 2)
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		local b = server:join({ UserId = 2, Name = "Alexandra", viewport = viewport })
		world:advance(3)
		setTheme(world, a, theme)
		setTheme(world, b, theme)

		tap(world, a, "Social", 1)
		a:shot(tag .. "-20-friends")
		tap(world, a, "Play", 0.5)
		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		tap(world, a, "Invite", 1)
		t.ok(seen(a, "Invited"), "shows the invite as pending")
		a:shot(tag .. "-21-room-invited")
		waitFor(world, b, "Accept")
		b:shot(tag .. "-22-invite-banner")
		tap(world, b, "Accept", 0.9)
		a:shot(tag .. "-23-meet")
		waitFor(world, a, "Your turn", 8)
		waitFor(world, b, "Cue" and "turn", 8)
		world:advance(1)
		tap(world, b, "React", 0.4)
		b:shot(tag .. "-24-react-tray")
		tap(world, b, "👍", 0.3)
		a:shot(tag .. "-25-match-online")
		finishTicTacToe(world, a, b)
		a:shot(tag .. "-26-result")
		b:shot(tag .. "-27-result-other")
		tap(world, b, "Rematch", 1)
		t.ok(seen(a, "wants to play again"), "the other side hears about the rematch")
		a:shot(tag .. "-28-rematch-asked")
		tap(world, a, "Rematch", 5)
		t.ok(not over(a), "a new match started")
		t.ok(a:find({ Name = "Cue" }), "match screen is back")
		finishTicTacToe(world, a, b)
		tap(world, b, "ResultLeave", 1.5)
		t.ok(seen(a, "has left"), "told the other left")
		a:shot(tag .. "-29-result-left")
		tap(world, a, "ResultLeave", 1.5)
		t.ok(seen(a, "Quick Match"), "home again")

		tap(world, a, "Profile", 2)
		a:shot(tag .. "-30-profile-played")
		local scroll
		for _, s in a:findAll({ ClassName = "ScrollingFrame" }) do
			scroll = s
		end
		scroll.CanvasPosition = Vector2.new(0, 520)
		world:advance(0.3)
		a:shot(tag .. "-31-profile-lower")
		scroll.CanvasPosition = Vector2.new(0, 4000)
		world:advance(0.3)
		a:shot(tag .. "-32-profile-settings")
		tap(world, a, "Social", 1.5)
		a:shot(tag .. "-33-friends-record")
		tap(world, a, "Friend", 2)
		a:shot(tag .. "-34-other-profile")
		return world, a, b
	end

	t.test("friends phone light", function()
		friends(PHONE, "phone-light", "Light")
	end)
	t.test("friends phone dark", function()
		friends(PHONE, "phone-dark", "Dark")
	end)
	t.test("friends wide light", function()
		friends(WIDE, "wide-light", "Light")
	end)
	t.test("friends wide dark", function()
		friends(WIDE, "wide-dark", "Dark")
	end)

	t.test("quick match finds the other player and ends a warm-up", function()
		local world, _, a, b = boot(PHONE, { "Robin", "Sam" })
		tap(world, a, "TicTacToe")
		tap(world, a, "FindOpponent", 1)
		tap(world, a, "Warmup", 4)
		t.ok(seen(a, "CPU"))
		tap(world, b, "TicTacToe")
		t.ok(seen(b, "1 waiting"), "the sheet says someone is waiting")
		b:shot("phone-dark-35-one-waiting")
		tap(world, b, "FindOpponent", 1)
		waitFor(world, a, "Sam", 12)
		waitFor(world, a, "Your turn", 1)
	end)

	t.test("join by code", function()
		local world, _, a, b = boot(PHONE, { "Robin", "Sam" })
		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		local code = a:find({ Name = "RoomCode" }).Text
		tap(world, b, "JoinCode", 1)
		b:type(b:find({ Name = "CodeInput" }), string.lower(code))
		world:advance(1)
		b:shot("phone-dark-36-joined-meet")
		world:advance(5)
		t.ok(seen(a, "Sam") and seen(b, "Robin"), "both are in the match")
		t.ok(not seen(b, "Join with Code"), "the code screen is gone")
	end)

	t.test("five matches in a row leave nothing behind", function()
		local world, _, a = boot(PHONE)
		local function count()
			local gui = a.gui.Minigames
			return #gui:GetDescendants()
		end
		local after = {}
		for i = 1, 5 do
			tap(world, a, "TicTacToe")
			tap(world, a, "Easy", 4)
			finishTicTacToe(world, a)
			tap(world, a, "ResultLeave", 2)
			world:advance(3)
			after[i] = count()
		end
		t.eq(after[5], after[2], "instances grow between matches")
	end)

	t.test("rapid taps and closing mid-animation", function()
		local world, _, a = boot(PHONE)
		local card = button(a, "TicTacToe")
		a:tap(card)
		a:key(Enum.KeyCode.Escape)
		world:advance(0.25)
		a:tap(card)
		world:advance(0.02)
		a:key(Enum.KeyCode.Escape)
		world:advance(1)
		t.ok(not seen(a, "Play a Friend"))
		tap(world, a, "Social", 0.01)
		tap(world, a, "Profile", 0.01)
		tap(world, a, "Play", 0.5)
		tap(world, a, "TicTacToe", 0.3)
		tap(world, a, "Easy", 1)
		clearHowTo(world, a)
		a:key(Enum.KeyCode.Escape)
		world:advance(1)
		tap(world, a, "Confirm", 1)
		t.ok(seen(a, "Quick Match"))
	end)
end
