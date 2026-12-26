-- Mounts the Mini Golf view on its own and putts with real drags against the
-- real Rules, then plays it in the app.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local PC = { viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

-- How to Play opens on a first game; MatchFrame.spec covers it.
local function seenHowTo(c)
	c:run(function()
		local Store = c:require(c.ctx.playerScripts.Client.Core.Store)
		local settings = table.clone(Store.get("settings"))
		settings.howToSeen = setmetatable({}, {
			__index = function()
				return true
			end,
		})
		Store.set("settings", settings)
	end)
end

-- The home screen scrolls down, and its rows sideways.
local function reveal(world, card)
	local scroll = card.Parent
	while scroll do
		if scroll:IsA("ScrollingFrame") then
			local at = card.AbsolutePosition - scroll.AbsolutePosition
			local past = at + card.AbsoluteSize - scroll.AbsoluteSize
			scroll.CanvasPosition += Vector2.new(math.max(0, past.X + 8), math.max(0, past.Y + 80))
			world:advance(0.2)
		end
		scroll = scroll.Parent
	end
end

return function(t)
	local function stage(screen, seed, options, theme)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(1)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.MiniGolf.Rules)
		local Cpu = client:require(shared.Games.MiniGolf.Cpu)
		local Physics = client:require(shared.Games.MiniGolf.Physics)
		local Holes = client:require(shared.Games.MiniGolf.Holes)
		local Rng = client:require(shared.Rng)
		local View = client:require(scripts.Games.MiniGolfView)
		local Theme = client:require(scripts.Ui.Theme)

		local s =
			{ world = world, client = client, Rules = Rules, Physics = Physics, Holes = Holes, sent = {} }
		s.state = Rules.new(seed, 1, options)
		local queue, busy, started = {}, false, 0
		local function now()
			return world:now() - started
		end
		s.now = now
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
		function s.push(events)
			table.insert(queue, { state = copy(Rules.view(s.state, 1)), events = copy(events) })
			globals.task.delay(0.1, pump)
		end
		function s.act(who, action)
			t.ok(Rules.validate(s.state, who, action, now()), "view or test sent an illegal putt")
			local events = Rules.apply(s.state, who, action, now())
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
			started = world:now()
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = copy(Rules.view(s.state, 1)),
				act = function(action)
					table.insert(s.sent, action)
					s.act(1, action)
				end,
				now = now,
			})
			s.view.setTurn(true)
		end)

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
		function s.shot(name)
			client:shot("minigolf_" .. name)
		end
		s.theme(theme or "dark")

		-- Where to press and let go for a given putt.
		function s.gesture(action)
			local field = s.find("Course")
			local full = math.clamp(field.AbsoluteSize.Y * 0.36, 90, 170)
			local length = 16 + (full - 16) * action.power
			local from = s.area.AbsolutePosition + s.area.AbsoluteSize / 2
			return from, from - Vector2.new(action.x, action.y) * length
		end
		function s.putt(action)
			local from, to = s.gesture(action)
			client:drag({ from, to }, 0.2)
		end
		local rng = Rng.new(5)
		-- What a CPU of this level would do now.
		function s.pick(seat, level)
			local action
			client:run(function()
				local _, chosen = Cpu.next(s.state, seat, level or "hard", rng, now())
				action = chosen
			end)
			world:advance(1)
			return action
		end
		return s
	end

	local function holeId(s, name)
		for id, hole in s.Holes.list do
			if hole.name == name then
				return id
			end
		end
		error("no hole " .. name)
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

	local function centre(instance)
		return instance.AbsolutePosition + instance.AbsoluteSize / 2
	end

	local function match(screen, name, theme)
		return function()
			local s = stage(screen, 3, nil, theme)
			for _, part in { "Course", "Title", "Detail", "Strokes", "Rival", "Ball", "Ghost" } do
				inside(s, s.find(part))
			end
			s.shot(name .. "_start")
			s.theme(if theme == "dark" then "light" else "dark")
			s.shot(name .. "_start_other")
			s.theme(theme)

			-- a short pull is taken back
			local from = centre(s.find("Course"))
			s.client:drag({ from, from + Vector2.new(0, 60), from + Vector2.new(0, 4) }, 0.6)
			s.wait(0.2)
			t.eq(#s.sent, 0, "cancelled pull still putted")

			local action = s.pick(1)
			local a, b = s.gesture(action)
			s.client:run(function()
				s.client.ctx.globals.task.delay(0.5, function()
					t.ok(s.find("Shaft"), "no arrow while pulling")
					s.shot(name .. "_aim")
				end)
			end)
			s.client:drag({ a, b, b }, 0.8)
			t.eq(#s.sent, 1)
			t.near(s.sent[1].x, action.x, 0.02)
			t.near(s.sent[1].y, action.y, 0.02)
			t.near(s.sent[1].power, action.power, 0.02)
			s.wait(0.35)
			s.shot(name .. "_rolling")
			-- nothing can be hit while it rolls
			s.putt({ x = 0, y = -1, power = 0.5 })
			t.eq(#s.sent, 1, "putted a rolling ball")

			-- the other player putts: their ghost moves
			local before = centre(s.find("Ghost"))
			s.act(2, s.pick(2, "medium"))
			s.wait(0.6)
			t.ok((centre(s.find("Ghost")) - before).Magnitude > 4, "ghost did not move")
			s.shot(name .. "_ghost")
			s.wait(7)

			-- play my three holes out
			local banner = false
			for _ = 1, 30 do
				if s.Rules.done(s.state, 1) then
					break
				end
				s.putt(s.pick(1))
				for _ = 1, 16 do
					s.wait(0.5)
					if not banner and s.find("Banner") and s.find("Banner").Text ~= "Splash! +1" then
						banner = true
						s.shot(name .. "_holed")
					end
				end
				if s.state.hole[1] == 2 and s.state.strokes[1] == 0 then
					s.shot(name .. "_hole2")
				end
			end
			t.ok(banner, "no banner for a finished hole")
			t.ok(s.Rules.done(s.state, 1), "did not finish")
			s.wait(3)
			t.ok(string.find(s.find("Status").Text, "watching"), "not watching them")
			s.shot(name .. "_waiting")
			local sent = #s.sent
			s.putt({ x = 0, y = -1, power = 0.5 })
			t.eq(#s.sent, sent, "putted after finishing")

			for _ = 1, 30 do
				if s.Rules.done(s.state, 2) then
					break
				end
				s.act(2, s.pick(2, "medium"))
				s.wait(8)
			end
			t.ok(s.Rules.result(s.state), "match did not end")
			s.shot(name .. "_end")
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end
	end

	t.test("phone match", match(PHONE, "phone", "light"))
	t.test("pc match", match(PC, "pc", "dark"))

	t.test("solo: no opponent anywhere, time up, resync", function()
		local s = stage(PHONE, 11, { solo = true }, "dark")
		t.ok(not s.find("Rival"), "solo shows an opponent")
		t.ok(not s.find("Ghost"), "solo shows a ghost")
		s.shot("solo_start")
		s.putt({ x = 0.3, y = -0.954, power = 0.6 })
		s.wait(0.4)
		s.push({ { kind = "resync" } })
		s.wait(8)
		t.eq(s.find("Strokes").Text, "1 stroke")
		s.putt({ x = 0, y = -1, power = 0.2 })
		t.eq(#s.sent, 2, "input did not come back after a resync")
		s.wait(8)
		s.push(s.Rules.finish(s.state, 180))
		s.wait(0.5)
		t.eq(s.find("Banner").Text, "Time!")
		s.shot("solo_time")
	end)

	t.test("every hole draws, in both themes", function()
		local s = stage(PHONE, 1, { solo = true }, "light")
		local names = {
			"Camber",
			"Beach",
			"Pinball",
			"The Fork",
			"Zigzag",
			"Shutter",
			"Uphill",
			"Keep",
			"Moat",
			"Creek",
		}
		for i, name in names do
			s.state = s.Rules.new(1, 1, { solo = true })
			local id = holeId(s, name)
			s.state.course[1] = { id = id, mirror = false }
			local tee = s.Rules.hole(s.state, 1).tee
			s.state.ball = { { x = tee.x, y = tee.y }, { x = tee.x, y = tee.y } }
			s.push({ { kind = "resync" } })
			s.wait(0.4)
			-- the name shows once a putt has been made
			t.ok(s.find("Title").Text ~= "", name)
			if i == 6 then
				s.theme("dark")
			end
			s.shot("hole_" .. string.gsub(name, " ", ""))
		end
	end)

	t.test("practice in the app, through to the result", function()
		for _, viewport in { PHONE.viewport, PC.viewport } do
			local wide = viewport.X > 700
			local world = t.World.new()
			local server = world:startServer()
			local a = server:join({ UserId = 1, Name = "Alice", viewport = viewport })
			world:advance(3)
			seenHowTo(a)
			local function tap(name, settle)
				local found = a:find({ Name = name, ClassName = "TextButton" })
					or a:find({ Text = name, ClassName = "TextButton" })
				t.ok(found, "no button " .. name .. "\n" .. a:tree())
				reveal(world, found)
				a:tap(found)
				world:advance(settle or 0.8)
			end
			local card = a:find({ Name = "MiniGolf", ClassName = "TextButton" })
			if not card then
				for _, scroll in a:findAll({ ClassName = "ScrollingFrame" }) do
					scroll.CanvasPosition = Vector2.new(0, 2000)
				end
				world:advance(0.2)
				card = a:find({ Name = "MiniGolf", ClassName = "TextButton" })
			end
			t.ok(card, "no Mini Golf card")
			local scroll = card.Parent
			while scroll.ClassName ~= "ScrollingFrame" do
				scroll = scroll.Parent
			end
			local offset = card.AbsolutePosition.Y - scroll.AbsolutePosition.Y
			scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.CanvasPosition.Y + offset - 120))
			world:advance(0.2)
			tap("MiniGolf")
			tap("Practice", 5)
			local zone = a:find({ Name = "PuttZone" })
			t.ok(zone, "practice did not open the course")
			local middle = zone.AbsolutePosition + zone.AbsoluteSize / 2
			a:drag({ middle, middle + Vector2.new(-10, 90) }, 0.3)
			world:advance(8)
			t.eq(a:find({ Name = "Strokes" }).Text, "1 stroke")
			a:shot("minigolf_app_" .. (wide and "pc" or "phone"))
			world:advance(185, { dt = 0.1 })
			world:advance(3)
			t.ok(a:find({ Name = "ResultLeave" }), "no result sheet\n" .. a:tree())
			a:shot("minigolf_result_" .. (wide and "pc" or "phone"))
		end
	end)
end
