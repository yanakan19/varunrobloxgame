-- Mounts the Cup Pong view on its own and plays it with real flicks against the
-- real Rules.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local SMALL = { viewport = Vector2.new(360, 640), area = Vector2.new(328, 400) }
local PC = { viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(screen, seat, first, theme, mode, prepare, reducedMotion)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({
			UserId = 7,
			Name = "Tester",
			viewport = screen.viewport,
			reducedMotion = reducedMotion,
		})
		world:advance(1)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.CupPong.Rules)
		local Physics = client:require(shared.Games.CupPong.Physics)
		local View = client:require(scripts.Games[if mode == "aim" then "CupPongAimView" else "CupPongView"])
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, Physics = Physics, sent = {} }
		s.globals = globals
		s.state = Rules.new(1, first or seat)
		if prepare then
			prepare(s.state, Rules)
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
			local now = world:now() -- cups that are closing up take no throw
			t.ok(Rules.validate(s.state, who, action, now), "view or test sent an illegal move")
			local events = Rules.apply(s.state, who, action, now)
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
		function s.cups(owner)
			return #client:findAll(function(x)
				return x:IsDescendantOf(s.area) and string.match(x.Name, "^Cup" .. owner .. "_") ~= nil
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

		function s.centre(instance)
			return instance.AbsolutePosition + instance.AbsoluteSize / 2
		end
		-- A flick of a given speed (play-area heights a second) and slant.
		function s.flick(speed, slant, seconds)
			seconds = seconds or 0.15
			local from = s.centre(s.find("Ball"))
			local rise = speed * s.area.AbsoluteSize.Y * seconds
			client:drag({ from, from + Vector2.new(rise * slant, -rise) }, seconds)
		end
		-- The flick that sends the ball into cup `index` of the other rack.
		function s.flickAt(index)
			local cup = s.state.racks[3 - seat][index]
			local x, y = Physics.flickAt(cup.x, cup.y)
			local low, high = 0.2, 3.8
			for _ = 1, 40 do
				local mid = (low + high) / 2
				local u = math.clamp((mid - 2) / 1.8, -1, 1)
				if 0.5 + 0.25 * u + 0.25 * u * u * u < y then
					low = mid
				else
					high = mid
				end
			end
			s.flick(low, x / 1.8)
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

	local function firstUp(s, owner)
		for i, cup in s.state.racks[owner] do
			if cup.up then
				return i
			end
		end
		return nil
	end

	local MISS = { x = 1, y = 0 }

	t.test("phone: cancel, throw, opponent, balls back, rerack, end", function()
		local s = stage(PHONE, 1, 1, "light")
		t.eq(s.cups(1), 10)
		t.eq(s.cups(2), 10)
		t.ok(s.find("Ball"), "no ball to flick")
		t.ok(s.find("FlickZone").AbsoluteSize.Y >= 200)
		t.eq(s.find("Left").Text, "2 throws left")
		for _, child in
			s.client:findAll(function(x)
				return x:IsDescendantOf(s.area) and string.match(x.Name, "^Cup") ~= nil
			end)
		do
			inside(s, child)
		end
		inside(s, s.find("Ball"))
		s.client:shot("cuppong_phone_start_light")
		s.theme("dark")
		t.ok(s.find("Ball").BackgroundColor3.R > 0.9, "ball should stay white in dark")
		s.client:shot("cuppong_phone_start_dark")

		-- too gentle, and downwards: the ball comes back and nothing is spent
		local home = s.centre(s.find("Ball"))
		s.client:run(function()
			s.globals.task.delay(0.7, function()
				t.ok(s.find("Aim3"), "no aim hint while holding")
				s.client:shot("cuppong_phone_aiming")
			end)
		end)
		s.client:drag({ home, home + Vector2.new(8, 24), home + Vector2.new(12, 0) }, 1)
		s.wait(0.4)
		t.ok(not s.find("Aim3"), "aim hint left behind")
		s.flick(0.2, 0, 0.3)
		s.wait(0.4)
		s.client:drag({ home, home + Vector2.new(0, 60) }, 0.2)
		s.wait(0.4)
		t.eq(#s.sent, 0)
		t.near(s.centre(s.find("Ball")).Y, home.Y, 2)
		-- a flick that stops before letting go is not a throw either
		s.client:drag({ home, home + Vector2.new(0, -90), home + Vector2.new(0, -90.5) }, 1.2)
		s.wait(0.4)
		t.eq(#s.sent, 0, "threw after the finger had stopped")

		s.flickAt(6)
		t.eq(#s.sent, 1)
		local x, y = s.Physics.flickAt(s.state.racks[2][6].x, s.state.racks[2][6].y)
		t.near(s.sent[1].x, x, 0.03)
		t.near(s.sent[1].y, y, 0.02)
		t.eq(s.find("Left").Text, "1 throw left")
		s.wait(0.45)
		s.client:shot("cuppong_phone_flight_mine")
		-- cannot throw while one is in the air
		s.client:drag({ home, home + Vector2.new(0, -140) }, 0.15)
		t.eq(#s.sent, 1, "threw twice")
		s.wait(0.65)
		s.client:shot("cuppong_phone_splash")
		s.wait(4)
		t.eq(s.cups(2), 9)

		s.flickAt(firstUp(s, 2))
		s.wait(5.5)
		t.eq(s.cups(2), 8)
		t.eq(s.state.turn, 1, "two hits bring the balls back")
		t.eq(s.find("Left").Text, "2 throws left")
		s.flickAt(firstUp(s, 2))
		s.wait(5.5)
		s.flickAt(firstUp(s, 2))
		s.wait(1.6)
		s.client:shot("cuppong_phone_rerack_moving")
		s.wait(4.5)
		t.eq(s.state.turn, 2)
		t.eq(s.cups(2), 6)
		s.client:shot("cuppong_phone_rerack")

		-- their turn: the ball comes from the far end
		t.ok(not s.find("Ball"), "my ball is out on their turn")
		local cup = s.state.racks[1][8]
		local ax, ay = s.Physics.flickAt(cup.x, cup.y)
		s.act(2, { x = ax, y = ay })
		s.wait(0.5)
		inside(s, s.find("Ball"))
		s.client:shot("cuppong_phone_flight_theirs_early")
		local early = s.centre(s.find("Ball")).Y
		s.wait(0.5)
		t.ok(s.centre(s.find("Ball")).Y > early, "their ball should come towards me")
		s.client:shot("cuppong_phone_flight_theirs")
		s.wait(4.5)
		t.eq(s.cups(1), 9)
		t.eq(s.find("Left").Text, "1 throw left")
		s.act(2, MISS)
		s.wait(5.5)
		t.eq(s.state.turn, 1)
		t.ok(s.find("Ball"), "no ball for my turn")
		s.client:shot("cuppong_phone_after_hits")
		s.theme("light")
		s.client:shot("cuppong_phone_after_hits_light")

		-- finish it
		for _ = 1, 20 do
			if s.Rules.result(s.state) then
				break
			end
			if s.state.turn == 1 then
				s.flickAt(firstUp(s, 2))
			else
				s.act(2, MISS)
			end
			s.wait(7.5)
		end
		t.ok(s.Rules.result(s.state), "match did not end")
		t.eq(s.cups(2), 0)
		t.ok(not s.find("Ball"))
		s.client:shot("cuppong_phone_end")
		local sent = #s.sent
		s.client:drag({ home, home + Vector2.new(0, -140) }, 0.15)
		t.eq(#s.sent, sent, "threw after the end")
		s.client:run(s.view.destroy)
		t.eq(#s.area:GetChildren(), 0)
	end)

	t.test("pc: mouse flicks, a timeout throw, resync mid-flight, seat 2", function()
		local s = stage(PC, 2, 2, "dark")
		t.eq(s.cups(1), 10)
		s.client:shot("cuppong_pc_start_dark")
		s.flick(2, 0.05)
		t.eq(#s.sent, 1)
		t.near(s.sent[1].y, 0.5, 0.02)
		t.near(s.sent[1].x, 0.09, 0.02)
		s.wait(0.5)
		s.client:shot("cuppong_pc_flight")
		s.wait(5.5)
		t.eq(s.find("Left").Text, "1 throw left")

		-- the server refuses the next one while the ball is in the air
		s.refuse = true
		local cups = s.cups(1)
		s.flickAt(firstUp(s, 1))
		t.eq(#s.sent, 2)
		s.wait(0.4)
		s.push({ { kind = "resync" } })
		s.wait(0.2)
		t.eq(s.cups(1), cups)
		t.eq(s.find("Left").Text, "1 throw left")
		t.ok(s.find("Ball"), "input should come back after a resync")
		s.wait(4.5)
		t.eq(s.cups(1), cups, "the abandoned throw still took a cup")
		s.refuse = false

		s.state = s.Rules.new(1, 2)
		s.push({ { kind = "resync" } })
		s.wait(0.5)
		t.eq(s.cups(1), 10)
		s.flickAt(1)
		s.wait(5.5)
		t.eq(#s.sent, 3)
		t.eq(s.cups(1), 9)

		-- the clock ran out: the server throws for us
		s.act(2, s.Rules.timeout(s.state, 2))
		s.wait(5.5)
		t.eq(s.state.turn, 1)
		t.ok(not s.find("Ball"))
		s.theme("light")
		s.act(1, { x = 0.02, y = 0.5 })
		s.wait(0.6)
		s.client:shot("cuppong_pc_flight_theirs_light")
		-- the whole arc stays on screen
		for _ = 1, 20 do
			s.wait(0.05)
			local ball = s.find("Ball")
			if ball then
				inside(s, ball)
			end
		end
		s.wait(4)
		s.client:shot("cuppong_pc_after_light")
	end)

	-- Aim mode ----------------------------------------------------------------

	local SWEEP = 1.1

	local function press(s, from, to, seconds)
		s.client:drag({ from, to or from }, seconds or 0.05)
	end

	local function aimOf(s, index)
		local cup = s.state.racks[3 - 1][index]
		return s.Physics.flickAt(cup.x, cup.y)
	end

	-- Drags sideways until the aim is `x`, then lets go to lock it.
	local function drag(s, x)
		local from = s.centre(s.find("Ball"))
		local current = s.aim or 0
		local way = if x > current then 1 else -1
		-- the first pixels of a drag only tell it apart from a tap
		local reach = (x - current) / 1.4 * s.area.AbsoluteSize.X
		s.client:drag({ from, from + Vector2.new(way * 10, 0), from + Vector2.new(way * 10 + reach, 0) }, 0.2)
		s.aim = x
	end

	-- Taps when the marker should be at `power` on its first run up.
	local function stopAt(s, power)
		local from = s.centre(s.find("Ball"))
		local marker = s.find("Marker")
		local bar = s.find("PowerBar")
		for _ = 1, 600 do
			local at = 1 - marker.Position.Y.Scale
			if at >= power - 0.008 and at <= power + 0.03 then
				break
			end
			s.wait(1 / 120)
		end
		t.ok(bar.Visible)
		press(s, from, from, 0.02)
	end

	t.test("aim: drag to aim, stop the bar, re-aim, keys, timeout", function()
		local s = stage(PHONE, 1, 1, "light", "aim")
		local zone = s.find("AimZone")
		t.ok(zone and zone.AbsoluteSize.Y >= 400, "no aim zone")
		t.ok(not s.find("PowerBar"), "bar before aiming")
		t.ok(s.find("Aim4"), "no aim guide")
		t.eq(s.find("Hint").Text, "Drag left or right to aim")
		s.client:shot("cuppong_aim_phone_start_light")
		s.theme("dark")
		s.client:shot("cuppong_aim_phone_start_dark")

		local straight = s.find("Aim7").AbsolutePosition.X
		local from = s.centre(s.find("Ball"))
		s.client:run(function()
			s.globals.task.delay(0.6, function()
				s.client:shot("cuppong_aim_phone_aiming")
			end)
		end)
		s.client:drag({ from, from + Vector2.new(10, 0), from + Vector2.new(70, 0) }, 0.8)
		t.ok(s.find("Aim7").AbsolutePosition.X > straight + 10, "guide did not swing")
		t.ok(s.find("PowerBar"), "letting go did not start the bar")
		t.eq(#s.sent, 0)
		inside(s, s.find("PowerBar"))
		inside(s, s.find("Marker"))
		inside(s, s.find("PowerLabel"))
		s.wait(0.3)
		local low = 1 - s.find("Marker").Position.Y.Scale
		s.wait(0.3)
		t.ok(1 - s.find("Marker").Position.Y.Scale > low + 0.2, "bar not moving")
		s.client:shot("cuppong_aim_phone_power_dark")

		-- dragging again cancels the bar and re-aims
		s.client:run(function()
			s.globals.task.delay(0.4, function()
				t.ok(not s.find("PowerBar"), "bar kept running while re-aiming")
			end)
		end)
		s.client:drag({ from, from + Vector2.new(-10, 0), from + Vector2.new(-80, 0) }, 0.6)
		t.ok(s.find("PowerBar"), "bar should restart")
		t.ok(s.find("Aim7").AbsolutePosition.X < straight + 1)
		t.eq(#s.sent, 0)

		-- a tap stops it where it is
		s.wait(0.55)
		press(s, from)
		t.eq(#s.sent, 1)
		t.ok(math.abs(s.sent[1].y - 0.55 / SWEEP) < 0.08, "power " .. s.sent[1].y)
		t.ok(not s.find("PowerBar"))
		s.wait(0.4)
		s.client:shot("cuppong_aim_phone_flight")
		s.wait(5)

		-- a measured throw goes in
		s.aim = s.sent[1].x
		local x, y = aimOf(s, 6)
		local before = s.cups(2)
		drag(s, x)
		stopAt(s, y)
		t.eq(#s.sent, 2)
		t.near(s.sent[2].x, x, 0.03)
		t.near(s.sent[2].y, y, 0.05)
		s.wait(0.9)
		s.client:shot("cuppong_aim_phone_hit")
		s.wait(5)
		t.ok(s.cups(2) <= before)

		-- their turn: no guide, no bar, presses do nothing
		if s.state.turn == 1 then
			s.state.turn = 2
			s.state.thrown = 0
			s.push({})
			s.wait(0.3)
		end
		t.ok(not s.find("Aim4") and not s.find("PowerBar"))
		local sent = #s.sent
		press(s, from)
		s.client:key(s.globals.Enum.KeyCode.Space)
		s.wait(0.2)
		t.eq(#s.sent, sent)
		s.act(2, MISS)
		s.wait(5.5)
		s.act(2, MISS)
		s.wait(5.5)

		-- the clock runs out with the bar running
		press(s, from)
		t.ok(s.find("PowerBar"))
		s.act(1, s.Rules.timeout(s.state, 1))
		s.wait(5.5)
		t.eq(s.find("Left").Text, "1 throw left")

		s.push({ { kind = "resync" } })
		s.wait(0.3)
		t.ok(not s.find("PowerBar"))
		s.client:run(s.view.destroy)
		t.eq(#s.area:GetChildren(), 0)
	end)

	t.test("aim: keyboard on a PC", function()
		local s = stage(PC, 1, 1, "dark", "aim")
		s.client:shot("cuppong_aim_pc_start_dark")
		local straight = s.find("Aim7").AbsolutePosition.X
		for _ = 1, 4 do
			s.client:key(s.globals.Enum.KeyCode.Right)
		end
		t.ok(s.find("Aim7").AbsolutePosition.X > straight)
		s.client:key(s.globals.Enum.KeyCode.Left)
		s.client:key(s.globals.Enum.KeyCode.Space)
		t.ok(s.find("PowerBar"))
		s.wait(0.5)
		s.client:shot("cuppong_aim_pc_power")
		s.client:key(s.globals.Enum.KeyCode.Space)
		t.eq(#s.sent, 1)
		t.near(s.sent[1].x, 0.075, 0.001)
		s.wait(5.5)
		s.theme("light")
		s.client:key(s.globals.Enum.KeyCode.Space)
		s.wait(0.4)
		s.client:shot("cuppong_aim_pc_power_light")
		inside(s, s.find("PowerBar"))
	end)

	t.test("aim: small phone", function()
		local s = stage(SMALL, 2, 2, "light", "aim")
		local from = s.centre(s.find("Ball"))
		press(s, from)
		s.wait(0.4)
		inside(s, s.find("PowerBar"))
		s.client:shot("cuppong_aim_small_power")
	end)

	t.test("aim: the bar runs up and down, and a hit sinks the cup", function()
		local s = stage(PHONE, 1, 1, "dark", "aim")
		local from = s.centre(s.find("Ball"))
		press(s, from)
		local at = {}
		for i = 1, 5 do
			s.wait(SWEEP / 2)
			at[i] = 1 - s.find("Marker").Position.Y.Scale
		end
		t.ok(at[1] > 0.3 and at[1] < 0.7 and at[2] > 0.95 and at[4] < 0.05, "not a sweep")
		press(s, from)
		s.wait(5.5)
		press(s, from)
		local _, y = aimOf(s, 9)
		-- wait for the marker to come up past the row, then stop it
		s.wait(0.05)
		stopAt(s, y)
		local cups = s.cups(2)
		s.wait(1.75)
		s.client:shot("cuppong_aim_phone_sinking")
		s.wait(4.5)
		t.eq(s.cups(2), cups - 1, "a throw down the middle missed")
	end)

	t.test("resizing mid-flight keeps everything in place", function()
		local s = stage(SMALL, 1, 1, "light")
		s.client:shot("cuppong_small_start")
		s.flickAt(6)
		s.wait(0.3)
		s.client:run(function()
			s.area.Size = UDim2.fromOffset(358, 560)
		end)
		s.wait(0.3)
		s.client:shot("cuppong_resized_flight")
		s.wait(5)
		t.eq(s.cups(2), 9)
		for _, child in
			s.client:findAll(function(x)
				return x:IsDescendantOf(s.area) and string.match(x.Name, "^Cup") ~= nil
			end)
		do
			inside(s, child)
		end
		inside(s, s.find("Ball"))
		inside(s, s.find("Throws"))
	end)

	-- Re-racking -------------------------------------------------------------

	-- Leaves `count` cups in `owner`'s rack, where a rack of `shape` had them.
	local function thin(owner: number, count: number, shape: number)
		return function(state, Rules)
			local spots = Rules.layout(shape)
			for i, cup in state.racks[owner] do
				cup.up = i <= count
				if cup.up then
					cup.x, cup.y = spots[i].x, spots[i].y
				end
			end
			state.tightened[owner] = shape
		end
	end

	-- The cups on screen stand where the rules have them: same order across.
	local function matches(s, owner: number, seat: number)
		local shown = {}
		for i, cup in s.state.racks[owner] do
			local art = s.find(`Cup{owner}_{i}`)
			t.eq(art ~= nil, cup.up, `cup {owner}_{i}`)
			if cup.up then
				table.insert(
					shown,
					{ x = if owner == seat then -cup.x else cup.x, at = art.AbsolutePosition }
				)
			end
		end
		for _, a in shown do
			for _, b in shown do
				if a.x < b.x - 0.5 then
					t.ok(a.at.X < b.at.X, "cups drawn in the wrong places")
				end
			end
		end
		if #shown == 2 then
			t.near(shown[1].at.Y, shown[2].at.Y, 1, "two cups should sit side by side")
		end
	end

	for _, seat in { 1, 2 } do
		for _, still in { false, true } do
			local how = if still then "less movement" else "moving"
			t.test(`the ball and the re-rack can be followed, {how}`, function()
				local s = stage(PHONE, 1, 2, "dark", nil, thin(1, 4, 6), still)
				local cup = s.state.racks[1][firstUp(s, 1)]
				local x, y = s.Physics.flickAt(cup.x, cup.y)
				local events = s.act(2, { x = x, y = y })
				t.ok(
					events[1].pause >= s.Rules.playTime(events[1].time) + 0.7,
					"the clock runs during the flight"
				)
				t.ok(events[2].pause >= 1.8, "the clock runs during the re-rack")
				local flying, noted, places = 0, 0, {}
				for _ = 1, 140 do
					s.wait(0.05)
					if s.find("Ball") and noted == 0 then
						flying += 0.05
					end
					if s.find("Reracking") then
						noted += 0.05
						local where = {}
						for i = 1, 10 do
							local art = s.find(`Cup1_{i}`)
							if art then
								table.insert(where, tostring(art.AbsolutePosition))
							end
						end
						places[table.concat(where, " ")] = true
					end
				end
				if not still then
					t.ok(
						flying >= events[1].time / 0.65,
						`the ball was in the air {flying}s of {events[1].time}s`
					)
				end
				t.ok(noted >= 1.8, "the note lasted " .. noted)
				local seen = 0
				for _ in places do
					seen += 1
				end
				if still then
					t.ok(seen <= 3, "cups moved with less movement: " .. seen)
				else
					t.ok(seen >= 10, "cups jumped to their places: " .. seen)
				end
			end)
		end

		t.test(`seat {seat}: four to two in one turn, then one, with a quick next throw`, function()
			local owner = 3 - seat
			local s = stage(PHONE, seat, seat, "light", nil, thin(owner, 4, 6))
			local home = s.centre(s.find("Ball"))
			s.flickAt(1)
			t.eq(#s.sent, 1)
			-- the ball has landed and the cups are moving: nothing can be thrown
			for _ = 1, 100 do
				s.wait(0.05)
				if s.find("Reracking") then
					break
				end
			end
			t.ok(s.find("Reracking"), "no re-rack after the first ball")
			t.ok(not s.find("Ball"), "ball offered while the cups move")
			s.client:drag({ home, home + Vector2.new(0, -140) }, 0.15)
			t.eq(#s.sent, 1, "threw into moving cups")
			s.wait(2.4)
			t.eq(s.cups(owner), 3)
			matches(s, owner, seat)

			s.flickAt(firstUp(s, owner))
			s.wait(6)
			t.eq(s.cups(owner), 2)
			matches(s, owner, seat)
			t.eq(s.find("Left").Text, "2 throws left", "balls back")
			s.client:shot(`cuppong_two_left_seat{seat}`)

			s.flickAt(firstUp(s, owner))
			s.wait(6)
			t.eq(s.cups(owner), 1)
			matches(s, owner, seat)
		end)

		t.test(`seat {seat}: their ball tightens my rack, and a rejoin shows it`, function()
			local s = stage(PHONE, seat, 3 - seat, "dark", nil, thin(seat, 3, 3))
			local function theirs()
				local cup = s.state.racks[seat][firstUp(s, seat)]
				local x, y = s.Physics.flickAt(cup.x, cup.y)
				s.act(3 - seat, { x = x, y = y })
				s.wait(6.5)
			end
			theirs()
			t.eq(s.cups(seat), 2)
			matches(s, seat, seat)
			theirs() -- the second ball of their turn: balls back too
			t.eq(s.cups(seat), 1)
			matches(s, seat, seat)

			-- joining again part way through draws the racks as they now stand
			local again = stage(PHONE, seat, seat, "light", nil, thin(seat, 2, 2))
			t.eq(again.cups(seat), 2)
			matches(again, seat, seat)
		end)

		t.test(`seat {seat}: aim mode waits for the cups too`, function()
			local owner = 3 - seat
			local s = stage(PHONE, seat, seat, "dark", "aim", thin(owner, 4, 6))
			local from = s.centre(s.find("Ball"))
			local cup = s.state.racks[owner][1]
			local x, y = s.Physics.flickAt(cup.x, cup.y)
			s.act(seat, { x = x, y = y }) -- as the clock would
			for _ = 1, 100 do
				s.wait(0.05)
				if s.find("Reracking") then
					break
				end
			end
			t.ok(s.find("Reracking"))
			s.client:drag({ from, from }, 0.05)
			s.client:key(s.globals.Enum.KeyCode.Space)
			t.ok(not s.find("PowerBar"), "aiming while the cups move")
			s.wait(2.4)
			s.client:drag({ from, from }, 0.05)
			t.ok(s.find("PowerBar"), "no throw once they stand still")
		end)
	end
end
