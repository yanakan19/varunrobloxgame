--!nocheck
-- Records split, old saves, favourites, flairs, settings, rounds and reset.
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

	-- Makes a Tic-Tac-Toe room with both in it, past the countdown.
	local function begin(world, a, b)
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		a:clear()
		b:clear()
		b:ok("RoomJoin", { code = room.code })
		world:advance(3.5)
		return room.code
	end

	-- Plays Tic-Tac-Toe so that `winner` takes three rounds.
	local function play(world, winner, loser)
		for _ = 1, 200 do
			if winner:last("end") and winner:last("end").matchId == match(winner).matchId then
				return winner:last("end"), loser:last("end")
			end
			for _, client in { winner, loser } do
				local start, latest = match(client)
				if latest.turn == start.seat and not latest.state.done then
					local order = if client == winner then { 1, 2, 3 } else { 4, 5, 8, 7, 9, 6 }
					for _, cell in order do
						if latest.state.cells[cell] == 0 then
							client:act(start.matchId, { cell = cell })
							break
						end
					end
					world:advance(0.4)
				end
			end
		end
		error("match did not finish")
	end

	local function module(server, path)
		return server:require("ServerScriptService.Server.Systems." .. path)
	end

	local function finished(world, a, b)
		begin(world, a, b)
		world:advance(20)
		play(world, a, b)
		world:advance(1)
	end

	t.test("an old save is upgraded and nothing is lost", function()
		local world = boot()
		local server = world:startServer()
		join(server, 101, "Ann")
		server:shutdown()
		world:advance(5)

		-- Written by hand in the version 1 format.
		local history = {}
		for index = 1, 12 do
			history[index] =
				{ game = "TicTacToe", opponentId = 9, opponent = "Old", outcome = "win", at = 100 - index }
		end
		local old = {
			version = 1,
			name = "Ann",
			xp = 2000,
			played = 40,
			total = { w = 30, l = 8, d = 2 },
			games = {
				TicTacToe = { w = 28, l = 8, d = 2, streak = 12, bestStreak = 12 },
				MathBattle = { w = 2, l = 0, d = 0, streak = 2, bestStreak = 2, best = 17 },
			},
			cpu = { Chess = { hard = { w = 1, l = 2, d = 0 } } },
			history = history,
			marks = { MathBattle = { all = 17 } },
			settings = { theme = "dark", sound = false, haptics = true },
			daily = { day = 0, first = false, cpuXp = 0, versus = {} },
		}
		local bucket
		for id, each in world.cloud.data do
			if id:find("Players1", 1, true) then
				bucket = each
			end
		end
		bucket.keys["101"].value.Data = old

		local fresh = world:startServer()
		local a = join(fresh, 101, "Ann")
		local profile = a.boot.profile
		t.eq(profile.xp, 2000)
		t.eq(profile.total, { w = 30, l = 8, d = 2 })
		t.eq(profile.games.MathBattle.best, 17)
		t.eq(#profile.history, 12)
		t.eq(profile.stats.matches, 43)
		t.eq(profile.stats.people, { w = 30, l = 8, d = 2 })
		t.eq(profile.stats.peopleRate, 75)
		t.eq(profile.stats.cpu, { w = 1, l = 2, d = 0 })
		t.eq(profile.stats.cpuRate, 33)
		t.eq(profile.stats.games.TicTacToe.matches, 38)
		t.eq(a.boot.settings.theme, "dark")
		t.eq(a.boot.settings.sound, false)
		t.eq(a.boot.settings.invites, "everyone")
		t.eq(a.boot.settings.leaderboards, true)
		t.ok(profile.flairStatus.founder.unlocked)
		t.ok(profile.flairStatus.hotStreak.unlocked, "12 wins running in the history")
		t.ok(profile.flairStatus["fan:TicTacToe"].unlocked)
		t.eq(profile.favourites, {})
		world:advance(15)
		local board = a:ok("Leaderboard", { board = "MathBattle", period = "all", scope = "everyone" })
		t.eq(board.rows[1].value, 17, "old bests reach the leaderboard")
		t.eq(a:ok("Leaderboard", { board = "all", period = "all", scope = "everyone" }).me.value, 1100)
	end)

	t.test("favourites", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		t.eq(a:ok("Favourite", { gameId = "Chess", on = true }).favourites, { "Chess" })
		world:advance(1)
		t.eq(a:ok("Favourite", { gameId = "Chess", on = true }).favourites, { "Chess" })
		t.ok(not a:call("Favourite", { gameId = "Nope", on = true }).ok)
		t.ok(not a:call("Favourite", { gameId = "Chess", on = 1 }).ok)
		world:advance(2)
		t.eq(a:ok("Favourite", { gameId = "Chess", on = false }).favourites, {})
	end)

	t.test("flairs are checked, and others see them", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		t.ok(a.boot.profile.flairStatus.founder.unlocked)
		t.ok(not a:call("SetFlairs", { flairs = { "legend" } }).ok)
		t.ok(not a:call("SetFlairs", { flairs = { "supporter" } }).ok)
		t.eq(a:ok("SetFlairs", { flairs = { "founder" } }).flairs, { "founder" })
		begin(world, a, b)
		t.eq(match(b).players[1].flairs, { "founder" })
		t.eq(b:room().members[1].flairs, { "founder" })
		t.eq(b:ok("Profile", { userId = 101 }).flairs, { "founder" })
		world:advance(15)
		t.eq(b:ok("Summaries", { userIds = { 101 } }).players[1].flairs, { "founder" })
	end)

	t.test("who can invite, and quick messages", function()
		local world = boot()
		local server = world:startServer()
		local other = world:startServer()
		local a, b = pair(world, server)
		local c = join(other, 303, "Cat")
		a:ok("RoomCreate", { gameId = "TicTacToe" })
		b:ok("Settings", { invites = "nobody" })
		c:ok("Settings", { invites = "friends" })
		a:ok("RoomInvite", { userId = 202 })
		world:advance(2)
		t.eq(b:last("invite"), nil)
		t.eq(a:room().invites[1].status, "declined")
		world:setFriends(101, 303, true)
		a:ok("RoomInvite", { userId = 303 })
		world:advance(3)
		t.ok(c:last("invite"), "a friend on another server")
		world:setFriends(101, 303, false)
		b:ok("Settings", { invites = "friends" })
		world:advance(11)
		a:ok("RoomInvite", { userId = 202 })
		world:advance(2)
		t.eq(b:last("invite"), nil, "not friends")

		-- The code still works, and messages can be switched off.
		b:ok("Settings", { quickMessages = false })
		b:ok("RoomJoin", { code = a:room().code })
		world:advance(1)
		a:ok("React", { emoji = 1 })
		b:ok("React", { emoji = 2 })
		world:advance(1)
		t.eq(b:last("react"), nil)
		t.eq(a:last("react").emoji, 2)
	end)

	t.test("rounds are validated, and quick match keeps the usual", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		t.ok(not a:call("RoomCreate", { gameId = "TicTacToe", rounds = 2 }).ok)
		t.eq(a:ok("RoomCreate", { gameId = "TicTacToe", rounds = 5 }).rounds, 5)
		t.eq(a:ok("RoomCreate", { gameId = "TicTacToe", rounds = 3 }).rounds, nil)
		a:ok("RoomGame", { gameId = "TicTacToe", rounds = 1 })
		world:advance(0.2)
		t.eq(a:room().rounds, 1)
		a:ok("RoomGame", { gameId = "FourInARow" })
		world:advance(0.2)
		t.eq(a:room().rounds, nil)
		a:ok("RoomLeave")
		a:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		b:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(8)
		t.eq(a:room().random, true)
		a:call("RoomGame", { gameId = "TicTacToe", rounds = 5 })
		world:advance(0.2)
		t.eq(a:room().rounds, nil)
	end)

	t.test("popularity: the picked order until there are enough plays", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		t.eq(a.boot.popular[1], "FourInARow")
		finished(world, a, b)
		world:advance(70)
		local day = tostring(math.floor(world:epoch() / 86400))
		local bucket = world.cloud.sorted.Popular[day]
		t.eq(bucket.value.TicTacToe, 1, "written")
		bucket.value.Chess = 250
		local other = world:startServer()
		world:advance(2)
		local c = join(other, 303, "Cat")
		t.eq(c.boot.popular[1], "Chess")
		t.eq(c.boot.popular[2], "TicTacToe")
	end)

	t.test("reset keeps what was chosen or bought, and can be undone once", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		a:ok("Favourite", { gameId = "Chess", on = true })
		a:ok("Settings", { theme = "dark" })
		finished(world, a, b)
		world:advance(15)
		local Records = module(server, "Records")
		t.ok(not a:call("Reset", {}).ok, "no op reaches it")
		t.ok(server:run(Records.reset, 101))
		world:advance(15)
		local profile = a:ok("Profile", { userId = 101 })
		t.eq(profile.xp, 0)
		t.eq(profile.total, { w = 0, l = 0, d = 0 })
		t.eq(#profile.history, 0)
		t.eq(profile.favourites, { "Chess" })
		t.ok(profile.flairStatus.founder.unlocked)
		t.eq(profile.backup, nil)
		t.eq(b:ok("Profile", { userId = 101 }).versus.total, { w = 0, l = 0, d = 0 })
		local board = b:ok("Leaderboard", { board = "all", period = "all", scope = "everyone" })
		t.eq(#board.rows, 1, "gone from the leaderboard")

		t.ok(server:run(Records.restore, 101))
		t.ok(not server:run(Records.restore, 101), "once")
		world:advance(70)
		profile = a:ok("Profile", { userId = 101 })
		t.eq(profile.xp, 55)
		t.eq(profile.total.w, 1)
		t.eq(b:ok("Profile", { userId = 101 }).versus.total, { w = 0, l = 1, d = 0 })
		board = b:ok("Leaderboard", { board = "all", period = "today", scope = "everyone" })
		t.eq(#board.rows, 2)

		t.ok(server:run(Records.reset, 101))
		world:advance(8 * 86400, { dt = 3600 })
		t.ok(not server:run(Records.restore, 101), "a week only")
	end)
end
