-- Penalty Shootout: the view on its own, a room on the real server to see what
-- each player is sent, and the whole match screen at three sizes.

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
		local Rules = client:require(shared.Games.PenaltyShootout.Rules)
		local View = client:require(scripts.Games.PenaltyShootoutView)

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
		-- A point of the goal: x -1..1 across, y 0..1 up.
		function s.point(x, y)
			local goal = s.find("Goal")
			local low, size = goal.AbsolutePosition, goal.AbsoluteSize
			return Vector2.new(low.X + (x + 1) / 2 * size.X, low.Y + (1 - y) * size.Y)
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
		t.test("aim, set the power, shoot, watch it: " .. name, function()
			local s = stage(screen, 1, 1)
			t.eq(s.find("Cue").Text, "SHOOT")
			for _, id in { "Goal", "Ball", "Slider", "Lock", "Cue", "Hint", "Keeper" } do
				inside(s, s.find(id))
			end
			t.ok(s.find("Lock").AbsoluteSize.Y >= 44 and s.find("Slider").AbsoluteSize.Y >= 44)

			-- drag from the ball into the top corner
			local ball = s.middle(s.find("Ball"))
			s.client:drag({ ball, s.point(0.9, 0.8) }, 0.6)
			t.eq(#s.sent, 0, "aiming is not shooting")
			t.near(s.middle(s.find("Aim")).X, s.point(0.9, 0.8).X, 2)
			local slider = s.find("Slider")
			local low, width = slider.AbsolutePosition, slider.AbsoluteSize.X
			local y = s.middle(slider).Y
			s.client:drag({ Vector2.new(low.X + width / 2, y), Vector2.new(low.X + width - 2, y) }, 0.3)
			t.eq(s.find("Reading").Text, "Power 100%")
			t.eq(s.find("Hint").Text, "Too hard: misses!")
			local lands = s.find("Lands")
			t.ok(lands, "where it really goes is shown")
			inside(s, lands)
			s.client:shot("penalty_" .. name .. "_too_hard")
			s.client:drag({ Vector2.new(low.X + width - 2, y), Vector2.new(low.X + width * 0.62, y) }, 0.3)

			s.client:tap(s.find("Lock"))
			t.eq(#s.sent, 1)
			local sent = s.sent[1]
			t.near(sent.x, 0.9, 0.03)
			t.near(sent.y, 0.8, 0.04)
			t.eq(sent.kick, 1)
			t.eq(s.find("Cue").Text, "Locked in")
			-- locked: nothing moves and nothing more is sent
			s.client:drag({ ball, s.point(-0.5, 0.5) }, 0.3)
			t.near(s.middle(s.find("Aim")).X, s.point(0.9, 0.8).X, 2)
			t.ok(s.Rules.validate(s.state, 1, sent, 1))
			s.Rules.apply(s.state, 1, sent, 1)
			s.push({})
			t.eq(s.find("Cue").Text, "Locked in")

			local events = s.Rules.apply(s.state, 2, { kick = 1, x = -0.7, y = 0.3, early = 1 }, 2)
			s.push(events)
			s.world:advance(0.25)
			t.ok(not s.find("Aim") and not s.find("Banner"))
			s.client:shot("penalty_" .. name .. "_flight")
			s.world:advance(1)
			t.eq(s.find("Banner").Text, "GOAL!")
			inside(s, s.find("Banner"))
			t.ok(s.find("Dot1_1:goal"))
			s.client:shot("penalty_" .. name .. "_goal")

			-- my turn in the gloves
			s.push(s.Rules.tick(s.state, 2.1 + s.Rules.SHOW))
			t.eq(s.find("Cue").Text, "SAVE")
			t.ok(not s.find("Banner"))
			s.client:drag({ s.middle(s.find("Keeper")), s.point(-0.6, 0.4) }, 0.4)
			t.near(s.middle(s.find("Reach")).X, s.point(-0.6, 0.4).X, 3)
			inside(s, s.find("Reach"))
			s.client:shot("penalty_" .. name .. "_save_aim")
			s.client:tap(s.find("Lock"))
			local mine = s.sent[2]
			t.near(mine.x, -0.6, 0.03)
			t.eq({ mine.kick, mine.early }, { 2, 0.5 })
			s.Rules.apply(s.state, 1, mine, 6)
			s.push(s.Rules.apply(s.state, 2, { kick = 2, x = -0.6, y = 0.4, power = 0.6 }, 6))
			s.world:advance(1.2)
			t.eq(s.find("Banner").Text, "You saved it!")
			t.ok(s.find("Dot2_1:save"), "their kick is marked as saved")
			s.client:shot("penalty_" .. name .. "_saved")
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	t.test("a choice not locked goes when time is nearly up; resync; less movement", function()
		local s = stage(PHONE, 1, 1, true)
		s.client:drag({ s.middle(s.find("Ball")), s.point(0.5, 0.4) }, 0.3)
		s.world:advance(9.7)
		t.eq(#s.sent, 1)
		-- refused: the choice can be made again
		s.push({ { kind = "resync" } })
		t.eq(s.find("Cue").Text, "SHOOT")
		t.eq(s.find("Lock").Text, "Shoot")
		-- a quick flick carries on to the goal
		local ball = s.middle(s.find("Ball"))
		local goal = s.point(0, 0)
		s.client:drag({ ball, Vector2.new(ball.X + 20, goal.Y + 10) }, 0.1)
		s.client:tap(s.find("Lock"))
		t.ok(s.sent[2].y > 0.3 and s.sent[2].x > 0, `flick went to {s.sent[2].x} {s.sent[2].y}`)
		s.Rules.apply(s.state, 1, s.sent[2], 1)
		s.push(s.Rules.apply(s.state, 2, { kick = 1, x = -0.8, y = 0.5, early = 1 }, 1))
		s.world:advance(0.2)
		t.ok(s.find("Banner"), "with less movement the result is there at once")
		-- a drag that ran over the end of the kick is dropped
		s.push(s.Rules.tick(s.state, 1.1 + s.Rules.SHOW))
		t.eq(s.find("Cue").Text, "SAVE")
		t.eq(#s.sent, 2)
	end)

	t.test("neither player is sent the other's choice before both are in", function()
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
		local room = call(1, "RoomCreate", { gameId = "PenaltyShootout" })
		call(2, "RoomJoin", { code = room.code })
		world:advance(7)
		t.ok(starts[1] and starts[2])

		-- Every number and key in what was sent, looking for the secret ones.
		local function holds(value, secret)
			if type(value) ~= "table" then
				return value == secret
			end
			for _, v in value do
				if holds(v, secret) then
					return true
				end
			end
			return false
		end
		local function act(i, action)
			clients[i]:run(function()
				remotes[i].Act:FireServer(starts[i].matchId, action)
			end)
			world:advance(0.5)
		end

		for kick = 1, 2 do
			local shooter = if (starts[1].state.shooter == starts[1].seat) == (kick == 1) then 1 else 2
			-- the shooter goes first on one kick, the keeper on the other
			local first = if kick == 1 then shooter else 3 - shooter
			local other = 3 - first
			-- numbers of its own each kick: the last one is in the history by now
			local a, b, c = 0.123456 + kick / 100, 0.234567 + kick / 100, 0.345678 + kick / 100
			local secret = { kick = kick, x = a, y = b }
			secret[if first == shooter then "power" else "early"] = c
			table.clear(pushes[1])
			table.clear(pushes[2])
			act(first, secret)
			for _, update in pushes[other] do
				t.eq(update.events, {})
				t.eq(update.state.mine, nil)
				for _, n in { a, b, c } do
					t.ok(not holds(update, n), "the choice was sent early")
				end
			end
			t.ok(holds(pushes[first], a), "my own choice comes back to me")
			local reply = { kick = kick, x = -0.5, y = 0.5 }
			reply[if other == shooter then "power" else "early"] = 0.5
			act(other, reply)
			for i = 1, 2 do
				t.ok(holds(pushes[i], a), "both see the kick")
				t.eq(pushes[i][#pushes[i]].events[1].kind, "kick")
			end
			t.eq(pushes[1][#pushes[1]].state.history, pushes[2][#pushes[2]].state.history)
			world:advance(3.5)
		end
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
						settings.howToSeen = { PenaltyShootout = true }
						Store.set("settings", settings)
						session = Session.cpu("PenaltyShootout", "medium", 3)
						Match.open(app, session, nil)
					end)
					world:advance(5)
					c:shot("penalty_match_" .. tag)
					-- play it out: lock whatever is set, every kick
					for _ = 1, 200 do
						local lock = c:find({ Name = "Lock" })
						if not lock or session.state.done then
							break
						end
						if session.state.phase == "aim" and lock.Active then
							c:tap(lock)
						end
						world:advance(1)
					end
					t.ok(session.state.done, "the match did not end")
					world:advance(3)
					c:shot("penalty_end_" .. tag)
				end)
			end
		end
	end
end
