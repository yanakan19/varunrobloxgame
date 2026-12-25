-- Darts: the view on its own and the whole match screen at three sizes.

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

	local function stage(screen, seat, first, reducedMotion)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({
			UserId = 7,
			Name = "Tester",
			viewport = screen.viewport,
			reducedMotion = reducedMotion,
		})
		world:advance(3)
		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.Darts.Rules)
		local View = client:require(scripts.Games.DartsView)

		local s = { world = world, client = client, Rules = Rules, sent = {}, now = 0 }
		s.state = Rules.new(1, first)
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
		function s.middle(object)
			return object.AbsolutePosition + object.AbsoluteSize / 2
		end
		return s
	end

	local function inside(s, object)
		local low, high = s.area.AbsolutePosition, s.area.AbsolutePosition + s.area.AbsoluteSize
		local at, size = object.AbsolutePosition, object.AbsoluteSize
		t.ok(
			at.X >= low.X - 0.5
				and at.Y >= low.Y - 0.5
				and at.X + size.X <= high.X + 0.5
				and at.Y + size.Y <= high.Y + 0.5,
			`{object.Name} sticks out: {at} {size} of {low} {high}`
		)
	end

	for name, screen in { phone = PHONE, small = SMALL, pc = PC } do
		t.test("pull back, watch the ring, throw: " .. name, function()
			local s = stage(screen, 1, 1)
			for _, id in { "Head", "Dartboard", "Held", "MyLeft", "TheirLeft", "Slot1", "Slot3", "Hint" } do
				inside(s, s.find(id))
			end
			t.eq(s.find("MyLeft").Text, "301")
			t.ok(not s.find("Ring"))
			local board = s.find("Dartboard")
			local from = s.middle(s.find("Held"))
			local side = board.AbsoluteSize.X
			-- a tiny pull is not a throw
			s.client:drag({ from, from + Vector2.new(0, 6) }, 0.3)
			t.eq(#s.sent, 0)
			s.client:drag({ from, from + Vector2.new(0, side * 0.26) }, 0.4)
			t.eq(#s.sent, 1)
			local sent = s.sent[1]
			t.near(sent.x, 0, 0.01)
			t.ok(sent.y > 0.2 and sent.y < 0.9, "aim " .. sent.y)
			t.ok(s.Rules.validate(s.state, 1, sent, sent.at + 0.1))
			-- the dart is drawn where the rules will put it
			local sx, sy = s.Rules.sway(s.state.sway, sent.at)
			local events = s.Rules.apply(s.state, 1, sent, sent.at + 0.1)
			t.near(events[1].x, sent.x + sx, 1e-9)
			t.near(events[1].y, sent.y + sy, 1e-9)
			s.push(events)
			s.world:advance(0.6)
			t.ok(s.find("Stuck1"))
			local tip = s.find("Stuck1").Position
			t.near(tip.X.Scale, 0.5 + events[1].x * 0.4, 1e-6)
			t.near(tip.Y.Scale, 0.5 - events[1].y * 0.4, 1e-6)
			t.eq(s.find("MyLeft").Text, tostring(301 - events[1].points))
			t.ok(s.find("Banner"))
			inside(s, s.find("Banner"))
			s.client:shot("darts_" .. name .. "_one")

			-- the other side's turn: their darts fly in and nothing can be thrown
			s.push(s.Rules.apply(s.state, 1, s.Rules.timeout(s.state, 1), 2))
			t.ok(not s.find("Held"))
			t.eq(s.find("Hint").Text, "Their throw")
			for i = 1, 2 do
				local x, y = s.Rules.spot(19, i)
				local ox, oy = s.Rules.sway(s.state.sway, 2 + i)
				s.push(s.Rules.apply(s.state, 2, { dart = s.state.count + 1, x = x - ox, y = y - oy }, 2 + i))
				s.world:advance(0.6)
			end
			t.eq(s.find("Slot2").Text, "D19")
			t.ok(s.find("Stuck2"))
			s.client:shot("darts_" .. name .. "_theirs")

			-- a finish is suggested, and the ring shows while pulling
			s.state.left[1], s.state.from = 32, 32
			s.push(s.Rules.apply(s.state, 2, s.Rules.timeout(s.state, 2), 6))
			t.eq(s.find("Hint").Text, "To finish: hit double 16")
			s.client:run(function()
				local input = s.find("Zone")
				t.ok(input.AbsoluteSize.Y >= 44)
			end)
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	t.test("a flick up throws from the bottom of the pull; less movement; resync", function()
		local s = stage(PHONE, 1, 1, true)
		local from = s.middle(s.find("Held"))
		local low = from + Vector2.new(0, 90)
		s.client:drag({ from, low, low - Vector2.new(0, 70) }, 0.2)
		t.eq(#s.sent, 1)
		t.ok(s.sent[1].y > 0.3, "aim " .. s.sent[1].y)
		s.push({ { kind = "resync" } })
		t.eq(s.find("MyLeft").Text, "301")
		t.ok(not s.find("Stuck1"))
		t.ok(s.find("Held"), "can be thrown again")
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
						settings.howToSeen = { Darts = true }
						Store.set("settings", settings)
						session = Session.cpu("Darts", "medium", 3)
						Match.open(app, session, nil)
					end)
					world:advance(5)
					c:shot("darts_match_" .. tag)
					-- play it out: pull back and let go, every time it is my turn
					for _ = 1, 400 do
						if session.ended then
							break
						end
						local zone = c:find({ Name = "Zone" })
						local held = c:find({ Name = "Held" })
						if zone and held and session.turn == 1 then
							local from = held.AbsolutePosition + held.AbsoluteSize / 2
							local side = c:find({ Name = "Dartboard" }).AbsoluteSize.X
							c:drag({ from, from + Vector2.new(0, side * 0.26) }, 0.3)
						end
						world:advance(1.5)
					end
					t.ok(session.ended, "the match did not end")
					world:advance(3)
					c:shot("darts_end_" .. tag)
				end)
			end
		end
	end
end
