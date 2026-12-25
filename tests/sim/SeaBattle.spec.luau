--!nocheck
-- Sea Battle: a whole CPU match through the app, and the things only the screen does.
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
	local PHONE = Vector2.new(390, 844)
	local SMALL = Vector2.new(360, 640)
	local PC = Vector2.new(1280, 800)

	local function boot(viewport, theme, pictures)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Robin", viewport = viewport })
		if pictures then
			client:run(function()
				local Images = client:require(client.ctx.playerScripts.Client.Ui.Images)
				Images.sheets["play-sea"] = "rbxasset://harness/play-sea.png"
			end)
		end
		world:advance(3)
		seenHowTo(client)
		local s = { world = world, client = client }
		function s.theme(name)
			client:run(function()
				local Theme = client:require(client.ctx.playerScripts.Client.Ui.Theme)
				Theme.set(name)
			end)
			world:advance(0.4)
		end
		s.theme(theme)

		function s.find(name, class)
			return client:find({ Name = name, ClassName = class })
		end
		function s.tap(name, settle)
			local found = s.find(name, "TextButton") or client:find({ Text = name, ClassName = "TextButton" })
			t.ok(found, "no button " .. name .. "\n" .. client:tree())
			-- The home rows scroll sideways as well as down.
			local parent = found.Parent
			while parent do
				if parent:IsA("ScrollingFrame") then
					local past = found.AbsolutePosition
						+ found.AbsoluteSize
						- parent.AbsolutePosition
						- parent.AbsoluteSize
					if past.X > 0 then
						parent.CanvasPosition += Vector2.new(past.X + 8, 0)
					end
				end
				parent = parent.Parent
			end
			client:reveal(found)
			world:advance(0.1)
			client:tap(found)
			world:advance(settle or 0.6)
		end
		function s.open(level)
			local card = s.find("SeaBattle", "TextButton")
			if not card then
				for _, scroll in client:findAll({ ClassName = "ScrollingFrame" }) do
					scroll.CanvasPosition = Vector2.new(0, 2000)
				end
				world:advance(0.2)
				card = s.find("SeaBattle", "TextButton")
			end
			local scroll = card.Parent
			while scroll.ClassName ~= "ScrollingFrame" do
				scroll = scroll.Parent
			end
			local offset = card.AbsolutePosition.Y - scroll.AbsolutePosition.Y
			scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.CanvasPosition.Y + offset - 120))
			world:advance(0.2)
			s.tap("SeaBattle", 0.8)
			s.tap(level, 1)
		end
		-- The middle of square (column, row), counted from 0.
		function s.at(sea, column, row)
			local pitch = sea.AbsoluteSize.X / 8
			return sea.AbsolutePosition + Vector2.new((column + 0.5) * pitch, (row + 0.5) * pitch)
		end
		function s.press(sea, column, row)
			client:drag({ s.at(sea, column, row) }, 0.05)
			world:advance(0.05)
		end
		function s.inside(sea)
			local area = s.find("GameArea")
			local low, high = area.AbsolutePosition, area.AbsolutePosition + area.AbsoluteSize
			for _, x in area:GetDescendants() do
				if
					x:IsA("GuiObject")
					and x.Visible
					and x.Name ~= "Countdown"
					and (x == sea or x:IsA("TextButton"))
				then
					local at, size = x.AbsolutePosition, x.AbsoluteSize
					t.ok(
						at.X >= low.X - 1
							and at.Y >= low.Y - 1
							and at.X + size.X <= high.X + 1
							and at.Y + size.Y <= high.Y + 1,
						`{x.Name} sticks out: {at} {size}`
					)
				end
			end
		end
		function s.ships()
			local out = {}
			for i = 1, 5 do
				local ship = s.find("MySea"):FindFirstChild("Ship" .. i)
				out[i] = `{ship.Position} {ship.Size}`
			end
			return table.concat(out, "|")
		end
		return s
	end

	local function play(name, viewport, theme, level, pictures)
		local s = boot(viewport, theme, pictures)
		local world, a = s.world, s.client
		s.open(level or "Easy")
		world:advance(3)
		local mine = s.find("MySea")
		t.ok(mine, "no sea\n" .. a:tree())
		s.inside(mine)
		a:shot(`sea-{name}-1-place`)

		-- turning, dragging and shuffling each change the layout, and stay legal
		local before = s.ships()
		local hull = mine:FindFirstChild("Ship1")
		local pitch = mine.AbsoluteSize.X / 8
		local first = hull.AbsolutePosition + Vector2.new(pitch / 2, pitch / 2)
		a:drag({ first }, 0.05)
		world:advance(0.5)
		t.ok(s.ships() ~= before, "tap did not turn the ship")
		before = s.ships()
		s.tap("Shuffle")
		t.ok(s.ships() ~= before, "shuffle did nothing")
		before = s.ships()
		for i = 1, 5 do
			local ship = mine:FindFirstChild("Ship" .. i)
			local from = ship.AbsolutePosition + Vector2.new(pitch / 2 - 2, pitch / 2 - 2)
			for _, to in { Vector2.new(0, 7), Vector2.new(4, 7), Vector2.new(0, 0), Vector2.new(5, 2) } do
				if s.ships() == before then
					a:drag({ from, s.at(mine, to.X, to.Y) }, 0.3)
					world:advance(0.2)
				end
			end
		end
		t.ok(s.ships() ~= before, "no ship could be dragged")
		local placed = s.ships()
		s.tap("Ready", 0.3)
		world:advance(3)
		t.eq(s.ships(), placed, "my layout changed after Ready")

		local theirs = s.find("TheirSea")
		t.ok(theirs, "battle did not start\n" .. a:tree())
		s.inside(theirs)

		-- fire at squares in a scattered order until it is over
		local order = {}
		for k = 0, 63 do
			local cell = (k * 27) % 64
			table.insert(order, { cell % 8, cell // 8 })
		end
		local next_, shots, seen = 1, 0, {}
		local function marked(cell)
			for _, kind in { "Miss", "Hit", "Sunk", "Smoke" } do
				if theirs:FindFirstChild(kind .. cell) then
					return true
				end
			end
			return false
		end
		for _ = 1, 600 do
			if a:findText("You won!") or a:findText("CPU won") then
				break
			end
			-- (once it is over the server shows the rest)
			local over = a:findText("Fleet sunk") or a:findText("Your fleet is gone")
			for _, x in theirs:GetChildren() do
				if not over and x.Name:match("^Ship%d") then
					-- a sunk ship: every square under it has been marked as sunk
					local low = x.AbsolutePosition - theirs.AbsolutePosition
					local pitch = theirs.AbsoluteSize.X / 8
					local cell = math.round(low.Y / pitch) * 8 + math.round(low.X / pitch) + 1
					t.ok(theirs:FindFirstChild("Sunk" .. cell), "an unsunk enemy boat is shown: " .. x.Name)
				end
			end
			local cue = a:find({ Name = "Cue" })
			local ready = cue and cue.Text == "Your turn" and theirs.AbsoluteSize.X > mine.AbsoluteSize.X - 2
			if ready and next_ <= #order then
				local column, row = order[next_][1], order[next_][2]
				local cell = row * 8 + column + 1
				next_ += 1
				if not marked(cell) then
					s.press(theirs, column, row)
					if viewport ~= PHONE and viewport.X < 500 and not marked(cell) then
						t.ok(theirs:FindFirstChild("Target"), "no aim on a small square")
						s.press(theirs, column, row)
					end
					shots += 1
					-- follow up a hit, so that ships actually sink
					if shots == 1 then
						world:advance(0.12)
						a:shot(`sea-{name}-3-drop`)
						world:advance(0.2)
						a:shot(`sea-{name}-3-splash`)
					end
					world:advance(2) -- the animation, and the change of seas after a miss
					t.ok(marked(cell), "the shot left no mark at " .. cell .. "\n" .. a:tree())
					if theirs:FindFirstChild("Hit" .. cell) then
						for _, d in { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } } do
							local c, r = column + d[1], row + d[2]
							if c >= 0 and c < 8 and r >= 0 and r < 8 then
								table.insert(order, next_, { c, r })
							end
						end
					end
					if a:findText("You sank") and not seen.sunk then
						seen.sunk = true
						a:shot(`sea-{name}-4-sunk`)
					end
					if shots == 24 then
						a:shot(`sea-{name}-5-mid`)
					end
				end
			else
				world:advance(0.4)
				if
					not seen.theirs
					and cue
					and cue.Text ~= "Your turn"
					and mine.AbsoluteSize.X >= theirs.AbsoluteSize.X - 2
				then
					world:advance(0.6)
					seen.theirs = true
					a:shot(`sea-{name}-2-theirturn`)
				end
			end
		end
		world:advance(3)
		t.ok(a:findText("You won!") or a:findText("CPU won"), "no result\n" .. a:tree())
		a:shot(`sea-{name}-6-result`)
		a:key(Enum.KeyCode.Escape)
		world:advance(1.5)
		a:shot(`sea-{name}-7-end`)
	end

	t.test("phone, light", function()
		play("phone-light", PHONE, "light")
	end)
	t.test("phone, dark, against hard", function()
		play("phone-dark", PHONE, "dark", "Hard")
	end)
	t.test("small phone", function()
		play("small-dark", SMALL, "dark", "Medium")
	end)
	t.test("pc, light", function()
		play("pc-light", PC, "light")
	end)
	t.test("pc, dark", function()
		play("pc-dark", PC, "dark", "Medium")
	end)
	t.test("pictures: phone, dark", function()
		play("pic-phone-dark", PHONE, "dark", "Medium", true)
	end)
	t.test("pictures: phone, light", function()
		play("pic-phone-light", PHONE, "light", "Easy", true)
	end)
	t.test("pictures: narrowest phone", function()
		play("pic-320-dark", Vector2.new(320, 568), "dark", "Medium", true)
	end)
	t.test("narrowest phone", function()
		play("320-light", Vector2.new(320, 568), "light")
	end)
	t.test("pictures: pc, dark", function()
		play("pic-pc-dark", Vector2.new(1440, 810), "dark", "Medium", true)
	end)
	t.test("pictures: pc, light", function()
		play("pic-pc-light", Vector2.new(1440, 810), "light", "Easy", true)
	end)

	t.test("doing nothing: the dealt layout goes in, and the clock fires", function()
		local s = boot(PHONE, "light")
		s.open("Easy")
		s.world:advance(10)
		local placed = s.ships()
		s.world:advance(40)
		t.ok(s.find("TheirSea"), "the battle never started\n" .. s.client:tree())
		t.eq(s.ships(), placed, "the layout on screen was not the one sent")
		-- once it is our turn, the clock takes a shot for us
		s.world:advance(60)
		local marks = 0
		for _, x in s.find("TheirSea"):GetChildren() do
			if x.Name:match("^Miss") or x.Name:match("^Hit") or x.Name:match("^Sunk") then
				marks += 1
			end
		end
		t.ok(marks >= 1, "no shot was taken for us\n" .. s.client:tree())
	end)

	t.test("two people: the server runs both phases and keeps the ships apart", function()
		local world = t.World.new()
		local server = world:startServer()
		local a = server:join({ UserId = 1, Name = "Robin", viewport = PHONE })
		local b = server:join({ UserId = 2, Name = "Sam", viewport = PC })
		world:advance(3)
		seenHowTo(a)
		seenHowTo(b)
		server:run(function()
			local Matches = server:require("ServerScriptService.Server.Systems.Matches")
			local match = Matches.start("SeaBattle", {
				{ userId = 1, name = "Robin", level = 1 },
				{ userId = 2, name = "Sam", level = 1 },
			}, 1, function() end)
			Matches.begin(match)
		end)
		world:advance(8)
		local function sea(client, name)
			return client:find({ Name = name, ClassName = "TextButton" })
		end
		t.ok(sea(a, "MySea") and sea(b, "MySea"), "no placement screen\n" .. a:tree())
		a:tap(a:find({ Name = "Ready", ClassName = "TextButton" }))
		world:advance(1.5)
		t.ok(a:findText("Waiting for your opponent"))
		t.ok(b:findText("They are ready"), b:tree())
		-- Sam never presses Ready: the layout on Sam's screen goes in by itself
		world:advance(40)
		t.ok(sea(a, "TheirSea") and sea(b, "TheirSea"), "battle did not start\n" .. b:tree())
		for _, x in sea(a, "TheirSea"):GetDescendants() do
			t.ok(not x.Name:match("^Ship"), "their ship is on my screen")
		end
		local theirs = sea(a, "TheirSea")
		a:drag({ theirs.AbsolutePosition + theirs.AbsoluteSize / 16 }, 0.05)
		world:advance(2)
		local struck = 0
		for _, x in sea(b, "MySea"):GetChildren() do
			if x.Name == "Miss1" or x.Name == "Hit1" then
				struck += 1
			end
		end
		t.eq(struck, 1, "Sam did not see the shot")
		a:shot("sea-online-a")
		b:shot("sea-online-b")
	end)
end
