-- Tank Duel: the view on its own and the whole match screen at three sizes.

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
		local Rules = client:require(shared.Games.TankDuel.Rules)
		local View = client:require(scripts.Games.TankDuelView)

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
		t.test("aim, set the power, fire and see a life lost: " .. name, function()
			local s = stage(screen, 1, 1)
			for _, id in
				{
					"Field",
					"PowerSlider",
					"Fire",
					"Wind",
					"WindBar",
					"Shots",
					"Hint",
					"Obstacle",
					"Degrees",
					"Life1_1",
					"Life2_3",
				}
			do
				inside(s, s.find(id))
			end
			for _, id in { "PowerSlider", "Fire" } do
				t.ok(s.find(id).AbsoluteSize.Y >= 44, id .. " is too small")
			end
			t.ok(not s.find("AngleSlider"))
			local zone = s.find("AimZone")
			local tank = s.find("Tank1")
			local from = tank.AbsolutePosition + tank.AbsoluteSize * Vector2.new(0.5, 0.54)
			local w = zone.AbsoluteSize.X
			s.client:drag({ from, from + Vector2.new(w * 0.1, -w * 0.25) }, 0.3)
			t.eq(#s.sent, 0, "a drag never fires")
			t.eq(s.find("Degrees").Text, "68°")
			s.client:shot("tanks_" .. name .. "_aim")
			local bar = s.find("PowerSlider")
			local mid = s.middle(bar)
			s.client:drag({ mid, mid + Vector2.new(bar.AbsoluteSize.X, 0) }, 0.3)
			t.eq(s.find("PowerSlider"):FindFirstChild("Reading").Text, "Power 100")
			s.client:drag({ mid, mid + Vector2.new(-4, 0) }, 0.3)
			s.client:tap(s.find("Fire"))
			t.eq(#s.sent, 1)
			local sent = s.sent[1]
			t.eq(sent.angle, 68)
			t.ok(s.Rules.validate(s.state, 1, sent, 1))
			s.world:advance(0.4)
			t.ok(s.find("Shell"))
			local events = s.Rules.apply(s.state, 1, sent, 1)
			-- as if it had landed on them
			s.state.hp[2], events[1].damage = 2, { 0, 1 }
			s.push(events)
			s.world:advance(events[1].time)
			t.eq(s.find("Banner").Text, "Hit them!")
			inside(s, s.find("Banner"))
			t.ok(not s.find("Shell"))
			t.eq(s.find("Life2_3").BackgroundTransparency, 1)
			t.ok(s.find("Life2_3"):FindFirstChild("Gone").Visible)
			t.eq(s.find("Life2_2").BackgroundTransparency, 0)
			s.client:shot("tanks_" .. name .. "_landed")

			-- their shell flies, leaves a faint path, and nothing can be fired meanwhile
			local theirs = s.Rules.apply(s.state, 2, { shot = 2, angle = 60, power = 60 }, 2)
			s.push(theirs)
			s.world:advance(0.5)
			t.ok(s.find("Shell"))
			t.ok(not s.find("Fire").Active)
			s.world:advance(theirs[1].time + 1.5)
			t.ok(s.find("Trail"), "no faint path")
			s.client:shot("tanks_" .. name .. "_path")
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	t.test("clouds drift with the wind, and hold still with less movement or once closed", function()
		for _, still in { false, true } do
			local s = stage(PHONE, 1, 1, still)
			s.state.wind = 8
			s.push({})
			local cloud = s.find("Cloud1")
			local before = cloud.Position.X.Scale
			s.world:advance(2)
			if still then
				t.eq(cloud.Position.X.Scale, before)
			else
				t.ok(cloud.Position.X.Scale > before)
				s.client:run(s.view.destroy)
				local last = cloud.Position.X.Scale
				s.world:advance(1)
				t.eq(cloud.Position.X.Scale, last)
			end
		end
	end)

	t.test("each kind of obstacle is drawn, with and without the pictures", function()
		for _, kind in { "tower", "windmill", "rocks" } do
			local s = stage(PHONE, 1, 1)
			s.client:run(s.view.destroy)
			s.state.block.kind = kind
			local globals = s.client.ctx.globals
			local View = s.client:require(s.client.ctx.playerScripts.Client.Games.TankDuelView)
			s.client:run(function()
				s.view = View.mount({
					parent = s.area,
					seat = 2,
					state = copy(s.Rules.view(s.state, 2)),
					act = function() end,
					now = function()
						return 0
					end,
				})
				globals.task.wait()
			end)
			s.world:advance(0.3)
			t.eq(s.find("Obstacle"):GetAttribute("Kind"), kind)
			inside(s, s.find("Obstacle"))
			s.client:shot("tanks_obstacle_" .. kind)
		end
	end)

	t.test("the second seat sees itself on the left; less movement; resync", function()
		local s = stage(PHONE, 2, 2, true)
		local field = s.find("Field")
		t.ok(s.find("Tank1").AbsolutePosition.X < field.AbsolutePosition.X + field.AbsoluteSize.X / 3)
		s.state.wind = 6
		s.push({})
		t.eq(s.find("Wind").Text, "Wind 6")
		t.eq(s.find("Arrow1").Text, "<")
		s.client:tap(s.find("Fire"))
		t.eq(#s.sent, 1)
		t.ok(not s.find("Shell"))
		s.push({ { kind = "resync" } })
		t.ok(s.find("Fire").Active, "can be fired again")
		s.push(s.Rules.apply(s.state, 2, s.Rules.timeout(s.state, 2), 3))
		t.eq(s.find("Banner").Text, "Out of time")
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
						settings.howToSeen = { TankDuel = true }
						Store.set("settings", settings)
						session = Session.cpu("TankDuel", "medium", 3)
						Match.open(app, session, nil)
					end)
					world:advance(5)
					c:shot("tanks_match_" .. tag)
					-- play it out: drag to aim and fire, every time it is my turn
					local shots = 0
					for i = 1, 500 do
						if session.ended then
							break
						end
						local zone = c:find({ Name = "AimZone" })
						local button = c:find({ Name = "Fire" })
						if zone and button and button.Active and session.turn == 1 then
							local tank = c:find({ Name = "Tank1" })
							local from = tank.AbsolutePosition + tank.AbsoluteSize * Vector2.new(0.5, 0.54)
							local w = zone.AbsoluteSize.X
							c:drag({ from, from + Vector2.new(w * 0.3, -w * (0.25 + (i % 4) * 0.05)) }, 0.3)
							c:tap(button)
							shots += 1
							if shots == 2 then
								world:advance(0.6)
								c:shot("tanks_flying_" .. tag)
								world:advance(9)
								c:shot("tanks_mid_" .. tag)
							end
						end
						world:advance(1)
					end
					t.ok(shots > 0, "never fired")
					t.ok(session.ended, "the match did not end")
					world:advance(3)
					c:shot("tanks_end_" .. tag)
				end)
			end
		end
	end
end
