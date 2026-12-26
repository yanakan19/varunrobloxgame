-- Knockout: the view on its own, the whole match screen at three sizes, and what
-- each player is sent by the real server.
return function(t)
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

	local function stage(viewport, size, seat, reducedMotion, pictures)
		local world = t.World.new({ pictures = pictures })
		local server = world:startServer()
		local client =
			server:join({ UserId = 7, Name = "Tester", viewport = viewport, reducedMotion = reducedMotion })
		world:advance(3)
		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		if pictures then
			client:require(scripts.Ui.Images).sheets["play-knockout"] = "rbxasset://harness/play-knockout.png"
		end
		local Rules = client:require(shared.Games.Knockout.Rules)
		local View = client:require(scripts.Games.KnockoutView)
		local s = { world = world, client = client, Rules = Rules, sent = {}, now = 0 }
		s.state = Rules.new(1, 1)
		client:run(function()
			local gui = globals.Instance.new("ScreenGui")
			gui.DisplayOrder = 100
			local back = globals.Instance.new("Frame")
			back.Size = UDim2.fromScale(1, 1)
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(size.X, size.Y)
			area.Parent = back
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = seat,
				state = copy(Rules.view(s.state, seat)),
				act = function(action)
					table.insert(s.sent, action)
				end,
				now = function()
					return s.now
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
		function s.push(events)
			local state = copy(Rules.view(s.state, seat))
			client:run(function()
				globals.task.spawn(s.view.update, state, copy(events))
			end)
			world:advance(0.1)
		end
		function s.middle(name)
			local object = s.find(name)
			return object.AbsolutePosition + object.AbsoluteSize / 2
		end
		return s
	end

	local function inside(s, name)
		local object = s.find(name)
		t.ok(object, name .. " is missing")
		local low, high = s.area.AbsolutePosition, s.area.AbsolutePosition + s.area.AbsoluteSize
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		t.ok(
			at.X >= low.X - 0.5
				and at.Y >= low.Y - 0.5
				and at.X + size.X <= high.X + 0.5
				and at.Y + size.Y <= high.Y + 0.5,
			`{name} sticks out: {at} {size} of {low} {high}`
		)
	end

	for _, screen in
		{
			{ "small", Vector2.new(320, 568), Vector2.new(300, 320), 2 },
			{ "phone", Vector2.new(390, 844), Vector2.new(358, 520), 1 },
			{ "pc", Vector2.new(1440, 810), Vector2.new(640, 620), 1 },
		}
	do
		local name, seat = screen[1], screen[4]
		t.test("drag, ready, watch: " .. name, function()
			local s = stage(screen[2], screen[3], seat, false, name == "phone")
			local base = (seat - 1) * 4
			for _, id in { "Status", "Note", "Board", "Ready" } do
				inside(s, id)
			end
			for i = 1, 8 do
				inside(s, "Puck" .. i)
				-- my own start at the bottom, whichever seat
				t.eq(s.middle("Puck" .. i).Y > s.middle("Board").Y, (i > 4) == (seat == 2))
			end
			t.ok(s.find("Ready").AbsoluteSize.Y >= 44)
			local board = s.find("Board").AbsoluteSize.X
			for i = 1, 4 do
				local from = s.middle("Puck" .. (base + i))
				s.client:drag({ from, from + Vector2.new((i - 2.5) * board * 0.04, -board * 0.45) }, 0.4)
			end
			t.eq(#s.sent, 0, "aiming is not sending")
			t.eq(s.find("Ready").Text, "Ready (4 of 4 aimed)")
			-- dragging back onto the puck takes the arrow away
			local from = s.middle("Puck" .. (base + 4))
			s.client:drag({ from, from - Vector2.new(0, board * 0.3), from }, 0.4)
			t.eq(s.find("Ready").Text, "Ready (3 of 4 aimed)")
			s.client:drag({ from, from - Vector2.new(0, board * 0.4) }, 0.4)
			s.client:shot("knockout_" .. name .. "_aim")

			s.client:tap(s.find("Ready"))
			t.eq(#s.sent, 1)
			t.eq(s.find("Ready").Text, "Locked in")
			local sent = s.sent[1]
			t.ok(s.Rules.validate(s.state, seat, sent, 1))
			t.ok(sent.moves[1].y * (if seat == 1 then 1 else -1) > 0.3, "up the screen is away from me")
			s.client:drag({ from, from + Vector2.new(30, 0) }, 0.3)
			t.eq(#s.sent, 1)
			s.Rules.apply(s.state, seat, sent, 1)
			s.push({})

			local theirs = { volley = 1, moves = {} }
			for i = 1, 4 do
				theirs.moves[i] = { x = 0.2, y = (if seat == 1 then -1 else 1) * (0.3 + i * 0.1) }
			end
			local events = s.Rules.apply(s.state, 3 - seat, theirs, 2)
			s.push(events)
			s.client:shot("knockout_" .. name .. "_reveal")
			s.world:advance(1.3)
			s.client:shot("knockout_" .. name .. "_sliding")
			s.world:advance(3)
			s.push(s.Rules.tick(s.state, 2 + s.state.showFor + 0.1))
			s.world:advance(0.5)
			t.eq(s.find("Ready").Text:sub(1, 5), "Ready")
			for i, puck in s.state.pucks do
				t.eq(s.find("Puck" .. i) ~= nil, not puck.out, "puck " .. i)
			end
			inside(s, "NextEdge")
			s.client:shot("knockout_" .. name .. "_second")
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	-- What a player sees of a go: every puck that moves does so bit by bit, above
	-- the water and the ice, and one that leaves shrinks away.
	local function watch(client)
		local seen = { moved = 0, worst = 0, sinking = 0, collided = 0, faults = {} }
		client:run(function()
			local last = {}
			game:GetService("RunService").Heartbeat:Connect(function()
				local board = client:find(function(x)
					return x.Name == "Board" and x:FindFirstChild("Puck1") ~= nil
				end)
				local status = client:find({ Name = "Status" })
				if not board then
					last = {}
					return
				end
				local unit = board.AbsoluteSize.X
				for i = 1, 8 do
					local puck = board:FindFirstChild("Puck" .. i)
					if puck and puck.Visible then
						local at = (puck.AbsolutePosition + puck.AbsoluteSize / 2 - board.AbsolutePosition)
							/ unit
						local before = last[i]
						if before and status and status.Text == "Here they go!" then
							local step = (at - before).Magnitude
							if step > 0.001 then
								seen.moved += 1
								seen.worst = math.max(seen.worst, step)
								-- one of the other side's moving was hit or sent
								if i > 4 then
									seen.collided += 1
								end
								for _, other in board:GetChildren() do
									if
										other:IsA("GuiObject")
										and other.Visible
										and (other.Name == "Water" or other.Name == "Ice")
										and other.ZIndex >= puck.ZIndex
									then
										table.insert(seen.faults, "under " .. other.Name)
									end
								end
							end
						end
						local scale = puck:FindFirstChildOfClass("UIScale")
						if scale and scale.Scale < 0.95 and scale.Scale > 0.05 then
							seen.sinking += 1
						end
						last[i] = at
					else
						last[i] = nil
					end
				end
			end)
		end)
		return seen
	end

	for _, mode in { "computer", "online" } do
		t.test(`{mode}: pucks are seen to slide, hit and drop off, with pictures`, function()
			local world = t.World.new({ pictures = true, latency = 0.15 })
			local server = world:startServer()
			local clients = { server:join({ UserId = 1, Name = "Robin", viewport = Vector2.new(390, 844) }) }
			if mode == "online" then
				clients[2] = server:join({ UserId = 2, Name = "Sam", viewport = Vector2.new(320, 568) })
			end
			world:advance(3)
			local seen = {}
			for i, c in clients do
				c:run(function()
					local scripts = c.ctx.playerScripts.Client
					local Store = c:require(scripts.Core.Store)
					local settings = table.clone(Store.get("settings"))
					settings.howToSeen = { Knockout = true }
					Store.set("settings", settings)
				end)
				seen[i] = watch(c)
			end
			if mode == "online" then
				local room
				clients[1]:run(function()
					room = game:GetService("ReplicatedStorage").Remotes.Call
						:InvokeServer("RoomCreate", { gameId = "Knockout" }).data
				end)
				clients[2]:run(function()
					game:GetService("ReplicatedStorage").Remotes.Call
						:InvokeServer("RoomJoin", { code = room.code })
				end)
			else
				local c = clients[1]
				c:run(function()
					local scripts = c.ctx.playerScripts.Client
					local Session = c:require(scripts.Core.Session)
					local Match = c:require(scripts.Screens.Match)
					local app = { overlay = c.gui, versus = {} }
					function app.warmupKind()
						return nil
					end
					function app.roomCode()
						return nil
					end
					for _, name in
						{ "mainMenu", "closeMatch", "react", "rematch", "changeGame", "changeOpponent" }
					do
						app[name] = function() end
					end
					Match.open(app, Session.cpu("Knockout", "hard"), nil)
				end)
			end
			world:advance(5)
			-- three goes, everyone flicking hard at the other side, fanned out
			for go = 1, 3 do
				for i, c in clients do
					local board = c:find(function(x)
						return x.Name == "Board" and x:FindFirstChild("Puck1") ~= nil
					end)
					local ready = c:find({ Name = "Ready" })
					if board and ready then
						for n = 1, 4 do
							local puck = board:FindFirstChild("Puck" .. ((i - 1) * 4 + n))
							if puck.Visible then
								local from = puck.AbsolutePosition + puck.AbsoluteSize / 2
								local fan = Vector2.new((n - 2.5) * (if i == 1 then 0.2 else 0.05), -0.45)
								c:drag({ from, from + fan * board.AbsoluteSize.Y }, 0.3)
							end
						end
						c:tap(ready)
					end
				end
				world:advance(1.8)
				if go == 1 then
					clients[1]:shot("knockout_slide_" .. mode)
				end
				world:advance(12)
			end
			for i in clients do
				local s = seen[i]
				t.eq(s.faults[1], nil)
				t.ok(s.moved > 60, `seat {i} saw {s.moved} moving frames`)
				t.ok(s.worst < 0.05, `seat {i} saw a jump of {s.worst}`)
				t.ok(s.collided > 0, `seat {i} never saw a puck of seat 2 move`)
				t.ok(s.sinking > 0, `seat {i} saw none drop off`)
			end
		end)
	end

	t.test("aimed but not pressed still goes; less movement; resync", function()
		local s = stage(Vector2.new(390, 844), Vector2.new(358, 520), 1, true, false)
		local from = s.middle("Puck1")
		s.client:drag({ from, from - Vector2.new(0, 100) }, 0.3)
		s.now = s.Rules.DECIDE - 0.3
		s.world:advance(0.5)
		t.eq(#s.sent, 1)
		s.Rules.apply(s.state, 1, s.sent[1], 10)
		s.push({ { kind = "resync" } })
		t.eq(s.find("Ready").Text, "Locked in")
		local events = s.Rules.tick(s.state, s.Rules.DECIDE + 1)
		s.push(events)
		s.world:advance(2)
		s.push(s.Rules.tick(s.state, 40))
		t.eq(s.find("Ready").Text, "Ready (0 of 4 aimed)")
		s.client:run(s.view.destroy)
	end)

	for _, size in
		{
			{ "small", Vector2.new(320, 568) },
			{ "phone", Vector2.new(390, 844) },
			{ "pc", Vector2.new(1440, 810) },
		}
	do
		for _, theme in { "dark", "light" } do
			for _, pictures in { true, false } do
				local tag = `{size[1]}_{theme}_{if pictures then "pictures" else "frames"}`
				t.test("the match screen " .. tag, function()
					local world = t.World.new({ pictures = pictures })
					local server = world:startServer()
					local c = server:join({ UserId = 1, Name = "Robin", viewport = size[2] })
					world:advance(3)
					local scripts = c.ctx.playerScripts.Client
					local Images = c:require(scripts.Ui.Images)
					if pictures then
						Images.sheets["play-knockout"] = "rbxasset://harness/play-knockout.png"
					end
					local Store = c:require(scripts.Core.Store)
					local Session = c:require(scripts.Core.Session)
					local Match = c:require(scripts.Screens.Match)
					local Theme = c:require(scripts.Ui.Theme)
					local app = { overlay = c.gui, versus = {} }
					function app.warmupKind()
						return nil
					end
					function app.roomCode()
						return nil
					end
					for _, name in
						{ "mainMenu", "closeMatch", "react", "rematch", "changeGame", "changeOpponent" }
					do
						app[name] = function() end
					end
					c:run(function()
						Theme.set(theme)
						local settings = table.clone(Store.get("settings"))
						settings.howToSeen = { Knockout = true }
						Store.set("settings", settings)
						Match.open(app, Session.cpu("Knockout", "medium", 3), nil)
					end)
					world:advance(5)
					local function find(name)
						return c:find({ Name = name })
					end
					local board = find("Board")
					for i = 1, 4 do
						local puck = find("Puck" .. i)
						local from = puck.AbsolutePosition + puck.AbsoluteSize / 2
						c:drag({ from, from - Vector2.new(0, board.AbsoluteSize.Y * 0.4) }, 0.3)
					end
					c:shot("knockout_match_" .. tag)
					c:tap(find("Ready"))
					world:advance(12)
					c:shot("knockout_match_after_" .. tag)
					if tag == "phone_dark_pictures" then
						for _ = 1, 40 do
							local button = find("Ready")
							if not button then
								break
							end
							world:advance(23, { dt = 1 / 20 })
						end
						world:advance(5)
						c:shot("knockout_end_" .. tag)
					end
				end)
			end
		end
	end

	t.test("a choice stays on the server until both are in", function()
		local world = t.World.new()
		local server = world:startServer()
		local clients = {
			server:join({ UserId = 1, Name = "Robin", viewport = Vector2.new(390, 844) }),
			server:join({ UserId = 2, Name = "Sam", viewport = Vector2.new(390, 844) }),
		}
		world:advance(3)
		local remotes, pushes, starts = {}, { {}, {} }, {}
		for i, client in clients do
			client:run(function()
				remotes[i] = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
				remotes[i].Push.OnClientEvent:Connect(function(kind, payload)
					if kind == "start" then
						starts[i] = payload
					elseif kind == "update" then
						table.insert(pushes[i], payload)
					end
				end)
			end)
		end
		local room
		clients[1]:run(function()
			room = remotes[1].Call:InvokeServer("RoomCreate", { gameId = "Knockout" }).data
		end)
		clients[2]:run(function()
			remotes[2].Call:InvokeServer("RoomJoin", { code = room.code })
		end)
		world:advance(4)
		local function holds(value, wanted)
			if value == wanted then
				return true
			elseif type(value) ~= "table" then
				return false
			end
			for _, v in value do
				if holds(v, wanted) then
					return true
				end
			end
			return false
		end
		local function act(i, number)
			local moves = {}
			for n = 1, 4 do
				moves[n] = { x = number, y = 0 }
			end
			clients[i]:run(function()
				remotes[i].Act:FireServer(starts[i].matchId, { volley = 1, moves = moves })
			end)
			world:advance(0.5)
		end
		act(1, 0.123456)
		for _, update in pushes[2] do
			t.eq(update.events, {})
			t.ok(not holds(update, 0.123456), "sent early")
		end
		t.ok(holds(pushes[1], 0.123456), "my own comes back to me")
		act(2, -0.25)
		for i = 1, 2 do
			t.eq(pushes[i][#pushes[i]].events[1].kind, "volley")
		end
		t.eq(pushes[1][#pushes[1]].state.last, pushes[2][#pushes[2]].state.last)
	end)
end
