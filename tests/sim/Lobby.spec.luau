--!nocheck
-- The party lobby on the server (docs/UI-PLAN.md section 13), driven by bare clients,
-- with the friend on the same server and on another one.
return function(t)
	local function boot()
		local world = t.World.new()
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
	function Client:err(op, payload)
		local reply = self:call(op, payload)
		t.ok(not reply.ok, op .. " should have been refused")
		return reply.err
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
	function Client:lobby()
		local room = self:room()
		return room and room.lobby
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

	local function match(client)
		local start, latest
		client:attach()
		for _, item in client.log do
			if item.kind == "start" then
				start, latest = item.payload, item.payload
			elseif item.kind == "update" and start and item.payload.matchId == start.matchId then
				latest = item.payload
			end
		end
		return start, latest
	end

	-- Plays Tic-Tac-Toe so that `winner` takes it.
	local function play(world, winner, loser)
		for _ = 1, 60 do
			local ended = winner:last("end")
			if ended and ended.matchId == match(winner).matchId then
				return ended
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

	-- Ann hosts; Bob joins on the same server, or from another one.
	local function pair(across)
		local world = boot()
		local one = world:startServer()
		local two = if across then world:startServer() else one
		world:setFriends(101, 202)
		local a = join(one, 101, "Ann")
		local b = join(two, 202, "Bob")
		local room = a:ok("LobbyCreate")
		world:advance(0.5)
		return world, a, b, room, one, two
	end

	local function enter(world, b, code)
		local reply = b:ok("RoomJoin", { code = code })
		if reply.moving then
			world:advance(4)
			b:ok("Bootstrap")
		end
		world:advance(1)
	end

	local function together(across)
		local world, a, b, room, one, two = pair(across)
		enter(world, b, room.code)
		t.eq(#a:room().members, 2)
		t.eq(#b:room().members, 2)
		return world, a, b, room, one, two
	end

	local function ready(world, a, b)
		a:ok("LobbyReady", { on = true })
		b:ok("LobbyReady", { on = true })
		world:advance(0.3)
	end

	-- A Tic-Tac-Toe and Four in a Row mix, in that order, short.
	local function mix(world, a, b, picks)
		a:ok(
			"LobbySet",
			{ picks = picks or { "TicTacToe", "FourInARow" }, order = "picked", length = "short" }
		)
		world:advance(0.3)
		ready(world, a, b)
		world:advance(3.5)
	end

	local function stage(client)
		return client:lobby().stage
	end

	for _, across in { false, true } do
		local where = if across then "another server" else "same server"

		t.test(`create, join, flairs, quick messages and Ready: {where}`, function()
			local world, a, b, room = pair(across)
			t.eq(#room.code, 5)
			t.eq(room.lobby.stage, "setup")
			t.eq(room.lobby.play, "mix")
			t.eq(room.lobby.order, "shuffled")
			t.eq(room.lobby.length, "usual")
			t.eq(#room.lobby.picks, 6, "a new player gets six at random")
			t.eq(a:err("LobbyReady", { on = true }), "Wait for your friend")
			enter(world, b, room.code)
			t.eq(b:room().code, room.code)
			t.eq(b:lobby().hostId, 101)
			t.eq(a:room().members[2].flairs, {})
			t.eq(match(a), nil, "nothing starts by itself")

			b:ok("React", { emoji = 2 })
			world:advance(0.5)
			t.eq(a:last("react"), { userId = 202, emoji = 2 })

			a:ok("LobbyReady", { on = true })
			world:advance(0.3)
			t.eq(b:lobby().ready, { 101 })
			a:ok("LobbyReady", { on = false })
			world:advance(0.3)
			t.eq(b:lobby().ready, {})
			-- Changing the games takes both Readys back.
			b:ok("LobbyReady", { on = true })
			world:advance(0.3)
			a:ok("LobbySet", { order = "picked" })
			world:advance(0.3)
			t.eq(a:lobby().ready, {})
			t.eq(b:lobby().order, "picked", "the friend sees it")
			t.ok(b:err("LobbyReady", { on = true, rev = 1 }):find("changed"))
		end)

		t.test(`a mix from start to end, records and boards: {where}`, function()
			local world, a, b = together(across)
			mix(world, a, b)
			local room = a:room()
			t.eq(room.lobby.stage, "game")
			t.eq(room.lobby.queue, { "TicTacToe", "FourInARow" })
			t.eq(room.lobby.at, 1)
			t.eq(match(b).gameId, "TicTacToe")
			world:advance(19)
			play(world, a, b)
			world:advance(0.5)
			t.eq(stage(b), "between")
			t.eq(b:lobby().results[1], { gameId = "TicTacToe", winner = 101, how = "played" })
			t.eq(b:lobby().at, 2)
			local left = b:lobby().nextAt - world:epoch()
			t.ok(left > 8 and left < 12.1, "countdown " .. left)
			t.eq(a:ok("Profile", { userId = 101 }).total.w, 1)
			t.ok(a:ok("Profile", { userId = 101 }).xp > 0)
			t.eq(b:ok("Profile", { userId = 101 }).versus.total, { w = 0, l = 1, d = 0 })
			world:advance(13)
			t.eq(stage(a), "game")
			t.eq(match(a).gameId, "FourInARow")
			a:ok("LobbyForfeit")
			world:advance(0.5)
			t.eq(stage(a), "final", "the last game ends the run")
			t.eq(b:lobby().results[2], { gameId = "FourInARow", winner = 202, how = "forfeit" })
			local board = b:ok("Leaderboard", { board = "all", period = "all", scope = "everyone" })
			local found = false
			for _, row in board.rows do
				found = found or row.userId == 101
			end
			t.ok(found, "on the leaderboard")

			-- Play Again: the same games, a new order, when both ask.
			a:ok("LobbyReady", { on = true })
			world:advance(0.3)
			t.eq(stage(b), "final")
			b:ok("LobbyReady", { on = true })
			world:advance(0.3)
			t.eq(b:lobby().queue, { "FourInARow", "TicTacToe" })
			t.eq(b:lobby().results, {})
			world:advance(4)
			b:ok("LobbyForfeit")
			world:advance(0.5)
			ready(world, a, b)
			world:advance(4)
			a:ok("LobbyForfeit")
			world:advance(0.5)
			t.eq(stage(a), "final")
			t.eq(a:lobby().results[1].winner, 101)
			t.eq(a:lobby().results[2].winner, 202, "level: a draw")
			b:ok("LobbyChoose")
			world:advance(0.3)
			t.eq(stage(a), "setup")
			t.eq(a:lobby().results, {})
		end)

		t.test(`Leave Game, no countdown after it, then Leave Lobby: {where}`, function()
			local world, a, b, room = together(across)
			mix(world, a, b, { "TicTacToe", "FourInARow", "Filler" })
			b:ok("LobbyForfeit")
			world:advance(0.5)
			t.eq(a:last("end").outcome, "win")
			t.eq(b:last("end").outcome, "loss")
			t.eq(#a:room().members, 2, "both stay")
			t.eq(stage(a), "between")
			t.eq(a:lobby().nextAt, nil, "no countdown")
			world:advance(30, { dt = 0.5 })
			t.eq(stage(a), "between", "it waits")
			a:ok("LobbyReady", { on = true })
			world:advance(0.3)
			t.eq(stage(a), "between")
			b:ok("LobbyReady", { on = true })
			world:advance(4)
			t.eq(stage(a), "game")

			b:ok("RoomLeave")
			world:advance(0.5)
			t.eq(a:last("end").outcome, "win")
			t.eq(b:room(), nil)
			t.eq(#a:room().members, 1)
			t.eq(a:room().code, room.code)
			t.eq(stage(a), "setup", "the mix ends")
			t.eq(a:lobby().results, {}, "the score starts again")
			t.eq(a:lobby().note, { kind = "left", name = "Bob", midGame = true })
			local profile = a:ok("Profile", { userId = 202 })
			t.eq(profile.total.l, 2, "only the games that were played")
			-- They can invite someone else.
			a:ok("RoomInvite", { userId = 202 })
			world:advance(1)
			t.eq(b:last("invite").lobby, true)
			local reply = b:ok("InviteReply", { id = b:last("invite").id, accept = true })
			if reply.moving then
				world:advance(4)
				b:ok("Bootstrap")
			end
			world:advance(1)
			t.eq(#a:room().members, 2)
		end)

		t.test(`the host leaves during a game: the other takes over: {where}`, function()
			local world, a, b = together(across)
			mix(world, a, b)
			a:ok("RoomLeave")
			world:advance(0.5)
			t.eq(b:last("end").outcome, "win")
			t.eq(b:lobby().hostId, 202)
			t.eq(stage(b), "setup")
			t.eq(b:lobby().note.name, "Ann")
			b:ok("LobbySet", { play = "one", gameId = "Filler" })
		end)

		t.test(`leaving between games costs nothing: {where}`, function()
			local world, a, b = together(across)
			mix(world, a, b)
			b:ok("LobbyForfeit")
			world:advance(0.5)
			b:ok("RoomLeave")
			world:advance(0.5)
			t.eq(a:ok("Profile", { userId = 202 }).total, { w = 0, l = 1, d = 0 })
			t.eq(a:lobby().note.midGame, false)
		end)

		t.test(`lost connection: 30 seconds, then the game; the place a little longer: {where}`, function()
			local world, a, b, room, _, two = together(across)
			mix(world, a, b)
			local server = b.h.ctx.server
			b.h:leave()
			world:advance(1)
			t.eq(a:last("opponentAway").away, true)
			t.eq(a:lobby().away[1].userId, 202)
			t.ok(math.abs(a:lobby().away[1]["until"] - world:epoch() - 29) < 2)
			t.eq(stage(a), "game")
			world:advance(31, { dt = 0.5 })
			t.eq(a:last("end").outcome, "win")
			t.eq(a:lobby().results[1].how, "lost")
			t.eq(#a:room().members, 2, "place kept")
			t.eq(a:lobby().nextAt, nil)
			world:advance(30, { dt = 0.5 })
			t.eq(#a:room().members, 1)
			t.eq(a:lobby().note, { kind = "lost", name = "Bob", midGame = false })
			t.eq(stage(a), "setup")
			t.eq(a:room().code, room.code)
			t.ok(server and two)
		end)

		t.test(`Skip Game needs both and records nothing: {where}`, function()
			local world, a, b = together(across)
			mix(world, a, b)
			a:ok("LobbySkip", { on = true })
			world:advance(0.3)
			t.eq(b:lobby().skip, { 101 })
			t.eq(stage(b), "game")
			a:ok("LobbySkip", { on = false })
			b:ok("LobbySkip", { on = true })
			world:advance(1.2)
			t.eq(stage(b), "game")
			a:ok("LobbySkip", { on = true })
			world:advance(0.5)
			t.eq(stage(b), "between")
			t.eq(b:lobby().results[1], { gameId = "TicTacToe", winner = 0, how = "skipped" })
			t.ok(b:lobby().nextAt, "countdown")
			t.eq(a:last("end"), nil)
			local profile = a:ok("Profile", { userId = 101 })
			t.eq(profile.total, { w = 0, l = 0, d = 0 })
			t.eq(profile.xp, 0)
			t.eq(#profile.history, 0)
			t.eq(next(profile.games), nil)
			t.eq(a:room().phase, "after")
		end)
	end

	t.test("wrong, full and closed codes say which, here and across servers", function()
		for _, across in { false, true } do
			local world, a, b, room, one, two = together(across)
			local c = join(two, 303, "Cat")
			t.eq(c:err("RoomJoin", { code = "22222" }), "No room with that code")
			world:advance(1)
			t.eq(c:err("RoomJoin", { code = room.code }), "That lobby is full")
			a:ok("RoomLeave")
			b:ok("RoomLeave")
			world:advance(1)
			t.eq(c:err("RoomJoin", { code = room.code }), "That lobby has closed")
			t.ok(one)
		end
	end)

	t.test("who can invite me is respected", function()
		local world, a, b = pair(true)
		b:ok("Settings", { invites = "nobody" })
		a:ok("RoomInvite", { userId = 202 })
		world:advance(1)
		t.eq(b:last("invite"), nil)
		t.eq(a:room().invites[1].status, "declined")
	end)

	t.test("10 minutes alone closes it, with a warning a minute before", function()
		local world, a = pair(false)
		world:advance(520, { dt = 1 })
		t.ok(not a:toasted("closes in a minute"))
		world:advance(30, { dt = 1 })
		t.ok(a:toasted("closes in a minute"))
		a:ok("LobbySet", { order = "picked" })
		world:advance(60, { dt = 1 })
		t.ok(a:toasted("closed after waiting"), "alone is alone, fiddling or not")
		t.eq(a:room(), nil)
	end)

	t.test("waiting for Ready or paused: closes after 10 quiet minutes", function()
		local world, a, b = together(false)
		mix(world, a, b)
		a:ok("LobbySkip", { on = true })
		b:ok("LobbySkip", { on = true })
		world:advance(2)
		b:ok("LobbyPause")
		world:advance(0.3)
		t.eq(a:lobby().paused, true)
		t.eq(a:lobby().nextAt, nil)
		world:advance(400, { dt = 1 })
		a:ok("LobbyReady", { on = true })
		world:advance(400, { dt = 1 })
		t.ok(a:room(), "that was activity")
		world:advance(160, { dt = 1 })
		t.ok(a:toasted("closes in a minute") and b:toasted("closes in a minute"))
		world:advance(60, { dt = 1 })
		t.eq(a:room(), nil)
		t.eq(b:room(), nil)
	end)

	t.test("the countdown: Ready by both is sooner, Pause waits, the last second starts once", function()
		local world, a, b = together(false)
		mix(world, a, b, { "TicTacToe", "FourInARow", "Filler", "DotsAndBoxes" })
		local function skip()
			a:ok("LobbySkip", { on = true })
			b:ok("LobbySkip", { on = true })
			world:advance(1.2)
		end
		skip()
		ready(world, a, b)
		t.eq(stage(a), "game", "both Ready starts it sooner")
		skip()
		a:ok("LobbyPause")
		world:advance(20, { dt = 0.5 })
		t.eq(stage(a), "between")
		ready(world, a, b)
		t.eq(stage(a), "game")
		skip()
		world:advance(a:lobby().nextAt - world:epoch() - 0.15)
		a:clear()
		ready(world, a, b)
		world:advance(4)
		t.eq(#a:all("start"), 1, "one game, not two")
		t.eq(a:lobby().at, 4)
		t.eq(stage(a), "game")
	end)

	t.test("the host ends the mix early; only the host can; draws and skips count for nobody", function()
		local world, a, b = together(false)
		mix(world, a, b, { "TicTacToe", "FourInARow", "Filler" })
		a:ok("LobbySkip", { on = true })
		b:ok("LobbySkip", { on = true })
		world:advance(1)
		t.eq(b:err("LobbyEnd"), "Only the host can do that")
		a:ok("LobbyEnd")
		world:advance(0.3)
		t.eq(stage(b), "final")
		t.eq(b:lobby().results, { { gameId = "TicTacToe", winner = 0, how = "skipped" } })
		world:advance(20, { dt = 0.5 })
		t.eq(stage(b), "final")
	end)

	t.test("missing two turns loses the game and the next waits", function()
		local world, a, b = together(false)
		mix(world, a, b)
		world:advance(70, { dt = 0.5 })
		t.eq(a:lobby().results[1].how, "timeout")
		t.eq(a:lobby().nextAt, nil)
		t.eq(a:lobby().stage, "between")
	end)

	t.test("remove the other player: new code, no walking back, never mid-game", function()
		local world, a, b, room = together(false)
		t.eq(b:err("LobbyKick"), "Only the host can do that")
		mix(world, a, b)
		t.eq(a:err("LobbyKick"), "Wait until this game is over")
		a:ok("LobbySkip", { on = true })
		b:ok("LobbySkip", { on = true })
		world:advance(1)
		a:ok("LobbyKick")
		world:advance(1)
		t.eq(b:room(), nil)
		t.ok(b:toasted("removed you"))
		t.ok(a:room().code ~= room.code)
		t.eq(stage(a), "setup")
		t.eq(b:err("RoomJoin", { code = room.code }), "That lobby has closed")
		world:advance(2)
		enter(world, b, a:room().code)
		t.eq(#a:room().members, 2, "the new code works")
	end)

	t.test("choosing: host only, 2 to 10 different games, Surprise Me, remembered", function()
		local world, a, b = together(false)
		t.eq(b:err("LobbySet", { order = "picked" }), "Only the host can do that")
		t.eq(b:err("LobbySurprise"), "Only the host can do that")
		a:err("LobbySet", { picks = { "TicTacToe", "TicTacToe" } })
		world:advance(1)
		a:err("LobbySet", { picks = { "TicTacToe", "NotAGame" } })
		a:err("LobbySet", { picks = "TicTacToe" })
		world:advance(1)
		a:err("LobbySet", { play = "all" })
		a:err("LobbySet", { play = "one", gameId = "Chess", rounds = 5 })
		world:advance(1)
		local eleven = {
			"TicTacToe",
			"FourInARow",
			"Filler",
			"DotsAndBoxes",
			"Chess",
			"SeaBattle",
			"Pool",
			"MiniGolf",
			"Flags",
			"MathBattle",
			"WordHunt",
		}
		a:err("LobbySet", { picks = eleven })
		world:advance(1)
		a:ok("LobbySet", { picks = { "TicTacToe" } })
		world:advance(0.3)
		t.eq(a:err("LobbyReady", { on = true }), "Pick at least 2 games")
		a:ok("LobbySet", { picks = { "Filler", "Chess" } })
		world:advance(0.3)
		t.eq(b:lobby().picks, { "Filler", "Chess" })
		a:ok("LobbySurprise")
		world:advance(0.3)
		local seen = {}
		for _, id in b:lobby().picks do
			t.ok(not seen[id])
			seen[id] = true
		end
		t.eq(#b:lobby().picks, 6)
		a:ok("LobbySet", { picks = { "Filler", "Chess", "Pool" } })
		world:advance(1)
		a:ok("RoomLeave")
		world:advance(1)
		t.eq(a:ok("LobbyCreate").lobby.picks, { "Filler", "Chess", "Pool" }, "the last mix")
		-- Saving the other settings does not trip over it.
		a:ok("Settings", { sound = false, mix = {} })
	end)

	t.test("One Game with its rounds, Short length, and both orders", function()
		local world, a, b = together(false)
		a:ok("LobbySet", { play = "one", gameId = "FiveInARow", rounds = 3 })
		world:advance(0.3)
		t.eq(b:lobby().rounds, 3)
		ready(world, a, b)
		world:advance(4)
		t.eq(match(a).gameId, "FiveInARow")
		t.eq(match(a).state.series.total, 3)
		t.eq(a:lobby().queue, { "FiveInARow" })
		a:ok("LobbyForfeit")
		world:advance(0.5)
		t.eq(stage(a), "final")
		a:ok("LobbyChoose")
		world:advance(1)
		a:ok("LobbySet", {
			play = "mix",
			picks = { "MathBattle", "TicTacToe", "FourInARow", "Filler", "Chess", "Pool" },
			order = "shuffled",
			length = "short",
		})
		world:advance(0.3)
		ready(world, a, b)
		world:advance(4)
		local queue = a:lobby().queue
		t.eq(#queue, 6)
		local sorted = table.clone(queue)
		table.sort(sorted)
		t.eq(sorted, { "Chess", "Filler", "FourInARow", "MathBattle", "Pool", "TicTacToe" })
		if match(a).gameId == "MathBattle" or match(a).gameId == "TicTacToe" then
			t.eq(match(a).state.series.total, 1)
		end
	end)

	t.test("both leave at once: one game lost at most, and the lobby is gone", function()
		local world, a, b, room = together(false)
		mix(world, a, b)
		a:ok("RoomLeave")
		b:ok("RoomLeave")
		world:advance(1)
		t.eq(a:room(), nil)
		t.eq(b:room(), nil)
		t.eq(a:ok("Profile", { userId = 101 }).total, { w = 0, l = 1, d = 0 })
		world:advance(1)
		t.eq(a:ok("Profile", { userId = 202 }).total, { w = 0, l = 0, d = 0 }, "seconds in: no win")
		t.eq(a:err("RoomJoin", { code = room.code }), "That lobby has closed")

		a:ok("LobbyCreate")
		enter(world, b, a:room().code)
		a.h:leave()
		b.h:leave()
		world:advance(40, { dt = 0.5 })
	end)

	t.test("rejoin during the countdowns", function()
		local world, a, b, _, one = together(false)
		mix(world, a, b)
		-- During the 3-2-1 of a game: they come back to it.
		a:ok("LobbySkip", { on = true })
		b:ok("LobbySkip", { on = true })
		world:advance(1)
		ready(world, a, b)
		world:advance(0.5)
		b.h:leave()
		world:advance(1)
		local back = join(one, 202, "Bob")
		world:advance(1)
		t.eq(back.boot.room.lobby.stage, "game")
		t.ok(match(back), "the match reached them")
		t.eq(a:lobby().away, {})
		world:advance(30, { dt = 0.5 })
		t.eq(#a:room().members, 2)
	end)

	t.test("rejoin during the countdown between games: it waits for Ready", function()
		local world, a, b, _, one = together(false)
		mix(world, a, b)
		a:ok("LobbySkip", { on = true })
		b:ok("LobbySkip", { on = true })
		world:advance(3)
		b.h:leave()
		world:advance(1)
		t.eq(a:lobby().nextAt, nil, "countdown stopped")
		local back = join(one, 202, "Bob")
		world:advance(20, { dt = 0.5 })
		t.eq(back.boot.room.lobby.stage, "between")
		t.eq(stage(a), "between")
		ready(world, a, back)
		t.eq(stage(a), "game")
		t.eq(a:ok("Profile", { userId = 202 }).total.l, 0, "nothing lost between games")
	end)

	t.test("a full server moves the lobby and keeps its settings", function()
		local world = boot()
		world.cloud.reserved = setmetatable({}, {
			__index = function(all, id)
				local made = { privateServerId = id, placeId = 1000 }
				rawset(all, id, made)
				return made
			end,
		})
		local one, two = world:startServer(), world:startServer()
		world.teleportHook = function(request)
			if request.serverInstanceId == one.jobId then
				return { result = Enum.TeleportResult.GameFull, message = "full" }
			end
			return nil
		end
		local a = join(one, 101, "Ann")
		local b = join(two, 202, "Bob")
		local room = a:ok("LobbyCreate")
		a:ok("LobbySet", { picks = { "Filler", "Chess" }, order = "picked" })
		world:advance(0.5)
		b:ok("RoomJoin", { code = room.code })
		a:clear()
		b:clear()
		world:advance(12)
		t.eq(b.h.ctx.jobId, a.h.ctx.jobId, "together")
		local bootA, bootB = a:ok("Bootstrap"), b:ok("Bootstrap")
		t.eq(bootB.room.code, room.code)
		t.eq(#bootB.room.members, 2)
		t.eq(bootA.room.lobby.picks, { "Filler", "Chess" })
		t.eq(bootA.room.lobby.hostId, 101)
		t.eq(bootB.room.lobby.order, "picked")
	end)

	t.test("the server closing costs nobody a game; finished games stay", function()
		local world, a, b, _, one = together(false)
		mix(world, a, b)
		world:advance(19)
		play(world, a, b)
		world:advance(1)
		ready(world, a, b)
		world:advance(4)
		one:shutdown()
		world:advance(40, { dt = 0.5 })
		local two = world:startServer()
		local back = join(two, 101, "Ann")
		local profile = back:ok("Profile", { userId = 101 })
		t.eq(profile.total, { w = 1, l = 0, d = 0 })
		t.ok(profile.xp > 0)
		local other = join(two, 202, "Bob")
		t.eq(other:ok("Profile", { userId = 202 }).total, { w = 0, l = 1, d = 0 })
	end)

	t.test("a full mix of 10 games", function()
		local world, a, b = together(false)
		a:ok("LobbySet", {
			picks = {
				"TicTacToe",
				"FourInARow",
				"Filler",
				"DotsAndBoxes",
				"MathBattle",
				"Flags",
				"WordGuess",
				"WordHunt",
				"CupPong",
				"Chess",
			},
			length = "short",
		})
		world:advance(0.3)
		ready(world, a, b)
		for _ = 1, 400 do
			if stage(a) == "final" then
				break
			end
			if stage(a) == "between" and not a:lobby().nextAt then
				ready(world, a, b)
			end
			world:advance(20, { dt = 0.5 })
		end
		t.eq(stage(a), "final")
		t.eq(#a:lobby().results, 10)
		for _, result in a:lobby().results do
			t.ok(result.how ~= "skipped", result.gameId)
		end
		local total = a:ok("Profile", { userId = 101 }).total
		t.eq(total.w + total.l + total.d, 10, "each counts")
	end)

	t.test("ops outside a lobby are refused, and the old room ops inside one", function()
		local world = boot()
		local server = world:startServer()
		local a = join(server, 101, "Ann")
		for _, op in { "LobbySet", "LobbyReady", "LobbyKick", "LobbyForfeit", "LobbySkip", "LobbyEnd" } do
			a:err(op, { on = true })
		end
		a:ok("LobbyCreate")
		a:err("RoomGame", { gameId = "TicTacToe" })
		a:err("Rematch")
		world:advance(2)
		a:ok("RoomCreate", { gameId = "TicTacToe" })
		world:advance(0.3)
		t.eq(a:room().lobby, nil)
	end)

	t.test("the registry is written only for changes, and not faster than every 5 s", function()
		local world, a, b, room, one = pair(false)
		local writes = 0
		world.memoryStoreFailure = function(op, name)
			if tostring(name):find("RoomCodes") and op == "UpdateAsync" then
				writes += 1
			end
			return nil
		end
		local function published()
			return one:run(function()
				return game:GetService("MemoryStoreService"):GetHashMap("RoomCodes"):GetAsync(room.code)
			end)
		end
		world:advance(6)
		writes = 0
		for _ = 1, 4 do
			a:ok("LobbySet", { order = "shuffled" })
			world:advance(0.3)
		end
		t.eq(writes, 0, "nothing changed")
		for i = 1, 8 do
			a:ok("LobbySet", { order = if i % 2 == 0 then "shuffled" else "picked" })
			a:ok("LobbySet", { length = if i == 8 then "short" else "usual" })
			world:advance(0.5)
		end
		t.ok(writes <= 2, "writes " .. writes)
		world:advance(6)
		t.ok(writes <= 3, "writes " .. writes)
		t.eq(published().lobby.length, "short", "ends with the newest")
		t.eq(published().lobby.order, "shuffled")
		a:ok("LobbySet", { order = "picked" })
		writes = 0
		enter(world, b, room.code)
		t.eq(writes, 1, "members go at once")
		t.eq(published().members, { 101, 202 })
	end)

	-- Ann's lobby is on one server; Bob and Cat share one on another.
	local function twoLobbies()
		local world = boot()
		local one, two = world:startServer(), world:startServer()
		local a = join(one, 101, "Ann")
		local b = join(two, 202, "Bob")
		local c = join(two, 303, "Cat")
		local theirs = a:ok("LobbyCreate")
		local mine = b:ok("LobbyCreate")
		world:advance(0.5)
		c:ok("RoomJoin", { code = mine.code })
		world:advance(1)
		return world, a, b, c, theirs, mine
	end

	t.test("a move to another server that fails leaves you in your lobby", function()
		local world, _, b, c, theirs, mine = twoLobbies()
		world.teleportHook = function()
			return { result = Enum.TeleportResult.Failure }
		end
		t.eq(b:ok("RoomJoin", { code = theirs.code }).moving, true)
		world:advance(20, { dt = 0.1 })
		t.ok(b:toasted("Couldn't move you"))
		t.eq(b:room().code, mine.code)
		t.eq(#c:room().members, 2)
		t.eq(c:lobby().note, nil)
	end)

	t.test("really going leaves the old lobby", function()
		local world, a, b, c, theirs = twoLobbies()
		t.eq(b:ok("RoomJoin", { code = theirs.code }).moving, true)
		world:advance(4)
		b:ok("Bootstrap")
		world:advance(1)
		t.eq(#a:room().members, 2)
		t.eq(#c:room().members, 1)
		t.eq(c:lobby().note.kind, "left")
	end)

	t.test("disconnecting on the way counts as left, at once", function()
		local world, _, b, c, theirs = twoLobbies()
		world.teleportHook = function()
			return { result = Enum.TeleportResult.Failure }
		end
		b:ok("RoomJoin", { code = theirs.code })
		world:advance(1)
		b.h:leave()
		world:advance(1)
		t.eq(#c:room().members, 1)
		t.eq(c:lobby().note.kind, "left")
	end)
end
