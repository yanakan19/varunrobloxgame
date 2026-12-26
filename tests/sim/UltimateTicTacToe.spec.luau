--!nocheck
-- Ultimate Tic-Tac-Toe inside the real app against the CPU, played with real taps.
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
	local SCREENS = {
		{ "phone", Vector2.new(390, 844) },
		{ "small", Vector2.new(320, 568) },
		{ "pc", Vector2.new(1440, 810) },
	}

	for _, screen in SCREENS do
		t.test(`pressing shows where they are sent, and How to Play draws it ({screen[1]})`, function()
			local world = t.World.new()
			local server = world:startServer()
			local c = server:join({ UserId = 1, Name = "Robin", viewport = screen[2] })
			world:advance(3)
			local client = c.ctx.playerScripts.Client
			local Theme = c:require(client.Ui.Theme)
			local HowTo = c:require(client.Screens.HowTo)
			local Session = c:require(client.Core.Session)
			local Match = c:require(client.Screens.Match)
			local app =
				{ overlay = c.gui, versus = {}, warmupKind = function() end, roomCode = function() end }
			c:run(function()
				Theme.set(if screen[1] == "pc" then "light" else "dark")
				Match.open(app, Session.cpu("UltimateTicTacToe", "easy"), nil)
			end)
			world:advance(4.5) -- the first time, How to Play is up by itself
			c:shot(`ultimate_{screen[1]}_howto`)
			c:tap(c:find({ Name = "GotIt" }))
			world:advance(5) -- the countdown
			for _ = 1, 40 do
				if c:findText("Your turn") then
					break
				end
				world:advance(0.25)
			end
			world:advance(0.5)
			local function panel(i)
				return c:find({ Name = "Small" .. i })
			end
			local board = 1
			while not panel(board):GetAttribute("Lit") do
				board += 1
			end
			-- the top right square of a board that is in play
			local square
			for _, s in { 3, 1, 7, 9 } do
				local cell = c:find({ Name = "Cell" .. ((board - 1) * 9 + s) })
				if not cell:FindFirstChild("Cross") and not cell:FindFirstChild("Ring") then
					square = s
					break
				end
			end
			local cell = c:find({ Name = "Cell" .. ((board - 1) * 9 + square) })
			local at = cell.AbsolutePosition + cell.AbsoluteSize / 2
			local lit = {}
			world.sched:delay(c.ctx, 0.3, function()
				for i = 1, 9 do
					if c:find({ Name = "Sends" .. i }) then
						table.insert(lit, i)
					end
				end
				c:shot(`ultimate_{screen[1]}_sends`)
			end)
			c:drag({ at, at }, 0.6)
			t.eq(lit, { square })
			for i = 1, 9 do
				t.eq(c:find({ Name = "Sends" .. i }), nil, "the light stayed")
			end
			t.ok(cell:FindFirstChild("Cross") or cell:FindFirstChild("Ring"), "nothing was placed")
		end)

		for _, theme in { "light", "dark" } do
			t.test(`ultimate {screen[1]} {theme}`, function()
				local world = t.World.new()
				local server = world:startServer()
				local c = server:join({ UserId = 1, Name = "Robin", viewport = screen[2] })
				world:advance(3)
				seenHowTo(c)
				local client = c.ctx.playerScripts.Client
				local Theme = c:require(client.Ui.Theme)
				local Session = c:require(client.Core.Session)
				local Match = c:require(client.Screens.Match)
				local app = {
					overlay = c.gui,
					versus = {},
					warmupKind = function() end,
					roomCode = function() end,
				}
				c:run(function()
					Theme.set(theme)
					Match.open(app, Session.cpu("UltimateTicTacToe", "easy"), nil)
				end)
				world:advance(4.5)
				local name = `ultimate_{screen[1]}_{theme}`
				c:shot(name .. "_start")

				local function cell(n)
					return c:find({ Name = "Cell" .. n })
				end
				local function panel(i)
					return c:find({ Name = "Small" .. i })
				end
				local size = cell(1).AbsoluteSize
				if screen[1] == "small" then
					print("square at 320 wide:", size.X)
				end
				t.ok(size.X >= 28, "squares of " .. size.X)

				local function marks()
					local n = 0
					for i = 1, 81 do
						n += if cell(i):FindFirstChild("Cross") or cell(i):FindFirstChild("Ring")
							then 1
							else 0
					end
					return n
				end
				-- A tap a little outside a square still picks it.
				local function tap(n, off)
					local square = cell(n)
					local at = square.AbsolutePosition + square.AbsoluteSize / 2 + (off or Vector2.zero)
					c:drag({ at, at }, 0.05)
				end
				local function mine()
					for _ = 1, 40 do
						if c:findText("Your turn") or c:find({ Name = "Result" }) then
							break
						end
						world:advance(0.25)
					end
					world:advance(0.3)
					return c:findText("Your turn") ~= nil
				end

				local turns = 0
				while turns < 45 and mine() do
					local open = {}
					for i = 1, 81 do
						local p = panel((i - 1) // 9 + 1)
						if
							p:GetAttribute("Lit")
							and not cell(i):FindFirstChild("Cross")
							and not cell(i):FindFirstChild("Ring")
						then
							table.insert(open, i)
						end
					end
					if #open == 0 then
						break -- the game is over; the cue has not caught up
					end
					-- Win small boards from the top left when possible, so some are claimed.
					local pick = open[1 + (turns % 2) * (#open > 1 and 1 or 0)]
					local before = marks()
					tap(pick, if turns == 0 then size * -0.45 else nil)
					world:advance(0.1)
					t.ok(marks() > before, "the tap placed nothing")
					turns += 1
					world:advance(0.6) -- the cue changes hands
					if turns == 3 then
						c:shot(name .. "_early")
					end
					if turns == 14 then
						world:advance(2)
						c:shot(name .. "_mid")
					end
				end
				t.ok(turns > 5, "only " .. turns .. " turns")
				world:advance(4)
				c:shot(name .. "_end")
				t.ok(c:find({ Name = "Result" }) or c:findText("See result"), "no result")
			end)
		end
	end
end
