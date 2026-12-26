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

	local function stage(screen, seat, first, reducedMotion, pictures)
		local world = t.World.new({ pictures = pictures })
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

	-- The kick as it is seen: the ball in flight, the keeper, then what happened,
	-- all over the pictures and still there before the next kick.
	for _, seat in { 1, 2 } do
		for _, saved in { false, true } do
			t.test(`seat {seat}, {if saved then "a save" else "a goal"}: seen with pictures`, function()
				local s = stage(PHONE, seat, seat, false, true)
				s.Rules.apply(s.state, seat, { kick = 1, spot = 1 }, 1)
				local events =
					s.Rules.apply(s.state, 3 - seat, { kick = 1, spot = if saved then 1 else 2 }, 1)
				local done = false
				s.client:run(function()
					local state = copy(s.Rules.view(s.state, seat))
					s.client.ctx.globals.task.spawn(function()
						s.view.update(state, copy(events))
						done = true
					end)
				end)
				local ball, keeper = s.find("Ball"), s.find("Keeper")
				for _, layer in { s.find("Goal"), s.find("Turf"), keeper } do
					t.ok(ball.ZIndex > layer.ZIndex, "the ball is under " .. layer.Name)
				end
				t.ok(keeper.ZIndex > s.find("Goal").ZIndex)
				local from, dive = s.middle(ball), s.middle(keeper)
				local places, arrived = {}, nil
				for i = 1, 54 do
					s.world:advance(1 / 60)
					places[tostring(s.middle(ball))] = true
					if i == 27 then
						t.ok(not s.find("Banner"), "the result came before the ball")
						s.client:shot(`penalty_flight_{seat}_{saved}`)
					end
				end
				arrived = s.middle(ball)
				local count = 0
				for _ in places do
					count += 1
				end
				t.ok(count > 40, "the ball was seen in " .. count .. " places")
				t.ok((arrived - from).Magnitude > 80, "it did not fly")
				t.ok((s.middle(keeper) - dive).Magnitude > 30, "the keeper did not dive")
				s.world:advance(0.2)
				t.ok(s.find("Banner"))
				t.eq(s.find("Ripple") ~= nil, not saved)
				s.world:advance(0.6)
				t.ok((s.middle(ball) - arrived).Magnitude > 15, "nothing happened to the ball")
				s.client:shot(`penalty_result_{seat}_{saved}`)
				t.ok(not done, "the next kick came at once")
				s.world:advance(1)
				t.ok(done)
			end)
		end
	end

	t.test("less movement: the end is shown, and held as long", function()
		local s = stage(PHONE, 1, 1, true, true)
		s.Rules.apply(s.state, 1, { kick = 1, spot = 1 }, 1)
		local events = s.Rules.apply(s.state, 2, { kick = 1, spot = 1 }, 1)
		local done = false
		s.client:run(function()
			local state = copy(s.Rules.view(s.state, 1))
			s.client.ctx.globals.task.spawn(function()
				s.view.update(state, copy(events))
				done = true
			end)
		end)
		s.world:advance(0.1)
		local at = s.middle(s.find("Ball"))
		s.world:advance(1)
		t.eq(s.middle(s.find("Ball")), at)
		t.ok(s.find("Banner") and not done)
		s.world:advance(0.6)
		t.ok(done)
	end)

	for name, screen in { phone = PHONE, small = SMALL, pc = PC } do
		t.test("pick a spot, change it, lock it, watch it: " .. name, function()
			local s = stage(screen, 1, 1)
			t.eq(s.find("Cue").Text, "SHOOT")
			for _, id in { "Goal", "Ball", "Lock", "Cue", "Hint", "Keeper" } do
				inside(s, s.find(id))
			end
			local spots = {}
			for i = 1, 5 do
				spots[i] = s.find("Spot" .. i)
				inside(s, spots[i])
				t.ok(spots[i].AbsoluteSize.X >= 44 and spots[i].AbsoluteSize.Y >= 44, "spot too small")
				for j = 1, i - 1 do
					local a, b = spots[j], spots[i]
					local apart = a.AbsolutePosition.X + a.AbsoluteSize.X <= b.AbsolutePosition.X + 0.5
						or b.AbsolutePosition.X + b.AbsoluteSize.X <= a.AbsolutePosition.X + 0.5
						or a.AbsolutePosition.Y + a.AbsoluteSize.Y <= b.AbsolutePosition.Y + 0.5
						or b.AbsolutePosition.Y + b.AbsoluteSize.Y <= a.AbsolutePosition.Y + 0.5
					t.ok(apart, `spots {j} and {i} overlap`)
				end
			end
			t.eq(s.find("Lock").Text, "Pick a spot")
			t.ok(not s.find("Lock").Active)

			s.client:tap(spots[3])
			t.eq(#s.sent, 0, "a tap does not shoot")
			s.client:tap(spots[2])
			t.eq(s.find("Lock").Text, "Shoot")
			t.ok(spots[2]:FindFirstChild("Ring"):FindFirstChild("Pip").Visible)
			t.ok(not spots[3]:FindFirstChild("Ring"):FindFirstChild("Pip").Visible)
			s.client:shot("penalty_" .. name .. "_picked")
			s.client:tap(s.find("Lock"))
			t.eq(s.sent, { { kick = 1, spot = 2 } })
			t.eq(s.find("Cue").Text, "Locked in")
			-- locked: nothing moves and nothing more is sent
			t.ok(not spots[1].Active and not s.find("Lock").Active)
			t.eq(#s.sent, 1)
			t.ok(spots[2]:FindFirstChild("Ring"):FindFirstChild("Pip").Visible)
			t.ok(s.Rules.validate(s.state, 1, s.sent[1], 1))
			s.Rules.apply(s.state, 1, s.sent[1], 1)
			s.push({})
			t.eq(s.find("Cue").Text, "Locked in")

			local events = s.Rules.apply(s.state, 2, { kick = 1, spot = 3 }, 2)
			s.push(events)
			s.world:advance(0.25)
			t.ok(not s.find("Spot1") and not s.find("Banner"))
			s.client:shot("penalty_" .. name .. "_flight")
			s.world:advance(1)
			t.eq(s.find("Banner").Text, "GOAL!")
			s.world:advance(1.5)
			inside(s, s.find("Banner"))
			t.ok(s.find("Dot1_1:goal"))
			s.client:shot("penalty_" .. name .. "_goal")

			-- my turn in the gloves
			s.push(s.Rules.tick(s.state, 2.1 + s.Rules.SHOW))
			t.eq(s.find("Cue").Text, "SAVE")
			t.ok(not s.find("Banner"))
			s.client:tap(s.find("Spot4"))
			t.eq(s.find("Lock").Text, "Dive")
			s.client:tap(s.find("Lock"))
			t.eq(s.sent[2], { kick = 2, spot = 4 })
			s.Rules.apply(s.state, 1, s.sent[2], 6)
			s.push(s.Rules.apply(s.state, 2, { kick = 2, spot = 4 }, 6))
			s.world:advance(1.2)
			t.eq(s.find("Banner").Text, "You saved it!")
			t.ok(s.find("Dot2_1:save"), "their kick is marked as saved")
			s.client:shot("penalty_" .. name .. "_saved")
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	t.test("an unlocked pick is never sent; resync; less movement", function()
		local s = stage(PHONE, 1, 1, true)
		s.client:tap(s.find("Spot1"))
		s.world:advance(11)
		t.eq(#s.sent, 0, "the server picks for someone out of time")
		s.client:tap(s.find("Lock"))
		t.eq(#s.sent, 1)
		-- refused: the choice can be made again
		s.push({ { kind = "resync" } })
		t.eq(s.find("Cue").Text, "SHOOT")
		t.eq(s.find("Lock").Text, "Shoot")
		s.client:tap(s.find("Spot5"))
		s.client:tap(s.find("Lock"))
		s.Rules.apply(s.state, 1, s.sent[2], 1)
		s.push(s.Rules.apply(s.state, 2, { kick = 1, spot = 1 }, 1))
		s.world:advance(0.2)
		t.ok(s.find("Banner"), "with less movement the result is there at once")
		s.push(s.Rules.tick(s.state, 1.1 + s.Rules.SHOW))
		t.eq(s.find("Cue").Text, "SAVE")
		t.eq(s.find("Lock").Text, "Pick a spot")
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

		local function act(i, action)
			clients[i]:run(function()
				remotes[i].Act:FireServer(starts[i].matchId, action)
			end)
			world:advance(0.5)
		end
		-- Every key and value in what was sent, to see no spot slips out.
		local function keys(value, found)
			if type(value) == "table" then
				for k, v in value do
					found[k] = true
					keys(v, found)
				end
			end
			return found
		end

		for kick = 1, 2 do
			local shooter = if (starts[1].state.shooter == starts[1].seat) == (kick == 1) then 1 else 2
			-- the shooter goes first on one kick, the keeper on the other
			local first = if kick == 1 then shooter else 3 - shooter
			local other = 3 - first
			table.clear(pushes[1])
			table.clear(pushes[2])
			act(first, { kick = kick, spot = 4 })
			for _, update in pushes[other] do
				t.eq(update.events, {})
				t.eq(update.state.mine, nil)
				t.eq(update.state.picks, nil)
				t.eq(update.state.seed, nil)
				-- only the kicks already taken may name a spot
				local now = table.clone(update.state)
				now.history = nil
				local found = keys(now, {})
				t.ok(not found.spot and not found.dive and not found.mine, "the choice was sent early")
			end
			t.eq(pushes[first][#pushes[first]].state.mine, 4)
			act(other, { kick = kick, spot = 5 })
			for i = 1, 2 do
				local last = pushes[i][#pushes[i]]
				t.eq(last.events[1].kind, "kick")
				t.eq(last.events[1].record.outcome, "goal")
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
					for i = 1, 400 do
						local lock = c:find({ Name = "Lock" })
						if not lock or session.state.done then
							break
						end
						local spot = c:find({ Name = "Spot" .. (1 + i % 5) })
						if session.state.phase == "aim" and spot and spot.Active then
							c:tap(spot)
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
