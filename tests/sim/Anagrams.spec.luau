-- Mounts the Anagrams view on its own and drives it with real Rules, taps and keys.

local PHONE = { viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) }
local SMALL = { viewport = Vector2.new(360, 640), area = Vector2.new(328, 400) }
local PC = { viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) }

return function(t)
	local function stage(game, seed, screen, seat, prepare, options)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 7, Name = "Tester", viewport = screen.viewport })
		world:advance(1)

		local globals = client.ctx.globals
		local shared = globals.game:GetService("ReplicatedStorage").Shared
		local scripts = client.ctx.playerScripts.Client
		local Rules = client:require(shared.Games[game].Rules)
		local View = client:require(scripts.Games[game .. "View"])
		local Theme = client:require(scripts.Ui.Theme)

		local s = { world = world, client = client, Rules = Rules, Theme = Theme, sent = {} }
		s.state = Rules.new(seed, 1, options)
		if prepare then
			prepare(s.state)
		end
		local queue, busy = {}, false

		-- Updates arrive one at a time, as the match screen sends them.
		local function pump()
			if busy then
				return
			end
			busy = true
			while queue[1] do
				local item = table.remove(queue, 1)
				s.view.update(item.state, item.events)
			end
			busy = false
		end
		function s.push(events)
			local mine = {}
			for _, event in events do
				if event.only == nil or event.only == seat then
					table.insert(mine, event)
				end
			end
			table.insert(queue, { state = Rules.view(s.state, seat), events = mine })
			globals.task.delay(0.1, pump)
		end
		function s.act(who, action)
			t.ok(Rules.validate(s.state, who, action, 1), "view or test sent an illegal move")
			s.push(Rules.apply(s.state, who, action, 1))
		end

		client:run(function()
			local gui = globals.Instance.new("ScreenGui")
			gui.Name = "Stage"
			gui.DisplayOrder = 100
			local back = globals.Instance.new("TextButton")
			back.Text = ""
			back.AutoButtonColor = false
			back.Size = UDim2.fromScale(1, 1)
			Theme.bind(back, { BackgroundColor3 = "bg" })
			back.Parent = gui
			local area = globals.Instance.new("Frame")
			area.Name = "Area"
			area.BackgroundTransparency = 1
			area.AnchorPoint = Vector2.new(0.5, 0.5)
			area.Position = UDim2.fromScale(0.5, 0.5)
			area.Size = UDim2.fromOffset(screen.area.X, screen.area.Y)
			area.Parent = back
			gui.Parent = client.player.PlayerGui
			s.area = area
			s.view = View.mount({
				parent = area,
				seat = seat,
				state = Rules.view(s.state, seat),
				act = function(action)
					table.insert(s.sent, action)
					s.act(seat, action)
				end,
				now = function()
					return 1
				end,
			})
			s.view.setTurn(true)
		end)
		world:advance(0.2)

		function s.find(name)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(s.area)
			end)
		end
		function s.wait(seconds)
			world:advance(seconds)
		end
		function s.theme(name)
			client:run(function()
				Theme.set(name)
			end)
			world:advance(0.4)
		end
		s.theme("dark") -- whatever the app booted with
		return s
	end

	-- Everything you can press is inside the screen and at least `width` x 44.
	local function sized(button, width)
		t.ok(button.AbsoluteSize.X >= width and button.AbsoluteSize.Y >= 44, button.Name .. " too small")
	end

	local function inside(s, instance)
		local low, high = s.area.AbsolutePosition, s.area.AbsolutePosition + s.area.AbsoluteSize
		local at, size = instance.AbsolutePosition, instance.AbsoluteSize
		t.ok(
			at.X >= low.X - 0.5
				and at.Y >= low.Y - 0.5
				and at.X + size.X <= high.X + 0.5
				and at.Y + size.Y <= high.Y + 0.5,
			`{instance.Name} sticks out: {at} {size}`
		)
	end

	local Board

	local function use(s, letters)
		s.state.letters = letters
		s.state.words = Board.solve(letters)
	end

	local function setUp(screen, options, letters)
		local s = stage("Anagrams", 3, screen, 1, function(state)
			if letters then
				state.letters = letters
			end
		end, options)
		Board = s.client:require("ReplicatedStorage.Shared.Games.Anagrams.Board")
		if letters then
			use(s, letters)
		end
		return s
	end

	local function typeWord(s, word)
		for letter in string.gmatch(word, ".") do
			s.client:key(Enum.KeyCode[string.upper(letter)])
		end
		s.wait(0.25)
	end

	-- The answer row, read left to right.
	local function answer(s)
		local row = s.find("Answer1").AbsolutePosition.Y
		local up = {}
		for i = 1, 6 do
			local tile = s.find("Tile" .. i)
			if math.abs(tile.AbsolutePosition.Y - row) < 2 then
				table.insert(up, tile)
			end
		end
		table.sort(up, function(a, b)
			return a.AbsolutePosition.X < b.AbsolutePosition.X
		end)
		local text = ""
		for _, tile in up do
			text ..= tile.Text
		end
		return text
	end

	local function rack(s)
		local tiles = {}
		for i = 1, 6 do
			table.insert(tiles, s.find("Tile" .. i))
		end
		table.sort(tiles, function(a, b)
			return a.AbsolutePosition.X < b.AbsolutePosition.X
		end)
		local text = ""
		for _, tile in tiles do
			text ..= tile.Text
		end
		return text
	end

	t.test("every letter types from the keyboard", function()
		local s = setUp(PHONE, nil, "abcdef")
		for _, six in { "abcdef", "ghijkl", "mnopqr", "stuvwx", "yzaeio" } do
			use(s, six)
			-- remount so the tiles carry these letters
			s.client:run(function()
				s.view.destroy()
				local View = s.client:require(s.client.ctx.playerScripts.Client.Games.AnagramsView)
				s.view = View.mount({
					parent = s.area,
					seat = 1,
					state = s.Rules.view(s.state, 1),
					act = function() end,
					now = function()
						return 1
					end,
				})
				s.view.setTurn(true)
			end)
			s.wait(0.2)
			typeWord(s, six)
			t.eq(answer(s), string.upper(six))
		end
	end)

	for _, case in
		{
			{ name = "phone", screen = PHONE },
			{ name = "pc", screen = PC },
			{ name = "small", screen = SMALL },
		}
	do
		t.test("Anagrams " .. case.name .. ": tiles, keys, verdicts and the end lists", function()
			local s = setUp(case.screen, nil, "tsorek")
			for _, name in { "Tile1", "Tile6", "Shuffle", "Clear", "Enter" } do
				sized(s.find(name), 44)
				inside(s, s.find(name))
			end
			s.client:shot(`anagrams_{case.name}_start_dark`)

			-- tap up, tap back
			s.client:tap(s.find("Tile1"))
			s.client:tap(s.find("Tile2"))
			s.wait(0.3)
			t.eq(answer(s), "TS")
			s.client:tap(s.find("Tile1"))
			s.wait(0.3)
			t.eq(answer(s), "S")
			s.client:tap(s.find("Clear"))
			s.wait(0.3)
			t.eq(answer(s), "")

			typeWord(s, "so")
			s.client:tap(s.find("Enter"))
			s.wait(0.2)
			t.ok(s.client:findText("3 letters or more"))
			t.eq(answer(s), "SO")
			s.client:key(Enum.KeyCode.Backspace)
			s.wait(0.25)
			t.eq(answer(s), "S")
			s.client:key(Enum.KeyCode.Backspace)
			s.wait(0.25)

			local before = rack(s)
			s.client:key(Enum.KeyCode.Space)
			s.wait(0.3)
			t.ok(rack(s) ~= before, "shuffle changed nothing")
			s.client:tap(s.find("Shuffle"))
			s.wait(0.3)

			typeWord(s, "stroke")
			s.client:shot(`anagrams_{case.name}_typed`)
			s.client:key(Enum.KeyCode.Return)
			s.wait(0.12)
			s.client:shot(`anagrams_{case.name}_good`)
			s.wait(0.6)
			t.eq(s.sent, { { word = "stroke" } })
			t.eq(answer(s), "")
			t.eq(s.find("Tally").Text, "1 word · 2000")

			typeWord(s, "stroke")
			s.client:tap(s.find("Enter"))
			s.wait(0.1)
			t.ok(s.client:findText("Already found"))
			s.wait(0.6)
			typeWord(s, "kts")
			s.client:key(Enum.KeyCode.KeypadEnter)
			s.wait(0.1)
			t.ok(s.client:findText("Not a word"))
			s.client:shot(`anagrams_{case.name}_unknown`)
			t.eq(#s.sent, 1)
			-- typing straight over a verdict starts a fresh word
			typeWord(s, "rot")
			t.eq(answer(s), "ROT")
			s.client:key(Enum.KeyCode.Return)
			s.wait(0.6)

			for _, word in { "set", "toes", "rose", "store", "ore", "sort", "kite", "toe", "stoke" } do
				if s.Rules.validate(s.state, 1, { word = word }, 1) then
					typeWord(s, word)
					s.client:key(Enum.KeyCode.Return)
					s.wait(0.5)
				end
			end
			for _, word in { "set", "stroke", "rose" } do
				s.act(2, { word = word })
			end
			s.wait(1.5)
			t.eq(s.find("Rival").Text, "Them: 3 words")
			typeWord(s, "to")
			s.client:shot(`anagrams_{case.name}_mid_dark`)
			s.theme("light")
			s.client:shot(`anagrams_{case.name}_mid_light`)
			s.push({ { kind = "resync", only = 1 } })
			s.wait(0.5)
			t.eq(answer(s), "")
			t.ok(string.find(s.find("Tally").Text, #s.state.found[1] .. " words", 1, true))

			s.Rules.finish(s.state, 60)
			s.push({})
			s.wait(1)
			t.ok(s.client:findText("Best you both missed"))
			t.eq(s.find("Enter"), nil)
			inside(s, s.find("Lists"))
			s.client:shot(`anagrams_{case.name}_end_light`)
			s.theme("dark")
			s.client:shot(`anagrams_{case.name}_end_dark`)
			s.client:run(function()
				s.view.destroy()
			end)
			t.eq(s.find("Anagrams"), nil)
			s.client:key(Enum.KeyCode.A)
		end)
	end

	for _, case in { { name = "phone", screen = PHONE }, { name = "pc", screen = PC } } do
		t.test("Anagrams practice " .. case.name .. ": no opponent", function()
			local s = setUp(case.screen, { solo = true }, "tsorek")
			t.eq(s.find("Rival"), nil)
			t.eq(s.find("Points").Text, "0 points")
			s.client:shot(`solo_anagrams_{case.name}_start`)
			typeWord(s, "store")
			s.client:key(Enum.KeyCode.Return)
			s.wait(1.5)
			t.eq(s.find("Points").Text, "1200 points")
			s.client:shot(`solo_anagrams_{case.name}_mid`)
			s.Rules.finish(s.state, 60)
			s.push({})
			s.wait(1)
			t.ok(s.client:findText("Best you missed"))
			t.eq(s.client:find({ Text = "Them" }), nil)
			s.client:shot(`solo_anagrams_{case.name}_end`)
		end)
	end
end
