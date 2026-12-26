-- Air Hockey's screen at three sizes, and two people playing it through the real
-- server over a slow, uneven line.

local SCREENS = {
	{ name = "small", viewport = Vector2.new(320, 568), area = Vector2.new(300, 330) },
	{ name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 520) },
	{ name = "pc", viewport = Vector2.new(1440, 810), area = Vector2.new(640, 620) },
}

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

	local function stage(screen, seat, theme, pictures)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(3)
		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games.AirHockey.Rules)
		local View = client:require(scripts.Games.AirHockeyView)
		local Theme = client:require(scripts.Ui.Theme)
		if pictures then
			local Images = client:require(scripts.Ui.Images)
			Images.sheets["play-airhockey"] = "rbxasset://harness/play-airhockey.png"
		end
		local s = { world = world, client = client, Rules = Rules, sent = {}, now = 0 }
		s.state = Rules.new(1, seat)
		client:run(function()
			Theme.set(theme)
			local gui = globals.Instance.new("ScreenGui")
			gui.DisplayOrder = 100
			local back = globals.Instance.new("Frame")
			back.Size = UDim2.fromScale(1, 1)
			Theme.bind(back, { BackgroundColor3 = "bg" })
			back.Parent = gui
			local area = globals.Instance.new("Frame")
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
				return x:IsDescendantOf(s.area) and x.Name == name
			end)
		end
		function s.centre(name)
			local object = s.find(name)
			return object.AbsolutePosition + object.AbsoluteSize / 2
		end
		function s.run(seconds)
			for _ = 1, math.floor(seconds * 30) do
				s.now += 1 / 30
				world:advance(1 / 30)
			end
		end
		return s
	end

	t.test("your end is at the bottom and the mallet follows a drag, in both seats", function()
		for seat = 1, 2 do
			local s = stage(SCREENS[2], seat, "light")
			local board = s.find("Table")
			local middle = board.AbsolutePosition.Y + board.AbsoluteSize.Y / 2
			t.ok(s.centre("Mine").Y > middle, "mine is at the bottom")
			t.ok(s.centre("Theirs").Y < middle)
			local from = s.centre("Mine")
			local to = Vector2.new(board.AbsolutePosition.X + 30, board.AbsolutePosition.Y)
			s.client:drag({ from, to }, 0.2)
			s.run(0.5)
			local at = s.centre("Mine")
			t.ok(at.X < from.X - 30, "it moved left")
			t.ok(at.Y > middle, "and stayed in its own half")
			t.ok(#s.sent > 0 and #s.sent <= 8, "a few points sent: " .. #s.sent)
			for _, action in s.sent do
				t.ok(s.Rules.validate(s.state, seat, action, s.now))
			end
			local before = #s.sent
			s.run(1)
			t.eq(#s.sent, before, "nothing is sent while it rests")
		end
	end)

	t.test("it fits at every size, in both themes, drawn or with pictures", function()
		for _, screen in SCREENS do
			for _, theme in { "light", "dark" } do
				local s = stage(screen, 1, theme)
				s.state.base.x, s.state.base.y = 0.62, 0.95
				s.state.base.score = { 1, 0 }
				s.client:run(function()
					s.view.update(copy(s.Rules.view(s.state, 1)), {})
				end)
				s.run(0.2)
				local board, area = s.find("Table"), s.area
				for _, axis in { "X", "Y" } do
					t.ok(board.AbsolutePosition[axis] - 10 >= area.AbsolutePosition[axis] - 0.5)
					t.ok(
						board.AbsolutePosition[axis] + board.AbsoluteSize[axis] + 10
							<= area.AbsolutePosition[axis] + area.AbsoluteSize[axis] + 0.5
					)
				end
				t.ok(s.find("Note"), "the goal is said")
				s.client:shot(`airhockey-{screen.name}-{theme}`)
			end
		end
		local s = stage(SCREENS[2], 2, "dark", true)
		t.ok(s.find("airTable") or s.find("Table"))
		s.client:shot("airhockey-pictures")
	end)

	-- The whole game: two screens, the server, and fingers dragging.
	t.test("two people play over 150 ms with jitter", function()
		local world = t.World.new({ latency = 0.15 })
		local server = world:startServer()
		local clients = {
			server:join({ UserId = 1, Name = "Robin", viewport = Vector2.new(390, 844) }),
			server:join({ UserId = 2, Name = "Sam", viewport = Vector2.new(320, 568) }),
		}
		world:advance(3)
		local remotes, ends, updates = {}, {}, { 0, 0 }
		for i, client in clients do
			client:run(function()
				local Store = client:require(client.ctx.playerScripts.Client.Core.Store)
				local settings = table.clone(Store.get("settings"))
				settings.howToSeen = { AirHockey = true }
				Store.set("settings", settings)
				remotes[i] = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
				remotes[i].Push.OnClientEvent:Connect(function(kind, payload)
					if kind == "update" then
						updates[i] += 1
					elseif kind == "end" then
						ends[i] = payload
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
		local room = call(1, "RoomCreate", { gameId = "AirHockey" })
		call(2, "RoomJoin", { code = room.code })
		world:advance(8)

		-- Each finger goes after the puck it can see.
		local function centre(object)
			return object.AbsolutePosition + object.AbsoluteSize / 2
		end
		for turn = 1, 24 do
			local i = 1 + turn % 2
			local client = clients[i]
			local puck, mine = client:find({ Name = "Puck" }), client:find({ Name = "Mine" })
			if puck and mine then
				local at = centre(puck)
				client:drag({ centre(mine), at + Vector2.new(0, 40), at - Vector2.new(0, 10) }, 0.4)
			end
			world.latency = 0.15 + (turn % 3 - 1) * 0.015
			world:advance(0.3)
			if turn == 9 then
				clients[1]:shot("airhockey-match-phone")
				clients[2]:shot("airhockey-match-small")
			end
		end
		local seconds = 24 * 0.7
		t.ok(updates[1] > 0 and updates[1] / seconds <= 20, "updates " .. updates[1] / seconds)
		world:advance(125, { dt = 0.05 })
		t.ok(ends[1] and ends[2], "the match ended")
		t.eq(ends[1].result, ends[2].result)
		t.ok(ends[1].result.reason == "time" or ends[1].result.reason == "goals", ends[1].result.reason)
		clients[1]:shot("airhockey-end-phone")
	end)
end
