--!nocheck
-- Sudoku in the real match screen: every size on every screen, a wrong check and
-- a right one; then the view against the Rules with someone on the other side.
local SIZES = {
	{ "small", Vector2.new(320, 568), "light" },
	{ "phone", Vector2.new(390, 844), "dark" },
	{ "pc", Vector2.new(1440, 810), "light" },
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
			settings.howToSeen = { Sudoku = true }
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
		return s
	end

	-- The solution of what is on screen, found the way the CPU finds it.
	local function answer(s, size)
		local Board =
			s.c:require(s.c.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.Sudoku.Board)
		local puzzle, blank = {}, {}
		for i = 1, size * size do
			puzzle[i] = tonumber(s.find("Cell" .. i).Text) or 0
			if puzzle[i] == 0 then
				table.insert(blank, i)
			end
		end
		return Board.solve(puzzle, size), blank
	end

	-- Whole, on the screen, and nothing over anything else.
	local function laidOut(s, size, viewport)
		local names = { "Grid", "Erase", "Check" }
		for i = 1, size do
			table.insert(names, "Key" .. i)
		end
		local view = s.find("Sudoku")
		for i, name in names do
			local a = s.find(name)
			local low, high = a.AbsolutePosition, a.AbsolutePosition + a.AbsoluteSize
			t.ok(low.X >= 0 and high.X <= viewport.X and high.Y <= viewport.Y, name .. " off screen")
			t.ok(
				low.Y >= view.AbsolutePosition.Y - 1
					and high.Y <= view.AbsolutePosition.Y + view.AbsoluteSize.Y + 1,
				name .. " outside the game area"
			)
			for j = i + 1, #names do
				local b = s.find(names[j])
				local from, to = b.AbsolutePosition, b.AbsolutePosition + b.AbsoluteSize
				t.ok(
					high.X <= from.X + 0.5
						or to.X <= low.X + 0.5
						or high.Y <= from.Y + 0.5
						or to.Y <= low.Y + 0.5,
					name .. " overlaps " .. names[j]
				)
			end
		end
		for _, name in { "Note", "Check", "Erase" } do
			local label = s.find(name)
			if not label.TextWrapped then
				t.ok(label.TextBounds.X <= label.AbsoluteSize.X, name .. " is cut off")
			end
		end
		print(
			`{viewport.X}: {size}x{size} view {view.AbsoluteSize.X}x{view.AbsoluteSize.Y}, cell {s.find(
				"Cell1"
			).AbsoluteSize.X}`
		)
	end

	for _, screen in SIZES do
		local name, viewport, theme = screen[1], screen[2], screen[3]
		for _, size in { 4, 6, 9 } do
			t.test(`practice {size}x{size} ({name})`, function()
				local s = boot(viewport, theme)
				s.open(function()
					return s.Session.solo("Sudoku", size)
				end)
				laidOut(s, size, viewport)
				local solution, blank = answer(s, size)
				s.c:shot(`sudoku_{name}_{size}_start`)
				-- one wrong, the rest right
				for n, i in blank do
					s.tap("Cell" .. i)
					s.tap("Key" .. (if n == 1 then solution[i] % size + 1 else solution[i]))
					if n == #blank // 2 then
						s.c:shot(`sudoku_{name}_{size}_mid`)
					end
				end
				s.tap("Check")
				t.eq(s.find("Life3").BackgroundTransparency, 1, "a life is gone")
				s.c:shot(`sudoku_{name}_{size}_wrong`)
				s.world:advance(2)
				s.tap("Cell" .. blank[1])
				s.tap("Erase")
				t.eq(s.find("Cell" .. blank[1]).Text, "")
				s.tap("Hint")
				t.eq(s.find("Cell" .. blank[1]).Text, tostring(solution[blank[1]]))
				s.tap("Check")
				s.world:advance(2.5)
				s.c:shot(`sudoku_{name}_{size}_end`)
				t.ok(s.c:findText("Solved"), "no result\n" .. s.c:tree()) -- with a hint, so no time kept
			end)
		end

		t.test(`against the CPU, keys and the result ({name})`, function()
			local s = boot(viewport, theme)
			s.open(function()
				return s.Session.cpu("Sudoku", "medium", 4)
			end)
			laidOut(s, 4, viewport)
			local solution, blank = answer(s, 4)
			local Enum = s.c.ctx.globals.Enum
			local digits = { "One", "Two", "Three", "Four" }
			for _, i in blank do
				s.tap("Cell" .. i)
				s.c:key(Enum.KeyCode[digits[solution[i]]])
				s.world:advance(0.15)
			end
			t.ok(s.c:findText("Them:"))
			s.c:shot(`sudoku_{name}_versus`)
			s.c:key(Enum.KeyCode.Return)
			s.world:advance(3)
			t.ok(s.c:findText("You won!"), "no win\n" .. s.c:tree())
			t.ok(s.c:findText("You solved it first"))
			s.c:shot(`sudoku_{name}_won`)
		end)
	end

	for _, screen in SIZES do
		local name, viewport, theme = screen[1], screen[2], screen[3]
		t.test(`a right row glows, a wrong one says nothing ({name})`, function()
			local s = boot(viewport, theme)
			s.open(function()
				return s.Session.solo("Sudoku", 9)
			end)
			local solution = answer(s, 9)
			-- the row with the fewest to fill
			local best
			for row = 0, 8 do
				local open = {}
				for i = row * 9 + 1, row * 9 + 9 do
					if s.find("Cell" .. i).Text == "" then
						table.insert(open, i)
					end
				end
				if #open > 0 and (not best or #open < #best) then
					best = open
				end
			end
			for n, i in best do
				s.tap("Cell" .. i)
				if n < #best then
					s.tap("Key" .. solution[i])
				end
			end
			local last = best[#best]
			s.tap("Key" .. (solution[last] % 9 + 1))
			s.world:advance(0.3)
			t.eq(s.find("Glow"), nil, "a wrong row gave itself away")
			s.tap("Key" .. solution[last])
			t.ok(s.find("Glow"), "no glow")
			s.c:shot(`sudoku_{name}_glow`)
			s.world:advance(2)
			t.eq(s.find("Glow"), nil, "the glow stayed")
			s.tap("Cell" .. last) -- the grid still takes taps
		end)
	end

	t.test("the chosen difficulty is what practice plays", function()
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = Vector2.new(320, 568) })
		world:advance(4)
		local scripts = c.ctx.playerScripts.Client
		local Store = c:require(scripts.Core.Store)
		c:run(function()
			local settings = table.clone(Store.get("settings"))
			settings.howToSeen = { Sudoku = true }
			Store.set("settings", settings)
		end)
		world:advance(0.5)
		local card = c:find({ Name = "Sudoku", ClassName = "TextButton" })
		local page = card:FindFirstAncestor("Play"):FindFirstChildOfClass("ScrollingFrame")
		page.CanvasPosition = Vector2.new(0, card.AbsolutePosition.Y - 150)
		card.Parent.CanvasPosition = Vector2.new(card.AbsolutePosition.X - 80, 0) -- along its row
		world:advance(0.3)
		c:tap(card)
		world:advance(1)
		c:shot("sudoku_page")
		local hard = c:findText("Hard")
		t.ok(hard, "no difficulty choice\n" .. c:tree())
		c:tap(hard)
		world:advance(0.5)
		c:reveal(c:find({ Name = "Practice" }))
		c:tap(c:find({ Name = "Practice" }))
		world:advance(5)
		t.ok(c:find({ Name = "Cell81" }), "not the hard grid\n" .. c:tree())
	end)
end
