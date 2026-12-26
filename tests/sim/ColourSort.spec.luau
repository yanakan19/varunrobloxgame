-- Mounts the Colour Sort view on its own and plays it against the real Rules,
-- with the server's answer a little late, as it is online.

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
		local Rules = client:require(shared.Games.ColourSort.Rules)
		local Board = client:require(shared.Games.ColourSort.Board)
		local View = client:require(scripts.Games.ColourSortView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, Board = Board, sent = {}, time = 1 }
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
		-- a point on a bolt
		function s.at(bolt)
			local stand = s.find("Stand" .. bolt)
			return stand.AbsolutePosition + stand.AbsoluteSize / 2
		end
		function s.tap(bolt)
			client:drag({ s.at(bolt), s.at(bolt) }, 0.1)
			world:advance(0.2)
		end
		function s.side()
			return s.state.sides[1]
		end
		function s.solve(stopBefore)
			local moves = Board.solve(s.side().bolts)
			t.ok(moves)
			for i = 1, #moves - (stopBefore or 0) do
				s.tap(moves[i].from)
				s.tap(moves[i].to)
			end
		end
		function s.drawn()
			local count = 0
			for _, child in s.find("Bolts"):GetChildren() do
				if string.sub(child.Name, 1, 3) == "Nut" and child.Visible then
					count += 1
				end
			end
			return count
		end
		function s.shot(name)
			client:shot(`sort_{screen.name}_{theme}_{name}`)
		end
		return s
	end

	for _, screen in { PHONE, SMALL, PC } do
		for _, theme in { "light", "dark" } do
			t.test(`sorting, solving and the end ({screen.name}, {theme})`, function()
				local s = stage(screen, nil, theme)
				t.eq(s.drawn(), 16)
				for i = 1, 6 do
					local stand = s.find("Stand" .. i)
					t.ok(stand.AbsoluteSize.X >= 40 and stand.AbsoluteSize.Y >= 80, "too small to tap")
				end
				s.shot("start")
				s.solve(2)
				s.shot("mid")
				s.solve()
				s.shot("solved")
				s.world:advance(1)
				t.eq({ s.side().score, s.side().puzzle }, { 1, 2 })
				t.eq(s.drawn(), 16)
				-- the next four are solved without tapping, to get to seven colours
				for _ = 2, 5 do
					for _, move in s.Board.solve(s.side().bolts) do
						s.Rules.apply(s.state, 1, { from = move.from, to = move.to }, 1)
					end
				end
				s.push({ { kind = "solved", seat = 1 } })
				s.world:advance(1.5)
				t.eq(s.side().puzzle, 6)
				s.solve()
				s.world:advance(1)
				t.eq(s.drawn(), 28)
				s.shot("seven")
				local from = s.Board.solve(s.side().bolts)[1].from
				s.tap(from)
				s.shot("lifted")
				s.tap(from)
				s.Rules.finish(s.state, 120)
				s.push({ { kind = "time" } })
				s.world:advance(0.5)
				t.ok(s.client:findText("Time!"))
				s.shot("end")
				local count = #s.sent
				s.tap(from)
				s.tap(7)
				t.eq(#s.sent, count, "nothing after the end")
			end)
		end
	end

	t.test("drag, put down, undo and restart", function()
		local s = stage(PHONE, { solo = true }, "dark")
		local start = s.Board.copy(s.side().bolts)
		local function same()
			return s.Board.key(s.side().bolts) == s.Board.key(start)
		end
		t.ok(not s.find("Undo").Active)
		s.tap(1)
		s.tap(1)
		t.eq(#s.sent, 0, "picked up and put down")
		s.client:drag({ s.at(1), s.at(5) }, 0.3)
		s.world:advance(0.4)
		t.eq(#s.sent, 1, "a drag moves")
		t.ok(not same())
		s.client:tap(s.find("Undo"))
		s.world:advance(0.4)
		t.ok(same())
		s.client:drag({ s.at(2), s.at(5) }, 0.3)
		s.world:advance(0.4)
		s.client:tap(s.find("Restart"))
		s.world:advance(0.4)
		t.ok(same())
		t.eq(s.drawn(), 16)
		t.ok(s.client:findText("Solved 0"))
		-- a refused action puts the board back
		s.time = 121
		s.tap(1)
		t.eq(#s.sent, 4)
	end)
end
