--!nocheck
-- Every game inside the match frame, plus clocks, drops and a server that is not there.
return function(t)
	local PHONE = Vector2.new(390, 844)

	local function boot(viewport)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		world:advance(3)
		return world, server, client
	end

	local function tap(world, c, name, settle)
		local found = c:find({ Name = name, ClassName = "TextButton" })
			or c:find({ Text = name, ClassName = "TextButton" })
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:tap(found)
		world:advance(settle or 0.6)
	end

	local function show(world, c, id)
		-- The card may be below the fold.
		local card = c:find({ Name = id, ClassName = "TextButton" })
		if not card then
			for _, s in c:findAll({ ClassName = "ScrollingFrame" }) do
				s.CanvasPosition = Vector2.new(0, 2000)
			end
			world:advance(0.2)
			card = c:find({ Name = id, ClassName = "TextButton" })
		end
		local scroll = card.Parent
		while scroll.ClassName ~= "ScrollingFrame" do
			scroll = scroll.Parent
		end
		local offset = card.AbsolutePosition.Y - scroll.AbsolutePosition.Y
		scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.CanvasPosition.Y + offset - 120))
		world:advance(0.2)
		tap(world, c, id, 0.8)
	end

	local IDS = {
		"FourInARow",
		"TicTacToe",
		"DotsAndBoxes",
		"WordGuess",
		"WordHunt",
		"MathBattle",
		"Flags",
		"CupPong",
	}
	local SIZES = {
		{ "phone", PHONE },
		{ "wide", Vector2.new(1280, 800) },
		{ "small", Vector2.new(360, 640) },
	}
	for _, size in SIZES do
		t.test("games against the CPU " .. size[1], function()
			local world, _, a = boot(size[2])
			for _, id in IDS do
				show(world, a, id)
				tap(world, a, "Medium", 1)
				world:advance(8)
				a:shot(size[1] .. "-game-" .. id)
				tap(world, a, "Leave")
				local confirm = a:find({ Name = "Confirm", ClassName = "TextButton" })
				tap(world, a, if confirm then "Confirm" else "ResultLeave", 1)
				t.ok(a:findText("Quick match"), "home after " .. id)
			end
		end)
	end

	t.test("running out of time twice forfeits a CPU match", function()
		local world, _, a = boot(PHONE)
		tap(world, a, "TicTacToe")
		tap(world, a, "Easy", 1)
		world:advance(60)
		t.ok(a:findText("You ran out of time"), a:tree())
		a:shot("phone-timeout")
		a:key(Enum.KeyCode.Escape)
		world:advance(1)
		t.ok(a:find({ Name = "SeeResult" }), "the result can be brought back")
		a:shot("phone-result-put-away")
		tap(world, a, "SeeResult", 1)
		t.ok(a:findText("You lose"))
	end)

	t.test("a declined invite, then a dropped opponent", function()
		local world = t.World.new()
		world:setFriends(1, 2)
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		local b = server:join({ UserId = 2, Name = "Sam", viewport = PHONE })
		world:advance(3)
		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		tap(world, a, "Invite", 1)
		tap(world, b, "Decline", 1)
		t.ok(a:findText("Declined"), a:tree())
		a:shot("phone-declined")
		world:advance(10) -- the server's cooldown between invites
		tap(world, a, "Invite", 1) -- "Again"
		tap(world, b, "Accept", 6)
		b:leave()
		world:advance(3)
		t.ok(a:findText("dropped"), a:tree())
		a:shot("phone-away")
		world:advance(32)
		t.ok(a:findText("You win"), a:tree())
		a:shot("phone-result-dropped")
		tap(world, a, "ResultLeave", 1.5)
		t.ok(a:findText("Quick match"))
	end)

	t.test("a code from another server moves you over", function()
		local world = t.World.new()
		local one, two = world:startServer(), world:startServer()
		local a = one:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		local b = two:join({ UserId = 2, Name = "Sam", viewport = PHONE })
		world:advance(3)
		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		local code = ""
		for i = 1, 5 do
			code ..= a:find({ Name = "Code" .. i }).Text
		end
		tap(world, b, "JoinCode", 1)
		b:type(b:find({ Name = "CodeInput" }), code)
		world:advance(0.3)
		t.ok(b:findText("Moving you over"), b:tree())
		b:shot("phone-moving")
		world:advance(12)
		t.ok(b:findText("Robin") and a:findText("Sam"), b:tree())
	end)

	t.test("a friend's link lands you in the match, even when loading is slow", function()
		local world = t.World.new({ dsLatency = 2 })
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		world:advance(8)
		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		local code = ""
		for i = 1, 5 do
			code ..= a:find({ Name = "Code" .. i }).Text
		end
		local link = `\{"code":"{code}"}`
		local b = server:join({ UserId = 2, Name = "Sam", viewport = PHONE, launchData = link })
		world:advance(12)
		t.ok(a:findText("Sam"), a:tree())
		t.ok(b:find({ Name = "Leave", ClassName = "TextButton" }), "Sam sees the match\n" .. b:tree())
		t.ok(b:findText("Robin"), "Sam sees Robin\n" .. b:tree())
	end)

	t.test("no server answers, then it does", function()
		local world = t.World.new()
		local server = world:startServer()
		local remotes, parent
		server:run(function()
			remotes = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
			parent = remotes.Parent
			remotes.Parent = nil
		end)
		local a = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		world:advance(25)
		t.ok(a:findText("Try again"), a:tree())
		a:shot("phone-boot-failed")
		server:run(function()
			remotes.Parent = parent
		end)
		world:advance(1)
		tap(world, a, "Try again", 3)
		t.ok(a:findText("Quick match"), a:tree())
	end)
end
