-- The view driven by real taps: aim then confirm on a phone, one click on a PC.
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
				if device == "phone" then
					world:advance(0.1)
					client:tap(root.Place)
				end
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
					if device == "phone" then
						local p = board.AbsolutePosition + board.AbsoluteSize * 0.3
						client:drag({ p, p }, 0.05)
						world:advance(0.2)
					end
					client:shot("five_mid_" .. device)
				end
			end
			world:advance(1.5)
			t.eq(state.winner, 1)
			client:shot("five_end_" .. device)
		end)
	end
end
