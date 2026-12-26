-- Archery: the view on its own and the whole match screen at three sizes.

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

	local function stage(screen, seat, first, reducedMotion, options)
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
		local Rules = client:require(shared.Games.Archery.Rules)
		local View = client:require(scripts.Games.ArcheryView)

		local s = { world = world, client = client, Rules = Rules, sent = {}, now = 0 }
		s.state = Rules.new(1, first, options)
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
					if s.hook then
						s.hook()
					end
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

	-- The pull that puts a steady sight on the middle of the face.
	local function pull(s, x, y)
		local unit = math.max(130, s.find("Face").AbsoluteSize.X / 2)
		return Vector2.new(-x * unit / 1.6, (y + 1.25) * unit / 1.6)
	end

	for name, screen in { phone = PHONE, small = SMALL, pc = PC } do
		t.test("pull back, watch the sight, shoot: " .. name, function()
			local s = stage(screen, 1, 1)
			for _, id in { "Head", "Field", "Face", "Bow", "Wind", "Slot1", "Slot3", "Hint" } do
				inside(s, s.find(id))
			end
			t.ok(not s.find("Sight"))
			local from = s.middle(s.find("Face"))
			-- a tiny pull is not a shot
			s.client:drag({ from, from + Vector2.new(0, 6) }, 0.3)
			t.eq(#s.sent, 0)
			s.client:drag({ from, from + pull(s, 0, 0) }, 0.4)
			t.eq(#s.sent, 1)
			local sent = s.sent[1]
			t.ok(math.abs(sent.x) < 0.01 and math.abs(sent.y) < 0.02, "aim " .. sent.x .. " " .. sent.y)
			t.ok(s.Rules.validate(s.state, 1, sent, sent.at + 0.1))
			-- the arrow is drawn where the rules will put it
			local lx, ly = s.Rules.land(s.state.sway, s.state.wind[1], sent.x, sent.y, sent.at)
			local events = s.Rules.apply(s.state, 1, sent, sent.at + 0.1)
			t.eq({ events[1].x, events[1].y }, { lx, ly })
			s.push(events)
			s.world:advance(0.7)
			t.ok(s.find("Stuck1"))
			local tip = s.find("Stuck1").Position
			t.ok(
				math.abs(tip.X.Scale - (0.5 + lx / 2)) < 1e-6
					and math.abs(tip.Y.Scale - (0.5 - ly / 2)) < 1e-6
			)
			t.eq(s.find("Slot1").Text, tostring(events[1].points))
			t.ok(s.find("Banner"))
			inside(s, s.find("Banner"))
			s.client:shot("archery_" .. name .. "_one")

			-- an arrow lost to the clock, and then their turn
			s.push(s.Rules.apply(s.state, 1, s.Rules.timeout(s.state, 1), 3))
			t.eq(s.find("Slot2").Text, "x")
			s.push(s.Rules.apply(s.state, 1, { arrow = 3, x = -0.3, y = 0.2 }, 4))
			s.world:advance(0.7)
			t.ok(not s.find("Nocked"), "not my turn")
			t.eq(s.find("Hint").Text, "Their shot")
			for i = 1, 2 do
				s.push(s.Rules.apply(s.state, 2, { arrow = 3 + i, x = 0.2 * i, y = -0.3 }, 5 + i))
				s.world:advance(0.7)
			end
			t.ok(s.find("Stuck2"))
			s.client:shot("archery_" .. name .. "_theirs")
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	t.test("the sight shows while pulling", function()
		for name, screen in { phone = PHONE, small = SMALL, pc = PC } do
			local s = stage(screen, 1, 1)
			local from = s.middle(s.find("Face"))
			local frames = 0
			s.hook = function()
				frames += 1
				if frames == 25 then
					t.ok(s.find("Sight"))
					inside(s, s.find("Sight"))
					s.client:shot("archery_" .. name .. "_aim")
				end
			end
			s.client:drag({ from, from + pull(s, 0.1, 0.2), from + pull(s, 0.1, 0.2) }, 0.8)
			t.ok(frames >= 25, "frames " .. frames)
			t.ok(not s.find("Sight"))
		end
	end)

	t.test("less movement: a steady sight and a flag to the server; resync", function()
		local s = stage(PHONE, 1, 1, true)
		t.eq(s.find("Hint").Text, "Pull down. Steady sight, stronger wind")
		local from = s.middle(s.find("Face"))
		s.client:drag({ from, from + pull(s, 0, 0) }, 0.2)
		t.eq(#s.sent, 1)
		t.ok(s.sent[1].steady)
		s.push({ { kind = "resync" } })
		t.ok(not s.find("Stuck1"))
		t.ok(s.find("Nocked"), "can be shot again")
	end)

	t.test("practice alone, to the end", function()
		local world = t.World.new()
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = Vector2.new(320, 568) })
		world:advance(3)
		local scripts = c.ctx.playerScripts.Client
		local Store = c:require(scripts.Core.Store)
		local Session = c:require(scripts.Core.Session)
		local Match = c:require(scripts.Screens.Match)
		local app = { overlay = c.gui, versus = {} }
		function app.warmupKind()
			return nil
		end
		function app.roomCode()
			return nil
		end
		for _, name in { "mainMenu", "closeMatch", "react", "rematch", "changeGame", "changeOpponent" } do
			app[name] = function() end
		end
		local session
		c:run(function()
			local settings = table.clone(Store.get("settings"))
			settings.howToSeen = { Archery = true }
			Store.set("settings", settings)
			session = Session.solo("Archery")
			Match.open(app, session, nil)
		end)
		world:advance(5)
		for _ = 1, 40 do
			if session.ended then
				break
			end
			local face = c:find({ Name = "Face" })
			if face and c:find({ Name = "Nocked" }) then
				local from = face.AbsolutePosition + face.AbsoluteSize / 2
				c:drag({ from, from + Vector2.new(0, 110) }, 0.3)
			end
			world:advance(1.5)
		end
		t.ok(session.ended, "practice did not end")
		world:advance(3)
		c:shot("archery_solo_end")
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
						settings.howToSeen = { Archery = true }
						Store.set("settings", settings)
						session = Session.cpu("Archery", "medium", 3)
						Match.open(app, session, nil)
					end)
					world:advance(5)
					c:shot("archery_match_" .. tag)
					-- play it out: pull back and let go, every time it is my turn
					for _ = 1, 100 do
						if session.ended then
							break
						end
						local face = c:find({ Name = "Face" })
						if face and c:find({ Name = "Nocked" }) and session.turn == 1 then
							local from = face.AbsolutePosition + face.AbsoluteSize / 2
							c:drag({ from, from + Vector2.new(0, 110) }, 0.3)
						end
						world:advance(1.5)
					end
					t.ok(session.ended, "the match did not end")
					world:advance(3)
					c:shot("archery_end_" .. tag)
				end)
			end
		end
	end
end
