--!nocheck
-- "Time limit: Off" over the server's remotes: rooms, quick match, idle runs,
-- leaving, rejoining, best of 3, the lobby and practice.
return function(t)
	---------------------------------------------------------------- helpers
	local function boot(opts)
		local world = t.World.new(opts)
		-- Roblox creates a reserved server on the first teleport to a new
		-- ReservedServerId; the harness wants it reserved first, so fake that.
		world.cloud.reserved = setmetatable({}, {
			__index = function(all, id)
				local made = { privateServerId = id, placeId = 1000 }
				rawset(all, id, made)
				return made
			end,
		})
		local files = {}
		for rel, file in world.files do
			if rel:sub(1, 7) ~= "client/" then
				files[rel] = file
			end
		end
		world.files = files
		return world
	end

	local Client = {}
	Client.__index = Client

	-- Listens on whatever server the client is on now (teleports replace it).
	function Client:attach()
		if self.attached ~= self.h.ctx and not self.h.ctx.dead then
			self.attached = self.h.ctx
			local remotes = self.h.ReplicatedStorage:FindFirstChild("Remotes")
			assert(remotes, "no remotes")
			remotes.Push.OnClientEvent:Connect(function(kind, payload)
				table.insert(self.log, { kind = kind, payload = payload })
			end)
		end
		return self.h.ReplicatedStorage:FindFirstChild("Remotes")
	end

	function Client:call(op, payload)
		local remotes = self:attach()
		return self.h:run(function()
			return remotes.Call:InvokeServer(op, payload)
		end)
	end

	function Client:ok(op, payload)
		local reply = self:call(op, payload)
		if not reply.ok then
			error(`{op} failed: {reply.err}`, 2)
		end
		return reply.data
	end

	function Client:act(matchId, action)
		local remotes = self:attach()
		self.h:run(function()
			remotes.Act:FireServer(matchId, action)
		end)
	end

	function Client:all(kind)
		self:attach()
		local found = {}
		for _, item in self.log do
			if item.kind == kind then
				table.insert(found, item.payload)
			end
		end
		return found
	end

	function Client:last(kind)
		local found = self:all(kind)
		return found[#found]
	end

	function Client:room()
		local push = self:last("room")
		return push and push.room
	end

	function Client:clear()
		self:attach()
		table.clear(self.log)
	end

	function Client:toasted(text)
		for _, toast in self:all("toast") do
			if toast.text:find(text, 1, true) then
				return true
			end
		end
		return false
	end

	local function join(server, id, name, info)
		info = info or {}
		info.UserId, info.Name = id, name
		local client = setmetatable({ h = server:join(info), log = {}, id = id }, Client)
		server.world:advance(1.2)
		client:attach()
		client.boot = client:ok("Bootstrap")
		server.world:advance(0.3)
		return client
	end

	-- What a client currently knows about its match.
	local function match(client)
		local start, latest
		for _, item in (client:attach() and client.log) do
			if item.kind == "start" then
				start, latest = item.payload, item.payload
			elseif item.kind == "update" and start and item.payload.matchId == start.matchId then
				latest = item.payload
			end
		end
		return start, latest
	end

	local function pair(world, serverA, serverB)
		local a = join(serverA, 101, "Ann")
		local b = join(serverB or serverA, 202, "Bob")
		return a, b
	end

	local function rules(server, id)
		return server:require("ReplicatedStorage.Shared.Games." .. id .. ".Rules")
	end

	-- A swipe that moves something, or one that does not.
	local function swipe(world, server, client, idle)
		local start, latest = match(client)
		local Rules = rules(server, "Game2048")
		local pick = server:run(function()
			for dir = 1, 4 do
				local _, _, changed = Rules.slide(latest.state.cells, dir)
				if changed == not idle then
					return dir
				end
			end
			return nil
		end)
		if pick then
			client:act(start.matchId, { dir = pick, n = latest.state.moves + 1 })
			world:advance(0.3)
		end
		return pick
	end

	local function wait(world, seconds)
		world:advance(seconds, { dt = 0.25 })
	end

	local function setUp(game, options)
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		options = options or {}
		options.gameId = game
		local room = a:ok("RoomCreate", options)
		a:clear()
		b:clear()
		b:ok("RoomJoin", { code = room.code })
		world:advance(3.5)
		return world, server, a, b, room
	end

	t.test("the host chooses, the guest sees it and cannot change it", function()
		local world, server, a, b = setUp("Game2048", { untimed = true })
		t.eq(b:room().untimed, true)
		t.ok(match(a).state.untimed, "the match has no clock")
		wait(world, 65) -- both sit out
		b:ok("RoomGame", { gameId = "Game2048", untimed = false })
		world:advance(0.3)
		t.eq(a:room().untimed, true, "a guest cannot switch it")
		t.eq(a:call("RoomCreate", { gameId = "Chess", untimed = true }).ok, false)
		t.eq(a:call("RoomGame", { gameId = "Game2048", untimed = "yes" }).ok, false)
		t.eq(a:call("RoomGame", { gameId = "Game2048", untimed = 0 / 0 }).ok, false)
	end)

	t.test("idle runs: far past two minutes, junk does not count, no XP for sitting out", function()
		local world, server, a, b = setUp("Game2048", { untimed = true })
		for _ = 1, 5 do
			swipe(world, server, a)
			swipe(world, server, b, true) -- moves nothing
			wait(world, 29)
		end
		local _, latest = match(a)
		t.ok(latest.state.untimed.theirs, "b was ended for not moving")
		t.ok(not latest.state.untimed.out and not a:last("end"), "a plays on past the usual two minutes")
		wait(world, 65)
		local mine, theirs = a:last("end"), b:last("end")
		t.ok(mine and theirs, "both runs over")
		t.eq(mine.result.reason, "most")
		t.ok(mine.xp.gained > 0, "played for minutes")
		t.eq(theirs.xp.gained, 0, "never moved")
		t.eq(a:ok("Profile", { userId = 101 }).games.Game2048.best, nil, "not a best")
		t.eq(a:room().phase, "after")
		a:ok("Rematch")
		b:ok("Rematch")
		world:advance(4)
		t.ok(match(a).state.untimed, "play again keeps it")
	end)

	t.test("a player certain to have won may leave; otherwise leaving is a loss", function()
		for _, ahead in { true, false } do
			local world, server, a, b = setUp("Game2048", { untimed = true })
			local leaver, stayer = a, b
			if ahead then
				-- they never move and are ended; the leaver goes on
				for _ = 1, 24 do
					swipe(world, server, a)
					wait(world, 3)
				end
			else
				-- ahead on points, but the other is still playing
				for _ = 1, 6 do
					swipe(world, server, a)
				end
			end
			local _, latest = match(leaver)
			t.eq(latest.state.untimed.won, ahead)
			leaver:ok("RoomLeave")
			world:advance(0.5)
			t.eq(stayer:last("end").outcome, if ahead then "loss" else "win")
			t.eq(stayer:last("end").result.reason, if ahead then "ahead" else "left")
		end
	end)

	t.test("a finished player who drops: the other finishes, or forfeits, as usual", function()
		local world, server, a, b = setUp("WordGuess", { untimed = true })
		local answer = "crane"
		local start = match(a)
		a:act(start.matchId, { word = "crane" })
		world:advance(1)
		wait(world, 25)
		b:act(start.matchId, { word = "slate" })
		wait(world, 38) -- a is out; b has until 60 after that guess
		local _, latest = match(b)
		if latest.state.done then
			return -- crane was the word
		end
		t.ok(latest.state.untimed.theirs)
		a.h:leave()
		wait(world, 24)
		t.ok(b:last("end"), "b's own minute ran out first")
		t.eq(b:last("end").result.reason ~= "left", true)
	end)

	t.test("rejoining keeps the untimed match", function()
		local world, server, a, b = setUp("Sudoku", { untimed = true })
		local matchId = match(a).matchId
		wait(world, 20)
		a.h:leave()
		wait(world, 8)
		local back = join(server, 101, "Ann")
		world:advance(1)
		t.eq(back:last("start").matchId, matchId)
		t.ok(back:last("start").state.untimed)
		t.eq(b:last("opponentAway").away, false)
	end)

	t.test("best of 3 with no time limit plays each round without a clock", function()
		local world, server, a, b = setUp("Backwords", { untimed = true, rounds = 3 })
		wait(world, 63)
		wait(world, 5)
		local _, latest = match(a)
		t.eq(latest.state.series.round, 2)
		t.ok(latest.state.untimed and not latest.state.untimed.out)
		wait(world, 140)
		t.ok(a:last("end"), "three rounds sat out end the match")
		t.eq(a:last("end").xp.gained, 0)
	end)

	t.test("a quick match is always timed", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		a:ok("QueueJoin", { gameIds = { "Game2048" } })
		b:ok("QueueJoin", { gameIds = { "Game2048" } })
		world:advance(6)
		t.eq(match(a).state.untimed, nil)
		wait(world, 125)
		t.ok(a:last("end"), "ended by the clock")
		a:ok("RoomGame", { gameId = "Game2048", untimed = true })
		b:ok("RoomGame", { gameId = "Game2048", untimed = true })
		world:advance(4)
		t.eq(a:room().untimed, nil)
		t.eq(match(a).state.untimed, nil, "nor after it")
	end)

	t.test("lobby: the host's choice covers the games that allow it", function()
		local world = boot()
		local server = world:startServer()
		world:setFriends(101, 202)
		local a, b = pair(world, server)
		local room = a:ok("LobbyCreate")
		b:ok("RoomJoin", { code = room.code })
		world:advance(1)
		a:ok("LobbySet", { picks = { "Game2048", "TicTacToe" }, order = "picked", untimed = true })
		world:advance(0.5)
		t.eq(b:room().lobby.untimed, true)
		t.eq(b:call("LobbySet", { untimed = false }).ok, false)
		t.eq(a:call("LobbySet", { untimed = "no" }).ok, false)
		a:ok("LobbyReady", { on = true })
		b:ok("LobbyReady", { on = true })
		world:advance(3.5)
		t.ok(match(a).state.untimed)
		wait(world, 64)
		t.eq(a:room().lobby.stage, "between")
		wait(world, 16)
		t.eq(match(a).gameId, "TicTacToe")
		t.eq(match(a).state.untimed, nil)
	end)

	t.test("practice and CPU: an untimed score is no best; only the six may ask", function()
		local world = boot()
		local server = world:startServer()
		local a = pair(world, server)
		a:ok("PracticeResult", { gameId = "Game2048", seconds = 900, value = 9999, untimed = true })
		world:advance(10)
		local profile = a:ok("Profile", { userId = 101 })
		t.ok(not (profile.marks["Game2048/practice"] or {}).all)
		t.eq(a:call("PracticeResult", { gameId = "Anagrams", seconds = 90, untimed = true }).ok, false)
		t.eq(
			a:call(
				"CpuResult",
				{ gameId = "Chess", level = "easy", outcome = "win", seconds = 90, untimed = true }
			).ok,
			false
		)
	end)
end
