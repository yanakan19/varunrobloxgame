--!nocheck
-- The server, driven over its remotes by bare clients (no client scripts).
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

	---------------------------------------------------------------- matches
	t.test("full match, records, XP, head-to-head, rematch and change game", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		t.eq(server.Players.CharacterAutoLoads, false)
		t.eq(a.boot.profile.xp, 0)
		t.ok(a.boot.counts.TicTacToe)

		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		t.eq(room.phase, "waiting")
		t.ok(room.code:match("^[2-9BCDFGHJKMNPQRSTVWXZ]+$") and #room.code == 5, room.code)
		local joined = b:ok("RoomJoin", { code = " " .. room.code:lower() })
		t.eq(joined.moving, false)
		t.eq(joined.room.phase, "starting")
		world:advance(0.2)
		local startA, startB = match(a), match(b)
		t.eq(startA.seat, 1)
		t.eq(startB.seat, 2)
		t.ok(startA.startedAt > world:epoch() + 2, "countdown")
		t.eq(a:room().phase, "starting")

		-- Nothing is accepted during the countdown.
		local mover = if startA.turn == 1 then a else b
		mover:act(match(mover).matchId, { cell = 1 })
		world:advance(0.3)
		t.eq(mover:last("update").events[1].kind, "resync")
		t.eq(mover:last("update").state.cells[1], 0)

		world:advance(3)
		t.eq(a:room().phase, "playing")
		t.eq(a.boot.counts.TicTacToe.playing, 0)
		t.eq(a:last("counts").TicTacToe.playing, 2)
		world:advance(20)
		local endA, endB = play(world, a, b)
		t.eq(endA.outcome, "win")
		t.eq(endB.outcome, "loss")
		t.eq(endA.xp.gained, 55, "20 + 10 + first of day")
		t.eq(endB.xp.gained, 45)
		t.eq(endA.versus.total, { w = 1, l = 0, d = 0 })
		t.eq(endB.versus.games.TicTacToe, { w = 0, l = 1, d = 0 })
		world:advance(0.5)
		t.eq(a:room().phase, "after")

		local seq = 0
		for _, update in a:all("update") do
			t.ok(update.seq == seq + 1, "sequence")
			seq = update.seq
		end

		local profile = b:ok("Profile", { userId = 101 })
		t.eq(profile.xp, 55)
		t.eq(profile.games.TicTacToe.w, 1)
		t.eq(profile.games.TicTacToe.best, nil, "a streak game keeps no score")
		t.eq(profile.games.TicTacToe.bestStreak, 1)
		t.eq(profile.history[1].opponentId, 202)
		t.eq(profile.history[1].score, { 3, 0 })
		t.eq(profile.versus.total, { w = 0, l = 1, d = 0 }, "from the asker's side")
		t.eq(profile.favourite, "TicTacToe")

		-- Rematch: the other player opens.
		a:ok("Rematch")
		world:advance(0.3)
		t.eq(b:room().rematch, { 101 })
		b:clear()
		a:clear()
		b:ok("Rematch")
		world:advance(0.3)
		local again = match(a)
		t.eq(again.turn, 3 - startA.turn, "first player alternates")

		-- Leaving mid-match is a loss with no XP.
		world:advance(25)
		a:ok("RoomLeave")
		world:advance(0.5)
		t.eq(b:last("end").result.reason, "left")
		t.eq(b:last("end").outcome, "win")
		t.eq(a:last("end").xp.gained, 0)
		t.eq(b:room().phase, "waiting")
		t.eq(#b:room().members, 1)

		-- Change game, then someone new joins on the same code.
		b:ok("RoomGame", { gameId = "FourInARow" })
		world:advance(0.2)
		t.eq(b:room().gameId, "FourInARow")
		a:ok("RoomJoin", { code = room.code })
		world:advance(0.5)
		t.eq(match(a).gameId, "FourInARow")
		world:advance(4)
		local start = match(a)
		local first = if start.turn == start.seat then a else b
		first:act(match(first).matchId, { column = 4 })
		world:advance(0.5)
	end)

	t.test("change game after a match counts as asking for a rematch", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		world:advance(20)
		play(world, a, b)
		world:advance(0.5)
		a:ok("RoomGame", { gameId = "FourInARow" })
		world:advance(0.3)
		t.eq(b:room().rematch, { 101 })
		b:clear()
		b:ok("Rematch")
		world:advance(0.3)
		t.eq(match(b).gameId, "FourInARow")
	end)

	t.test("refused moves resync only the sender", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		local start = match(a)
		local mover, other = a, b
		if start.turn ~= 1 then
			mover, other = b, a
		end
		other:act(match(other).matchId, { cell = 1 })
		world:advance(0.3)
		t.eq(other:last("update").events[1].kind, "resync")
		t.eq(mover:last("update"), nil)
		mover:act("wrong-match", { cell = 1 })
		mover:act(match(mover).matchId, { cell = 10 })
		world:advance(0.3)
		t.eq(mover:last("update").events[1].kind, "resync")
		t.eq(mover:last("update").state.cells[1], 0)
	end)

	t.test("turn timeout plays a move, the second in a row forfeits", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		local first = match(a).turn
		world:advance(20.5)
		t.eq(a:last("update").events[1].kind, "place", "the clock moved for them")
		t.eq(a:last("update").turn, 3 - first)
		world:advance(20.5)
		t.eq(a:last("end"), nil, "one timeout each so far")
		world:advance(20.5)
		t.eq(a:last("end").result, { winner = 3 - first, reason = "timeout", score = { 0, 0 } })
	end)

	t.test("disconnect and come back", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		local mover, other = a, b
		if match(a).turn ~= 1 then
			mover, other = b, a
		end
		mover:act(match(mover).matchId, { cell = 5 })
		world:advance(0.5)
		local matchId = match(mover).matchId
		a.h:leave()
		world:advance(1)
		t.eq(b:last("opponentAway").away, true)
		t.eq(#b:room().members, 2, "seat held")
		world:advance(8)
		local back = join(server, 101, "Ann")
		world:advance(1)
		t.eq(back.boot.room.phase, "playing")
		local start = back:last("start")
		t.eq(start.matchId, matchId)
		t.eq(start.seat, 1)
		t.eq(start.state.cells[5] ~= 0, true)
		t.eq(b:last("opponentAway").away, false)
		world:advance(35)
		t.ok(not (b:last("end") and b:last("end").result.reason == "left"), "no forfeit for leaving")
	end)

	t.test("giving up seconds in is a loss for the quitter and nothing for the winner", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		a:ok("RoomLeave")
		world:advance(0.5)
		t.eq(b:last("end").outcome, "win", "the match still says so")
		t.eq(b:last("end").xp.gained, 0)
		local winner = b:ok("Profile", { userId = 202 })
		t.eq(winner.total, { w = 0, l = 0, d = 0 })
		t.eq(next(winner.games), nil)
		t.eq(#winner.history, 0)
		local quitter = b:ok("Profile", { userId = 101 })
		t.eq(quitter.total, { w = 0, l = 1, d = 0 })
		local board = b:ok("Leaderboard", { board = "TicTacToe", period = "all", scope = "everyone" })
		t.eq(#board.rows, 0)
	end)

	t.test("disconnect for 30 seconds forfeits and is recorded", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		local code = begin(world, a, b)
		world:advance(17)
		a.h:leave()
		world:advance(31)
		t.eq(b:last("end").outcome, "win")
		t.eq(b:last("end").result.reason, "left")
		t.eq(b:room().phase, "waiting")
		t.eq(b:room().code, code)
		t.eq(#b:room().members, 1)
		local profile = b:ok("Profile", { userId = 101 })
		t.eq(profile.total, { w = 0, l = 1, d = 0 })
		t.eq(profile.xp, 0, "quitting earns nothing")
	end)

	t.test("short matches earn nothing; reactions go to the opponent only", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		a:ok("React", { emoji = 3 })
		world:advance(0.3)
		t.eq(b:last("react"), { userId = 101, emoji = 3 })
		t.eq(a:last("react"), nil)
		t.eq(a:call("React", { emoji = 7 }).ok, false)
		local endA = play(world, a, b)
		t.eq(endA.xp.gained, 0)
		t.eq(a:ok("Profile", { userId = 101 }).total.w, 1, "still recorded")
	end)

	t.test("every available game runs to an end with nobody touching it", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		local ran = {}
		for _, gameId in
			{
				"FourInARow",
				"TicTacToe",
				"DotsAndBoxes",
				"WordGuess",
				"WordHunt",
				"MathBattle",
				"Flags",
				"MapPin",
				"CupPong",
				"Game2048",
			}
		do
			world:advance(1)
			local reply = a:call("RoomCreate", { gameId = gameId })
			if not reply.ok then
				print(`not available: {gameId}`)
				continue
			end
			a:clear()
			b:clear()
			b:ok("RoomJoin", { code = reply.data.code })
			world:advance(1)
			-- The room announces the match before the match itself arrives.
			local order = {}
			for _, item in b.log do
				if
					item.kind == "start" or (item.kind == "room" and item.payload.room.phase == "starting")
				then
					table.insert(order, item.kind)
				end
			end
			t.eq(order, { "room", "start" }, gameId)
			world:advance(400, { dt = 0.2 })
			t.ok(a:last("end"), gameId .. " never ended")
			t.ok(b:last("end"), gameId)
			t.ok(a:last("end").result.reason ~= "error", gameId .. " errored")
			table.insert(ran, gameId)
			a:ok("RoomLeave")
			b:ok("RoomLeave")
		end
		t.ok(#ran >= 2)
		print("ran: " .. table.concat(ran, " "))
	end)

	---------------------------------------------------------------- invites and travel
	t.test("invite on the same server: accept and decline", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		a:ok("RoomCreate", { gameId = "TicTacToe" })
		a:ok("RoomInvite", { userId = 202 })
		world:advance(0.5)
		t.eq(a:room().invites[1].status, "invited")
		local invite = b:last("invite")
		t.eq(invite.from.userId, 101)
		b:ok("InviteReply", { id = invite.id, accept = false })
		world:advance(0.5)
		t.eq(a:room().invites[1].status, "declined")
		t.eq(a:call("RoomInvite", { userId = 202 }).ok, false, "cooldown")
		world:advance(11)
		a:ok("RoomInvite", { userId = 202 })
		world:advance(0.5)
		local reply = b:ok("InviteReply", { id = b:last("invite").id, accept = true })
		t.eq(reply.moving, false)
		world:advance(0.5)
		t.eq(#a:room().members, 2)
		t.eq(a:room().invites, {})
	end)

	t.test("an invite reaches someone mid-match, and lasts two minutes", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		local c = join(server, 303, "Cat")
		begin(world, b, c)
		a:ok("RoomCreate", { gameId = "TicTacToe" })
		a:ok("RoomInvite", { userId = 202 })
		world:advance(2)
		t.ok(b:last("invite"), "told at once")
		-- Not without agreeing to what it costs.
		t.eq(b:call("InviteReply", { id = b:last("invite").id, accept = true }).ok, false)
		t.eq(b:call("InviteReply", { id = b:last("invite").id, accept = true, leave = 1 }).ok, false)
		t.eq(c:last("end"), nil, "still playing")
		world:advance(100, { dt = 1 })
		t.eq(a:room().invites[1].status, "invited")
		world:advance(20, { dt = 1 })
		t.eq(a:room().invites[1].status, "noanswer")
		t.eq(b:last("inviteClosed").id, b:last("invite").id)
		t.eq(b:call("InviteReply", { id = b:last("invite").id, accept = true, leave = true }).ok, false)
		t.eq(a:call("RoomInvite", { userId = 999 }).ok, false, "not here and not a friend")
	end)

	t.test("accepting mid-match forfeits it, unless the invite is gone", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		local c = join(server, 303, "Cat")
		local d = join(server, 404, "Dee")
		begin(world, b, c)
		a:ok("RoomCreate", { gameId = "TicTacToe" })
		a:ok("RoomInvite", { userId = 202 })
		world:advance(1)
		local first = b:last("invite").id
		-- Someone else takes the place before the answer.
		d:ok("RoomJoin", { code = a:room().code })
		world:advance(1)
		t.eq(b:last("inviteClosed").id, first)
		t.eq(b:call("InviteReply", { id = first, accept = true, leave = true }).ok, false)
		t.eq(c:last("end"), nil, "not taken out of their match")
		t.eq(#c:room().members, 2)

		d:ok("RoomLeave")
		a:ok("RoomLeave")
		a:ok("RoomCreate", { gameId = "TicTacToe" })
		world:advance(11)
		a:ok("RoomInvite", { userId = 202 })
		world:advance(1)
		local reply = b:ok("InviteReply", { id = b:last("invite").id, accept = true, leave = true })
		t.eq(reply.moving, false)
		world:advance(1)
		t.eq(c:last("end").outcome, "win", "a forfeit")
		t.eq(c:last("end").result.reason, "left")
		t.eq(#c:room().members, 1)
		t.eq(#a:room().members, 2)
		t.eq(b:room().code, a:room().code)
	end)

	t.test("invite a friend on another server", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		world:setFriends(101, 202)
		local a, b = pair(world, one, two)
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		a:ok("RoomInvite", { userId = 202 })
		world:advance(1)
		local invite = b:last("invite")
		t.eq(invite.code, room.code)
		local reply = b:ok("InviteReply", { id = invite.id, accept = true })
		t.eq(reply.moving, true)
		world:advance(0.5)
		t.eq(a:room().invites[1].status, "joining")
		b:clear()
		world:advance(4)
		b:ok("Bootstrap")
		world:advance(1)
		t.eq(b.h.ctx.jobId, one.jobId)
		t.eq(#a:room().members, 2)
		t.ok(match(b), "the match reached them")
	end)

	t.test("launch data joins across servers, also when it is slow or junk", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		local a = join(one, 101, "Ann")
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		local b = join(two, 202, "Bob", { launchData = `\{"code":"{room.code}"}` })
		world:advance(4)
		t.eq(b.h.ctx.jobId, one.jobId)
		world:advance(1)
		t.eq(#a:room().members, 2)

		local c = join(two, 303, "Cat", { launchData = "not json {" })
		t.eq(c.boot.room, nil)
		local d = join(two, 404, "Dan", { launchData = [[{"code":"ZZZZZ"}]] })
		t.eq(d.boot.notice, "No room with that code")

		local host = join(one, 505, "Eve")
		local local_ = host:ok("RoomCreate", { gameId = "TicTacToe" })
		local f = join(one, 606, "Fay", { launchData = `\{"code":"{local_.code}"}` })
		t.eq(f.boot.room.code, local_.code, "same server: in Bootstrap")
	end)

	t.test("join by code from another server", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		local a = join(one, 101, "Ann")
		local b = join(two, 202, "Bob")
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		world:advance(0.5)
		t.eq(b:ok("RoomJoin", { code = room.code }).moving, true)
		world:advance(4)
		b:ok("Bootstrap")
		world:advance(1)
		t.eq(b.h.ctx.jobId, one.jobId)
		t.eq(#a:room().members, 2)
		t.eq(b:call("RoomJoin", { code = "22222" }).ok, false)
	end)

	t.test("full server: both move to a reserved server with the same code", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		world.teleportHook = function(request)
			if request.serverInstanceId == one.jobId then
				return { result = Enum.TeleportResult.GameFull, message = "full" }
			end
			return nil
		end
		local a = join(one, 101, "Ann")
		local b = join(two, 202, "Bob")
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		world:advance(0.5)
		b:ok("RoomJoin", { code = room.code })
		a:clear()
		b:clear()
		world:advance(12)
		t.ok(a.h.ctx.server.privateServerId ~= "", "host moved")
		t.eq(b.h.ctx.jobId, a.h.ctx.jobId, "together")
		a:ok("Bootstrap")
		local bootB = b:ok("Bootstrap")
		world:advance(1)
		t.eq(bootB.room.code, room.code)
		t.eq(#bootB.room.members, 2)
		t.ok(match(a) and match(b))
	end)

	t.test("a teleport that keeps failing tells the player", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		world.teleportHook = function()
			return { result = Enum.TeleportResult.Failure }
		end
		local a = join(one, 101, "Ann")
		local b = join(two, 202, "Bob")
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		world:advance(0.5)
		b:ok("RoomJoin", { code = room.code })
		world:advance(20)
		t.ok(b:toasted("Couldn't move you"))
		world:advance(40)
		t.ok(a:toasted("didn't make it"))
		t.eq(a:room().invites, {})
	end)

	t.test("waiting rooms close after ten minutes", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		local room = a:ok("RoomCreate", { gameId = "TicTacToe" })
		world:advance(606, { dt = 0.5 })
		t.eq(a:room(), nil)
		local b = join(server, 202, "Bob")
		t.eq(b:call("RoomJoin", { code = room.code }).ok, false)
	end)

	---------------------------------------------------------------- matchmaking
	local function paired(clients)
		local rooms, matched = {}, 0
		for _, client in clients do
			client:attach()
			local room = client:room()
			if room and #room.members == 2 then
				matched += 1
				rooms[room.code] = (rooms[room.code] or 0) + 1
				t.ok(room.members[1].userId ~= room.members[2].userId, "matched with themselves")
			end
		end
		for code, count in rooms do
			t.eq(count, 2, "room " .. code)
		end
		return matched
	end

	t.test("matchmaking in one server is instant; leaving the queue works", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		a:ok("QueueJoin", { gameIds = { "TicTacToe", "FourInARow" } })
		world:advance(0.5)
		t.eq(a:last("queue").state, "searching")
		t.eq(a:last("counts").FourInARow.waiting, 1)
		a:ok("QueueLeave")
		b:ok("QueueJoin", { gameIds = { "FourInARow" } })
		world:advance(3)
		t.eq(b:last("queue").state, "searching", "a left the queue")
		a:ok("QueueJoin", { gameIds = { "TicTacToe", "FourInARow" } })
		world:advance(1.5)
		t.eq(a:last("queue").state, "found")
		t.eq(a:all("room")[1].room.phase, "starting", "no half-made room shown")
		t.eq(a:room().gameId, "FourInARow")
		t.eq(a:room().random, true)
		t.eq(paired({ a, b }), 2)
		t.eq(a:call("QueueJoin", { gameIds = { "TicTacToe" } }).ok, false, "mid-match")
		t.eq(b:call("QueueJoin", { gameIds = {} }).ok, false)
	end)

	t.test("matchmaking across two servers", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		local a, b = pair(world, one, two)
		a:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(2)
		b:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(20)
		t.eq(a.h.ctx.jobId, b.h.ctx.jobId, "together")
		for _, client in { a, b } do
			if client.h.ctx ~= client.attached then
				client:clear()
				client:ok("Bootstrap")
			end
		end
		world:advance(1)
		t.ok(match(a) and match(b), "match started")
		t.eq(match(a).matchId, match(b).matchId)
	end)

	t.test("claim races across many servers never match anyone twice", function()
		for _, people in { 3, 4, 7 } do
			local world = boot()
			local clients = {}
			for i = 1, people do
				local server = world:startServer()
				clients[i] = join(server, 100 + i, "P" .. i)
			end
			for _, client in clients do
				client:ok("QueueJoin", { gameIds = { "TicTacToe" } })
			end
			world:advance(30, { dt = 0.1 })
			local ids, waiting = {}, 0
			for _, client in clients do
				local id = client.h.ctx.userId
				t.ok(not ids[id])
				ids[id] = true
				if client.h.ctx ~= client.attached then
					client:clear()
					client:ok("Bootstrap")
				end
			end
			world:advance(1)
			local members = {}
			for _, client in clients do
				local room = client:room()
				if room and #room.members == 2 then
					for _, member in room.members do
						if member.userId ~= client.id then
							t.ok(not members[member.userId], "matched twice")
							members[member.userId] = true
						end
					end
				else
					waiting += 1
				end
			end
			t.eq(waiting, people % 2, `{people} people: nobody stuck`)
		end
	end)

	t.test("an opponent who never arrives puts you back in the queue", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		world.teleportHook = function()
			return { result = Enum.TeleportResult.Failure }
		end
		local a, b = pair(world, one, two)
		a:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		b:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(60, { dt = 0.1 })
		t.ok(a:toasted("didn't make it") or b:toasted("didn't make it"))
		world.teleportHook = nil
		world:advance(20, { dt = 0.1 })
		t.eq(a.h.ctx.jobId, b.h.ctx.jobId, "matched again")
	end)

	t.test("cancelling while the other player is on the way", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		world.teleportHook = function()
			return { result = Enum.TeleportResult.Failure }
		end
		local a, b = pair(world, one, two)
		a:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		b:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		local host
		for _ = 1, 200 do
			world:advance(0.1)
			for _, client in { a, b } do
				if not host and client:last("queue") and client:last("queue").state == "found" then
					host = client
				end
			end
			if host then
				break
			end
		end
		t.ok(host, "found")
		host:ok("QueueLeave")
		world:advance(60, { dt = 0.1 })
		t.eq(host:room(), nil)
		t.eq(host:call("React", { emoji = 1 }).ok, false, "not left in a hidden room")
		t.ok(not host:toasted("didn't make it"))
	end)

	t.test("counts add up across servers; idle servers leave the queue alone", function()
		local world = boot()
		local queueCalls = 0
		world.memoryStoreFailure = function(_, name)
			if name == "Queue" then
				queueCalls += 1
			end
			return nil
		end
		local one, two = world:startServer(), world:startServer()
		local a, b = pair(world, one, two)
		t.eq(queueCalls, 0)
		a:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(45, { dt = 0.1 })
		t.eq(b:last("counts").TicTacToe.waiting, 1)
		a:ok("QueueLeave")
		world:advance(2)
		local before = queueCalls
		world:advance(30, { dt = 0.1 })
		t.eq(queueCalls, before)
	end)

	t.test("memory stores down: rooms and local matchmaking still work", function()
		local world = boot()
		world.memoryStoreFailure = function()
			return true
		end
		world.messagingFailure = function()
			return true
		end
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		t.ok(match(a))
		a:ok("RoomLeave")
		b:ok("RoomLeave")
		a:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(8)
		b:ok("QueueJoin", { gameIds = { "TicTacToe" } })
		world:advance(40, { dt = 0.1 })
		t.eq(a:room() and #a:room().members, 2)
	end)

	---------------------------------------------------------------- saving
	t.test("profiles and head-to-head survive a server restart", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		world:advance(20)
		play(world, a, b)
		a:ok("Settings", { theme = "dark", sound = false, haptics = true })
		world:advance(1)
		server:shutdown()
		world:advance(5)

		local fresh = world:startServer()
		local a2 = join(fresh, 101, "Ann")
		t.eq(a2.boot.profile.xp, 55)
		t.eq(a2.boot.profile.total, { w = 1, l = 0, d = 0 })
		t.eq(a2.boot.settings.theme, "dark")
		-- Bob is offline: read without taking his session.
		local profile = a2:ok("Profile", { userId = 202 })
		t.eq(profile.total.l, 1)
		t.eq(profile.versus.total, { w = 1, l = 0, d = 0 })
	end)

	t.test("DataStore outage: play goes on and nothing is overwritten", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		begin(world, a, b)
		world:advance(20)
		play(world, a, b)
		a.h:leave()
		b.h:leave()
		world:advance(5)

		world.dataStoreFailure = function(_, _, key)
			return if key == "101" or key == "101_202" then "502: down" else nil
		end
		local a2, b2 = pair(world, server)
		world:advance(10, { dt = 0.1 })
		t.eq(a2.boot.profile.xp, 0, "temporary")
		begin(world, a2, b2)
		world:advance(20)
		local endA, endB = play(world, a2, b2)
		t.eq(endA.xp.gained, 0)
		t.eq(endB.xp.gained, 20, "the one whose data did load")
		t.eq(endA.versus, nil)
		a2.h:leave()
		world:advance(5)

		world.dataStoreFailure = nil
		world:advance(30, { dt = 0.1 })
		local a3 = join(server, 101, "Ann")
		t.eq(a3.boot.profile.xp, 55, "what was saved before is intact")
		t.eq(a3.boot.profile.total, { w = 1, l = 0, d = 0 })
		world:expectErrors()
	end)

	t.test("a session taken by another server kicks", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		local a = join(one, 101, "Ann")
		local store = two:require("ServerScriptService.Server.Packages.ProfileStore").New("Players1")
		two:run(function()
			store:StartSessionAsync("101")
		end)
		world:advance(2)
		t.ok(a.h.ctx.kickMessage and a.h.ctx.kickMessage:find("another server"), "kicked")
	end)

	t.test("leaving mid-match and hopping to another server still counts the loss", function()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		local a, b = pair(world, one)
		begin(world, a, b)
		world:advance(20)
		a.h:leave()
		world:advance(2)
		local moved = join(two, 101, "Ann")
		world:advance(60, { dt = 0.1 })
		t.eq(b:last("end").outcome, "win")
		local profile = moved:ok("Profile", { userId = 101 })
		t.eq(profile.total.l, 1)
		t.eq(b:ok("Profile", { userId = 101 }).versus.total, { w = 1, l = 0, d = 0 })
	end)

	t.test("CPU results: validated, capped, kept apart", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		local good = { gameId = "TicTacToe", level = "hard", outcome = "win", seconds = 30, score = { 3, 1 } }
		local reply = a:ok("CpuResult", good)
		t.eq(reply.xp.gained, 5)
		t.eq(reply.best, { kind = "streak", value = 1, today = 1, all = 1 })
		t.eq(a:call("CpuResult", good).ok, false, "one per five seconds")
		for _, bad in
			{
				{ gameId = "Nope", level = "hard", outcome = "win", seconds = 30 },
				{ gameId = "TicTacToe", level = "god", outcome = "win", seconds = 30 },
				{ gameId = "TicTacToe", level = "easy", outcome = "won", seconds = 30 },
				{ gameId = "TicTacToe", level = "easy", outcome = "win", seconds = 1 },
				{ gameId = "TicTacToe", level = "easy", outcome = "win", seconds = 0 / 0 },
				{ gameId = "TicTacToe", level = "easy", outcome = "win", seconds = 9, score = { "3" } },
				{ gameId = "TicTacToe", level = "easy", outcome = "win", seconds = 9, score = { 1, 2, 3 } },
			}
		do
			world:advance(1.1)
			t.eq(a:call("CpuResult", bad).ok, false)
		end
		for _ = 1, 22 do
			world:advance(5.1, { dt = 0.5 })
			a:ok("CpuResult", good)
		end
		local profile = a:ok("Profile", { userId = 101 })
		t.eq(profile.xp, 100, "daily cap")
		t.eq(profile.cpu.TicTacToe.hard.w, 23)
		t.eq(profile.total, { w = 0, l = 0, d = 0 })
		t.eq(profile.games, {})
		t.eq(profile.history[1].opponentId, 0)
		t.eq(profile.history[1].level, "hard")
		-- Nobody else sees any of it.
		local b = join(server, 202, "Bob")
		local seen = b:ok("Profile", { userId = 101 })
		t.eq(seen.cpu, {})
		t.eq(seen.history, {})
		t.eq(seen.marks, {})
	end)

	---------------------------------------------------------------- practice and bests
	-- Runs on a clock the test can push into another day.
	local function calendar(world)
		local shift, real = 0, world.epoch
		world.epoch = function(self)
			return real(self) + shift
		end
		return function()
			shift += 86400
		end
	end

	t.test("practice: kept for its owner only, across days", function()
		local world = boot()
		local tomorrow = calendar(world)
		local server = world:startServer()
		local a, b = pair(world, server)
		local function practice(value, gameId)
			world:advance(5.1, { dt = 0.5 })
			return a:ok("PracticeResult", { gameId = gameId or "WordHunt", seconds = 80, value = value })
		end
		local first = practice(120)
		t.eq(first.xp.gained, 5)
		t.eq(first.best, { kind = "score", value = 120, today = 120, all = 120 })
		t.eq(practice(90).best, { kind = "score", value = 90, today = 120, all = 120 })
		t.eq(practice(150).best.fresh, "all")
		tomorrow()
		t.eq(practice(100).best, { kind = "score", value = 100, today = 100, all = 150 })
		t.eq(practice(110).best.fresh, "today")
		t.eq(practice(nil, "WordGuess").best, { kind = "score" })
		t.eq(practice(4, "WordGuess").best, { kind = "score", value = 4, today = 4, all = 4 })
		t.eq(practice(3, "WordGuess").best.fresh, "all", "fewer guesses is better")

		local own = a:ok("Profile", { userId = 101 })
		t.eq(own.marks["WordHunt/practice"].all, 150)
		t.eq(own.history, {})
		t.eq(own.games, {})
		t.eq(own.played, 0)
		local seen = b:ok("Profile", { userId = 101 })
		t.eq(seen.marks, {})
		t.eq(seen.games, {})
	end)

	t.test("faked practice reports are refused", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		local function good()
			return { gameId = "WordHunt", seconds = 80, value = 10 }
		end
		for field, values in
			{
				gameId = { "Nope", "TicTacToe", "CupPong", 5, false },
				seconds = { 1, 0 / 0, math.huge, "80", 1e9 },
				value = { -1, 0 / 0, math.huge, 1e12, "10", {} },
			}
		do
			for _, value in values do
				world:advance(1.1, { dt = 0.5 })
				local payload = good()
				payload[field] = value
				t.eq(a:call("PracticeResult", payload).ok, false, field)
			end
		end
		world:advance(2)
		t.eq(a:call("PracticeResult", { gameId = "WordGuess", seconds = 30, value = 0 }).ok, false)
		t.eq(a:ok("Profile", { userId = 101 }).xp, 0)
		world:advance(2)
		a:ok("PracticeResult", good())
		world:advance(1.1)
		t.eq(a:call("PracticeResult", good()).ok, false, "one per five seconds")
		for _ = 1, 25 do
			world:advance(5.1, { dt = 0.5 })
			a:ok("PracticeResult", good())
		end
		t.eq(a:ok("Profile", { userId = 101 }).xp, 100, "shares the CPU's daily cap")
	end)

	t.test("matches send each seat its best; a draw keeps the streak", function()
		local world = boot()
		-- A score game whose numbers the test chooses, by seat.
		local files = table.clone(world.files)
		files["shared/Games/MathBattle/Rules.luau"] = {
			path = "shared/Games/MathBattle/Rules.luau",
			source = [[
local storage = game:GetService("ReplicatedStorage")
local Rules = { duration = 6 }
function Rules.new() return { done = false } end
function Rules.turn() return 0 end
function Rules.validate() return false end
function Rules.apply() return {} end
function Rules.finish(state) state.done = true return {} end
function Rules.result(state)
	if state.done then return { winner = storage:GetAttribute("Winner"), reason = "points" } end
	return nil
end
function Rules.best(_, seat) return storage:GetAttribute("Value" .. seat) end
function Rules.view() return {} end
return Rules
]],
		}
		world.files = files
		local server = world:startServer()
		local a, b = pair(world, server)
		local function choose(winner, one, two)
			server:run(function()
				local storage = game:GetService("ReplicatedStorage")
				storage:SetAttribute("Winner", winner)
				storage:SetAttribute("Value1", one)
				storage:SetAttribute("Value2", two)
			end)
		end
		local function round(winner, one, two)
			choose(winner, one, two)
			a:clear()
			b:clear()
			a:ok("Rematch")
			b:ok("Rematch")
			world:advance(11)
			return a:last("end").best, b:last("end").best
		end
		choose(1, 30, 20)
		local room = a:ok("RoomCreate", { gameId = "MathBattle" })
		b:ok("RoomJoin", { code = room.code })
		world:advance(11)
		t.eq(a:last("end").best, { kind = "score", value = 30, today = 30, all = 30 })
		t.eq(b:last("end").best.value, 20)
		local one, two = round(1, 25, 45)
		t.eq(one, { kind = "score", value = 25, today = 30, all = 30 })
		t.eq(two.fresh, "all")
		local seen = b:ok("Profile", { userId = 101 })
		t.eq(seen.games.MathBattle.best, 30)
		t.eq(seen.marks.MathBattle.all, 30, "results against people are shown")

		-- Streaks, on a game that keeps no score.
		a:ok("RoomGame", { gameId = "TicTacToe" })
		b:ok("Rematch")
		world:advance(20)
		local endA = play(world, a, b)
		t.eq(endA.best, { kind = "streak", value = 1, today = 1, all = 1 })
		t.eq(b:last("end").best, { kind = "streak", value = 0 })
		-- A drawn score match leaves the streak alone.
		a:ok("RoomGame", { gameId = "MathBattle" })
		b:ok("Rematch")
		world:advance(11)
		local function running()
			return a:ok("Profile", { userId = 101 }).games.MathBattle.streak
		end
		local before = running()
		t.ok(before > 0)
		round(0, 1, 1)
		t.eq(running(), before)
		round(1, 1, 1)
		t.eq(running(), before + 1)
		round(2, 1, 1)
		t.eq(running(), 0)

		-- An abandoned match earns no number.
		choose(1, 999, 999)
		a:clear()
		b:clear()
		a:ok("Rematch")
		b:ok("Rematch")
		world:advance(4)
		b:ok("RoomLeave")
		world:advance(1)
		t.eq(a:last("end").best, nil, "given up seconds in: nothing for the winner")
		t.eq(a:ok("Profile", { userId = 101 }).games.MathBattle.best, 30)
	end)

	t.test("saves from before bests still work", function()
		local world = boot()
		local server = world:startServer()
		local store = server:require("ServerScriptService.Server.Packages.ProfileStore").New("Players1")
		local function record(best)
			return { w = 2, l = 0, d = 0, streak = 2, bestStreak = 4, best = best }
		end
		server:run(function()
			local session = store:StartSessionAsync("101")
			session.Data.version = 1
			session.Data.name = "Ann"
			session.Data.xp = 10
			session.Data.played = 6
			session.Data.total = { w = 6, l = 0, d = 0 }
			session.Data.games = { WordHunt = record(40), TicTacToe = record(3), WordGuess = record(9) }
			session.Data.marks = nil
			session:EndSession()
		end)
		world:advance(5)
		local a = join(server, 101, "Ann")
		local games = a.boot.profile.games
		t.eq(games.WordHunt.best, 40)
		t.eq(games.TicTacToe.best, nil)
		t.eq(games.WordGuess.best, nil, "a top score is no fewest-guesses best")
		t.eq(games.TicTacToe.bestStreak, 4)
		local reply = a:ok("PracticeResult", { gameId = "WordHunt", seconds = 80, value = 30 })
		t.eq(reply.best, { kind = "score", value = 30, today = 30, all = 40 })
		world:advance(2)
		local cpu = a:ok("CpuResult", { gameId = "TicTacToe", level = "easy", outcome = "loss", seconds = 9 })
		t.eq(cpu.best, { kind = "streak", value = 0 })
	end)

	---------------------------------------------------------------- hostile input
	t.test("hostile payloads over every op never error", function()
		local world = boot()
		local server = world:startServer()
		local a, b = pair(world, server)
		local huge = {}
		for i = 1, 3000 do
			huge[i] = i
		end
		local deep = { { { { { { { { 1 } } } } } } } }
		local values = {
			false,
			true,
			0,
			-1,
			1.5,
			0 / 0,
			math.huge,
			-math.huge,
			"",
			"x",
			string.rep("A", 5000),
			{},
			{ 1 },
			{ a = {} },
			huge,
			deep,
		}
		local ops = {
			"Bootstrap",
			"Profile",
			"Settings",
			"Favourite",
			"SetFlairs",
			"Summaries",
			"Leaderboard",
			"RoomCreate",
			"RoomJoin",
			"RoomLeave",
			"RoomGame",
			"RoomInvite",
			"InviteReply",
			"Rematch",
			"QueueJoin",
			"QueueLeave",
			"React",
			"CpuResult",
			"PracticeResult",
			"Nope",
		}
		local fields = {
			"gameId",
			"userId",
			"code",
			"id",
			"accept",
			"emoji",
			"gameIds",
			"theme",
			"level",
			"outcome",
			"value",
			"seconds",
		}
		local remotes = a:attach()
		local function fire()
			for _, op in ops do
				a.h:run(function()
					remotes.Call:InvokeServer(op, nil)
					remotes.Call:InvokeServer(op, "payload")
				end)
				for i, value in values do
					local payload = {}
					for _, field in fields do
						payload[field] = value
					end
					local reply = a.h:run(function()
						return remotes.Call:InvokeServer(op, payload)
					end)
					t.ok(type(reply.ok) == "boolean", op)
					t.ok(reply.err ~= "Something went wrong. Try again.", `{op} errored on value {i}`)
					if i % 4 == 0 then
						world:advance(2, { dt = 0.5 })
					end
				end
			end
		end
		fire()
		a.h:run(function()
			remotes.Call:InvokeServer(5, {})
			remotes.Call:InvokeServer({}, {})
		end)
		-- Again from inside a match, and at the move remote.
		world:advance(20)
		a:ok("RoomLeave")
		world:advance(5)
		begin(world, a, b)
		local id = match(a).matchId
		for _, value in values do
			a:act(value, { cell = 1 })
			a:act(id, value)
			a:act(id, { cell = value })
		end
		world:advance(2)
		t.ok(not a:last("end"), "nothing ended the match")
		for _ = 1, 100 do
			a:act(id, { cell = -1 })
		end
		world:advance(1)
		t.ok(#a:all("update") < 100, "rate limited")
		fire()
	end)
end
