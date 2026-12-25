-- Mounts the 2048 view on its own and swipes it against the real Rules, with the
-- server's answer a little late, as it is online.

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
		local Rules = client:require(shared.Games.Game2048.Rules)
		local Cpu = client:require(shared.Games.Game2048.Cpu)
		local View = client:require(scripts.Games.Game2048View)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, sent = {}, lag = 0.1 }
		s.state = Rules.new(41, 1, options)
		local queue, busy = {}, false
		local function push(events)
			table.insert(queue, { state = Rules.view(s.state, 1), events = events })
			globals.task.delay(s.lag, function()
				if busy then
					return
				end
				busy = true
				while queue[1] do
					local item = table.remove(queue, 1)
					s.view.update(item.state, item.events)
				end
				busy = false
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
					if Rules.validate(s.state, 1, action, 1) then
						push(Rules.apply(s.state, 1, action, 1))
					else
						push({ { kind = "resync" } })
					end
				end,
				now = function()
					return 1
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
		-- the numbers on screen, by cell
		function s.shown()
			local cells = table.create(16, 0)
			local inner = s.find("Cells")
			for _, tile in inner:GetChildren() do
				if tile.Name == "Tile" and tile.Visible then
					local column = math.round(tile.Position.X.Scale * 4)
					local row = math.round(tile.Position.Y.Scale * 4)
					local i = row * 4 + column + 1
					t.eq(cells[i], 0, "two tiles on one cell")
					cells[i] = tonumber(tile.Face:FindFirstChildOfClass("TextLabel").Text)
				end
			end
			return cells
		end
		function s.swipe(dir)
			local zone = s.find("SwipeZone")
			local from = zone.AbsolutePosition + zone.AbsoluteSize / 2
			local by = ({ Vector2.new(0, -90), Vector2.new(0, 90), Vector2.new(-90, 0), Vector2.new(90, 0) })[dir]
			client:drag({ from, from + by }, 0.05)
		end
		-- the best swipe for the board as it stands
		function s.play(count)
			for _ = 1, count do
				if s.state.boards[1].stuck then
					break
				end
				local _, best = Cpu.choose(s.state.boards[1].cells)
				s.swipe(best)
				world:advance(0.3)
			end
		end
		function s.shot(name)
			client:shot(`2048_{screen.name}_{theme}_{name}`)
		end
		return s
	end

	for _, screen in { PHONE, SMALL, PC } do
		for _, theme in { "light", "dark" } do
			t.test(`swipes, merges and the end ({screen.name}, {theme})`, function()
				local s = stage(screen, nil, theme)
				t.eq(s.shown(), s.state.boards[1].cells)
				s.shot("start")
				for _, name in { "Note", "Who" } do
					local label = s.find(name)
					t.ok(label.TextBounds.X <= label.AbsoluteSize.X, name .. " is cut off")
				end
				s.play(if screen == PHONE then 90 else 25)
				s.world:advance(0.5)
				t.eq(s.shown(), s.state.boards[1].cells)
				t.ok(s.state.boards[1].score > 0)
				s.shot("mid")
				local _, best = s.client
					:require(
						s.client.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.Game2048.Cpu
					)
					.choose(s.state.boards[1].cells)
				s.swipe(best)
				s.shot("sliding")
				s.world:advance(0.5)
				-- every tile value there is, to judge the colours
				s.state.boards[1].cells = { 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 0, 0, 0, 0 }
				s.state.boards[2].cells[1] = 512
				s.push({})
				s.world:advance(0.4)
				t.eq(s.shown(), s.state.boards[1].cells)
				s.shot("colours")
				s.Rules.finish(s.state, 120)
				s.push({ { kind = "time" } })
				s.world:advance(0.5)
				t.ok(s.client:findText("Time!"))
				s.shot("end")
				local count = #s.sent
				s.swipe(1)
				t.eq(#s.sent, count, "no swipes after the end")
			end)
		end
	end

	t.test("swipes made before the answer are drawn in turn", function()
		local s = stage(PHONE, nil, "dark")
		s.lag = 0.6
		for _, dir in { 3, 2, 4, 1, 3 } do
			s.swipe(dir)
		end
		t.ok(#s.sent >= 2 and #s.sent <= 3, "at most three wait")
		s.world:advance(3)
		t.eq(s.shown(), s.state.boards[1].cells)
		t.eq(s.sent[#s.sent].n, s.state.boards[1].moves)
	end)

	t.test("arrows and WASD, and a refused swipe is put right", function()
		local s = stage(PC, { solo = true }, "dark")
		local Enum = s.client.ctx.globals.Enum
		for _, key in { "Left", "S", "Right", "W", "A", "Down", "D", "Up" } do
			s.client:key(Enum.KeyCode[key])
			s.world:advance(0.3)
		end
		t.ok(#s.sent >= 4)
		t.eq(s.shown(), s.state.boards[1].cells)
		t.ok(s.client:findText("Best tile"))
		s.state.boards[1].moves += 1 -- the server disagrees: the next swipe is refused
		s.play(1)
		s.play(1)
		t.eq(s.shown(), s.state.boards[1].cells)
		s.state.boards[1].stuck = true
		s.push({})
		s.world:advance(0.4)
		t.ok(s.client:findText("No moves left"))
		s.shot("stuck")
	end)
end
