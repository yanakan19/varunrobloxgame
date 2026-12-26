--!nocheck
-- Watching their turn: two real clients, the real server, real drags. The aim
-- reaches the other side only, junk never costs a move, and the clock waits.
local function seenHowTo(c)
	c:run(function()
		local Store = c:require(c.ctx.playerScripts.Client.Core.Store)
		local settings = table.clone(Store.get("settings"))
		settings.howToSeen = setmetatable({}, {
			__index = function()
				return true
			end,
		})
		Store.set("settings", settings)
	end)
end

return function(t)
	local PHONE, SMALL, WIDE = Vector2.new(390, 844), Vector2.new(320, 568), Vector2.new(1280, 800)

	-- A room of two playing `id`. seats[n] is the client in seat n.
	local function match(id, options)
		options = options or {}
		local world = t.World.new({ latency = options.latency, pictures = true })
		local server = world:startServer()
		local clients = {
			server:join({ UserId = 1, Name = "Robin", viewport = options.first or PHONE }),
			server:join({
				UserId = 2,
				Name = "Sam",
				viewport = options.second or WIDE,
				reducedMotion = options.still,
			}),
		}
		world:advance(3 + 4 * (options.latency or 0))
		for _, client in clients do
			seenHowTo(client)
		end
		local Rules = server:require("ReplicatedStorage.Shared.Games." .. id .. ".Rules")
		local g = { world = world, server = server, clients = clients, Rules = Rules }
		local new = Rules.new
		Rules.new = function(...)
			g.state = new(...)
			return g.state
		end
		local remotes, log, starts = {}, { {}, {} }, {}
		for i, client in clients do
			client:run(function()
				remotes[i] = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
				remotes[i].Push.OnClientEvent:Connect(function(kind, payload)
					table.insert(
						log[i],
						{ kind = kind, payload = payload, at = workspace:GetServerTimeNow() }
					)
					if kind == "start" then
						starts[i] = payload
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
		local room = call(1, "RoomCreate", { gameId = id, rounds = options.rounds })
		world:advance(2 * (options.latency or 0))
		call(2, "RoomJoin", { code = room.code })
		world:advance(4 + 2 * (options.latency or 0))
		t.ok(starts[1] and starts[2], id .. " did not start")

		g.seats, g.log = {}, {}
		local index = {}
		for i = 1, 2 do
			local seat = starts[i].seat
			g.seats[seat], g.log[seat], index[seat] = clients[i], log[i], i
		end
		function g.act(seat, action)
			local i = index[seat]
			clients[i]:run(function()
				remotes[i].Act:FireServer(starts[i].matchId, action)
			end)
		end
		function g.leave(seat)
			call(index[seat], "RoomLeave", {})
		end
		-- The recordings a seat was sent, newest last.
		function g.watched(seat)
			local out = {}
			for _, item in g.log[seat] do
				if item.kind == "update" then
					for _, event in item.payload.events do
						if event.kind == "watch" then
							table.insert(out, event)
						end
					end
				end
			end
			return out
		end
		function g.last(seat, kind)
			local found
			for _, item in g.log[seat] do
				if item.kind == kind then
					found = item
				end
			end
			return found
		end
		function g.find(seat, name)
			return g.seats[seat]:find(function(x)
				return x.Name == name
			end)
		end
		-- Waits for `name` to show on a seat's screen.
		function g.sees(seat, name, seconds)
			for _ = 1, (seconds or 3) * 20 do
				world:advance(0.05)
				if g.find(seat, name) then
					return true
				end
			end
			return false
		end
		function g.centre(seat, name)
			local x = g.find(seat, name)
			t.ok(x, name .. " is not there")
			return x.AbsolutePosition + x.AbsoluteSize / 2
		end
		return g
	end

	local function recording(size, samples)
		local out = {}
		for i = 1, size * (samples or 30) do
			out[i] = i % 7 * 100
		end
		return out
	end

	local MOVES = {
		Pool = { 5, { x = 0, y = 1, power = 0.3 } },
		Darts = { 2, { dart = 1, x = 0, y = 0 } },
		CupPong = { 4, { x = 0, y = 0.5 } },
		CupPongAim = { 2, { x = 0, y = 0.5 } },
		Bowling = { 3, { n = 1, x = 0, dir = 0, spin = 0 } },
		MiniGolf = { 3, { x = 0, y = -1, power = 0.4 } },
	}

	for _, id in { "Pool", "Darts", "CupPong", "CupPongAim", "Bowling", "MiniGolf" } do
		t.test(`{id}: the recording goes to the other side only`, function()
			local g = match(id)
			local size, move = MOVES[id][1], table.clone(MOVES[id][2])
			local turn = g.Rules.turn(g.state)
			local actor = if turn == 0 then 1 else turn
			move.watch = recording(size)
			g.act(actor, move)
			g.world:advance(1)
			t.eq(#g.watched(3 - actor), 1, "not sent")
			t.eq(g.watched(3 - actor)[1].data, recording(size))
			t.eq(g.watched(3 - actor)[1].seat, actor)
			t.eq(#g.watched(actor), 0, "sent back to the thrower")
			g.world:advance(8)
		end)
	end

	t.test("junk and oversized recordings are dropped, never the move", function()
		local g = match("Darts")
		local deep = {}
		local at = deep
		for _ = 1, 40 do
			at[1] = {}
			at = at[1]
		end
		local huge = table.create(50000, 1)
		local junk = {
			"junk",
			string.rep("x", 200000),
			7,
			false,
			{},
			{ 1 },
			{ 1, 0 / 0 },
			{ 1, math.huge },
			{ 1, 0.5 },
			{ 1, 1e9 },
			{ a = 1 },
			deep,
			huge,
			recording(2, 31),
		}
		for i, value in junk do
			local turn = g.state.turn
			local count = g.state.count
			g.act(turn, { dart = count + 1, x = 0, y = 0, watch = value })
			g.world:advance(2)
			t.eq(g.state.count, count + 1, "move refused with junk " .. i)
			t.eq(#g.watched(1) + #g.watched(2), 0, "junk passed on " .. i)
		end
		-- a move that is itself too big or wrong is still refused
		local count = g.state.count
		g.act(g.state.turn, { dart = count + 1, x = 99, y = 0, watch = recording(2) })
		g.world:advance(1)
		t.eq(g.state.count, count)
		t.eq(#g.watched(1) + #g.watched(2), 0, "a refused move showed an aim")
	end)

	-- Seconds the deadline of the newest update stands past a plain turn.
	local function extra(g, seat)
		local item = g.last(seat, "update")
		local pause = 0
		for _, event in item.payload.events do
			pause += event.pause or 0
		end
		return item.payload.deadline - item.at - g.Rules.turnSeconds - pause
	end

	t.test("the turn clock waits for the playback, and only for the one watching", function()
		local plain = match("CupPong")
		local first = plain.state.turn
		plain.act(first, { x = 1, y = 0 })
		plain.world:advance(1)
		plain.act(first, { x = 1, y = 0 })
		plain.world:advance(0.5)
		t.eq(plain.state.turn, 3 - first)
		assert(math.abs(extra(plain, 3 - first)) < 0.2, "no recording, no extra: " .. extra(plain, 3 - first))

		local g = match("CupPong")
		local actor = g.state.turn
		g.act(actor, { x = 1, y = 0, watch = recording(4) })
		g.world:advance(0.5)
		assert(math.abs(extra(g, actor)) < 0.2, "the thrower's next ball got more: " .. extra(g, actor))
		g.world:advance(0.5)
		g.act(actor, { x = 1, y = 0, watch = recording(4) })
		g.world:advance(0.5)
		-- both replays (2.9 s each) and both flights, less the second already gone
		local more = extra(g, 3 - actor)
		assert(more > 5.5 and more < 9, "watcher's clock: " .. more)
		-- it shows held at the full turn meanwhile
		local clock = g.find(3 - actor, "Clock")
		local seconds = tonumber(string.match(clock.Text, ":(%d+)"))
		t.ok(seconds <= g.Rules.turnSeconds, "clock shows " .. clock.Text)
		-- once they have moved they are up to date again
		g.world:advance(14)
		g.act(3 - actor, { x = 1, y = 0 })
		g.world:advance(0.5)
		assert(math.abs(extra(g, 3 - actor)) < 0.2, "left over: " .. extra(g, 3 - actor))
	end)

	t.test("less movement: no playback, the shot still shows", function()
		local g = match("Darts", { still = true })
		local actor = 1
		if g.state.turn ~= 1 then
			g.act(2, { dart = 1, pass = true })
			g.world:advance(3)
		end
		g.act(actor, { dart = g.state.count + 1, x = 0, y = 0, watch = recording(2) })
		t.ok(not g.sees(2, "Ring", 1.5), "played back")
		t.ok(g.find(2, "Stuck1"))
	end)

	t.test("an aim that arrives late is not played", function()
		local g = match("Darts", { latency = 1.5 })
		local quick = match("Darts")
		for _, each in { g, quick } do
			local actor = each.state.turn
			each.act(actor, { dart = 1, x = 0, y = 0, watch = recording(2) })
		end
		t.ok(quick.sees(3 - quick.state.turn, "Ring", 1), "on a good connection it plays")
		-- 1.5 s each way: within the two seconds, so still played
		t.ok(g.sees(3 - g.state.turn, "Ring", 4))
		local slow = match("Darts", { latency = 2.5 })
		local actor = slow.state.turn
		slow.act(actor, { dart = 1, x = 0, y = 0, watch = recording(2) })
		t.ok(not slow.sees(3 - actor, "Ring", 7), "played although late")
		t.eq(slow.state.count, 1)
	end)

	t.test("leaving in the middle of a playback", function()
		for _, who in { "watcher", "thrower" } do
			local g = match("Pool")
			local actor = g.state.turn
			g.act(actor, { x = 0, y = 1, power = 0.3, watch = recording(5) })
			g.world:advance(1)
			g.leave(if who == "watcher" then 3 - actor else actor)
			g.world:advance(12)
			local stays = if who == "watcher" then actor else 3 - actor
			t.ok(g.last(stays, "end"), who .. " leaving did not end it")
			t.eq(#g.world.errors, 0)
		end
	end)

	t.test("Word Guess: a typing sign and colours, never letters before the end", function()
		local g = match("WordGuess", { first = SMALL, second = PHONE })
		g.state.answer = "apple"
		local function typings(seat)
			local n = 0
			for _, item in g.log[seat] do
				if item.kind == "typing" then
					n += 1
					t.eq(next(item.payload), "matchId")
					t.eq(next(item.payload, "matchId"), nil)
				end
			end
			return n
		end
		local function tap(seat, letter)
			g.seats[seat]:tap(g.find(seat, "Key" .. letter))
		end
		t.ok(not g.seats[2]:findText("Typing"))
		tap(1, "C")
		g.world:advance(0.3)
		t.ok(g.seats[2]:findText("Typing..."), "no sign")
		t.ok(not g.seats[1]:findText("Typing..."))
		g.seats[2]:shot("watch_word_typing_phone")
		tap(1, "R")
		tap(1, "A")
		g.world:advance(0.3)
		t.eq(typings(2), 1, "more than one a second")
		g.world:advance(3)
		t.ok(not g.seats[2]:findText("Typing"), "the sign stayed")
		t.eq(typings(2), 1, "sent without a change")
		-- a client that shouts is held to one a second
		for _ = 1, 20 do
			g.act(1, { typing = true })
		end
		g.world:advance(0.5)
		t.eq(typings(2), 2)
		t.eq(typings(1), 0)

		tap(1, "N")
		tap(1, "E")
		tap(1, "Enter")
		g.world:advance(2)
		for _, item in g.log[2] do
			if item.kind == "update" then
				t.eq(item.payload.state.theirWords, nil, "letters before the end")
				for _, event in item.payload.events do
					t.eq(event.word, nil)
				end
			end
		end
		g.act(2, { word = "apple" })
		g.world:advance(4)
		t.ok(g.state.done)
		t.eq(g.last(1, "update").payload.state.theirWords, { "apple" })
		t.eq(g.last(2, "update").payload.state.theirWords, { "crane" })
		for seat, name in { "small", "phone" } do
			local sheet = g.seats[seat]
			sheet:run(function()
				sheet:require(sheet.ctx.playerScripts.Client.Core.Router).dismiss()
			end)
			g.world:advance(1)
			t.ok(g.find(seat, "TheirWords"))
			sheet:shot("watch_word_end_" .. name)
		end
	end)

	t.test("typing is nothing to other games", function()
		local g = match("Darts")
		g.act(g.state.turn, { typing = true })
		g.world:advance(1)
		t.eq(g.last(3 - g.state.turn, "typing"), nil)
		t.eq(g.state.count, 0)
	end)

	---- Real drags ------------------------------------------------------------

	local SCREENS = {
		{ "small", SMALL, "light" },
		{ "phone", PHONE, "dark" },
		{ "pc", WIDE, "light" },
		{ "small_dark", SMALL, "dark" },
		{ "phone_light", PHONE, "light" },
		{ "pc_dark", WIDE, "dark" },
	}

	local function theme(g, seat, name)
		local client = g.seats[seat]
		client:run(function()
			client:require(client.ctx.playerScripts.Client.Ui.Theme).set(name)
		end)
		g.world:advance(0.3)
	end

	local DRAGS = {
		Pool = {
			shows = "Guide",
			play = function(g, seat)
				local cue = g.centre(seat, "Felt")
				local client = g.seats[seat]
				client:drag({ cue + Vector2.new(-50, -60), cue + Vector2.new(50, -70) }, 1.5)
				local from = g.centre(seat, "Power")
				client:drag({ from - Vector2.new(0, 60), from + Vector2.new(0, 60) }, 1)
			end,
		},
		Darts = {
			shows = "Ring",
			play = function(g, seat)
				local from = g.centre(seat, "Zone") - Vector2.new(0, 40)
				g.seats[seat]:drag({
					from,
					from + Vector2.new(30, 90),
					from + Vector2.new(-30, 110),
					from + Vector2.new(0, 100),
				}, 2)
			end,
		},
		CupPong = {
			shows = "Aim1",
			play = function(g, seat)
				local from = g.centre(seat, "Ball")
				local path = { from }
				for i = 1, 12 do
					path[i + 1] = from + Vector2.new(if i % 4 < 2 then 30 else -30, 20)
				end
				table.insert(path, from + Vector2.new(0, -250))
				g.seats[seat]:drag(path, 1.6)
			end,
		},
		CupPongAim = {
			shows = "Aim1",
			play = function(g, seat)
				local client = g.seats[seat]
				local from = g.centre(seat, "Ball") - Vector2.new(0, 100)
				client:drag({ from, from + Vector2.new(60, 0), from - Vector2.new(30, 0) }, 1)
				g.world:advance(1.5)
				client:drag({ from, from }, 0.05)
			end,
		},
		MiniGolf = {
			shows = "TheirAim",
			play = function(g, seat)
				local from = g.centre(seat, "PuttZone")
				g.seats[seat]:drag({
					from,
					from + Vector2.new(60, 90),
					from + Vector2.new(-40, 100),
					from + Vector2.new(0, 110),
				}, 2)
			end,
		},
		Bowling = {
			shows = "TheirRing",
			-- only someone whose own game is over watches the other lane
			before = function(g, seat)
				g.state.doneAt[3 - seat] = 0
			end,
			play = function(g, seat)
				local zone = g.centre(seat, "Zone")
				local from = zone + Vector2.new(0, 100)
				g.seats[seat]:drag({
					from - Vector2.new(50, 0),
					from,
					from + Vector2.new(30, 0),
					from + Vector2.new(35, -150),
				}, 1.8)
			end,
		},
	}

	for _, id in { "Pool", "Darts", "CupPong", "CupPongAim", "MiniGolf", "Bowling" } do
		t.test(`{id}: real drags are watched on every screen`, function()
			local drag = DRAGS[id]
			for n = 1, #SCREENS, 2 do
				local a, b = SCREENS[n], SCREENS[n + 1]
				local g = match(id, { first = a[2], second = b[2] })
				-- both sizes get to watch: whoever does not have the turn
				local turn = g.Rules.turn(g.state)
				local actor = if turn == 0 then 1 else turn
				local watcher = 3 - actor
				local screen = if g.seats[watcher].viewport == a[2] then a else b
				theme(g, watcher, "light")
				if drag.before then
					drag.before(g, actor)
					if id == "Bowling" then
						-- tell the watcher's view that its game is over
						g.act(actor, { n = 1, x = 0, dir = 0.2, spin = 0 })
						g.world:advance(6)
					end
				end
				drag.play(g, actor)
				t.ok(g.sees(watcher, drag.shows, 6), id .. " nothing to watch on " .. screen[1])
				g.world:advance(0.5)
				local size = string.match(screen[1], "^%a+")
				g.seats[watcher]:shot(`watch_{id}_{size}_light`)
				theme(g, watcher, "dark")
				if id == "CupPongAim" then
					t.ok(g.sees(watcher, "PowerBar", 2), "their power bar")
				end
				g.seats[watcher]:shot(`watch_{id}_{size}_dark`)
				local sent = g.watched(watcher)
				local data = sent[#sent].data
				t.ok(#data >= 4, id .. " recording too short: " .. #data)
				t.eq(#g.watched(actor), 0)
				g.world:advance(12)
				-- unless it is their own turn now, and it is their own guide
				if g.state.turn ~= watcher or id ~= "Pool" then
					t.ok(not g.find(watcher, drag.shows), id .. " aim left on screen")
				end
				t.eq(#g.world.errors, 0)
			end
		end)
	end
end
