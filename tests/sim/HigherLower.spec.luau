-- Higher or Lower's view, driven by its real Rules: real taps and keys, both
-- themes, small phone to desktop.
local LATENCY = 0.1

return function(t)
	local function mount(viewport, size, seed: number, options: any?, theme: string?)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Alice", viewport = viewport })
		world:advance(0.5)
		local scripts = "Players.Alice.PlayerScripts.Client."
		local Kit = client:require(scripts .. "Ui.Kit")
		local Theme = client:require(scripts .. "Ui.Theme")
		local Rules = client:require("ReplicatedStorage.Shared.Games.HigherLower.Rules")
		local View = client:require(scripts .. "Games.HigherLowerView")

		local m = { world = world, client = client, sent = {}, refused = 0 }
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
			local parent = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(size.X, size.Y),
				BackgroundTransparency = 1,
				Parent = screen,
			})
			m.view = View.mount({
				parent = parent,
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
				if now() >= nextTick then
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
			m.run(0.4)
		end
		function m.find(name: string)
			return client:find({ Name = name })
		end
		function m.tap(name: string)
			client:tap(m.find(name))
		end
		m.run(0.6)
		m.theme(theme or "dark")
		return m
	end

	local CASES = {
		{ name = "phone", viewport = Vector2.new(390, 844), area = Vector2.new(358, 430) },
		{ name = "small", viewport = Vector2.new(320, 568), area = Vector2.new(296, 300) },
		{ name = "desktop", viewport = Vector2.new(1280, 800), area = Vector2.new(640, 640) },
	}
	local KEY = { "Up", "Down" }
	local BUTTON = { "Higher", "Lower" }

	for _, case in CASES do
		for _, theme in { "dark", "light" } do
			t.test(`a match on {case.name}, {theme}`, function()
				local m = mount(case.viewport, case.area, 7, nil, theme)
				for _, name in BUTTON do
					local size = m.find(name).AbsoluteSize
					t.ok(size.Y >= 44 and size.X >= 130, "small key")
				end
				t.ok(m.find("Hidden").AbsoluteSize.Y >= 70, "card too small")
				t.ok(m.client:findText("?"))
				m.client:shot(`higher_{case.name}_{theme}_ask`)
				local answer = m.state.rounds[1].answer
				m.tap(BUTTON[answer])
				m.tap(BUTTON[3 - answer]) -- locked: ignored
				t.eq(#m.sent, 1)
				m.run(0.3)
				m.play(2, { round = 1, choice = 3 - answer })
				m.run(0.5)
				t.eq(m.state.phase, "reveal")
				t.ok(m.client:findText("Correct · " .. BUTTON[answer]))
				m.client:shot(`higher_{case.name}_{theme}_reveal`)
				m.run(1.9)
				t.eq(m.state.round, 2)
				t.ok(m.client:findText(m.state.rounds[2].from.name))
				answer = m.state.rounds[2].answer
				m.play(2, { round = 2, choice = answer })
				m.run(0.4)
				t.ok(m.find("OpponentMarker").Visible)
				m.client:shot(`higher_{case.name}_{theme}_waiting`)
				m.tap(BUTTON[3 - answer])
				m.run(0.5)
				m.client:shot(`higher_{case.name}_{theme}_wrong`)
				m.run(2)
				m.run(10.6) -- nobody answers: the clock does it
				t.eq(m.state.phase, "reveal")
				m.push({ { kind = "resync" } })
				m.run(2)
				t.eq(m.refused, 0)
			end)
		end
	end

	t.test("practice runs to the end with the keys", function()
		local m = mount(Vector2.new(390, 844), Vector2.new(358, 430), 3, { solo = true })
		t.eq(m.find("OpponentMarker"), nil)
		t.eq(m.find("OpponentChoice"), nil)
		for _ = 1, 10 do
			m.client:key(Enum.KeyCode[KEY[m.state.rounds[m.state.round].answer]])
			m.run(2.7)
		end
		t.ok(m.state.done, "did not finish")
		t.eq(m.refused, 0)
		m.client:shot("higher_solo_end")
	end)
end
