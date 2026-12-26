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

	local function stage(screen, seat, theme, pictures, reducedMotion)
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
			for _ = 1, math.floor(seconds * 60) do
				s.now += 1 / 60
				world:advance(1 / 60)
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

	local Physics -- of the last stage
	local function centre(object)
		return object.AbsolutePosition + object.AbsoluteSize / 2
	end

	-- Records what is on screen after every frame. A serve may move the puck at
	-- once; anything else must be a glide, and it never goes inside a mallet.
	local function watch(client, root)
		local seen = { frames = 0, worst = 0, inside = 0, moved = 0, flashes = 0 }
		client:run(function()
			local RunService = game:GetService("RunService")
			local last = nil
			local lit = false
			RunService.Heartbeat:Connect(function(delta)
				local function find(name)
					return client:find(function(x)
						return x.Name == name and (not root or x:IsDescendantOf(root()))
					end)
				end
				local puck, mine, theirs, board = find("Puck"), find("Mine"), find("Theirs"), find("Table")
				if not (puck and mine and theirs and board) then
					last = nil
					return
				end
				local unit = board.AbsoluteSize.X
				local p = centre(puck)
				seen.frames += 1
				for _, mallet in { mine, theirs } do
					local reach = puck.AbsoluteSize.X / 2 + mallet.AbsoluteSize.X / 2
					seen.inside = math.max(seen.inside, (reach - (centre(mallet) - p).Magnitude) / unit)
				end
				if last then
					local u = (p.X - board.AbsolutePosition.X) / unit
					local v = (p.Y - board.AbsolutePosition.Y) / board.AbsoluteSize.Y
					local served = math.abs(u - 0.5) < 0.02
						and (math.abs(v - 0.3125) < 0.02 or math.abs(v - 0.6875) < 0.02)
					local step = (p - last).Magnitude / unit
					if not served and delta > 0 then
						seen.worst = math.max(seen.worst, step / delta)
					end
					if step > 0.001 then
						seen.moved += 1
					end
				end
				last = p
				local flash = find("Impact")
				if flash and not lit then
					seen.flashes += 1
				end
				lit = flash ~= nil
			end)
		end)
		return seen
	end

	-- The fastest the puck is ever drawn going, in table widths a second: its own
	-- catching up, or a mallet (3) sliding it along a rail. No frame jumps further.
	local GLIDE = 4.8

	-- Their swing, which the server hears of `late` seconds after it was made.
	local function lateHit(seat, late, reducedMotion)
		local s = stage(SCREENS[2], seat, "light", true, reducedMotion)
		Physics = s.client:require(
			s.client.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.AirHockey.Physics
		)
		local them = 3 - seat
		local far = if them == 1 then 1 else -1 -- from their goal towards the middle
		local base = s.state.base
		base.x, base.y = 0.5, if them == 1 then 0.5 else 1.1
		base.vx, base.vy = 0.05, 0
		base.side, base.sideAt = them, 0
		local function push()
			local view = copy(s.Rules.view(s.state, seat))
			s.client:run(function()
				s.view.update(view, {})
			end)
		end
		local behind = base.y - far * 0.3
		s.state.keys[them] = { { t = -100, x = 0.5, y = behind } }
		push()
		local seen = watch(s.client, function()
			return s.area
		end)
		s.run(1)
		local struck = s.now
		s.run(late)
		table.insert(s.state.keys[them], { t = struck, x = 0.5, y = behind + far * 0.3 })
		push()
		s.run(0.8)
		return s, seen
	end

	t.test("between words from the server the puck glides", function()
		local s = stage(SCREENS[2], 1, "light", true)
		s.state.base.vx, s.state.base.vy = 0.3, 0.8
		s.client:run(function()
			s.view.update(copy(s.Rules.view(s.state, 1)), {})
		end)
		local seen = watch(s.client, function()
			return s.area
		end)
		s.run(1)
		t.ok(seen.moved >= seen.frames - 2, `moved in {seen.moved} of {seen.frames}`)
		t.ok(seen.worst <= GLIDE, "jumped: " .. seen.worst)
	end)

	t.test("a hit heard of late is shown as a glide off the mallet, in both seats", function()
		for seat = 1, 2 do
			for _, late in { 0.1, 0.25, 0.38 } do
				local s, seen = lateHit(seat, late)
				local tag = `seat {seat}, {late}s late: `
				t.ok(seen.worst <= GLIDE, tag .. "jumped at " .. seen.worst)
				t.ok(seen.inside <= 0.012, tag .. "inside a mallet by " .. seen.inside)
				t.ok(seen.flashes >= 1, tag .. "no flash")
				t.ok(not s.find("Impact"), tag .. "the flash stayed")
				-- and it ends where the server says it is
				local board = s.find("Table")
				local head = s.client
					:require(
						s.client.ctx.globals.game:GetService("ReplicatedStorage").Shared.Games.AirHockey.Predict
					)
					.new(seat, s.Rules.view(s.state, seat))
				local puck = head:head(s.now)
				local u = if seat == 1 then puck.x else 1 - puck.x
				local v = if seat == 1 then 1 - puck.y / 1.6 else puck.y / 1.6
				local want = board.AbsolutePosition + board.AbsoluteSize * Vector2.new(u, v)
				local off = (s.centre("Puck") - want).Magnitude / board.AbsoluteSize.X
				t.ok(off < 0.02, tag .. "ended away from the truth by " .. off)
			end
		end
	end)

	t.test("less movement: the hit is not flashed", function()
		local _, seen = lateHit(1, 0.25, true)
		t.eq(seen.flashes, 0)
		t.ok(seen.worst <= GLIDE, "jumped: " .. seen.worst)
	end)

	t.test("a computer match glides and hits", function()
		local world = t.World.new({ pictures = true })
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin", viewport = Vector2.new(390, 844) })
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
		c:run(function()
			local settings = table.clone(Store.get("settings"))
			settings.howToSeen = { AirHockey = true }
			Store.set("settings", settings)
			Match.open(app, Session.cpu("AirHockey", "hard"), nil)
		end)
		world:advance(3.2)
		local seen = watch(c)
		for _ = 1, 20 do
			local puck, mine = c:find({ Name = "Puck" }), c:find({ Name = "Mine" })
			if puck and mine then
				c:drag(
					{ centre(mine), centre(puck) + Vector2.new(0, 40), centre(puck) - Vector2.new(0, 20) },
					0.4
				)
			end
			world:advance(0.5)
		end
		t.ok(seen.frames > 300, "frames " .. seen.frames)
		t.ok(seen.worst <= GLIDE, "jumped: " .. seen.worst)
		t.ok(seen.inside <= 0.012, "inside a mallet by " .. seen.inside)
		t.ok(seen.flashes > 0, "no hit was flashed")
		c:shot("airhockey-cpu")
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

		local seen = { watch(clients[1]), watch(clients[2]) }

		-- Each finger goes after the puck it can see.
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
		for i = 1, 2 do
			t.ok(seen[i].worst <= GLIDE, `seat {i} jumped: {seen[i].worst}`)
			t.ok(seen[i].inside <= 0.012, `seat {i} inside a mallet by {seen[i].inside}`)
			t.ok(seen[i].flashes > 0, `seat {i} saw no hit flashed`)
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
