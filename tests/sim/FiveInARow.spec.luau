-- The view driven by real taps: one tap or click places. On a phone a press may
-- also be dragged, which lifts the preview above the finger until it is let go.
return function(t)
	for _, case in { { "phone", "light", 390, 844, 358, 430 }, { "pc", "dark", 1280, 800, 640, 640 } } do
		local device, theme = case[1], case[2]
		t.test("five in a row " .. device, function()
			local world = t.World.new()
			local server = world:startServer()
			local client = server:join({ UserId = 7, Name = "T", viewport = Vector2.new(case[3], case[4]) })
			world:advance(5)
			local globals = client.ctx.globals
			local shared = globals.game:GetService("ReplicatedStorage").Shared
			local Rules = client:require(shared.Games.FiveInARow.Rules)
			local scripts = client.ctx.playerScripts.Client
			local View = client:require(scripts.Games.FiveInARowView)
			local Theme = client:require(scripts.Ui.Theme)
			local state = Rules.new(1, 1)
			local sent, view, area = {}, nil, nil

			local function act(seat: number, cell: number)
				local events = Rules.apply(state, seat, { cell = cell }, 1)
				globals.task.spawn(function()
					view.update(Rules.view(state, 1), events)
					view.setTurn(state.turn == 1 and not state.done)
				end)
			end

			client:run(function()
				client.player.PlayerGui:ClearAllChildren()
				Theme.set(theme)
				local gui = globals.Instance.new("ScreenGui")
				local back = globals.Instance.new("Frame")
				back.Size = UDim2.fromScale(1, 1)
				Theme.bind(back, { BackgroundColor3 = "bg" })
				back.Parent = gui
				area = globals.Instance.new("Frame")
				area.BackgroundTransparency = 1
				area.AnchorPoint = Vector2.new(0.5, 0.5)
				area.Position = UDim2.fromScale(0.5, 0.5)
				area.Size = UDim2.fromOffset(case[5], case[6])
				area.Parent = gui
				gui.Parent = client.player.PlayerGui
				view = View.mount({
					parent = area,
					seat = 1,
					state = Rules.view(state, 1),
					act = function(action)
						table.insert(sent, action.cell)
						act(1, action.cell)
					end,
					now = function()
						return world:now()
					end,
				})
				view.setTurn(true)
			end)
			world:advance(0.5)

			local root = area:FindFirstChild("FiveInARow")
			local board = root.Board
			local function play(column: number, row: number)
				local point = board.AbsolutePosition
					+ Vector2.new(
						(column - 0.5) / 13 * board.AbsoluteSize.X,
						(row - 0.5) / 13 * board.AbsoluteSize.Y
					)
				client:drag({ point, point }, 0.05)
				world:advance(0.6)
			end

			for i = 1, 5 do
				play(2 + i, 7)
				t.eq(#sent, i)
				if i < 5 then
					act(2, (8 - 1) * 13 + 2 + i)
					-- The second player's first turn is two stones.
					if i == 1 then
						act(2, (10 - 1) * 13 + 3)
					end
					world:advance(0.6)
				end
				if i == 4 then
					client:shot("five_mid_" .. device)
				end
			end
			world:advance(1.5)
			t.eq(state.winner, 1)
			client:shot("five_end_" .. device)
		end)
	end

	-- The view alone, to drive a finger by hand.
	local function stage()
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "T", viewport = Vector2.new(390, 844) })
		world:advance(5)
		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local Rules = client:require(shared.Games.FiveInARow.Rules)
		local View = client:require(client.ctx.playerScripts.Client.Games.FiveInARowView)
		local s = { world = world, client = client, sent = {} }
		client:run(function()
			client.player.PlayerGui:ClearAllChildren()
			local gui = globals.Instance.new("ScreenGui")
			local area = globals.Instance.new("Frame")
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(358, 430)
			area.Parent = gui
			gui.Parent = client.player.PlayerGui
			local view = View.mount({
				parent = area,
				seat = 1,
				state = Rules.view(Rules.new(1, 1), 1),
				act = function(action)
					table.insert(s.sent, action.cell)
				end,
				now = function()
					return world:now()
				end,
			})
			view.setTurn(true)
			s.board = area.FiveInARow.Board
		end)
		world:advance(0.5)
		function s.point(column: number, row: number)
			return s.board.AbsolutePosition
				+ Vector2.new(column - 0.5, row - 0.5) / 13 * s.board.AbsoluteSize.X
		end
		function s.ghost()
			return client:find({ Name = "Ghost" })
		end
		-- The point the preview is on.
		function s.preview()
			local ghost = s.ghost()
			local u = (ghost.AbsolutePosition + ghost.AbsoluteSize / 2 - s.board.AbsolutePosition)
				/ s.board.AbsoluteSize.X
			return math.floor(u.Y * 13) * 13 + math.floor(u.X * 13) + 1
		end
		return s
	end

	local function cell(column, row)
		return (row - 1) * 13 + column
	end

	t.test("a quick tap places at once, even with a little slip", function()
		local s = stage()
		s.client:drag({ s.point(5, 6), s.point(5, 6) + Vector2.new(11, 9) }, 0.05)
		t.eq(s.sent, { cell(5, 6) })
	end)

	t.test("a held press aims above the finger and lands on the preview", function()
		local s = stage()
		local seen
		s.world.sched:delay(s.client.ctx, 0.9, function()
			seen = s.preview()
			s.client:shot("five_aim_phone")
		end)
		-- To column 8, row 9, ending with a slip towards the next column.
		s.client:drag({ s.point(3, 9), s.point(8, 9), s.point(8, 9), s.point(8, 9) + Vector2.new(15, 0) }, 1)
		t.eq(seen, cell(8, 7), "preview two rows above the finger")
		t.eq(s.sent, { seen }, "landed where the preview was")
	end)

	t.test("dragging off the board cancels", function()
		local s = stage()
		s.client:drag({ s.point(5, 8), s.point(16, 8) }, 0.4)
		t.eq(s.sent, {})
		t.eq(s.ghost(), nil)
		-- the last row is reached with the finger below the board
		s.client:drag({ s.point(5, 8), s.point(5, 15) }, 0.4)
		t.eq(s.sent, { cell(5, 13) })
	end)
end
