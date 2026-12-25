-- Mounts the Colour Connect view on its own and draws on it against the real
-- Rules, with the server's answer a little late, as it is online.

local PHONE = { name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 560) }
local SMALL = { name = "small", viewport = Vector2.new(320, 568), area = Vector2.new(304, 290) }
local PC = { name = "pc", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(screen, options, theme)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(4) -- the app applies the saved theme once it has loaded

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.ColourConnect.Rules)
		local View = client:require(scripts.Games.ColourConnectView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, sent = {}, time = 1 }
		s.state = Rules.new(41, 1, options)
		local function push(events)
			local view = Rules.view(s.state, 1)
			globals.task.delay(0.1, function()
				s.view.update(view, events)
			end)
		end
		s.push = push

		client:run(function()
			local gui = globals.Instance.new("ScreenGui")
			gui.Name = "Stage"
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
					if Rules.validate(s.state, 1, action, s.time) then
						push(Rules.apply(s.state, 1, action, s.time))
					else
						push({ { kind = "resync" } })
					end
				end,
				now = function()
					return s.time
				end,
			})
			s.view.setTurn(true)
		end)
		client:run(function()
			Theme.set(theme)
		end)
		world:advance(0.4)

		function s.find(name)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.at(cell)
			local grid = s.find("Grid")
			local size = s.state.boards[s.state.at[1]].size
			local pitch = grid.AbsoluteSize.X / size
			return grid.AbsolutePosition
				+ Vector2.new((cell - 1) % size + 0.5, (cell - 1) // size + 0.5) * pitch
		end
		function s.stroke(cells)
			local points = {}
			for _, cell in cells do
				table.insert(points, s.at(cell))
			end
			if #points == 1 then
				points[2] = points[1]
			end
			client:drag(points, 0.1 * #points)
			world:advance(0.1)
		end
		-- how many squares have a piece of line in them
		function s.filled()
			local count = 0
			for _, child in s.find("Grid"):GetChildren() do
				if child.Name == "Joint" and child.Visible then
					count += 1
				end
			end
			return count
		end
		function s.solution()
			return s.state.boards[s.state.at[1]].solution
		end
		function s.solve()
			for _, line in s.solution() do
				s.stroke(line)
			end
			world:advance(1)
		end
		function s.shot(name)
			client:shot(`connect_{screen.name}_{theme}_{name}`)
		end
		return s
	end

	for _, screen in { PHONE, SMALL, PC } do
		for _, theme in { "light", "dark" } do
			t.test(`drawing, solving and the end ({screen.name}, {theme})`, function()
				local s = stage(screen, nil, theme)
				s.shot("start")
				s.solve()
				t.eq({ s.state.score[1], s.state.at[1], #s.sent }, { 1, 2, 1 })
				t.eq(s.filled(), 0, "the next board is empty")
				for _ = 1, 2 do
					s.solve()
				end
				t.eq(s.state.at[1], 4)
				t.eq(s.state.boards[4].size, 7)
				local lines = s.solution()
				for i = 1, #lines - 1 do
					s.stroke(lines[i])
				end
				-- the last line, held part of the way
				local points = {}
				for i = 1, #lines[#lines] - 1 do
					table.insert(points, s.at(lines[#lines][i]))
				end
				table.insert(points, points[#points] + Vector2.new(12, 9))
				s.client:drag(points, 0.1 * #points)
				s.world:advance(0.1)
				s.shot("mid")
				t.eq(#s.sent, 3, "not finished yet")
				s.stroke(lines[#lines])
				s.shot("solved")
				s.world:advance(1)
				t.eq(s.state.at[1], 5)

				t.ok(not s.find("Skip"), "no skip at once")
				s.time = 45
				s.world:advance(31)
				t.ok(s.find("Skip"))
				s.shot("skip")
				s.client:tap(s.find("Skip"))
				s.world:advance(0.5)
				t.eq({ s.state.at[1], s.state.score[1] }, { 6, 4 })
				t.ok(not s.find("Skip"))

				s.Rules.finish(s.state, 120)
				s.push({ { kind = "time" } })
				s.world:advance(0.5)
				t.ok(s.client:findText("Time!"))
				s.shot("end")
				local count = #s.sent
				s.solve()
				t.eq(#s.sent, count, "nothing after the end")
			end)
		end
	end

	t.test("lines cut, shorten and clear", function()
		local s = stage(PHONE, { solo = true }, "dark")
		local first, second = s.solution()[1], s.solution()[2]
		s.stroke(first)
		t.eq(s.filled(), #first)
		-- back along it from the far dot's neighbour
		s.stroke({ first[#first - 1], first[#first - 2] })
		t.eq(s.filled(), #first - 2, "dragging back shortens")
		s.stroke({ first[1] })
		t.eq(s.filled(), 0, "a tap on a dot clears")
		s.stroke(second)
		s.stroke({ second[#second] })
		t.eq(s.filled(), 0)
		-- a line drawn through another cuts it: find two that touch
		local Board = s.client:require(
			s.client.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.ColourConnect.Board
		)
		local board = s.state.boards[1]
		local near = Board.neighbours(board.size)
		local done = false
		for i, mine in board.solution do
			for j, theirs in board.solution do
				for a = 1, #mine - 1 do
					for b = 2, #theirs - 1 do
						if not done and i ~= j and table.find(near[mine[a]], theirs[b]) then
							done = true
							s.stroke(theirs)
							local path = table.move(mine, 1, a, 1, {})
							table.insert(path, theirs[b])
							s.stroke(path)
							t.eq(s.filled(), #path + (if b > 1 then b - 1 else 0) - (if b == 2 then 1 else 0))
						end
					end
				end
			end
		end
		t.ok(done)
		t.ok(s.client:findText("Solved 0"))
		t.eq(#s.sent, 0)
	end)
end
