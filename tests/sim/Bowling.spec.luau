-- Bowling: the view on its own and the whole match screen at three sizes.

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

	local function stage(screen, options, reducedMotion)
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
		local Rules = client:require(shared.Games.Bowling.Rules)
		local View = client:require(scripts.Games.BowlingView)

		local s = { world = world, client = client, Rules = Rules, sent = {}, now = 0 }
		s.state = Rules.new(1, 1, options)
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
				globals.task.spawn(s.view.update, state, copy(events))
			end)
			world:advance(0.1)
		end
		-- where a swipe starts: the ball waiting at the foul line
		function s.ball()
			local ball = s.find("Ball")
			return ball.AbsolutePosition + ball.AbsoluteSize / 2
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
		t.test("swipe up to bowl, and the pins fall as the rules say: " .. name, function()
			local s = stage(screen)
			for _, id in { "Cards", "Lane", "Ball", "Pin1", "Pin7", "Pin10", "Hint", "Frame5" } do
				inside(s, s.find(id))
			end
			t.ok(s.find("Zone").AbsoluteSize.Y >= 44)
			local from = s.ball()
			local up = s.find("Lane").AbsoluteSize.Y * 0.3
			-- a tiny swipe is not a throw
			s.client:drag({ from, from - Vector2.new(0, 10) }, 0.2)
			t.eq(#s.sent, 0)
			s.client:drag({ from, from - Vector2.new(-4, up) }, 0.2)
			t.eq(#s.sent, 1)
			local sent = s.sent[1]
			t.near(sent.x, 0, 0.5)
			t.ok(sent.dir > 0 and sent.dir < 0.05, "dir " .. sent.dir)
			t.eq(sent.spin, 0)
			t.ok(s.Rules.validate(s.state, 1, sent, 0))
			local events = s.Rules.apply(s.state, 1, sent, 0)
			s.world:advance(1.2)
			s.client:shot("bowling_" .. name .. "_rolling")
			s.push(events)
			s.world:advance(0.5)
			s.client:shot("bowling_" .. name .. "_falling")
			s.world:advance(events[1].time - 1.6)
			t.ok(s.find("Banner"), "no word on the ball")
			inside(s, s.find("Banner"))
			s.client:shot("bowling_" .. name .. "_down")
			s.world:advance(2)
			-- only the standing pins are left, and the card shows the count
			for i = 1, 10 do
				t.eq(s.find("Pin" .. i) ~= nil, table.find(s.state.standing[1], i) ~= nil, "pin " .. i)
			end
			t.ok(s.find("Frame1"):FindFirstChild("Marks").Text ~= "")

			-- their strike shows on their card without touching my lane
			local their = s.Rules.apply(s.state, 2, { n = 1, x = 3, dir = 0, spin = 0 }, 1)
			s.push(their)
			local theirs = s.find("Theirs"):FindFirstChild("Frame1"):FindFirstChild("Marks").Text
			t.ok(theirs ~= "", "their card")

			-- a curved swipe after sliding to one side
			s.now = 10
			local start = s.ball()
			local side = start + Vector2.new(30, 0)
			s.client:drag({ start, side, side + Vector2.new(18, -up / 2), side + Vector2.new(0, -up) }, 0.3)
			t.eq(#s.sent, 2)
			t.ok(s.sent[2].x > 3, "slid to " .. s.sent[2].x)
			t.ok(s.sent[2].spin < -0.2, "spin " .. s.sent[2].spin)
			s.client:run(s.view.destroy)
			t.eq(#s.area:GetChildren(), 0)
		end)
	end

	t.test("practice alone, less movement, resync and time", function()
		local s = stage(PHONE, { solo = true }, true)
		t.ok(not s.find("Theirs"))
		local from = s.ball()
		s.client:drag({ from, from - Vector2.new(0, 120) }, 0.2)
		t.eq(#s.sent, 1)
		s.world:advance(8)
		s.push({ { kind = "resync" } })
		t.eq(s.find("Frame1"):FindFirstChild("Marks").Text, "")
		s.client:drag({ from, from - Vector2.new(0, 120) }, 0.2)
		t.eq(#s.sent, 2, "can bowl again")
		s.push(s.Rules.finish(s.state, 150))
		t.eq(s.find("Banner").Text, "Time!")
	end)

	for _, size in
		{
			{ "phone", Vector2.new(390, 844) },
			{ "small", Vector2.new(320, 568) },
			{ "pc", Vector2.new(1280, 800) },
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
						settings.howToSeen = { Bowling = true }
						Store.set("settings", settings)
						session = Session.solo("Bowling")
						Match.open(app, session, nil)
					end)
					world:advance(5)
					c:shot("bowling_match_" .. tag)
					local throws = 0
					for _ = 1, 60 do
						if session.ended then
							break
						end
						local ball = c:find({ Name = "Ball" })
						if ball then
							local from = ball.AbsolutePosition + ball.AbsoluteSize / 2
							throws += 1
							c:drag({ from, from - Vector2.new(throws % 3 - 1, 130) }, 0.2)
							if throws == 7 then
								world:advance(2)
								c:shot("bowling_mid_" .. tag)
								world:advance(3)
								c:shot("bowling_next_" .. tag)
							end
						end
						world:advance(5)
					end
					t.ok(session.ended, "the match did not end")
					world:advance(3)
					c:shot("bowling_end_" .. tag)
				end)
			end
		end
	end
end
