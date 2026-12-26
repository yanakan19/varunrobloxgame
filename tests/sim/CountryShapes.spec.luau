-- Country Shapes' view, driven by its real Rules: real taps and keys, with the
-- sheets and without them, both themes, small phone to desktop.
local LATENCY = 0.1

return function(t)
	-- Plays the engine's part for one view.
	local function mount(game: string, viewport, size, seed: number, options: any?, pictures: boolean?)
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Alice", viewport = viewport })
		world:advance(0.5)
		local scripts = "Players.Alice.PlayerScripts.Client."
		local Kit = client:require(scripts .. "Ui.Kit")
		if pictures then
			local Images = client:require(scripts .. "Ui.Images")
			for n = 1, 8 do
				Images.sheets["shapes-" .. n] = `rbxasset://harness/shapes-{n}.png`
			end
		end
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
		for _, pictures in { false, true } do
			local kind = if pictures then "pictures" else "bars"
			t.test(`a match on {case.name} with {kind}`, function()
				local m = mount("CountryShapes", case.viewport, case.area, 7, nil, pictures)
				for i = 1, 4 do
					local size = m.find("Choice" .. i).AbsoluteSize
					t.ok(size.Y >= 44 and size.X >= 130, "small answer button")
				end
				local shape = m.find("Shape")
				t.ok(shape.AbsoluteSize.Y > 80, "outline too small")
				local frames = #shape:GetChildren()
				t.ok(if pictures then frames == 1 else frames > 1 and frames <= 60, "drawn with " .. frames)
				if pictures then
					local at = m.state.rounds[1].id
					local cell =
						m.client:require("ReplicatedStorage.Shared.Games.CountryShapes.Countries").byId[at].cell
					local picture = shape:GetChildren()[1]
					t.eq(picture.Image, `rbxasset://harness/shapes-{(cell - 1) // 16 + 1}.png`)
					t.eq(picture.ImageRectOffset, Vector2.new((cell - 1) % 4, (cell - 1) % 16 // 4) * 256)
					t.eq(picture.ImageRectSize, Vector2.new(256, 256))
				end
				m.client:shot(`shapes_{case.name}_{kind}_ask`)
				local answer = m.state.rounds[1].answer
				m.tap("Choice" .. answer)
				m.run(0.3)
				m.play(2, { round = 1, choice = answer % 4 + 1 })
				m.run(0.35)
				t.eq(m.state.phase, "reveal")
				local name =
					m.client:require("ReplicatedStorage.Shared.Games.CountryShapes.Countries").byId[m.state.rounds[1].id].name
				t.ok(m.client:findText("Correct · " .. name), "the right name is not said")
				m.client:shot(`shapes_{case.name}_{kind}_reveal`)
				m.run(1.5)
				t.eq(m.state.round, 2)
				m.theme("light")
				m.client:shot(`shapes_{case.name}_{kind}_light`)
				m.run(10)
				t.ok(m.state.round >= 2)
				t.eq(m.refused, 0)
			end)
		end
	end

	t.test("practice runs to the end with the keys", function()
		local m = mount("CountryShapes", Vector2.new(390, 844), Vector2.new(358, 430), 3, { solo = true })
		t.eq(m.find("OpponentMarker"), nil)
		local keys = { "One", "Two", "Three", "Four" }
		for _ = 1, 10 do
			m.client:key(Enum.KeyCode[keys[m.state.rounds[m.state.round].answer]])
			m.run(2.2)
		end
		t.ok(m.state.done, "did not finish")
		t.eq(m.refused, 0)
		m.client:shot("shapes_solo_end")
	end)
end
