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

	-- How to Play opens by itself the first time a game is played.
	local function clearHowTo(world, c)
		if c:find({ Name = "HowTo" }) then
			c:key(Enum.KeyCode.Escape)
			world:advance(0.5)
		end
	end

	local function tap(world, c, name, settle)
		clearHowTo(world, c)
		local found = c:find({ Name = name, ClassName = "TextButton" })
			or c:find({ Text = name, ClassName = "TextButton" })
		if name == "Back" then
			local all = c:findAll({ Name = name, ClassName = "TextButton" })
			found = all[#all] -- the screen on top
		end
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.6)
	end

	-- Opens a game's page from All Games: home rows only show a few at a time.
	local function show(world, c, id)
		if c:find({ Name = "SeeAll" }) then
			tap(world, c, "SeeAll", 0.8)
		end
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
	local SOLO = { WordGuess = true, WordHunt = true, MathBattle = true, Flags = true }
	for _, size in SIZES do
		t.test("games against the CPU " .. size[1], function()
			local world, _, a = boot(size[2])
			for _, id in IDS do
				show(world, a, id)
				tap(world, a, if SOLO[id] then "Practice" else "Medium", 1)
				world:advance(8)
				a:shot(size[1] .. "-game-" .. id)
				tap(world, a, "Leave")
				local confirm = a:find({ Name = "Confirm", ClassName = "TextButton" })
				tap(world, a, if confirm then "Confirm" else "ResultLeave", 1)
				t.ok(a:findText("Quick Match"), "home after " .. id)
			end
		end)
	end

	t.test("running out of time twice forfeits a CPU match", function()
		local world, _, a = boot(PHONE)
		tap(world, a, "TicTacToe")
		tap(world, a, "Easy", 1)
		clearHowTo(world, a)
		world:advance(60)
		t.ok(a:findText("You ran out of time"), a:tree())
		a:shot("phone-timeout")
		a:key(Enum.KeyCode.Escape)
		world:advance(1)
		t.ok(a:find({ Name = "SeeResult" }), "the result can be brought back")
		a:shot("phone-result-put-away")
		tap(world, a, "SeeResult", 1)
		t.ok(a:findText("CPU won"))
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
		t.ok(a:findText("You won!"), a:tree())
		a:shot("phone-result-dropped")
		tap(world, a, "ResultLeave", 1.5)
		t.ok(a:findText("Quick Match"))
	end)

	t.test("a code from another server moves you over", function()
		local world = t.World.new()
		local one, two = world:startServer(), world:startServer()
		local a = one:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		local b = two:join({ UserId = 2, Name = "Sam", viewport = PHONE })
		world:advance(3)
		tap(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		local code = a:find({ Name = "RoomCode" }).Text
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
		local code = a:find({ Name = "RoomCode" }).Text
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
		t.ok(a:findText("Quick Match"), a:tree())
	end)

	-- Stand-ins whose ending the test chooses: "Value" is the number earned (0 = none),
	-- "Winner" who took it. Set as attributes on whichever side runs the rules.
	local STUB_RULES = [[
local storage = game:GetService("ReplicatedStorage")
local Rules = { duration = 6 }
function Rules.new(_seed, _first, options)
	return {
		done = false,
		solo = options and options.solo,
		value = storage:GetAttribute("Value") or 0,
		winner = storage:GetAttribute("Winner") or 1,
	}
end
function Rules.turn() return 0 end
function Rules.validate() return false end
function Rules.apply() return {} end
function Rules.finish(state) state.done = true return {} end
function Rules.result(state)
	if state.done then return { winner = state.winner, reason = "points" } end
	return nil
end
function Rules.best(state) if state.value > 0 then return state.value end return nil end
function Rules.view(state) return { solo = state.solo } end
return Rules
]]
	local STUB_CPU = [[return { next = function() return 1, nil end }]]
	local STUB_VIEW = [[
return { mount = function()
	return { update = function() end, setTurn = function() end, destroy = function() end }
end }
]]

	local function stubbed()
		local world = t.World.new()
		local files = {}
		for rel, file in world.files do
			files[rel] = file
		end
		local function put(rel, source)
			files[rel] = { path = rel, source = source }
		end
		for _, id in { "MathBattle", "WordGuess", "DotsAndBoxes" } do
			put(`shared/Games/{id}/Rules.luau`, STUB_RULES)
			put(`shared/Games/{id}/Cpu.luau`, STUB_CPU)
			put(`client/Games/{id}View.luau`, STUB_VIEW)
		end
		-- The second way of playing Cup Pong, whether or not its own files are here yet.
		for from, to in
			{
				["shared/Games/TicTacToe/Rules.luau"] = "shared/Games/CupPongAim/Rules.luau",
				["shared/Games/TicTacToe/Cpu.luau"] = "shared/Games/CupPongAim/Cpu.luau",
				["client/Games/TicTacToeView.luau"] = "client/Games/CupPongAimView.luau",
			}
		do
			-- TicTacToe's Cpu reads its own Rules by path, so give it the same neighbour.
			put(to, files[from].source)
		end
		world.files = files
		local server = world:startServer()
		return world, server
	end

	local function join(world, server, id, name, viewport)
		local c = server:join({ UserId = id, Name = name, viewport = viewport or PHONE })
		world:advance(3)
		return c
	end

	local function set(c, name, value)
		c:run(function()
			game:GetService("ReplicatedStorage"):SetAttribute(name, value)
		end)
	end

	local function text(c, name)
		local found = c:find({ Name = name })
		return found and found.Text
	end

	-- Plays the stand-in to its end and waits for the sheet.
	local function finish(world, c)
		world:advance(1)
		clearHowTo(world, c)
		world:advance(11)
		t.ok(c:find({ Name = "Title" }), "no result sheet\n" .. c:tree())
	end

	local function sheetButtons(c)
		local names = {}
		for _, name in { "PlayAgain", "Rematch", "ChangeOpponent", "ResultLeave", "ChangeGame" } do
			local found = c:find({ Name = name, ClassName = "TextButton" })
			if found then
				table.insert(names, name .. ":" .. found.Text)
			end
		end
		return names
	end

	-- "Best today X · All time Y", read from the result's two boxes.
	local function bests(c)
		local function value(name)
			local box = c:find({ Name = name })
			return box and box:FindFirstChild("Value").Text
		end
		return value("BestToday"), value("BestAll")
	end

	local function checkBests(c, today, all)
		local shownToday, shownAll = bests(c)
		t.eq(shownToday, today)
		t.eq(shownAll, all)
	end

	t.test("practice: no opponent, the number as the title, bests across days", function()
		local world, server = stubbed()
		local shift, real = 0, world.epoch
		world.epoch = function(self)
			return real(self) + shift
		end
		local a = join(world, server, 1, "Robin")
		local function go(value, again)
			set(a, "Value", value)
			if again then
				tap(world, a, "PlayAgain", 1)
			else
				show(world, a, "MathBattle")
				t.ok(not a:find({ Name = "Easy" }), "no CPU for a game you can practise")
				tap(world, a, "Practice", 1)
			end
		end

		go(1240)
		world:advance(3)
		t.ok(not a:find({ Name = "Opponent" }), "no opponent bar")
		t.ok(not a:findText("Your turn"))
		t.eq(text(a, "ToBeat"), "No best yet")
		a:shot("phone-practice")
		finish(world, a)
		t.eq(text(a, "Title"), "1,240 points")
		t.ok(not a:findText("You won!"))
		t.ok(not a:find({ Name = "Fresh" }), "nothing was beaten the first time")
		t.ok(not a:find({ Name = "Confetti" }))
		checkBests(a, "1,240", "1,240")
		t.eq(sheetButtons(a), {
			"PlayAgain:Play Again",
			"ChangeOpponent:Change Opponent",
			"ResultLeave:Main Menu",
		})

		world:advance(5)
		go(1500, true)
		t.eq(text(a, "ToBeat"), "Best today 1,240 · All time 1,240")
		finish(world, a)
		t.eq(text(a, "Fresh"), "New best!")
		checkBests(a, "1,500", "1,500")
		a:shot("phone-practice-new-best")

		shift = 86400
		go(1300, true)
		t.eq(text(a, "ToBeat"), "Best all time 1,500", "yesterday is not today")
		finish(world, a)
		t.ok(not a:find({ Name = "Fresh" }))
		checkBests(a, "1,300", "1,500")
		a:shot("phone-practice-no-best")

		world:advance(5)
		go(1400, true)
		finish(world, a)
		t.eq(text(a, "Fresh"), "Best today!")

		tap(world, a, "ResultLeave", 1)
		tap(world, a, "Profile", 2)
		t.ok(a:find({ Name = "PracticeHead" }), a:tree())
		t.ok(a:findText("Best today 1,400 · All time 1,500"), a:tree())
		a:shot("phone-profile-practice")
	end)

	t.test("practice with nothing earned says so and never shows a zero", function()
		local world, server = stubbed()
		local a = join(world, server, 1, "Robin")
		set(a, "Value", 0)
		show(world, a, "WordGuess")
		tap(world, a, "Practice", 1)
		finish(world, a)
		t.eq(text(a, "Title"), "Not solved")
		t.ok(not a:find({ Name = "Bests" }), a:tree())
		tap(world, a, "ChangeOpponent", 1)
		tap(world, a, "Practice", 1)
		t.ok(a:find({ Name = "ToBeat" }), "practising again\n" .. a:tree())
		finish(world, a)
		tap(world, a, "ChangeOpponent", 1)
		tap(world, a, "Play a friend", 2)
		t.ok(a:findText("Room code"), a:tree())
		tap(world, a, "RoomAction", 1)
		t.ok(a:find({ Name = "ToBeat" }), "a solo warm-up is practice\n" .. a:tree())
	end)

	t.test("CPU sheet: win, draw, loss and the streak", function()
		local world, server = stubbed()
		local a = join(world, server, 1, "Robin")
		set(a, "Winner", 1)
		show(world, a, "DotsAndBoxes")
		tap(world, a, "Easy", 1)
		finish(world, a)
		t.eq(text(a, "Title"), "You won!")
		t.ok(a:findText("Win streak 1"), a:tree())
		t.ok(not a:find({ Name = "Fresh" }))

		local function again(winner)
			world:advance(5)
			set(a, "Winner", winner)
			tap(world, a, "PlayAgain", 1)
			finish(world, a)
		end
		again(1)
		t.eq(text(a, "Fresh"), "New best!")
		a:shot("phone-result-streak")
		again(0)
		t.eq(text(a, "Title"), "Draw")
		t.ok(a:findText("Win streak 2"), "a draw keeps the streak\n" .. a:tree())
		t.ok(not a:find({ Name = "Fresh" }))
		again(2)
		t.eq(text(a, "Title"), "CPU won")
		t.ok(not a:findText("Win streak"), "no zero streak")
		checkBests(a, "2", "2")

		-- Change opponent: dismissing keeps the board, picking starts that instead.
		tap(world, a, "ChangeOpponent", 1)
		t.ok(a:findText("Change Opponent"))
		a:shot("phone-change-opponent")
		a:key(Enum.KeyCode.Escape)
		world:advance(1)
		t.ok(a:find({ Name = "SeeResult" }), "still on the board")
		tap(world, a, "SeeResult", 1)
		tap(world, a, "ChangeOpponent", 1)
		tap(world, a, "Hard", 1)
		t.ok(a:findText("Hard") and not a:find({ Name = "Title" }), a:tree())
		finish(world, a)
		tap(world, a, "ChangeOpponent", 1)
		tap(world, a, "FindOpponent", 1)
		t.ok(a:findText("Looking for someone"), a:tree())
	end)

	t.test("online: change opponent leaves the room only once something is picked", function()
		local world, server = stubbed()
		world:setFriends(1, 2)
		local a = join(world, server, 1, "Robin")
		local b = join(world, server, 2, "Sam")
		set(server, "Value", 7)
		tap(world, a, "Social", 1)
		tap(world, a, "Play", 0.5)
		show(world, a, "DotsAndBoxes")
		tap(world, a, "Play a friend", 2)
		tap(world, a, "Invite", 1)
		tap(world, b, "Accept", 14)
		t.eq(sheetButtons(a), {
			"Rematch:Play Again",
			"ChangeOpponent:Change Opponent",
			"ResultLeave:Main Menu",
			"ChangeGame:Change Game",
		})
		t.ok(a:findText("Win streak 1"), a:tree())
		tap(world, b, "Rematch", 1)
		t.eq(a:find({ Name = "Rematch" }).Text, "Accept")
		a:shot("phone-result-online-asked")
		tap(world, a, "ChangeOpponent", 1)
		t.ok(not b:findText("has left"), "nothing picked yet")
		tap(world, a, "Medium", 2)
		t.ok(b:findText("has left"), b:tree())
		t.ok(a:findText("Medium"), a:tree())
		tap(world, a, "Leave")
		tap(world, a, "Confirm", 1)
		t.ok(a:findText("Quick Match"), "the Play tab\n" .. a:tree())
		tap(world, b, "ResultLeave", 1)
		t.ok(b:findText("Quick Match"), b:tree())
	end)

	t.test("Main menu from a match started on another tab lands on Play", function()
		local world, server = stubbed()
		world:setFriends(1, 2)
		local a = join(world, server, 1, "Robin")
		local b = join(world, server, 2, "Sam")
		tap(world, a, "Social", 1)
		tap(world, a, "Invite", 1)
		tap(world, a, "DotsAndBoxes", 2)
		tap(world, b, "Accept", 14)
		tap(world, a, "ResultLeave", 1.5)
		t.ok(a:findText("Quick Match"), a:tree())
	end)

	t.test("a variant: picked in the game's sheet, used for CPU, friend and quick match", function()
		for _, size in { PHONE, Vector2.new(360, 640) } do
			local world, server = stubbed()
			local a = join(world, server, 1, "Robin", size)
			t.ok(not a:find({ Name = "CupPongAim" }), "not a card of its own")
			show(world, a, "CupPong")
			local function picked()
				return a:find({ Name = "Aim", ClassName = "TextButton" }).BackgroundTransparency == 0
			end
			t.ok(not picked(), a:tree())
			tap(world, a, "Aim", 1)
			t.ok(picked())
			a:shot(`{size.X}-variant-sheet`)
			tap(world, a, "Easy", 1)
			t.ok(a:findText("First to three") or a:find({ Name = "Cell1" }), "the Aim stand-in\n" .. a:tree())
			tap(world, a, "Leave")
			tap(world, a, "Confirm", 1)

			show(world, a, "CupPong")
			t.ok(picked(), "remembered")
			tap(world, a, "Play a friend", 2)
			t.ok(a:findText("Cup Pong: Aim"), a:tree())
			tap(world, a, "Back", 1)

			show(world, a, "CupPong")
			tap(world, a, "FindOpponent", 1)
			t.ok(a:findText("Cup Pong: Aim"), a:tree())
			tap(world, a, "Cancel", 1)

			-- The base tile of quick match queues for every way of playing.
			local b = join(world, server, 2, "Sam", size)
			tap(world, a, "Back", 1) -- from All Games
			tap(world, a, "QuickMatch", 1)
			t.ok(not a:find({ Name = "CupPongAim" }))
			a:shot(`{size.X}-quick-picker`)
			tap(world, a, "Find a match", 1)
			show(world, b, "CupPong")
			tap(world, b, "Aim", 0.5)
			tap(world, b, "FindOpponent", 6)
			t.ok(a:findText("Sam"), a:tree())
		end
	end)

	t.test("the pick sheet asks which way to play", function()
		local world, server = stubbed()
		local a = join(world, server, 1, "Robin", Vector2.new(360, 640))
		show(world, a, "TicTacToe")
		tap(world, a, "Play a friend", 2)
		tap(world, a, "Change", 1)
		a:shot("360-pick")
		local card = a:find({ Name = "Pick" }):FindFirstChild("CupPong", true)
		a:reveal(card)
		a:tap(card)
		world:advance(1)
		tap(world, a, "Aim", 1.5)
		t.ok(a:findText("Cup Pong: Aim"), a:tree())
	end)
end
