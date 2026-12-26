-- Mounts the Word Cross view on its own and drives it with real Rules and swipes.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local SMALL = { viewport = Vector2.new(320, 568), area = Vector2.new(304, 290) }
local PC = { viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(screen, options)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(1)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.WordCross.Rules)
		local View = client:require(scripts.Games.WordCrossView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, sent = {} }
		s.state = Rules.new(5, 1, options)
		local queue, busy = {}, false
		local function pump()
			if busy then
				return
			end
			busy = true
			while queue[1] do
				local item = table.remove(queue, 1)
				s.view.update(item.state, item.events)
			end
			busy = false
		end
		function s.act(seat, action)
			t.ok(Rules.validate(s.state, seat, action, 1), "an illegal move")
			local events = {}
			for _, event in Rules.apply(s.state, seat, action, 1) do
				if event.only == nil or event.only == 1 then
					table.insert(events, event)
				end
			end
			table.insert(queue, { state = Rules.view(s.state, 1), events = events })
			globals.task.delay(0.1, pump)
		end

		client:run(function()
			local gui = globals.Instance.new("ScreenGui")
			gui.DisplayOrder = 100
			local back = globals.Instance.new("TextButton")
			back.Text = ""
			back.AutoButtonColor = false
			back.Size = UDim2.fromScale(1, 1)
			Theme.bind(back, { BackgroundColor3 = "bg" })
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.BackgroundTransparency = 1
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = back
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = Rules.view(s.state, 1),
				act = function(action)
					table.insert(s.sent, action)
					s.act(1, action)
				end,
				now = function()
					return 1
				end,
			})
			s.view.setTurn(true)
		end)
		world:advance(0.3)

		function s.find(name)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.theme(name)
			client:run(function()
				Theme.set(name)
			end)
			world:advance(0.4)
		end
		s.theme("dark")

		-- The wheel letters that spell `word`, and the middles of their buttons.
		function s.path(word)
			local grid = s.state.grids[s.state.at[1]]
			local path, used = {}, {}
			for i = 1, #word do
				for at = 1, #grid.letters do
					if not used[at] and string.sub(grid.letters, at, at) == string.sub(word, i, i) then
						used[at] = true
						path[i] = at
						break
					end
				end
			end
			return path
		end
		function s.swipe(path)
			local points = {}
			for i, at in path do
				local face = s.find("Letter" .. at)
				points[i] = face.AbsolutePosition + face.AbsoluteSize / 2
			end
			client:drag(points, 0.2)
			world:advance(0.5)
		end
		return s
	end

	local function inside(s, instance)
		local low, high = s.area.AbsolutePosition, s.area.AbsolutePosition + s.area.AbsoluteSize
		local at, size = instance.AbsolutePosition, instance.AbsoluteSize
		t.ok(
			at.X >= low.X - 0.5
				and at.Y >= low.Y - 0.5
				and at.X + size.X <= high.X + 0.5
				and at.Y + size.Y <= high.Y + 0.5,
			`{instance.Name} sticks out: {at} {size}`
		)
	end

	local function apart(a, b)
		local p, q = a.AbsolutePosition, b.AbsolutePosition
		return p.X + a.AbsoluteSize.X <= q.X + 0.5
			or q.X + b.AbsoluteSize.X <= p.X + 0.5
			or p.Y + a.AbsoluteSize.Y <= q.Y + 0.5
			or q.Y + b.AbsoluteSize.Y <= p.Y + 0.5
	end

	local function fits(s)
		local header = s.find("Rival") or s.find("Points")
		for _, pair in { { "Grid", "Word" }, { "Grid", "Board" }, { "Grid", "Wheel" }, { "Grid", "Mix" } } do
			t.ok(apart(s.find(pair[1]), s.find(pair[2])), pair[1] .. " overlaps " .. pair[2])
		end
		for _, name in { "Word", "Board", "Wheel" } do
			t.ok(apart(header, s.find(name)), "header overlaps " .. name)
		end
		for _, cell in s.find("Board"):GetChildren() do
			if cell.Visible then
				t.ok(cell.AbsoluteSize.Y >= 22, "square " .. cell.AbsoluteSize.Y)
			end
		end
		for _, name in { "Grid", "Board", "Word", "Wheel", "Mix" } do
			inside(s, s.find(name))
		end
		local board, chip = s.find("Board"), s.find("Word")
		-- The word is under the grid, or above it on a short screen.
		t.ok(
			board.AbsolutePosition.Y + board.AbsoluteSize.Y <= chip.AbsolutePosition.Y + 0.5
				or chip.AbsolutePosition.Y + chip.AbsoluteSize.Y <= board.AbsolutePosition.Y + 0.5,
			"grid overlaps the word"
		)
		local letters = #s.state.grids[s.state.at[1]].letters
		for i = 1, letters do
			local a = s.find("Letter" .. i)
			t.ok(a.AbsoluteSize.X >= 44, "letter too small")
			for k = i + 1, letters do
				local b = s.find("Letter" .. k)
				t.ok(
					(a.AbsolutePosition - b.AbsolutePosition).Magnitude >= a.AbsoluteSize.X,
					"letters overlap"
				)
			end
		end
	end

	for name, screen in { phone = PHONE, small = SMALL, pc = PC } do
		t.test("WordCross " .. name .. ": swipes fill the grid and the next one comes", function()
			local s = stage(screen)
			fits(s)
			s.client:shot("wordcross_" .. name .. "_start")
			local grid = s.state.grids[1]

			-- A held swipe shows the letters, then one short of three sends nothing.
			s.swipe({ 1, 2 })
			t.eq(#s.sent, 0)

			s.swipe(s.path(grid.words[1]))
			t.eq(s.sent, { { grid = 1, path = s.path(grid.words[1]) } })
			s.swipe(s.path(grid.words[1]))
			t.eq(#s.sent, 1, "a word already found is not sent again")
			s.swipe(s.path(grid.words[2]))
			t.eq(s.state.found[1][2], true)
			s.client:shot("wordcross_" .. name .. "_mid")
			s.theme("light")
			s.client:shot("wordcross_" .. name .. "_light")
			s.theme("dark")

			for i = 3, #grid.words do
				s.swipe(s.path(grid.words[i]))
			end
			s.client:shot("wordcross_" .. name .. "_done")
			s.world:advance(1.5)
			t.eq(s.state.at[1], 2)
			t.eq(s.find("Grid").Text, "Grid 2")
			fits(s)

			s.client:tap(s.find("Mix"))
			s.world:advance(0.4)
			fits(s)
			s.swipe(s.path(s.state.grids[2].words[1]))
			t.eq(s.state.found[1][1], true, "swiping works after a mix")
		end)
	end

	t.test("WordCross: the biggest wheel on a small phone, practice, and tidy up", function()
		local s = stage(SMALL, { solo = true })
		local guard = 0
		while s.state.at[1] < 5 do
			for _, word in table.clone(s.state.grids[s.state.at[1]].words) do
				s.act(1, { grid = s.state.at[1], path = s.path(word) })
			end
			s.world:advance(2)
			guard += 1
			t.ok(guard < 10)
		end
		s.world:advance(3)
		t.eq(#s.state.grids[5].letters, 7)
		fits(s)
		t.ok(s.find("Points"))
		s.swipe(s.path(s.state.grids[5].words[1]))
		s.client:shot("wordcross_small_seven")
		s.client:run(function()
			s.view.destroy()
		end)
		t.eq(s.find("WordCross"), nil)
	end)
end
