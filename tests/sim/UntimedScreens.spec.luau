--!nocheck
-- "Time limit" on the game page, in a room, a lobby and a match with no clock.
local SMALL = Vector2.new(320, 568)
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
		tap(world, c, name)
		tap(world, c, "Play")
	end

	-- A game's card may be far along a strip, down the page: scroll both to it.
	local function open(world, c, id)
		clearHowTo(world, c)
		local card = button(c, id)
		t.ok(card, "no card for " .. id)
		local at = card.Parent
		while at do
			if at.ClassName == "ScrollingFrame" then
				local by = card.AbsolutePosition - at.AbsolutePosition - Vector2.new(8, 8)
				local x, y = at.CanvasPosition.X, at.CanvasPosition.Y
				if at.Name == "Strip" then
					x = math.max(0, x + by.X)
				else
					y = math.max(0, y + by.Y)
				end
				at.CanvasPosition = Vector2.new(x, y)
				world:advance(0.3)
			end
			at = at.Parent
		end
		c:tap(card)
		world:advance(0.8)
	end

	local function words(c, name)
		local found = c:find({ Name = name })
		return found and found.Text or ""
	end

	local function walk(viewport, tag, theme)
		local world = t.World.new()
		world:setFriends(1, 2)
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		local b = server:join({ UserId = 2, Name = "Alexandra", viewport = viewport })
		world:advance(3)
		setTheme(world, a, theme)
		setTheme(world, b, theme)

		open(world, a, "Sudoku")
		t.ok(a:find({ Name = "TimeLimit" }), "offered for Sudoku")
		a:shot(tag .. "-game-sheet-sudoku")
		a:reveal(button(a, "Off"))
		a:tap(button(a, "Off"))
		world:advance(0.5)
		a:shot(tag .. "-game-sheet-off")
		tap(world, a, "Play a friend", 2)
		tap(world, a, "Invite", 1)
		waitFor(world, b, "Accept")
		tap(world, b, "Accept", 0.9)
		waitFor(world, a, "Leave")
		world:advance(5)
		clearHowTo(world, a)
		clearHowTo(world, b)
		world:advance(1)
		t.eq(words(a, "Clock"), "", "no countdown")
		a:shot(tag .. "-match-sudoku")
		-- neither moves: the warning, then the end
		world:advance(42)
		t.ok(words(a, "Cue"):find("Run ends in"), "warned: " .. words(a, "Cue"))
		a:shot(tag .. "-match-warning")
		world:advance(20)
		a:shot(tag .. "-match-over")
		world:advance(2)
		a:shot(tag .. "-result")
		b:shot(tag .. "-room-guest-result")
		tap(world, a, "ResultLeave", 1.5)
		b:shot(tag .. "-result-left")
		tap(world, b, "ResultLeave", 1.5)

		-- the room itself, as the host and as the guest
		open(world, a, "Game2048")
		tap(world, a, "Off", 0.5)
		tap(world, a, "Play a friend", 2)
		a:reveal(a:find({ Name = "TimeLimit" }))
		world:advance(0.3)
		a:shot(tag .. "-room-host")
		tap(world, a, "Invite", 1)
		waitFor(world, b, "Accept")
		b:shot(tag .. "-invite")
		tap(world, b, "Accept", 0.9)
		waitFor(world, a, "Leave")
		world:advance(5)
		clearHowTo(world, a)
		clearHowTo(world, b)
		-- Robin swipes; Alexandra sits out and is ended
		for i = 1, 24 do
			local zone = a:find({ Name = "SwipeZone" })
			local from = zone.AbsolutePosition + zone.AbsoluteSize / 2
			local by = ({ Vector2.new(0, -90), Vector2.new(-90, 0), Vector2.new(0, 90), Vector2.new(90, 0) })[i % 4 + 1]
			a:drag({ from, from + by }, 0.05)
			world:advance(3)
		end
		t.ok(words(b, "Cue"):find("Waiting for"), "finished, waiting: " .. words(b, "Cue"))
		b:shot(tag .. "-match-waiting")
		a:shot(tag .. "-match-2048-ahead")
		tap(world, a, "Leave", 0.6)
		t.ok(seen(a, "keeps the win"), "told leaving is safe")
		a:shot(tag .. "-leave-won")
	end

	local function alone(viewport, tag, theme)
		local world, _, a = boot(viewport)
		setTheme(world, a, theme)
		open(world, a, "Game2048")
		tap(world, a, "Off", 0.5)
		a:shot(tag .. "-game-sheet-2048")
		tap(world, a, "Practice", 1)
		world:advance(3)
		clearHowTo(world, a)
		world:advance(125)
		t.eq(words(a, "Clock"), "")
		t.eq(words(a, "Cue"), "")
		t.ok(not over(a), "past two minutes and still going")
		a:shot(tag .. "-practice-2048")
		tap(world, a, "Leave", 0.6)
		tap(world, a, "Confirm", 1)

		-- practice: a different game, no warning however long
		open(world, a, "StackUp")
		tap(world, a, "Off", 0.5)
		tap(world, a, "Practice", 1)
		world:advance(3)
		clearHowTo(world, a)
		world:advance(200)
		t.eq(words(a, "Cue"), "")
		t.ok(not over(a), "practice does not time out")
		t.ok(seen(a, "No time limit"))
		a:shot(tag .. "-practice")
		tap(world, a, "Leave", 0.6)
		tap(world, a, "Confirm", 1)
	end

	local function lobby(viewport, tag, theme)
		local world = t.World.new()
		world:setFriends(1, 2)
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		local b = server:join({ UserId = 2, Name = "Alexandra", viewport = viewport })
		world:advance(3)
		setTheme(world, a, theme)
		setTheme(world, b, theme)
		local function call(c, op, payload)
			local remotes = c.game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
			return c:run(function()
				return remotes.Call:InvokeServer(op, payload)
			end)
		end
		tap(world, a, "Social", 1)
		tap(world, a, "Play", 0.5)
		local reply = call(a, "LobbyCreate", {})
		t.ok(reply.ok, reply.err)
		world:advance(1)
		call(b, "RoomJoin", { code = reply.data.code })
		world:advance(2)
		call(a, "LobbySet", { picks = { "Game2048", "TicTacToe" }, untimed = true })
		world:advance(2)
		for name, c in { host = a, guest = b } do
			local control = c:find({ Name = "TimeLimit" })
			t.ok(control, "shown to the " .. name)
			c:reveal(control)
			world:advance(0.2)
			c:shot(`{tag}-lobby-{name}-mix`)
		end
		call(a, "LobbySet", { play = "one", gameId = "Sudoku" })
		world:advance(2)
		for name, c in { host = a, guest = b } do
			local control = c:find({ Name = "TimeLimit" })
			t.ok(control, "shown to the " .. name)
			c:reveal(control)
			world:advance(0.2)
			c:shot(`{tag}-lobby-{name}-one`)
		end
	end

	for _, case in
		{
			{ SMALL, "small-light", "Light" },
			{ PHONE, "phone-dark", "Dark" },
			{ WIDE, "wide-light", "Light" },
		}
	do
		t.test(`a friend, {case[2]}`, function()
			walk(table.unpack(case))
		end)
		t.test(`alone, {case[2]}`, function()
			alone(table.unpack(case))
		end)
		t.test(`lobby, {case[2]}`, function()
			lobby(table.unpack(case))
		end)
	end
end
