--!nocheck
-- Backwords in the real match screen on every size: a miss, a non-word, a hint and
-- all four rows in practice; then against the CPU.
local SIZES = {
	{ "small", Vector2.new(320, 568), "light" },
	{ "phone", Vector2.new(390, 844), "dark" },
	{ "pc", Vector2.new(1280, 800), "light" },
	{ "smalldark", Vector2.new(320, 568), "dark" },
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
		s.Session = c:require(scripts.Core.Session)
		s.Match = c:require(scripts.Screens.Match)
		local Theme = c:require(scripts.Ui.Theme)
		c:run(function()
			Theme.set(theme)
			local settings = table.clone(s.Store.get("settings"))
			settings.howToSeen = { Backwords = true }
			s.Store.set("settings", settings)
		end)
		function s.open(make)
			local app = { overlay = c.gui, versus = {} }
			function app.warmupKind()
				return nil
			end
			function app.roomCode()
				return nil
			end
			for _, name in { "mainMenu", "closeMatch", "react", "rematch", "changeGame", "changeOpponent" } do
				app[name] = function() end
			end
			c:run(function()
				s.session = make()
				s.match = s.Match.open(app, s.session, nil)
			end)
			world:advance(4.5)
		end
		function s.find(name)
			return c:find({ Name = name })
		end
		function s.tap(name)
			c:tap(s.find(name))
			world:advance(0.15)
		end
		function s.word(word)
			for letter in string.gmatch(string.upper(word), ".") do
				s.tap("Key" .. letter)
			end
			s.tap("KeyEnter")
			world:advance(0.4)
		end
		return s
	end

	local function shared(s, path)
		local at = s.c.ctx.globals.game:GetService("ReplicatedStorage").Shared
		for name in string.gmatch(path, "[^%.]+") do
			at = at[name]
		end
		return s.c:require(at)
	end

	-- A word with (or without) the colours of row `r`, worked out from the screen.
	local function wordFor(s, r, fits)
		local Rules = shared(s, "Games.Backwords.Rules")
		local Answers = shared(s, "Games.WordGuess.Answers")
		local state = s.session.state
		local target, pattern = "", state and state.patterns[r]
		for c = 1, 5 do
			target ..= string.lower(s.find("Answer" .. c).Letter.Text)
		end
		for _, word in Answers do
			if (Rules.score(target, word) == pattern) == fits then
				return word
			end
		end
		error("no word")
	end

	-- Whole, on the screen, and nothing over anything else.
	local function laidOut(s, viewport, solo)
		local view = s.find("Backwords")
		local objects = {
			s.find("Answer1"),
			s.find("Answer5"),
			s.find("Mine"),
			s.find(if solo then "Hint" else "Theirs"),
			s.find("Note"),
			s.find("Keyboard"),
		}
		for r = 1, 4 do
			table.insert(objects, s.find("Row" .. r))
		end
		for i, a in objects do
			local low, high = a.AbsolutePosition, a.AbsolutePosition + a.AbsoluteSize
			t.ok(low.X >= -0.5 and high.X <= viewport.X + 0.5, a.Name .. " off screen")
			t.ok(
				low.Y >= view.AbsolutePosition.Y - 1
					and high.Y <= view.AbsolutePosition.Y + view.AbsoluteSize.Y + 1,
				a.Name .. " outside the game area"
			)
			for j = i + 1, #objects do
				local b = objects[j]
				local from, to = b.AbsolutePosition, b.AbsolutePosition + b.AbsoluteSize
				t.ok(
					high.X <= from.X + 0.5
						or to.X <= low.X + 0.5
						or high.Y <= from.Y + 0.5
						or to.Y <= low.Y + 0.5,
					a.Name .. " overlaps " .. b.Name
				)
			end
		end
		local key = s.find("KeyQ").AbsoluteSize
		print(
			`{viewport.X}: view {view.AbsoluteSize.X}x{view.AbsoluteSize.Y}, tile {s.find("Answer1").AbsoluteSize.X}, key {key.X}x{key.Y}`
		)
	end

	for _, screen in SIZES do
		local name, viewport, theme = screen[1], screen[2], screen[3]
		t.test(`practice ({name})`, function()
			local s = boot(viewport, theme)
			s.open(function()
				return s.Session.solo("Backwords")
			end)
			laidOut(s, viewport, true)
			s.c:shot(`backwords_{name}_start`)
			s.word("zzzzz")
			t.ok(s.c:findText("Not in the list"))
			t.eq(s.find("Life6").BackgroundTransparency, 0)
			for _ = 1, 5 do
				s.tap("KeyDelete")
			end
			s.word(wordFor(s, 1, false))
			t.eq(s.find("Life6").BackgroundTransparency, 1, "a life is gone")
			s.c:shot(`backwords_{name}_miss`)
			s.world:advance(2)
			s.word(wordFor(s, 1, true))
			s.tap("Hint")
			s.world:advance(0.3)
			t.eq(s.find("Row2").Tile3.Letter.Text, "")
			t.ok(s.find("Row2").Tile2.Letter.Text ~= "", "no start")
			s.c:shot(`backwords_{name}_hint`)
			for _ = 1, 2 do
				s.tap("KeyDelete")
			end
			for r = 2, 4 do
				s.word(wordFor(s, r, true))
			end
			s.world:advance(2.5)
			s.c:shot(`backwords_{name}_end`)
			t.ok(s.c:findText("Solved"), "no result\n" .. s.c:tree())
		end)
	end

	for _, screen in { SIZES[1], SIZES[2], SIZES[3] } do
		local name, viewport, theme = screen[1], screen[2], screen[3]
		t.test(`against the CPU, with the keyboard ({name})`, function()
			local s = boot(viewport, theme)
			s.open(function()
				return s.Session.cpu("Backwords", "medium")
			end)
			laidOut(s, viewport, false)
			local Enum = s.c.ctx.globals.Enum
			for r = 1, 4 do
				for letter in string.gmatch(string.upper(wordFor(s, r, true)), ".") do
					s.c:key(Enum.KeyCode[letter])
				end
				s.c:key(Enum.KeyCode.Return)
				s.world:advance(0.6)
				if r == 3 then
					s.world:advance(20)
					s.c:shot(`backwords_{name}_versus`)
				end
			end
			s.world:advance(3)
			t.ok(s.c:findText("You won!"), "no win\n" .. s.c:tree())
			t.ok(s.c:findText("You filled every row first"))
			s.c:shot(`backwords_{name}_won`)
		end)
	end
end
