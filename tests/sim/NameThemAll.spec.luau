-- Name Them All's view, driven by its real Rules: real taps and keys, both themes,
-- small phone to desktop.
local LATENCY = 0.1

return function(t)
	-- Plays the engine's part for one view.
	local function mount(viewport, size, seed: number, options: any?)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Alice", viewport = viewport })
		world:advance(0.5)
		local scripts = "Players.Alice.PlayerScripts.Client."
		local Kit = client:require(scripts .. "Ui.Kit")
		local Theme = client:require(scripts .. "Ui.Theme")
		local Rules = client:require("ReplicatedStorage.Shared.Games.NameThemAll.Rules")
		local View = client:require(scripts .. "Games.NameThemAllView")

		local m = { world = world, client = client, Rules = Rules, sent = {} }
		m.state = Rules.new(seed, 1, options)
		local start = world:now()
		local function now()
			return world:now() - start
		end
		local function copy(value)
			if type(value) ~= "table" then
				return value
			end
			local out = {}
			for k, v in value do
				out[k] = copy(v)
			end
			return out
		end
		function m.push(events)
			local mine = {}
			for _, event in events do
				if event.only == nil or event.only == 1 then
					table.insert(mine, event)
				end
			end
			client:run(function()
				m.view.update(copy(Rules.view(m.state, 1)), mine)
			end)
		end
		local inbox = {}
		client:run(function()
			client.player.PlayerGui:ClearAllChildren()
			local screen = Kit.new("ScreenGui", { Name = "Test", Parent = client.player.PlayerGui })
			Kit.new("Frame", {
				Position = UDim2.fromOffset(0, -100),
				Size = UDim2.new(1, 0, 1, 200),
				Theme = { BackgroundColor3 = "bg" },
				Parent = screen,
			})
			m.parent = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(size.X, size.Y),
				BackgroundTransparency = 1,
				Parent = screen,
			})
			m.view = View.mount({
				parent = m.parent,
				seat = 1,
				state = copy(Rules.view(m.state, 1)),
				act = function(action)
					table.insert(m.sent, action)
					table.insert(inbox, { due = now() + LATENCY, action = action })
				end,
				now = now,
			})
			m.view.setTurn(true)
		end)
		function m.play(seat: number, word: string)
			t.ok(Rules.validate(m.state, seat, { word = word }, 1), "refused " .. word)
			m.push(Rules.apply(m.state, seat, { word = word }, 1))
		end
		function m.run(seconds: number)
			local target = world:now() + seconds
			while world:now() < target - 1e-6 do
				world:advance(0.05)
				while inbox[1] and inbox[1].due <= now() do
					local action = table.remove(inbox, 1).action
					t.ok(Rules.validate(m.state, 1, action, 1), "view sent an illegal move")
					m.push(Rules.apply(m.state, 1, action, 1))
				end
			end
		end
		function m.theme(name: string)
			client:run(Theme.set, name)
			m.run(0.3)
		end
		function m.find(name: string)
			return client:find(function(x)
				return x.Name == name and x:IsDescendantOf(m.parent)
			end)
		end
		function m.key(name: string)
			client:key(Enum.KeyCode[name])
		end
		function m.type(word: string)
			for letter in string.gmatch(word, "%a") do
				m.key(string.upper(letter))
			end
			m.key("Return")
			m.run(0.25)
		end
		function m.finish()
			Rules.finish(m.state, 60)
			m.push({})
			m.run(0.6)
		end
		m.run(0.6)
		m.theme("dark") -- after the app has applied its own saved setting
		return m
	end

	local function inside(m, instance)
		local low, high = m.parent.AbsolutePosition, m.parent.AbsolutePosition + m.parent.AbsoluteSize
		local at, size = instance.AbsolutePosition, instance.AbsoluteSize
		t.ok(
			at.X >= low.X - 0.5
				and at.Y >= low.Y - 0.5
				and at.X + size.X <= high.X + 0.5
				and at.Y + size.Y <= high.Y + 0.5,
			`{instance.Name} sticks out: {at} {size}`
		)
	end

	local CASES = {
		{ name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) },
		{ name = "small", viewport = Vector2.new(320, 568), area = Vector2.new(296, 300) },
		{ name = "desktop", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) },
	}
	for _, case in CASES do
		t.test(`a match on {case.name}`, function()
			-- seed 1: countries in Africa, the longest names
			local m = mount(case.viewport, case.area, 1)
			t.ok(m.client:findText("Countries in Africa"))
			for _, name in { "KeyQ", "KeyM", "KeyEnter", "KeyDelete", "Box" } do
				inside(m, m.find(name))
				t.ok(m.find(name).AbsoluteSize.Y >= (if case.name == "small" then 34 else 44), name)
			end
			m.client:shot(`names_{case.name}_start`)

			-- the on-screen keys
			for _, key in { "KeyM", "KeyA", "KeyL", "KeyI", "KeyI", "KeyDelete" } do
				m.client:tap(m.find(key))
			end
			t.eq(m.find("Entry").Text, "MALI")
			m.client:tap(m.find("KeyEnter"))
			m.run(0.3)
			t.eq(m.sent, { { word = "mali" } })
			t.ok(m.client:findText("Yes: Mali"))
			t.eq(m.find("Tally").Text, "1 answer")
			m.type("mali")
			t.ok(m.client:findText("Already named: Mali"))
			m.type("narnia")
			t.ok(m.client:findText("Not on the list: NARNIA"))
			m.client:shot(`names_{case.name}_unknown`)
			for _, word in
				{
					"central african republic",
					"democratic republic of the congo",
					"sao tome and principe",
					"egypt",
					"kenya",
					"equatorial guinea",
					"chad",
					"togo",
				}
			do
				m.type(word)
			end
			for _, word in { "ghana", "egypt", "burkina faso" } do
				m.play(2, word)
			end
			m.run(1.8)
			t.eq(m.find("Rival").Text, "Them: 3")
			t.eq(m.client:findText("Burkina"), nil, "their answers show too early")
			m.client:shot(`names_{case.name}_mid_dark`)
			m.theme("light")
			m.client:shot(`names_{case.name}_mid_light`)
			m.push({ { kind = "resync" } })
			m.run(0.3)
			t.eq(m.find("Tally").Text, "9 answers")

			m.finish()
			t.ok(m.client:findText("Some you missed"))
			t.ok(m.client:findText("Burkina Faso"))
			t.eq(m.find("KeyEnter"), nil)
			inside(m, m.find("Lists"))
			inside(m, m.find("Missed"))
			m.client:shot(`names_{case.name}_end_light`)
			m.theme("dark")
			m.client:shot(`names_{case.name}_end_dark`)
			m.client:run(function()
				m.view.destroy()
			end)
			t.eq(m.find("NameThemAll"), nil)
			m.key("A")
		end)
	end

	t.test("practice has no opponent", function()
		local m = mount(Vector2.new(390, 844), Vector2.new(358, 430), 0, { solo = true })
		t.eq(m.find("Rival"), nil)
		m.type("texas")
		m.type("new york")
		m.finish()
		t.ok(m.client:findText("Some you missed"))
		t.eq(m.client:find({ Text = "Them" }), nil)
		m.client:shot("names_solo_end")
	end)

	t.test("a practice with nothing named", function()
		local m = mount(Vector2.new(320, 568), Vector2.new(296, 300), 6, { solo = true })
		m.finish()
		t.ok(m.client:findText("None this time"))
		m.client:shot("names_small_none")
	end)
end
