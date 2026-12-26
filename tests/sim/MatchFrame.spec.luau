--!nocheck
-- The frame round a match: the board in the middle of the space between the two
-- bars on every screen, How to Play once, rounds, the leave popup and the result.
local SIZES = {
	{ "phone", Vector2.new(390, 844) },
	{ "small", Vector2.new(320, 568) },
	{ "tablet", Vector2.new(768, 1024) },
	{ "pc", Vector2.new(1440, 810) },
}

return function(t)
	local function boot(viewport, theme)
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		world:advance(3)
		local scripts = c.ctx.playerScripts.Client
		local s = { world = world, c = c }
		s.Store = c:require(scripts.Core.Store)
		s.Games = c:require(scripts.Core.Games)
		s.Session = c:require(scripts.Core.Session)
		s.Match = c:require(scripts.Screens.Match)
		s.Theme = c:require(scripts.Ui.Theme)
		c:run(function()
			s.Theme.set(theme or "dark")
		end)

		function s.seen(ids)
			c:run(function()
				local settings = table.clone(s.Store.get("settings"))
				settings.howToSeen = {}
				for _, id in ids do
					settings.howToSeen[id] = true
				end
				s.Store.set("settings", settings)
			end)
		end

		-- `options.online` pretends the CPU is a person, for the quick messages button.
		function s.open(gameId, options)
			options = options or {}
			local app = { overlay = c.gui, versus = {} }
			function app.warmupKind()
				return nil
			end
			function app.roomCode()
				return nil
			end
			for _, name in { "mainMenu", "closeMatch", "react", "rematch", "changeGame", "changeOpponent" } do
				app[name] = function()
					s.asked = name
				end
			end
			c:run(function()
				local session = if s.Games.solo(gameId)
					then s.Session.solo(gameId)
					else s.Session.cpu(gameId, "medium", options.rounds)
				if options.online then
					session.online = true
					session.players[2].name = "Sam"
					session.players[2].cpu = nil
					session.players[2].level = 14
					session.players[2].flairs = { "fan:Chess", "gold", "founder" }
				end
				s.match = s.Match.open(app, session, nil)
			end)
			world:advance(options.settle or 4.5)
		end

		function s.close()
			c:run(function()
				s.match.close()
			end)
			world:advance(1)
		end

		function s.find(name)
			return c:find({ Name = name })
		end
		return s
	end

	local function middle(object)
		return object.AbsolutePosition + object.AbsoluteSize / 2
	end

	for _, size in SIZES do
		t.test("the board is in the middle " .. size[1], function()
			local s = boot(size[2], if size[1] == "tablet" or size[1] == "pc" then "light" else "dark")
			local ids = {}
			s.c:run(function()
				for _, info in s.Games.available() do
					table.insert(ids, info.id)
				end
			end)
			s.seen(ids)
			t.ok(#ids > 15, "games missing")
			local wrong = {}
			for _, id in ids do
				s.open(id)
				s.c:shot(`frame-{size[1]}-{id}`)
				local top = s.find("Opponent") or s.find("TopBar")
				local mine = s.find("You")
				local area = s.find("GameArea")
				local holder = area:FindFirstChild("View")
				local between = (top.AbsolutePosition.Y + top.AbsoluteSize.Y + mine.AbsolutePosition.Y) / 2
				t.near(middle(area).Y, between, 1, id .. " area")

				-- A keyboard stays close under its rows, and the two are centred together
				-- (so does the letter wheel under a crossword).
				local board = if id == "WordGuess"
						or id == "Backwords"
						or id == "WordCross"
					then nil
					else holder:FindFirstChild("Board", true)
				local low, high
				if board then
					low, high = board.AbsolutePosition, board.AbsolutePosition + board.AbsoluteSize
				else
					low, high = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
					for _, object in holder:GetDescendants() do
						local shown = object:IsA("GuiObject") and object.AbsoluteSize.X > 0
						local parent = object
						-- What is on its side is measured as it lies, with nothing inside it.
						local turned = object:IsA("GuiObject") and math.abs(object.Rotation) % 180 == 90
						while shown and parent ~= holder do
							shown = not parent:IsA("GuiObject") or parent.Visible
							parent = parent.Parent
							shown = shown
								and (
									parent == holder
									or not parent:IsA("GuiObject")
									or math.abs(parent.Rotation) % 180 ~= 90
								)
						end
						if
							shown
							and (
								object.BackgroundTransparency < 0.98
								or (
									(object:IsA("TextLabel") or object:IsA("TextButton"))
									and object.Text ~= ""
								)
							)
						then
							local at, wide = object.AbsolutePosition, object.AbsoluteSize
							if turned then
								at += Vector2.new(wide.X - wide.Y, wide.Y - wide.X) / 2
								wide = Vector2.new(wide.Y, wide.X)
							end
							low = low:Min(at)
							high = high:Max(at + wide)
						end
					end
					low = low:Max(area.AbsolutePosition)
					high = high:Min(area.AbsolutePosition + area.AbsoluteSize)
				end
				local off = (low + high) / 2 - Vector2.new(size[2].X / 2, between)
				local taken = high - low
				print(
					string.format(
						"%s %s: off %.0f,%.0f board %.0fx%.0f in %.0fx%.0f",
						size[1],
						id,
						off.X,
						off.Y,
						taken.X,
						taken.Y,
						area.AbsoluteSize.X,
						area.AbsoluteSize.Y
					)
				)
				-- Sea Battle lays out its own header and fleet strip, a few pixels off.
				local slack = if id == "SeaBattle" then 6 else 2
				if math.abs(off.X) > slack or math.abs(off.Y) > slack then
					table.insert(wrong, `{id} {off}`)
				end
				local cue = s.find("Cue")
				local status = cue and cue.Parent
				if
					status
					and status.Name == "Status"
					and status.Visible
					and status.AbsolutePosition.X + status.AbsoluteSize.X > low.X + 1
				then
					if status.AbsolutePosition.Y + status.AbsoluteSize.Y > low.Y + 1 then
						table.insert(wrong, `{id}: status over the board {status.AbsolutePosition} {low}`)
					end
				end
				s.close()
			end
			t.eq(wrong, {}, size[1])
		end)
	end

	local function tap(s, name, settle)
		local found = s.c:find({ Name = name, ClassName = "TextButton" })
		t.ok(found, "no button " .. name .. "\n" .. s.c:tree())
		s.c:reveal(found)
		s.c:tap(found)
		s.world:advance(settle or 0.6)
	end

	t.test("How to Play opens by itself once, before the start, and from ?", function()
		for _, size in { SIZES[1], SIZES[4] } do
			local s = boot(size[2])
			s.open("FourInARow", { settle = 8 })
			t.ok(s.c:findText("How to Play"), "opens the first time\n" .. s.c:tree())
			t.ok(s.c:findText("Tap a column"))
			local clock = s.find("Clock")
			t.ok(not clock or clock.Text == "", "no turn runs while it is read")
			s.c:shot(`frame-{size[1]}-howto`)
			tap(s, "GotIt", 1)
			t.ok(not s.c:findText("How to Play"))
			t.ok(s.find("Countdown"), "the countdown starts after")
			s.world:advance(3)
			t.ok(s.find("Clock").Text ~= "", "then the match runs\n" .. s.c:tree())
			s.close()

			s.open("FourInARow")
			t.ok(not s.c:findText("How to Play"), "only the first time")
			tap(s, "Help")
			t.ok(s.c:findText("How to Play"))
			tap(s, "Close")
			t.ok(not s.c:findText("How to Play"))
			local seen
			s.c:run(function()
				seen = s.Store.get("settings").howToSeen.FourInARow
			end)
			t.eq(seen, true)
		end
	end)

	t.test("leave popup, quick messages and the result of a lost match", function()
		for _, size in { SIZES[1], SIZES[2], SIZES[4] } do
			local s = boot(size[2], if size[1] == "pc" then "light" else "dark")
			s.seen({ "FourInARow" })
			s.open("FourInARow", { online = true })
			local bar, react = s.find("You"), s.find("React")
			t.ok(react and react.AbsolutePosition.X >= bar.AbsolutePosition.X + bar.AbsoluteSize.X)
			t.ok(react.AbsoluteSize.X >= 44)
			s.c:shot(`frame-{size[1]}-online`)
			tap(s, "Leave")
			t.ok(s.c:findText("Leave the match?"))
			t.ok(s.c:findText("It counts as a loss, and Sam wins."), s.c:tree())
			s.c:shot(`frame-{size[1]}-leave`)
			tap(s, "Stay")
			t.ok(not s.c:findText("Leave the match?"))
			t.eq(s.asked, nil)
			tap(s, "Leave")
			tap(s, "Confirm")
			t.eq(s.asked, "mainMenu")
		end
	end)

	t.test("rounds: dots, a card between rounds, and the result", function()
		for _, size in { SIZES[1], SIZES[4] } do
			local s = boot(size[2])
			s.seen({ "FourInARow" })
			s.open("FourInARow", { rounds = 3 })
			t.ok(s.find("You"):FindFirstChild("Dot2", true), "two rounds to win")
			t.ok(not s.find("You"):FindFirstChild("Dot3", true))
			local seen, result = {}, nil
			for _ = 1, 900 do
				-- My turns run out, so the CPU wins, round after round or by forfeit.
				s.world:advance(0.25)
				local card = s.find("RoundTitle")
				if card and not seen[card.Text] then
					seen[card.Text] = true
					s.world:advance(0.25)
					s.c:shot(`frame-{size[1]}-round-{(card.Text:sub(1, 5):gsub(" ", "-"))}`)
				end
				local column = s.c:find({ Name = "Column1", ClassName = "TextButton" })
				local cue = s.find("Cue")
				if column and cue and cue.Text == "Your turn" and not s.find("RoundCard") then
					for i = 1, 7 do
						local ok = pcall(function()
							s.c:tap(s.c:find({ Name = "Column" .. i, ClassName = "TextButton" }))
						end)
						s.world:advance(0.1)
						if ok and cue.Text ~= "Your turn" then
							break
						end
					end
				end
				result = s.find("Title")
				if result then
					break
				end
			end
			t.ok(result, "no result\n" .. s.c:tree())
			t.ok(seen["CPU won the round"], "a card for a lost round")
			t.ok(seen["Round 2"], "a card for the next round")
			t.eq(result.Text, "CPU won")
			s.world:advance(2)
			t.ok(s.c:findText("Four in a Row against CPU"))
			for _, name in { "PlayAgain", "ChangeOpponent", "ResultLeave" } do
				t.ok(s.find(name), name)
			end
			s.c:shot(`frame-{size[1]}-result`)
			t.eq(s.find("Cue").Text, "CPU wins!")
			tap(s, "ChangeOpponent", 1.5)
			t.eq(s.asked, "changeOpponent")
		end
	end)

	t.test("colour-blind symbols only when switched on", function()
		for _, on in { false, true } do
			local s = boot(SIZES[1][2])
			s.seen({ "Filler" })
			s.c:run(function()
				local settings = table.clone(s.Store.get("settings"))
				settings.colourBlind = on
				s.Store.set("settings", settings)
			end)
			s.open("Filler")
			local button = s.c:find({ Name = "Colour1", ClassName = "TextButton" })
			local marks = 0
			for _, child in button:GetDescendants() do
				if child:IsA("GuiObject") and child:GetAttribute("Shape") then
					marks += #child:GetChildren()
				end
			end
			t.eq(marks > 1, on, "shapes on the buttons")
			s.c:shot(`frame-filler-symbols-{on}`)
		end
	end)
end
