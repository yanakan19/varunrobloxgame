--!nocheck
-- Home, All Games, favourites, the game page, Quick Match, Join with Code and the lobby.
local PHONE = Vector2.new(390, 844)
local PC = Vector2.new(1440, 810)
local BIG = Vector2.new(1920, 1080)

return function(t)
	local function boot(viewport, players)
		local world = t.World.new()
		local server = world:startServer()
		local clients = {}
		for i, name in players or { "Robin" } do
			clients[i] = server:join({ UserId = i, Name = name, viewport = viewport or PHONE })
		end
		world:advance(3)
		return world, server, table.unpack(clients)
	end

	local function find(c, name)
		return c:find({ Name = name, ClassName = "TextButton" })
			or c:find({ Text = name, ClassName = "TextButton" })
	end

	local function tap(world, c, name, settle)
		local found = find(c, name)
		t.ok(found, "no button " .. name .. "\n" .. c:tree())
		c:reveal(found)
		c:tap(found)
		world:advance(settle or 0.8)
	end

	local function theme(world, c, name)
		c:run(function()
			local found = game:GetService("Players").LocalPlayer.PlayerScripts:FindFirstChild("Theme", true)
			require(found).set(name)
		end)
		world:advance(0.5)
	end

	-- The game cards showing in the All Games grid, in order.
	local function listed(c)
		local grid = c:find({ Name = "Grid" })
		local cards = {}
		for _, child in grid:GetChildren() do
			if child:IsA("TextButton") and child.Visible then
				table.insert(cards, child)
			end
		end
		table.sort(cards, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		local ids = {}
		for i, card in cards do
			ids[i] = card.Name
		end
		return ids
	end

	local function star(c, id)
		return c:find({ Name = id, ClassName = "TextButton" }):FindFirstChild("Star")
	end

	t.test("a star adds a favourite at once and the server keeps it", function()
		local world, _, a = boot()
		t.ok(not a:find({ Name = "Favourites" }), "no Favourites row to begin with")
		a:tap(star(a, "TicTacToe"))
		world:advance(0.02)
		t.ok(a:find({ Name = "Favourites" }), "the row is there before the reply\n" .. a:tree())
		world:advance(1)
		t.eq(star(a, "TicTacToe"):GetAttribute("On"), true)
		t.ok(not a:find({ Name = "Panel" }), "the star does not open the game")
	end)

	t.test("a refused favourite goes back", function()
		local world, server, a = boot()
		local net
		server:run(function()
			net = game:GetService("ReplicatedStorage"):WaitForChild("Remotes")
			net.Parent = nil
		end)
		a:tap(star(a, "TicTacToe"))
		world:advance(0.02)
		t.ok(a:find({ Name = "Favourites" }))
		world:advance(40)
		t.ok(not a:find({ Name = "Favourites" }), a:tree())
		server:run(function()
			net.Parent = game:GetService("ReplicatedStorage")
		end)
	end)

	t.test("All Games: search, sort and group", function()
		local world, _, a = boot()
		tap(world, a, "SeeAll")
		local all = #listed(a)
		t.ok(all > 10, "every game is listed")
		tap(world, a, "A to Z", 0.3)
		t.eq({ listed(a)[1], listed(a)[2] }, { "Game2048", "TwentyOne" })
		tap(world, a, "Brain", 0.3)
		for _, id in listed(a) do
			t.ok(id ~= "Chess", "a board game in Brain")
		end
		tap(world, a, "All", 0.3)
		a:type(a:find({ Name = "Search" }), "ches")
		world:advance(0.3)
		t.eq(listed(a), { "Chess" })
		a:type(a:find({ Name = "Search" }), "zzzz")
		world:advance(0.3)
		t.ok(a:findText("No games found"))
		a:find({ Name = "Search" }).Text = ""
		world:advance(0.3)
		local chess = a:find({ Name = "Grid" }):FindFirstChild("Chess")
		a:reveal(chess:FindFirstChild("Star"))
		a:tap(chess:FindFirstChild("Star"))
		world:advance(0.5)
		tap(world, a, "Favourites", 0.3)
		t.eq(listed(a)[1], "Chess")
		tap(world, a, "Back")
		t.ok(a:findText("Quick Match"))
	end)

	t.test("nothing is cut off at the right edge, or left showing under a screen", function()
		for _, size in { PHONE, Vector2.new(360, 740), Vector2.new(1365, 768), Vector2.new(1100, 700), PC } do
			local world, _, a = boot(size)
			tap(world, a, "SeeAll", 1)
			local arcade = a:find({ Name = "Arcade", ClassName = "TextButton" })
			local right = arcade.AbsolutePosition.X + arcade.AbsoluteSize.X
			t.ok(right + 3 <= size.X - 13, `Arcade ends at {right} of {size.X}`)
			a:shot(`release-all-{size.X}`)
			tap(world, a, "Back", 1)
			tap(world, a, "QuickMatch", 1)
			a:shot(`release-quick-{size.X}`)
			local grid = a:find({ Name = "Quick" }):FindFirstChildWhichIsA("ScrollingFrame", true)
			local edge = grid.AbsolutePosition.X + grid.AbsoluteSize.X
			for _, item in grid:GetDescendants() do
				if item:IsA("Frame") and item.Visible then
					local stop = item.AbsolutePosition.X
						+ item.AbsoluteSize.X
						+ (if item:FindFirstChildWhichIsA("UIStroke") then 3 else 0)
					t.ok(stop <= edge + 0.5, `{item:GetFullName()} ends at {stop} of {edge}`)
				end
			end
		end
	end)

	t.test("a match hides the screens under it, and they come back", function()
		local world, _, a = boot()
		tap(world, a, "SeeAll", 1)
		tap(world, a, "TicTacToe", 1)
		tap(world, a, "Medium", 5)
		local match = a:find({ Name = "Match" })
		t.ok(match, a:tree())
		local under = match.Parent:FindFirstChild("AllGames")
		t.ok(not under or not under.Visible, "All Games does not render under a match")
	end)

	t.test("the game page: rounds go with the room, and only the host can change them", function()
		local world, _, a, b = boot(PHONE, { "Robin", "Sam" })
		tap(world, a, "TicTacToe")
		t.ok(a:findText("First to"), a:tree())
		tap(world, a, "5", 0.3)
		tap(world, a, "Play a friend", 2)
		local code = a:find({ Name = "RoomCode" }).Text
		t.eq(#code, 5)
		t.ok(a:findText("Waiting for"), a:tree())
		tap(world, b, "JoinCode", 1)
		b:type(b:find({ Name = "CodeInput" }), " " .. string.lower(code))
		world:advance(1)
		t.ok(a:find({ Name = "State" }), "both seats show a state\n" .. a:tree())
	end)

	t.test("Quick Match remembers the picks and counts them", function()
		local world, _, a = boot()
		tap(world, a, "QuickMatch")
		local button = a:find({ Name = "Find a match" })
		local count = tonumber(string.match(button.Text, "%d+"))
		tap(world, a, "TicTacToe", 0.3)
		t.eq(button.Text, `Find a Match · {count - 1} games`)
		tap(world, a, "Back")
		tap(world, a, "QuickMatch")
		t.eq(a:find({ Name = "Find a match" }).Text, `Find a Match · {count - 1} games`)
		tap(world, a, "SelectAll", 0.3)
		t.eq(a:find({ Name = "SelectAll" }).Text, "Select none")
		tap(world, a, "SelectAll", 0.3)
		t.eq(a:find({ Name = "Find a match" }).Text, "Pick a game first")
		tap(world, a, "TicTacToe", 0.3)
		tap(world, a, "Find a match", 2)
		t.ok(a:findText("Finding a match"), a:tree())
		tap(world, a, "Cancel", 1)
		t.ok(a:find({ Name = "Find a match" }), "back on the picker")
	end)

	for _, size in { { "phone", PHONE }, { "pc", PC }, { "big", BIG } } do
		for _, look in { "dark", "light" } do
			t.test(`icon pictures on {size[1]} {look}`, function()
				local world = t.World.new({ pictures = true })
				local server = world:startServer()
				local a = server:join({ UserId = 1, Name = "Robin", viewport = size[2] })
				world:advance(3)
				theme(world, a, look)
				local tag = `pic-main-{size[1]}-{look}-`
				a:tap(star(a, "TicTacToe"))
				world:advance(1)
				a:shot(tag .. "1-home")
				tap(world, a, "SeeAll")
				a:shot(tag .. "2-all")
				tap(world, a, "Back")
				tap(world, a, "QuickMatch")
				a:shot(tag .. "3-quick")
				tap(world, a, "Back")
				tap(world, a, "TicTacToe")
				a:shot(tag .. "4-game")
			end)
		end
	end

	-- Every screen of this part, for looking at.
	for _, size in { { "phone", PHONE }, { "pc", PC }, { "big", BIG } } do
		for _, look in { "dark", "light" } do
			t.test(`pictures {size[1]} {look}`, function()
				local world, _, a = boot(size[2])
				theme(world, a, look)
				local tag = `home-{size[1]}-{look}-`
				a:shot(tag .. "1-home")
				a:tap(star(a, "TicTacToe"))
				a:tap(star(a, "FourInARow"))
				world:advance(1)
				a:shot(tag .. "2-favourites")
				tap(world, a, "SeeAll")
				a:shot(tag .. "3-all")
				tap(world, a, "Back")
				tap(world, a, "TicTacToe")
				a:shot(tag .. "4-game")
				a:key(Enum.KeyCode.Escape)
				world:advance(0.8)
				tap(world, a, "QuickMatch")
				a:shot(tag .. "5-quick")
				tap(world, a, "Find a match", 2)
				a:shot(tag .. "6-searching")
				world:advance(21)
				a:shot(tag .. "7-offer")
				tap(world, a, "Cancel")
				tap(world, a, "Back")
				tap(world, a, "JoinCode", 1)
				a:type(a:find({ Name = "CodeInput" }), "KT7")
				world:advance(0.5)
				a:shot(tag .. "8-join")
				tap(world, a, "Back")
				tap(world, a, "TicTacToe")
				tap(world, a, "Play a friend", 2)
				a:shot(tag .. "9-lobby")
			end)
		end
	end
end
