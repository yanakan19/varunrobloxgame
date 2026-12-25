--!nocheck
-- Leaderboards over two servers.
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
	-- Tic-Tac-Toe in which `winner` really does win, whoever starts.
	local LINES = { "123", "456", "789", "147", "258", "369", "159", "357" }

	local function finishing(cells, mark)
		for _, line in LINES do
			local own, empty = 0, nil
			for digit in line:gmatch(".") do
				local cell = tonumber(digit)
				if cells[cell] == mark then
					own += 1
				elseif cells[cell] == 0 then
					empty = cell
				end
			end
			if own == 2 and empty then
				return empty
			end
		end
		return nil
	end

	local function play(world, winner, loser)
		for _ = 1, 300 do
			if winner:last("end") and winner:last("end").matchId == match(winner).matchId then
				return
			end
			for _, client in { winner, loser } do
				local start, latest = match(client)
				if latest.turn == start.seat and not latest.state.done then
					local cells = latest.state.cells
					local choice
					if client == winner then
						choice = finishing(cells, start.seat) or finishing(cells, 3 - start.seat)
					end
					local order = if client == winner
						then { 5, 1, 9, 3, 7, 2, 4, 6, 8 }
						else { 2, 4, 6, 8, 1, 3, 7, 9, 5 }
					for _, cell in order do
						if not choice and cells[cell] == 0 then
							choice = cell
						end
					end
					if choice then
						client:act(start.matchId, { cell = choice })
					end
					world:advance(0.4)
				end
			end
			world:advance(0.1)
		end
		error("match did not finish")
	end

	local function ask(client, board, period, scope, friends)
		return client:ok(
			"Leaderboard",
			{ board = board, period = period, scope = scope or "everyone", friends = friends }
		)
	end

	local function names(reply)
		local out = {}
		for _, row in reply.rows do
			table.insert(out, row.name .. " " .. row.value)
		end
		return out
	end

	t.test("two players on different servers share one board", function()
		local world = boot()
		local first, second = world:startServer(), world:startServer()
		local a, b = pair(world, first)
		local c, d = join(second, 303, "Cat"), join(second, 404, "Dan")
		begin(world, a, b)
		world:advance(20)
		play(world, a, b)
		begin(world, c, d)
		world:advance(20)
		play(world, c, d)
		world:advance(70)
		for _, period in { "today", "week", "all" } do
			local reply = ask(c, "all", period)
			t.eq(reply.kind, "xp")
			t.eq(names(reply), { "Ann 55", "Cat 55", "Bob 45", "Dan 45" })
			t.eq(reply.me, { rank = 2, value = 55 })
			t.eq(names(ask(a, "TicTacToe", period)), { "Ann 1", "Cat 1" })
		end

		-- Friends only, checked by the server.
		world:setFriends(303, 101, true)
		for _, period in { "today", "week", "all" } do
			local reply = ask(c, "all", period, "friends", { 101, 202 })
			t.eq(names(reply), { "Ann 55", "Cat 55" })
		end

		-- Switching off removes them and stops new writes.
		a:ok("Settings", { leaderboards = false })
		world:advance(70)
		t.eq(ask(a, "all", "all").me, { hidden = true })
		for _, period in { "today", "week", "all" } do
			t.eq(names(ask(d, "all", period)), { "Cat 55", "Bob 45", "Dan 45" })
		end
		t.eq(names(ask(c, "all", "today", "friends", { 101 })), { "Cat 55" })
		a:ok("Settings", { leaderboards = true })
		world:advance(70)
		t.eq(#ask(d, "all", "week").rows, 4)

		-- Flipping it back and forth ends as the last choice says.
		for _ = 1, 4 do
			a:ok("Settings", { leaderboards = false })
			a:ok("Settings", { leaderboards = true })
		end
		a:ok("Settings", { leaderboards = false })
		world:advance(130)
		t.eq(#ask(d, "all", "week").rows, 3)
		t.eq(#ask(d, "all", "all").rows, 3)
	end)

	t.test("CPU games never count, and bad requests are refused", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		a:ok(
			"CpuResult",
			{ gameId = "MathBattle", level = "hard", outcome = "win", seconds = 60, value = 40 }
		)
		world:advance(15)
		t.eq(#ask(a, "all", "all").rows, 0)
		t.eq(#ask(a, "MathBattle", "all").rows, 0)
		for _, bad in
			{
				{ board = "Nope", period = "all", scope = "everyone" },
				{ board = "all", period = "month", scope = "everyone" },
				{ board = "all", period = "all", scope = "world" },
				{ board = "all", period = "all", scope = "friends", friends = { "1" } },
				{ board = "all", period = "all", scope = "friends", friends = { 1.5 } },
			}
		do
			world:advance(3)
			t.eq(a:call("Leaderboard", bad).ok, false)
		end
		local many = {}
		for index = 1, 200 do
			many[index] = 1000 + index
		end
		world:advance(20)
		t.eq(#ask(a, "all", "today", "friends", many).rows, 0)
		table.insert(many, 2000)
		t.eq(
			a:call("Leaderboard", { board = "all", period = "all", scope = "friends", friends = many }).ok,
			false
		)
	end)

	t.test("a store that fails says try again", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		world.memoryStoreFailure = function()
			return true
		end
		world.dataStoreFailure = function(_, name)
			return name:sub(1, 3) == "LB1"
		end
		for _, period in { "today", "all" } do
			local reply = a:call("Leaderboard", { board = "all", period = period, scope = "everyone" })
			t.eq(reply.ok, false)
			t.ok(reply.err:find("Try again"))
		end
		world.memoryStoreFailure, world.dataStoreFailure = nil, nil
		world:advance(3)
		ask(a, "all", "all")
	end)
end
