-- Map Pin: the view on its own (pointing, zoom, reveal), a room on the real
-- server to see what each player is sent, and the whole match screen.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 520) }
local SMALL = { viewport = Vector2.new(320, 568), area = Vector2.new(300, 320) }
local PC = { viewport = Vector2.new(1440, 810), area = Vector2.new(640, 620) }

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

	local function stage(screen, pictures)
		local world = t.World.new({ pictures = pictures })
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(3)
		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.MapPin.Rules)
		local View = client:require(scripts.Games.MapPinView)

		local s = { world = world, client = client, Rules = Rules, sent = {}, now = 0 }
		s.state = Rules.new(4, 1)
		client:run(function()
			local gui = globals.Instance.new("ScreenGui")
			gui.DisplayOrder = 100
			local back = globals.Instance.new("Frame")
			back.Size = UDim2.fromScale(1, 1)
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = back
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = 1,
				state = copy(Rules.view(s.state, 1)),
				opponent = "Sam",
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
			local state = copy(Rules.view(s.state, 1))
			client:run(function()
				s.view.update(state, copy(events))
			end)
			world:advance(0.4)
		end
		function s.middle(object)
			return object.AbsolutePosition + object.AbsoluteSize / 2
		end
		-- The screen point of a latitude and longitude on the map as it now lies.
		function s.point(lat, lon)
			local map = s.find("World")
			return map.AbsolutePosition + map.AbsoluteSize * Vector2.new((lon + 180) / 360, (90 - lat) / 180)
		end
		return s
	end

	for name, screen in { phone = PHONE, small = SMALL, pc = PC } do
		for _, pictures in { true, false } do
			local tag = `{name}_{if pictures then "pictures" else "frames"}`
			t.test("point, zoom, confirm and see: " .. tag, function()
				local s = stage(screen, pictures)
				t.eq(s.find("Land") ~= nil, pictures)
				t.eq(s.find("LandBars") ~= nil, not pictures)
				if not pictures then
					t.ok(#s.find("LandBars"):GetChildren() < 400)
				end
				local window, map = s.find("Window"), s.find("World")
				t.near(map.AbsoluteSize.X, 2 * map.AbsoluteSize.Y, 0.01)
				t.near(map.AbsoluteSize.X, math.min(window.AbsoluteSize.X, window.AbsoluteSize.Y * 2), 1.5)
				for _, id in { "Confirm", "ZoomIn", "ZoomOut", "SlideX", "SlideY" } do
					local size = s.find(id).AbsoluteSize
					t.ok(size.X >= 44 and size.Y >= 44, id)
				end
				t.ok((s.middle(s.find("MyPin")) - s.middle(map)).Magnitude < 1.5, "not in the middle")

				-- a tap drops the pin exactly there
				s.client:drag({ s.point(48.86, 2.35) }, 0.05)
				t.ok(s.find("MyPin"), "no pin")
				local off = s.middle(s.find("MyPin")) - s.point(48.86, 2.35)
				t.ok(off.Magnitude < 1.5, `pin is {off} out`)
				-- a drag moves it
				s.client:drag({ s.point(48.86, 2.35), s.point(30, 31) }, 0.3)
				t.ok((s.middle(s.find("MyPin")) - s.point(30, 31)).Magnitude < 1.5)

				-- zoomed, the pin stays on its spot and a drag elsewhere moves the map
				s.client:tap(s.find("ZoomIn"))
				s.client:tap(s.find("ZoomIn"))
				s.client:tap(s.find("ZoomIn"))
				local wide = math.min(window.AbsoluteSize.X, window.AbsoluteSize.Y * 2)
				t.near(map.AbsoluteSize.X, 3 * wide, 3)
				t.ok((s.middle(s.find("MyPin")) - s.point(30, 31)).Magnitude < 1.5)
				local from = map.AbsolutePosition
				local start = s.middle(window) + Vector2.new(-60, 40)
				s.client:drag({ start, start + Vector2.new(70, -30) }, 0.3)
				t.ok((map.AbsolutePosition - from).Magnitude > 30, "map did not move")
				s.client:shot("mappin_" .. tag .. "_zoom")
				-- and a tap is still exact
				local spot = s.middle(window) + Vector2.new(31, -17)
				local u = (spot - map.AbsolutePosition) / map.AbsoluteSize
				s.client:drag({ spot }, 0.05)
				s.client:tap(s.find("Confirm"))
				t.eq(#s.sent, 1)
				local sent = s.sent[1]
				t.near(sent.lon, u.X * 360 - 180, 0.01)
				t.near(sent.lat, 90 - u.Y * 180, 0.01)
				t.eq(sent.round, 1)
				-- locked: nothing changes it
				s.client:drag({ spot + Vector2.new(20, 20) }, 0.05)
				s.client:tap(s.find("Confirm"))
				t.eq(#s.sent, 1)
				t.eq(s.find("Confirm").Text, "Locked in")

				t.ok(s.Rules.validate(s.state, 1, sent, 3))
				s.Rules.apply(s.state, 1, sent, 3)
				s.push({})
				t.ok(not s.find("Answer") and not s.find("TheirPin"))
				local events = s.Rules.apply(s.state, 2, { round = 1, lat = -20, lon = 40 }, 4)
				s.push(events)
				t.ok(s.find("Answer") and s.find("TheirPin") and s.find("MyPin"))
				t.ok(s.find("Dot"), "lines to the answer")
				t.ok(
					string.find(s.find("Line1").Text, "You: ") and string.find(s.find("Line2").Text, "Sam: ")
				)
				s.client:shot("mappin_" .. tag .. "_reveal")

				s.push(s.Rules.tick(s.state, 4 + s.Rules.REVEAL))
				t.ok(not s.find("Answer") and not s.find("Dot"))
				t.ok((s.middle(s.find("MyPin")) - s.middle(map)).Magnitude < 1.5, "not back in the middle")
				t.near(map.AbsoluteSize.X, wide, 2)
				s.client:shot("mappin_" .. tag .. "_ask")
				s.client:run(s.view.destroy)
				t.eq(#s.area:GetChildren(), 0)
			end)
		end
	end

	t.test("an unconfirmed pin counts when time runs out; resync", function()
		local s = stage(PHONE, true)
		s.client:drag({ s.point(10, 10) }, 0.05)
		s.now = s.Rules.ASK - 0.05
		s.world:advance(0.2)
		t.eq(#s.sent, 1)
		s.push({ { kind = "resync" } }) -- refused: it can be done again
		s.now = 3
		s.client:drag({ s.point(20, 20) }, 0.05)
		s.client:tap(s.find("Confirm"))
		t.eq(#s.sent, 2)
	end)

	t.test("a pin nobody touched is no answer, unless it is confirmed", function()
		local s = stage(PHONE, true)
		s.now = s.Rules.ASK - 0.05
		s.world:advance(0.3)
		t.eq(#s.sent, 0)

		local c = stage(PHONE, true)
		c.client:tap(c.find("Confirm"))
		t.eq(c.sent, { { round = 1, lat = 0, lon = 0 } })
	end)

	-- How far the pin goes, in screen px, with a slider held `pulled` px from its
	-- middle for `seconds`, the frames `dt` apart.
	local function slid(screen, name, pulled, seconds, zooms, dt)
		local s = stage(screen, true)
		for _ = 1, zooms do
			s.client:tap(s.find("ZoomIn"))
		end
		local map, box = s.find("World"), s.find(name)
		local function pin()
			return (s.middle(s.find("MyPin")) - map.AbsolutePosition) / map.AbsoluteSize
		end
		local from, size = pin(), map.AbsoluteSize
		local start = s.middle(box)
		s.world:advance(0.1)
		local point = start + (if name == "SlideX" then Vector2.new(pulled, 0) else Vector2.new(0, pulled))
		if dt then
			-- The same length of time in longer frames.
			local step = s.world.step
			s.world.step = function(world)
				step(world, dt)
			end
			s.client:drag({ point, point }, seconds / (60 * dt))
			s.world.step = step
		else
			s.client:drag({ point, point }, seconds)
		end
		local moved = (pin() - from) * size
		local after = pin()
		s.world:advance(0.5)
		t.ok((pin() - after).Magnitude < 1e-6, "the slider did not spring back")
		t.ok((s.middle(s.find("Knob")) - s.middle(s.find("Knob").Parent)).Magnitude < 1)
		return moved, s
	end

	t.test("sliders: the further the pull the faster, alike at every zoom", function()
		local gentle = slid(PHONE, "SlideX", 12, 1, 0).X
		local half = slid(PHONE, "SlideX", 40, 1, 0).X
		local full = slid(PHONE, "SlideX", 115, 1, 0).X
		t.ok(gentle > 0.3 and gentle < 4, "near the middle: " .. gentle)
		t.ok(half > gentle * 4 and half < 40, "halfway: " .. half)
		t.near(full, 180, 8)
		t.near(slid(PHONE, "SlideX", 115, 1, 0, 1 / 15).X, full, 13, "frame rate changed the speed")
		local zoomed, s = slid(PHONE, "SlideX", 115, 0.5, 3)
		t.near(zoomed.X, 90, 8)
		t.ok(math.abs(s.middle(s.find("MyPin")).X - s.middle(s.find("Window")).X) < 2, "the map stayed")
		local down = slid(PHONE, "SlideY", 48, 0.3, 0)
		t.near(down.Y, 48, 6)
		t.near(down.X, 0, 0.01)
		t.ok(slid(SMALL, "SlideY", -48, 0.3, 0).Y < -42)
		-- moving it makes it an answer
		local _, moved = slid(PC, "SlideX", -155, 0.5, 0)
		moved.now = moved.Rules.ASK - 0.05
		moved.world:advance(0.2)
		t.eq(#moved.sent, 1)
		t.ok(moved.sent[1].lon < -5)
	end)

	t.test("an arrow key nudges one pixel", function()
		local s = stage(PC, true)
		local Enum = s.client.ctx.globals.Enum
		local from = s.middle(s.find("MyPin"))
		s.client:key(Enum.KeyCode.Right)
		s.client:key(Enum.KeyCode.Up)
		s.world:advance(1)
		local moved = s.middle(s.find("MyPin")) - from
		t.ok((moved - Vector2.new(1, -1)).Magnitude < 0.05, tostring(moved))
	end)

	t.test("neither player is sent the answer or the other's pin early", function()
		local world = t.World.new()
		local server = world:startServer()
		local clients = {
			server:join({ UserId = 1, Name = "Robin" }),
			server:join({ UserId = 2, Name = "Sam" }),
		}
		world:advance(3)
		local remotes, starts, pushes = {}, {}, { {}, {} }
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
		local function call(i, op, payload)
			local reply
			clients[i]:run(function()
				reply = remotes[i].Call:InvokeServer(op, payload)
			end)
			t.ok(reply.ok, op .. ": " .. tostring(reply.err))
			return reply.data
		end
		local room = call(1, "RoomCreate", { gameId = "MapPin" })
		call(2, "RoomJoin", { code = room.code })
		world:advance(7)
		t.ok(starts[1] and starts[2])

		local function keys(value, found)
			if type(value) == "table" then
				for k, v in value do
					found[k] = true
					keys(v, found)
				end
			end
			return found
		end
		t.ok(not keys(starts[1].state, {}).lat)
		clients[1]:run(function()
			remotes[1].Act:FireServer(starts[1].matchId, { round = 1, lat = 12.5, lon = 34.5 })
		end)
		world:advance(1)
		for _, update in pushes[2] do
			local found = keys(update, {})
			t.ok(not found.lat and not found.lon and not found.km, "something was sent early")
		end
		t.ok(pushes[2][#pushes[2]].state.opponentLocked)
		-- time runs out for the other one, and then both see everything
		world:advance(16)
		local seen
		for _, update in pushes[2] do
			seen = seen or update.state.reveal
		end
		t.ok(seen and seen.pins[1].lat == 12.5 and seen.pins[2] == false)
	end)

	for _, size in
		{
			{ "phone", Vector2.new(390, 844) },
			{ "small", Vector2.new(320, 568) },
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
					local session
					c:run(function()
						Theme.set(theme)
						local settings = table.clone(Store.get("settings"))
						settings.howToSeen = { MapPin = true }
						Store.set("settings", settings)
						session = Session.cpu("MapPin", "medium", 3)
						Match.open(app, session, nil)
					end)
					world:advance(5)
					local function tapMap(x, y)
						local map = c:find({ Name = "World" })
						c:drag({ map.AbsolutePosition + map.AbsoluteSize * Vector2.new(x, y) }, 0.05)
					end
					tapMap(0.52, 0.25)
					c:shot("mappin_match_" .. tag)
					for round = 1, 3 do
						tapMap(0.4 + round / 20, 0.3)
						c:tap(c:find({ Name = "Confirm" }))
						for _ = 1, 40 do
							if session.state.phase == "reveal" then
								break
							end
							world:advance(0.5)
						end
						t.eq(session.state.phase, "reveal")
						world:advance(0.5)
						c:shot(`mappin_match_reveal{round}_{tag}`)
						for _ = 1, 20 do
							if session.state.done or session.state.phase == "ask" then
								break
							end
							world:advance(0.5)
						end
					end
					t.ok(session.state.done, "the match did not end")
					world:advance(3)
					c:shot("mappin_end_" .. tag)
				end)
			end
		end
	end
end
