--!nocheck
-- Race games with timed rounds, using a made-up rules module.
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
		for _ = 1, 60 do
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

	local FAKE = [[
local Rules = { duration = 100 }
function Rules.new(_, _, options)
	local mode = options and options.rounds
	return { clock = 10, round = 1, acts = 0, ends = {}, stuck = mode == 5, quick = mode == 1, done = false }
end
function Rules.clock(state)
	return state.clock
end
function Rules.turn()
	return 0
end
function Rules.validate(state, _, action)
	return not state.done and type(action) == "table"
end
function Rules.apply(state)
	state.acts += 1
	return { { kind = "act" } }
end
function Rules.finish(state, now)
	table.insert(state.ends, now)
	if not state.stuck then
		state.round += 1
		state.done = state.round > (if state.quick then 4 else 2)
		state.clock += if state.quick then 0.01 else 10
	end
	return { { kind = "roundEnd" } }
end
function Rules.result(state)
	return if state.done then { winner = 1, reason = "rounds" } else nil
end
function Rules.view(state)
	return { round = state.round, acts = state.acts, ends = state.ends }
end
return Rules
]]
	local CPU = [[
return { next = function()
	return 1, nil
end }
]]

	local function fake(world)
		world.files = table.clone(world.files)
		for name, source in { Rules = FAKE, Cpu = CPU } do
			local rel = `shared/Games/TicTacToe/{name}.luau`
			assert(world.files[rel], rel)
			world.files[rel] = { path = rel, source = source }
		end
		return world
	end

	local function start(rounds)
		local world = fake(boot())
		local server = world:startServer()
		local a, b = pair(world, server)
		local room = a:ok("RoomCreate", { gameId = "TicTacToe", rounds = rounds })
		b:ok("RoomJoin", { code = room.code })
		world:advance(3.5)
		return world, a, b
	end

	t.test("two timed rounds, and the deadline follows the clock", function()
		local world, a = start(nil)
		local begun = match(a)
		t.eq(begun.deadline, begun.startedAt + 10)
		world:advance(11)
		t.eq(a:last("update").state.round, 2)
		t.eq(a:last("update").deadline, begun.startedAt + 20)
		t.eq(a:last("end"), nil)
		a:act(begun.matchId, {})
		world:advance(0.3)
		t.eq(a:last("update").state.acts, 1, "the next round takes moves")
		world:advance(10)
		t.eq(a:last("end").result.reason, "rounds")
		t.eq(a:last("update").state.ends, { 10, 20 })
	end)

	t.test("several clocks run out in one step", function()
		local world, a = start(1)
		world:advance(11)
		t.eq(a:last("end").result.reason, "rounds")
		t.eq(#a:last("update").state.ends, 4)
	end)

	t.test("a clock that never moves: no moves, no loop, and the cap ends it", function()
		local world, a = start(5)
		local id = match(a).matchId
		world:advance(15)
		t.eq(a:last("update").state.ends, { 10 })
		a:act(id, {})
		world:advance(0.5)
		t.eq(a:last("update").events[1].kind, "resync", "after the limit")
		t.eq(a:last("update").state.acts, 0)
		world:advance(1800, { dt = 0.5 })
		t.eq(a:last("end").result.reason, "time")
	end)

	t.test("against the CPU the same clock is kept", function()
		local world = fake(t.World.new())
		local server = world:startServer()
		local c = server:join({ UserId = 1, Name = "Robin" })
		world:advance(3)
		local Session = c:require(c.ctx.playerScripts.Client.Core.Session)
		local function play_(rounds)
			local session = c:run(Session.cpu, "TicTacToe", "easy", rounds)
			local seen = {}
			c:run(session.run, {
				update = function(state)
					seen.state = state
				end,
				applied = function()
					seen.deadline = session.deadline
				end,
				ended = function(ending)
					seen.ending = ending
				end,
			})
			return session, seen
		end
		local session, seen = play_(nil)
		world:advance(14)
		t.eq(seen.state.round, 2)
		t.eq(seen.deadline, session.startedAt + 20)
		world:advance(12)
		t.eq(seen.ending.result.reason, "rounds")

		session, seen = play_(5)
		world:advance(20)
		t.eq(seen.state.ends, { 10 })
		c:run(session.act, {})
		world:advance(1)
		t.eq(seen.state.acts, 0)
		world:advance(1800, { dt = 0.5 })
		t.eq(seen.ending.result.reason, "time")
	end)
end
