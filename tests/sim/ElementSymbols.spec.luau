-- Element Symbols' view, driven by its real Rules: real taps and keys, both themes,
-- small phone to desktop.
local LATENCY = 0.1

return function(t)
	-- Plays the engine's part for one view.
	local function mount(game: string, viewport, size, seed: number, options: any?)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Alice", viewport = viewport })
		world:advance(0.5)
		local scripts = "Players.Alice.PlayerScripts.Client."
		local Kit = client:require(scripts .. "Ui.Kit")
		local Theme = client:require(scripts .. "Ui.Theme")
		local Rules = client:require(`ReplicatedStorage.Shared.Games.{game}.Rules`)
		local View = client:require(scripts .. "Games." .. game .. "View")

		local m = { world = world, client = client, Rules = Rules, Theme = Theme, sent = {}, refused = 0 }
		m.state = Rules.new(seed, 1, options)
		local start = world:now()
		local function now()
			return world:now() - start
		end
		m.now = now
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
		local inbox = {} -- { due, action }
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

		function m.push(events)
			client:run(function()
				m.view.update(copy(Rules.view(m.state, 1)), events)
			end)
		end
		function m.play(seat: number, action)
			t.ok(Rules.validate(m.state, seat, action, now()), "rules refused a scripted move")
			m.push(Rules.apply(m.state, seat, action, now()))
		end
		function m.run(seconds: number)
			local target = world:now() + seconds
			local nextTick = 0
			while world:now() < target - 1e-6 do
				world:advance(0.05)
				while inbox[1] and inbox[1].due <= now() do
					local action = table.remove(inbox, 1).action
					if Rules.validate(m.state, 1, action, now()) then
						m.push(Rules.apply(m.state, 1, action, now()))
					else
						m.refused += 1
						m.push({ { kind = "resync" } })
					end
				end
				if Rules.tick and now() >= nextTick then
					nextTick = now() + 0.2
					local events = Rules.tick(m.state, now())
					if #events > 0 then
						m.push(events)
					end
				end
			end
		end
		function m.theme(name: string)
			client:run(Theme.set, name)
			m.run(0.3)
		end
		function m.find(name: string)
			return client:find({ Name = name })
		end
		function m.tap(name: string)
			client:tap(m.find(name))
		end
		m.run(0.6)
		m.theme("dark") -- after the app has applied its own saved setting
		return m
	end

	local CASES = {
		{ name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) },
		{ name = "small", viewport = Vector2.new(320, 568), area = Vector2.new(296, 300) },
		{ name = "desktop", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) },
	}
	for _, case in CASES do
		t.test(`a match on {case.name}`, function()
			local m = mount("ElementSymbols", case.viewport, case.area, 7)
			for i = 1, 4 do
				local size = m.find("Choice" .. i).AbsoluteSize
				t.ok(size.Y >= 44 and size.X >= 130, "small answer button")
			end
			t.ok(m.client:findText(m.state.rounds[1].id), "the symbol is not shown")
			m.client:shot(`elements_{case.name}_ask`)
			local answer = m.state.rounds[1].answer
			m.tap("Choice" .. answer)
			m.run(0.3)
			m.play(2, { round = 1, choice = answer % 4 + 1 })
			m.run(0.35)
			t.eq(m.state.phase, "reveal")
			t.ok(m.client:findText("Correct"))
			m.client:shot(`elements_{case.name}_reveal`)
			m.run(1.5)
			t.eq(m.state.round, 2)
			local second = m.Rules.view(m.state, 1)
			t.ok(m.client:findText(second.question))
			m.theme("light")
			m.client:shot(`elements_{case.name}_light`)
			m.run(10)
			t.eq(m.refused, 0)
		end)
	end

	t.test("the longest names fit on a small phone, both ways round", function()
		local m = mount("ElementSymbols", Vector2.new(320, 568), Vector2.new(296, 300), 7)
		local round = m.state.rounds[1]
		round.id = "Rf"
		round.choices = { "Rf", "Pr", "Pa", "Ds" }
		round.answer = 1
		m.push({ { kind = "resync" } })
		m.run(0.4)
		t.ok(m.client:findText("Protactinium"))
		m.client:shot("elements_small_long")
		round.reversed = true
		m.push({ { kind = "resync" } })
		m.run(0.4)
		t.ok(m.client:findText("Rutherfordium"))
		t.ok(m.client:findText("Symbol for"))
		m.client:shot("elements_small_reversed")
	end)

	t.test("practice runs to the end with the keys", function()
		local m = mount("ElementSymbols", Vector2.new(390, 844), Vector2.new(358, 430), 3, { solo = true })
		t.eq(m.find("OpponentMarker"), nil)
		local keys = { "One", "Two", "Three", "Four" }
		for _ = 1, 10 do
			m.client:key(Enum.KeyCode[keys[m.state.rounds[m.state.round].answer]])
			m.run(2.2)
		end
		t.ok(m.state.done, "did not finish")
		t.eq(m.refused, 0)
		m.client:shot("elements_solo_end")
	end)
end
