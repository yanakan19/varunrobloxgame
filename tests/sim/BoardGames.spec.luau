-- Four in a Row and Dots & Boxes views, driven by their real Rules and CPUs
-- through real taps and drags.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local PC = { viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }
local SCREENS =
	{ { "phone", "light", PHONE }, { "phone", "dark", PHONE }, { "pc", "light", PC }, { "pc", "dark", PC } }

return function(t)
	local function stage(game: string, screen, theme: string, seed: number)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(5) -- the app has loaded and applied the saved theme by now

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games[game].Rules)
		local Cpu = client:require(shared.Games[game].Cpu)
		local Rng = client:require(shared.Rng)
		local View = client:require(scripts.Games[game .. "View"])
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, Theme = Theme, sent = {} }
		s.state = Rules.new(seed, 1)
		local rng = Rng.new(seed)
		local queue, busy = {}, false

		-- Updates arrive one at a time, followed by whose turn it is.
		local function pump()
			if busy then
				return
			end
			busy = true
			while queue[1] do
				local item = table.remove(queue, 1)
				s.view.update(item.state, item.events)
				s.view.setTurn(item.state.turn == 1 and not item.state.done)
			end
			busy = false
		end
		local function copy(value)
			if type(value) ~= "table" then
				return value
			end
			local out = {}
			for k, v in value do
				out[k] = copy(v)
			end
			return out
		end
		function s.push(events)
			table.insert(queue, { state = copy(Rules.view(s.state, 1)), events = events })
			globals.task.delay(0.1, pump)
		end
		function s.act(seat: number, action)
			t.ok(Rules.validate(s.state, seat, action, 1), "illegal move from the view or test")
			s.push(Rules.apply(s.state, seat, action, 1))
		end
		function s.think(seat: number, level: string)
			-- The hard CPU spreads its thinking over several frames.
			local action
			client:run(function()
				local _, chosen = Cpu.next(s.state, seat, level, rng, 0)
				action = chosen
			end)
			return action
		end

		client:run(function()
			client.player.PlayerGui:ClearAllChildren()
			Theme.set(theme)
			local gui = globals.Instance.new("ScreenGui")
			gui.Name = "Stage"
			local back = globals.Instance.new("Frame")
			back.Position = UDim2.fromOffset(0, -100)
			back.Size = UDim2.new(1, 0, 1, 200)
			back.BorderSizePixel = 0
			Theme.bind(back, { BackgroundColor3 = "bg" })
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.Name = "Area"
			area.BackgroundTransparency = 1
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = gui
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = copy(Rules.view(s.state, 1)),
				act = function(action)
					table.insert(s.sent, action)
					if s.refuse then
						s.push({ { kind = "resync" } })
					else
						s.act(1, action)
					end
				end,
				now = function()
					return world:now()
				end,
			})
			s.view.setTurn(true)
		end)
		world:advance(0.5)
		t.eq(Theme.name, theme)

		s.root = s.area:GetChildren()[1]
		return s
	end

	local function count(holder, prefix: string): number
		local n = 0
		for _, child in holder:GetChildren() do
			if string.sub(child.Name, 1, #prefix) == prefix then
				n += 1
			end
		end
		return n
	end

	local function filled(list): number
		local n = 0
		for _, value in list do
			n += if value ~= 0 then 1 else 0
		end
		return n
	end

	-- A point given as fractions of the view's square.
	local function at(s, x: number, y: number): Vector2
		return s.root.AbsolutePosition + Vector2.new(x * s.root.AbsoluteSize.X, y * s.root.AbsoluteSize.Y)
	end

	local function tapColumn(s, column: number)
		s.client:tap(s.root:FindFirstChild("Column" .. column))
	end

	local function lineMiddle(line: number): (number, number)
		local step = (1 - 0.06 * 2) / 5
		if line <= 30 then
			return 0.06 + ((line - 1) % 5 + 0.5) * step, 0.06 + ((line - 1) // 5) * step
		end
		return 0.06 + ((line - 31) % 6) * step, 0.06 + ((line - 31) // 6 + 0.5) * step
	end

	local function tapLine(s, line: number)
		local point = at(s, lineMiddle(line))
		s.client:drag({ point, point }, 0.05)
	end

	for _, screen in SCREENS do
		local device, theme, size = screen[1], screen[2], screen[3]
		local tag = `{device}_{theme}`

		t.test("four in a row, a whole match " .. tag, function()
			local s = stage("FourInARow", size, theme, 4)
			s.client:shot("four_start_" .. tag)
			local moves = 0
			while not s.Rules.result(s.state) do
				local before = #s.sent
				if s.state.turn == 1 then
					tapColumn(s, s.think(1, "hard").column)
					t.eq(#s.sent, before + 1, "tap did not send a move")
				else
					tapColumn(s, 4) -- a tap out of turn does nothing
					t.eq(#s.sent, before)
					s.act(2, s.think(2, "medium"))
				end
				s.world:advance(2.5)
				moves += 1
				t.eq(count(s.root.Discs, "Disc"), moves, "discs drawn")
				t.eq(filled(s.state.cells), moves)
				if moves == 5 then
					s.client:shot("four_mid_" .. tag)
				end
			end
			s.world:advance(2)
			t.ok(count(s.root.Stripes, "Stripe") > 0 or s.state.winner == 0, "no winning stripe")
			s.client:shot("four_end_" .. tag)
		end)

		t.test("dots and boxes, a whole match " .. tag, function()
			local s = stage("DotsAndBoxes", size, theme, 3)
			s.client:shot("dots_start_" .. tag)
			local moves, shot = 0, false
			while not s.Rules.result(s.state) do
				local before = #s.sent
				if s.state.turn == 1 then
					tapLine(s, s.think(1, "hard").line)
					t.eq(#s.sent, before + 1, "tap did not send a move")
				else
					s.act(2, s.think(2, "medium"))
				end
				s.world:advance(1.2)
				moves += 1
				t.eq(count(s.root.Lines, "Line"), moves, "lines drawn")
				t.eq(count(s.root.Boxes, "Box"), filled(s.state.boxes), "boxes drawn")
				if not shot and filled(s.state.boxes) >= 8 then
					shot = true
					s.client:shot("dots_mid_" .. tag)
				end
			end
			s.world:advance(1)
			t.eq(count(s.root.Boxes, "Box"), 25)
			s.client:shot("dots_end_" .. tag)
		end)
	end

	t.test("four in a row: aim by dragging, cancel outside, hover ghost", function()
		for _, size in { PHONE, PC } do
			local s = stage("FourInARow", size, "light", 1)
			local y = 0.5
			s.client:drag({ at(s, 0.07, y), at(s, 0.64, y) }, 0.2)
			t.eq(s.sent[#s.sent], { column = 5 }, "released over column 5")
			s.world:advance(2)
			s.act(2, { column = 5 })
			s.world:advance(2)
			local before = #s.sent
			s.client:drag({ at(s, 0.5, y), at(s, 0.5, 1.3) }, 0.2)
			t.eq(#s.sent, before, "released outside")
		end
		local s = stage("FourInARow", PC, "dark", 1)
		s.client:run(function()
			s.view.setTurn(false)
		end)
		s.client:drag({ at(s, 0.2, 0.6), at(s, 0.21, 0.6) }, 0.1)
		t.eq(#s.sent, 0)
		s.client:run(function()
			s.view.setTurn(true)
		end)
		s.world:advance(0.3)
		local ghost = s.root:FindFirstChild("Ghost")
		t.ok(ghost and ghost.Visible, "no ghost under the mouse")
		t.near(ghost.Position.X.Scale, 1.5 / 7, 0.001)
		s.client:shot("four_ghost_pc_dark")
	end)

	t.test("four in a row: full column, resync, resize, theme switch", function()
		local s = stage("FourInARow", PHONE, "light", 1)
		for _ = 1, 3 do
			tapColumn(s, 1)
			s.world:advance(1.5)
			s.act(2, { column = 1 })
			s.world:advance(1.5)
		end
		local before = #s.sent
		tapColumn(s, 1)
		t.eq(#s.sent, before, "full column")

		-- A move the server refuses: the disc goes away again.
		s.push({ { kind = "resync" } })
		s.world:advance(1)
		t.eq(count(s.root.Discs, "Disc"), 6)

		s.client:run(function()
			s.area.Size = UDim2.fromOffset(640, 300)
		end)
		s.world:advance(0.2)
		t.near(s.root.AbsoluteSize.X, 300, 1)
		t.near(s.root.AbsoluteSize.Y, 300, 1)
		tapColumn(s, 2)
		t.eq(s.sent[#s.sent], { column = 2 })
		s.world:advance(1.5)
		s.client:shot("four_resized")
		-- Switching theme mid-match recolours what is already on the board.
		local disc = s.root.Discs:FindFirstChild("Disc2") or s.root.Discs:GetChildren()[1]
		local before_ = disc.BackgroundColor3
		s.client:run(function()
			s.Theme.set("dark")
		end)
		s.world:advance(0.5)
		t.ok(disc.BackgroundColor3 ~= before_, "disc kept its colour")
	end)

	t.test("dots: slide to correct, cancel, resync, resize", function()
		for _, size in { PHONE, PC } do
			local s = stage("DotsAndBoxes", size, "light", 1)
			local ax, ay = lineMiddle(1)
			local bx, by = lineMiddle(13)
			s.client:drag({ at(s, ax, ay), at(s, bx, by) }, 0.2)
			t.eq(s.sent[#s.sent], { line = 13 }, "takes the line under the release")
			s.world:advance(1)
			s.act(2, { line = 1 })
			s.world:advance(1)
			local before = #s.sent
			tapLine(s, 1)
			t.ok(#s.sent == before or s.sent[#s.sent].line ~= 1, "drew a line twice")
			s.world:advance(1)
		end
		local s = stage("DotsAndBoxes", PHONE, "light", 1)
		s.client:drag({ at(s, lineMiddle(8)), at(s, 0.5, 1.2) }, 0.2)
		t.eq(#s.sent, 0, "released off the board")
		tapLine(s, 8)
		s.world:advance(1)
		t.eq(count(s.root.Lines, "Line"), 1)
		s.push({ { kind = "resync" } })
		s.world:advance(0.5)
		t.eq(count(s.root.Lines, "Line"), 1)
		s.client:run(function()
			s.area.Size = UDim2.fromOffset(300, 500)
		end)
		s.world:advance(0.2)
		t.near(s.root.AbsoluteSize.X, 300, 1)
		s.act(2, { line = 9 })
		s.world:advance(1)
		tapLine(s, 20)
		t.eq(s.sent[#s.sent], { line = 20 })
	end)

	t.test("a refused move is taken back and can be played again", function()
		local four = stage("FourInARow", PHONE, "light", 1)
		local dots = stage("DotsAndBoxes", PHONE, "light", 1)
		for _, case in
			{
				{
					s = four,
					holder = four.root.Discs,
					tap = function()
						tapColumn(four, 3)
					end,
				},
				{
					s = dots,
					holder = dots.root.Lines,
					tap = function()
						tapLine(dots, 7)
					end,
				},
			}
		do
			case.s.refuse = true
			case.tap()
			t.eq(#case.holder:GetChildren(), 1, "not drawn at once")
			case.s.world:advance(1)
			t.eq(#case.holder:GetChildren(), 0, "refused move still on the board")
			case.s.refuse = false
			case.tap()
			case.s.world:advance(1)
			t.eq(#case.holder:GetChildren(), 1)
			t.eq(#case.s.sent, 2)
		end
	end)

	t.test("dots: the line under the mouse is previewed", function()
		local s = stage("DotsAndBoxes", PC, "dark", 1)
		s.client:run(function()
			s.view.setTurn(false)
		end)
		local point = at(s, lineMiddle(13))
		s.client:drag({ point, point + Vector2.new(2, 3) }, 0.1)
		t.eq(#s.sent, 0)
		s.client:run(function()
			s.view.setTurn(true)
		end)
		s.world:advance(0.2)
		t.ok(s.root.Candidate.Visible, "no preview")
		s.client:shot("dots_hover_pc_dark")
	end)

	t.test("destroy leaves nothing behind", function()
		for _, game in { "FourInARow", "DotsAndBoxes" } do
			local s = stage(game, PHONE, "light", 1)
			s.client:run(function()
				s.view.destroy()
			end)
			t.eq(#s.area:GetChildren(), 0)
		end
	end)
end
