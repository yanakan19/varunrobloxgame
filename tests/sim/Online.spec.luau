--!nocheck
-- Two people play every game in one room, start to finish, through the real
-- server and both real screens. The moves come from the CPU modules.
-- How to Play opens on a first game; MatchFrame.spec covers it.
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
	local PHONE, WIDE = Vector2.new(390, 844), Vector2.new(1280, 800)
	-- One test per group, so tools/check.sh can run them side by side.
	local GROUPS = {
		{ "FourInARow", "TicTacToe", "DotsAndBoxes", "WordGuess", "WordHunt" },
		{ "MathBattle", "Flags", "CupPong", "CupPongAim", "MiniGolf" },
		{ "Pool", "SeaBattle", "Anagrams", "Filler" },
		{ "Chess", "TwentyOne", "StackUp", "FiveInARow", "Game2048" },
		{ "UltimateTicTacToe", "ColourConnect", "PenaltyShootout", "MapPin", "CountryShapes" },
		{ "Darts", "HigherLower", "Capitals", "TankDuel", "NameThemAll" },
		{ "Sudoku", "Bowling" },
		{ "OddOneOut", "ElementSymbols" },
		{ "Backwords" },
		-- group Shuffleboard
		-- group ColourSort
		-- group MemoryMatch
		-- group Checkers
		-- group Reversi
		-- group Archery
		-- group EmojiRiddles
		-- group MysteryAnimal
		-- group WordBits
		-- group WordCross
		-- group WordRescue
		-- group Minesweeper
		-- group Knockout
		-- group AirHockey
		-- group ReactionDuel
		-- group Mancala
		-- group BlockTower
	}

	local function play(IDS)
		local world = t.World.new()
		local server = world:startServer()
		local clients = {
			server:join({ UserId = 1, Name = "Robin", viewport = PHONE }),
			server:join({ UserId = 2, Name = "Sam", viewport = WIDE }),
		}
		world:advance(3)
		for _, client in clients do
			seenHowTo(client)
		end

		-- What each client was last told, and a way to call the server as them.
		local starts, ends = {}, {}
		local remotes = {}
		for i, client in clients do
			client:run(function()
				remotes[i] = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
				remotes[i].Push.OnClientEvent:Connect(function(kind, payload)
					if kind == "start" then
						starts[i] = payload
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

		local Rng = server:require("ReplicatedStorage.Shared.Rng")
		local rng = Rng.new(5)
		local sizes = {}
		local floated = {}

		for index, id in IDS do
			local Rules = server:require("ReplicatedStorage.Shared.Games." .. id .. ".Rules")
			local Cpu = server:require("ReplicatedStorage.Shared.Games." .. id .. ".Cpu")
			local state
			local new = Rules.new
			Rules.new = function(...)
				state = new(...)
				return state
			end

			table.clear(starts)
			table.clear(ends)
			if index == 1 then
				local room = call(1, "RoomCreate", { gameId = id })
				call(2, "RoomJoin", { code = room.code })
			else
				call(1, "RoomGame", { gameId = id })
				call(2, "RoomGame", { gameId = id })
			end
			world:advance(3.5)
			t.ok(starts[1] and starts[2], id .. " did not start")

			local wake, planned = { 0, 0 }, {}
			local levels = { "medium", "easy" }
			local clock, shot = 0, false
			while not (ends[1] and ends[2]) and clock < 900 do
				for i = 1, 2 do
					local seat = starts[i].seat
					local turn = Rules.turn(state)
					if not Rules.result(state) and (turn == 0 or turn == seat) and clock >= wake[i] then
						if planned[i] then
							local action = planned[i]
							clients[i]:run(function()
								remotes[i].Act:FireServer(starts[i].matchId, action)
							end)
							planned[i] = nil
							wake[i] = clock + 0.4
						else
							local wait, action
							server:run(function()
								local w, chosen = Cpu.next(state, seat, levels[seat], rng, clock)
								wait, action = w, chosen
							end)
							wake[i], planned[i] = clock + wait, action
						end
					end
				end
				world:advance(0.1)
				clock += 0.1
				for i, client in clients do
					for _, change in client:findAll({ Name = "ScoreChange" }) do
						local name = change.Parent.Name
						if not floated[i .. name] then
							floated[i .. name] = true
							world:advance(0.15)
							client:shot("online-score-" .. i .. "-" .. name)
						end
					end
				end
				if not shot and clock > 12 then
					shot = true
					clients[1]:shot("online-" .. id .. "-phone")
					clients[2]:shot("online-" .. id .. "-wide")
				end
			end
			Rules.new = new
			t.ok(ends[1] and ends[2], id .. " never ended")
			t.eq(ends[1].result.winner, ends[2].result.winner, id)
			t.ok(
				ends[1].result.reason ~= "error" and ends[1].result.reason ~= "timeout",
				id .. " ended by " .. ends[1].result.reason
			)
			-- A view still playing the last shots back gets to the result a little late.
			world:advance(10)
			for i, client in clients do
				local them = if i == 1 then "Sam" else "Robin"
				local title = ({ win = "You won!", loss = them .. " won", draw = "Draw" })[ends[i].outcome]
				t.ok(client:findText(title), id .. ": no result on screen\n" .. client:tree())
				client:shot("online-" .. id .. "-end-" .. i)
			end
			if id == "WordHunt" then
				t.ok(
					clients[1]:findText("Best you both missed"),
					"the word lists show\n" .. clients[1]:tree()
				)
			end
			sizes[index] = #clients[1].player.PlayerGui:GetDescendants()
		end

		t.ok(sizes[#IDS] < 3000, "the screen keeps growing: " .. table.concat(sizes, " "))
		print("instances on screen after each match: " .. table.concat(sizes, " "))

		for _, seen in { "1You", "1Opponent", "2You", "2Opponent" } do
			t.ok(floated[seen], "a changing score is shown: " .. seen)
		end

		-- Many matches later, both agree on the score between them.
		local mine = call(1, "Profile", { userId = 2 }).versus.total
		local theirs = call(2, "Profile", { userId = 1 }).versus.total
		t.eq(mine.w + mine.l + mine.d, #IDS)
		t.eq({ mine.w, mine.l, mine.d }, { theirs.l, theirs.w, theirs.d })
	end

	for number, ids in GROUPS do
		t.test("online group " .. number, function()
			play(ids)
		end)
	end
end
