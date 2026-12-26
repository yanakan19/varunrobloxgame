-- Mounts the 8 Ball view on its own and plays it with real drags against the
-- real Rules.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(366, 560) }
local SMALL = { viewport = Vector2.new(360, 640), area = Vector2.new(328, 400) }
local PC = { viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(screen, seat, first, theme, prepare)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(1)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.Pool.Rules)
		local Physics = client:require(shared.Games.Pool.Physics)
		local View = client:require(scripts.Games.PoolView)
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, Physics = Physics, sent = {} }
		s.globals = globals
		s.state = Rules.new(1, first or seat)
		if prepare then
			prepare(s.state)
		end
		local queue, busy = {}, false

		local function pump()
			if busy then
				return
			end
			busy = true
			while queue[1] do
				local item = table.remove(queue, 1)
				s.view.update(item.state, item.events)
				s.view.setTurn(item.state.turn == seat and not item.state.done)
			end
			busy = false
		end
		-- a copy, as a RemoteEvent would send it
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
			table.insert(queue, { state = copy(Rules.view(s.state, seat)), events = copy(events) })
			globals.task.delay(0.1, pump)
		end
		function s.act(who, action)
			if s.refuse then
				return {}
			end
			t.ok(Rules.validate(s.state, who, action, 1), "view or test sent an illegal move")
			local events = Rules.apply(s.state, who, action, 1)
			s.push(events)
			return events
		end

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
			area.Name = "Area"
			area.BackgroundTransparency = 1
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = back
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = seat,
				state = copy(Rules.view(s.state, seat)),
				act = function(action)
					table.insert(s.sent, action)
					s.act(seat, action)
				end,
				now = function()
					return 1
				end,
			})
			s.view.setTurn(s.state.turn == seat)
		end)
		world:advance(0.2)

		function s.find(name)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.wait(seconds)
			world:advance(seconds)
		end
		function s.theme(name)
			client:run(function()
				Theme.set(name)
			end)
			world:advance(0.4)
		end
		s.theme(theme or "dark")

		-- table units to screen pixels
		function s.screen(x, y)
			local board = s.find("Board")
			local unit = board.AbsoluteSize.X / 122
			return board.AbsolutePosition + Vector2.new(x + 11, y + 11) * unit
		end
		function s.tap(x, y)
			local at = s.screen(x, y)
			client:drag({ at, at + Vector2.new(1, 0) }, 0.1)
		end
		-- pulls the slider down by `power` of its full pull
		function s.pull(power, during)
			local knob = s.find("Knob")
			local track = knob.Parent
			local from = knob.AbsolutePosition + knob.AbsoluteSize / 2
			local reach = math.max(80, track.AbsoluteSize.Y * 0.8)
			if during then
				client:run(function()
					s.globals.task.delay(0.5, during)
				end)
			end
			client:drag(
				{ from, from + Vector2.new(0, power * reach), from + Vector2.new(0, power * reach + 0.1) },
				if during then 1 else 0.2
			)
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

	local function checkLayout(s)
		for _, name in { "Board", "Racks", "Power", "MyRack", "TheirRack", "Knob" } do
			inside(s, s.find(name))
		end
		local board, power = s.find("Board"), s.find("Power")
		local mine, theirs = s.find("MyRack"), s.find("TheirRack")
		t.ok(power.AbsoluteSize.X >= 44, "slider too narrow")
		local left = board.AbsolutePosition.X
		local right = left + board.AbsoluteSize.X
		-- the players sit either side of the table, the pull under theirs
		t.ok(mine.AbsolutePosition.X + mine.AbsoluteSize.X <= left, "my rack over the table")
		t.ok(theirs.AbsolutePosition.X >= right, "their rack over the table")
		t.ok(right <= power.AbsolutePosition.X, "slider over table")
		t.ok(
			theirs.AbsolutePosition.Y + theirs.AbsoluteSize.Y <= power.AbsolutePosition.Y + 1,
			"rack under slider"
		)
		for i = 1, if s.find("Pocket1") then 6 else 0 do
			local hole = s.find("Pocket" .. i)
			local at, size = hole.AbsolutePosition, hole.AbsoluteSize
			local low = board.AbsolutePosition
			local high = low + board.AbsoluteSize
			t.ok(
				at.X >= low.X + 0.5
					and at.Y >= low.Y + 0.5
					and at.X + size.X <= high.X - 0.5
					and at.Y + size.Y <= high.Y - 0.5,
				`pocket {i} touches the edge of the frame`
			)
			t.near(size.X, s.find("Pocket1").AbsoluteSize.X, 0.5, "pockets of different sizes")
			t.near(size.X, size.Y, 0.5)
		end
	end

	-- a finished-looking mid game: some balls gone, groups decided
	local function midGame(state)
		state.broken, state.hand = true, false
		state.groups = { "solid", "stripe" }
		local spots = {
			[0] = { 52, 148 },
			[2] = { 20, 22 },
			[5] = { 76, 82 },
			[6] = { 30, 130 },
			[8] = { 60, 60 },
			[10] = { 82, 170 },
			[11] = { 44, 96 },
			[13] = { 14, 112 },
			[15] = { 66, 30 },
		}
		for i, ball in state.balls do
			local spot = spots[i - 1]
			ball.on = spot ~= nil
			if spot then
				ball.x, ball.y = spot[1], spot[2]
			end
		end
	end

	local PHONE_DARK = "pool_phone_"

	t.test("phone: place, aim, cancel, break, their shot", function()
		local s = stage(PHONE, 1, 1, "light")
		checkLayout(s)
		t.ok(s.find("Cue"), "no cue on my turn")
		s.client:shot(PHONE_DARK .. "start_light")
		s.theme("dark")
		s.client:shot(PHONE_DARK .. "start_dark")

		-- drag the white ball behind the line
		local from = s.screen(50, 150)
		s.client:drag({ from, s.screen(65, 170) }, 0.4)
		s.wait(0.2)
		local ball = s.find("Ball0")
		t.ok((ball.AbsolutePosition + ball.AbsoluteSize / 2 - s.screen(65, 170)).Magnitude < 3, "not moved")
		s.client:drag({ s.screen(65, 170), s.screen(65, 100) }, 0.3)
		s.wait(0.2)
		ball = s.find("Ball0")
		t.ok(ball.AbsolutePosition.Y + ball.AbsoluteSize.Y / 2 >= s.screen(0, 149).Y, "crossed the line")
		s.client:drag({ s.screen(65, 150), s.screen(50, 160) }, 0.3)
		s.wait(0.2)

		s.tap(50, 55) -- aim at the rack
		-- pull and go back to zero: no shot
		s.pull(0.02)
		s.wait(0.3)
		t.eq(#s.sent, 0)
		s.pull(1, function()
			s.client:shot(PHONE_DARK .. "pulling")
		end)
		t.eq(#s.sent, 1)
		t.ok(s.sent[1].power > 0.97)
		t.ok(math.abs(s.sent[1].cx - 50) < 1 and math.abs(s.sent[1].cy - 160) < 1)
		s.wait(0.5)
		s.client:shot(PHONE_DARK .. "break_moving")
		s.pull(0.5)
		t.eq(#s.sent, 1, "shot twice")
		s.wait(8)
		for i, b in s.state.balls do
			local frame = s.find("Ball" .. (i - 1))
			if b.on then
				local at = frame.AbsolutePosition + frame.AbsoluteSize / 2
				t.ok((at - s.screen(b.x, b.y)).Magnitude < 2, "view and rules disagree on ball " .. (i - 1))
			end
		end
		s.client:shot(PHONE_DARK .. "after_break")

		if s.state.turn == 1 then
			s.state.turn = 2
			s.push({})
			s.wait(0.5)
		end
		t.ok(not s.find("Cue"), "cue out on their turn")
		s.act(2, s.Rules.timeout(s.state, 2))
		s.wait(0.45)
		s.client:shot(PHONE_DARK .. "their_aim")
		s.wait(8)
		s.client:shot(PHONE_DARK .. "after_theirs")
	end)

	t.test("phone mid game: aim guide, potting, the end", function()
		for _, theme in { "light", "dark" } do
			local s = stage(PHONE, 1, 1, theme, midGame)
			checkLayout(s)
			-- straight at the 2 in the top left pocket
			s.tap(24, 30)
			s.client:shot("pool_mid_" .. theme)
		end
		local s = stage(PHONE, 1, 1, "dark", function(state)
			midGame(state)
			for i, ball in state.balls do
				ball.on = i == 1 or i == 9 or i == 11
			end
			state.balls[1].x, state.balls[1].y = 40, 40
			state.balls[9].x, state.balls[9].y = 20, 20
		end)
		s.tap(20, 20)
		s.client:shot("pool_mid_eight")
		s.pull(0.55)
		s.wait(0.55)
		s.client:shot("pool_sinking")
		s.wait(5)
		t.eq(s.state.winner, 1)
		t.ok(not s.find("Cue"))
		s.client:shot("pool_end")
		t.ok(not s.find("Knob"), "slider still out after the end")
		s.client:run(s.view.destroy)
		t.eq(#s.area:GetChildren(), 0)
	end)

	t.test("pc and small phone: seat 2, resync, resize", function()
		local s = stage(PC, 2, 2, "light", midGame)
		checkLayout(s)
		s.tap(80, 172)
		s.client:shot("pool_pc_light")
		s.theme("dark")
		s.client:shot("pool_pc_dark")
		s.refuse = true
		s.pull(0.6)
		t.eq(#s.sent, 1)
		s.wait(0.4)
		s.push({ { kind = "resync" } })
		s.wait(0.3)
		t.ok(s.find("Cue"), "input should come back after a resync")
		s.refuse = false
		s.pull(0.4)
		s.wait(1)
		s.client:shot("pool_pc_moving")
		s.wait(7)
		s.client:shot("pool_pc_after")

		local small = stage(SMALL, 1, 1, "light", midGame)
		checkLayout(small)
		small.client:shot("pool_small")
		small.client:run(function()
			small.area.Size = UDim2.fromOffset(358, 560)
		end)
		small.wait(0.3)
		checkLayout(small)
		local big = stage(PC, 1, 1, "light")
		checkLayout(big)
		big.client:shot("pool_pc_start")
	end)

	-- runs until the note over the table says `text`
	local function noteSays(s, text)
		for _ = 1, 100 do
			s.wait(0.1)
			local note = s.find("Note")
			if note and note.Text == text then
				inside(s, note)
				return
			end
		end
		error("no note saying " .. text)
	end

	t.test("messages: foul, ball in hand, group", function()
		for _, theme in { "light", "dark" } do
			local s = stage(PHONE, 1, 1, theme, midGame)
			s.tap(95, 140) -- at nothing
			s.pull(0.1)
			noteSays(s, "Foul: No ball hit")
			s.wait(0.2)
			s.client:shot("pool_msg_foul_" .. theme)

			local hand = stage(PHONE, 1, 2, theme, midGame)
			hand.act(2, { x = 1, y = 0, power = 0.05 })
			noteSays(hand, "Foul! Your ball in hand")
			hand.wait(0.3)
			t.eq(hand.find("Hint").Text, "Drag the white ball to place it")
			hand.client:shot("pool_msg_hand_" .. theme)

			local open = stage(PHONE, 1, 1, theme, function(state)
				midGame(state)
				state.groups = { "", "" }
				state.balls[1].x, state.balls[1].y = 40, 40
				state.balls[11].x, state.balls[11].y = 20, 20
				state.balls[3].x, state.balls[3].y = 80, 40
			end)
			open.tap(20, 20)
			open.pull(0.45)
			noteSays(open, "You are stripes")
			open.wait(0.2)
			open.client:shot("pool_msg_group_" .. theme)
		end
	end)
end
