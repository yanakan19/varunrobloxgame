-- Math Battle and Flags views, driven by their real Rules through a hand-made
-- ViewContext: real taps and keys, a little latency, resync, resize and themes.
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

	local PHONE, PHONE_AREA = Vector2.new(390, 844), Vector2.new(358, 430)
	local DESKTOP, DESKTOP_AREA = Vector2.new(1280, 800), Vector2.new(640, 640)

	local function typeAnswer(m, value: number, how: "tap" | "key")
		local names = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
		for digit in string.gmatch(tostring(value), "%d") do
			local n = tonumber(digit) :: number
			if how == "tap" then
				m.tap("Key" .. n)
			else
				m.client:key(Enum.KeyCode[names[n + 1]])
			end
		end
	end

	local function answerOf(m)
		return m.Rules.solve(m.state.questions[m.state.index[1]])
	end

	local function typed(m)
		return m.find("Typed").Text
	end

	local function questionText(m)
		local found
		for _, label in m.client:findAll({ Name = "Question" }) do
			found = label.Text
		end
		return found
	end

	for _, case in
		{
			{ name = "phone", viewport = PHONE, area = PHONE_AREA, how = "tap" },
			{ name = "desktop", viewport = DESKTOP, area = DESKTOP_AREA, how = "key" },
		}
	do
		t.test("math battle on " .. case.name, function()
			local m = mount("MathBattle", case.viewport, case.area, 3)
			for _, name in { "Key1", "Key9", "Delete", "Enter" } do
				local size = m.find(name).AbsoluteSize
				t.ok(size.Y >= 56 and size.X >= 56, `{name} is {size.X}x{size.Y}`)
			end
			t.eq(questionText(m), m.Rules.text(m.state.questions[1]))

			-- A right answer goes by itself and the next sum is up within 200 ms.
			local value = answerOf(m)
			typeAnswer(m, value, case.how)
			m.run(0.2)
			t.eq(m.state.score, { 1, 0 })
			t.eq(questionText(m), m.Rules.text(m.state.questions[2]))
			t.eq(typed(m), "?")

			for _ = 1, 3 do
				m.run(0.3)
				typeAnswer(m, answerOf(m), case.how)
			end
			m.run(0.3)
			t.eq(m.state.score, { 4, 0 })
			m.play(2, { index = 1, answer = m.Rules.solve(m.state.questions[1]) })
			m.run(0.5)
			m.client:shot(`math_{case.name}_dark`)

			-- A wrong one is sent with the tick or Enter, then locks for a moment.
			local wrong = if answerOf(m) == 1 then 2 else 1
			typeAnswer(m, wrong, case.how)
			if case.how == "tap" then
				m.tap("Enter")
			else
				m.client:key(Enum.KeyCode.Return)
			end
			m.run(0.15)
			t.ok(string.find(typed(m), "wrong"), "no feedback: " .. typed(m))
			m.client:shot(`math_{case.name}_wrong`)
			local sent = #m.sent
			typeAnswer(m, 5, case.how)
			t.eq(#m.sent, sent, "typed through the lockout")
			m.run(0.8)
			t.eq(m.state.score, { 3, 1 })
			t.eq(typed(m), "?")
			t.eq(questionText(m), m.Rules.text(m.state.questions[m.state.index[1]]))

			-- Delete works before anything is sent.
			local longer = if answerOf(m) == 111 then 222 else 111
			typeAnswer(m, longer // 100, case.how)
			if typed(m) ~= "?" then
				if case.how == "tap" then
					m.tap("Delete")
				else
					m.client:key(Enum.KeyCode.Backspace)
				end
				t.eq(typed(m), "?")
			end

			-- Fast, correct typing is paced so the rules never refuse it.
			for _ = 1, 12 do
				typeAnswer(m, answerOf(m), case.how)
				local shown = m.state.index[1]
				for _ = 1, 20 do
					if m.state.index[1] > shown then
						break
					end
					m.run(0.05)
				end
			end
			t.eq(m.refused, 0)
			t.eq(m.state.score, { 15, 1 })

			-- A refused answer redraws from the server.
			m.state.lockedUntil[1] = m.now() + 2
			typeAnswer(m, answerOf(m), case.how)
			m.run(0.3)
			t.eq(m.refused, 1)
			t.eq(questionText(m), m.Rules.text(m.state.questions[m.state.index[1]]))
			m.run(2.2)

			m.theme("light")
			typeAnswer(m, 1, case.how)
			m.run(0.1)
			m.client:shot(`math_{case.name}_light`)
		end)
	end

	t.test("math battle on a resized area stays usable", function()
		local m = mount("MathBattle", PHONE, PHONE_AREA, 4)
		m.client:run(function()
			m.parent.Size = UDim2.fromOffset(343, 390)
		end)
		m.run(0.3)
		t.ok(m.find("Key5").AbsoluteSize.Y >= 44)
		local card, entry, key = m.find("Card"), m.find("Entry"), m.find("Key1")
		t.ok(card.AbsolutePosition.Y + card.AbsoluteSize.Y <= entry.AbsolutePosition.Y, "card over entry")
		t.ok(entry.AbsolutePosition.Y + entry.AbsoluteSize.Y <= key.AbsolutePosition.Y, "entry over keys")
		typeAnswer(m, answerOf(m), "tap")
		m.run(0.4)
		t.eq(m.state.score, { 1, 0 })
		m.client:shot("math_small")
		m.client:run(m.view.destroy)
	end)

	for _, case in
		{
			{ name = "phone", viewport = PHONE, area = PHONE_AREA, key = false },
			{ name = "desktop", viewport = DESKTOP, area = DESKTOP_AREA, key = true },
		}
	do
		t.test("flags on " .. case.name, function()
			local m = mount("Flags", case.viewport, case.area, 7)
			for i = 1, 4 do
				local size = m.find("Choice" .. i).AbsoluteSize
				t.ok(size.Y >= 56 and size.X >= 150, "small answer button")
			end
			local function choose(choice: number)
				if case.key then
					m.client:key(Enum.KeyCode[({ "One", "Two", "Three", "Four" })[choice]])
				else
					m.tap("Choice" .. choice)
				end
			end

			m.client:shot(`flags_{case.name}_ask`)
			local answer = m.state.rounds[1].answer
			choose(answer)
			choose(answer % 4 + 1) -- locked: ignored
			t.eq(#m.sent, 1)
			m.run(0.3)
			t.eq(m.state.picks[1], answer)
			m.client:shot(`flags_{case.name}_locked`)
			m.play(2, { round = 1, choice = answer % 4 + 1 })
			m.run(0.35)
			t.eq(m.state.phase, "reveal")
			t.eq(m.find("Choice" .. answer):FindFirstChildOfClass("TextLabel").TextTransparency, 0)
			m.client:shot(`flags_{case.name}_reveal`)
			m.run(1.5)
			t.eq(m.state.round, 2)

			-- Wrong pick, light theme, opponent first.
			m.theme("light")
			answer = m.state.rounds[2].answer
			m.play(2, { round = 2, choice = answer })
			m.run(0.3)
			t.ok(m.find("OpponentMarker").Visible)
			m.client:shot(`flags_{case.name}_waiting_light`)
			choose(answer % 4 + 1)
			m.run(0.4)
			m.client:shot(`flags_{case.name}_wrong_light`)
			m.run(1.5)
			t.eq(m.state.round, 3)

			-- Nobody answers: the clock does it.
			m.run(4)
			m.client:shot(`flags_{case.name}_timer_light`)
			m.run(4.6)
			t.eq(m.state.phase, "reveal")
			m.run(1.6)
			t.eq(m.state.round, 4)

			-- A dropped prediction redraws from state.
			m.push({ { kind = "resync" } })
			m.run(0.2)
			for _ = 4, 10 do
				choose(m.state.rounds[m.state.round].answer)
				m.run(10.5)
			end
			t.ok(m.state.done, "did not finish")
			t.eq(m.refused, 0)
		end)
	end

	t.test("every flag draws, in a sheet", function()
		local world = t.World.new()
		local server = world:startServer()
		local client = server:join({ UserId = 1, Name = "Alice", viewport = Vector2.new(1280, 800) })
		world:advance(0.5)
		local scripts = "Players.Alice.PlayerScripts.Client."
		local Kit = client:require(scripts .. "Ui.Kit")
		local Flag = client:require(scripts .. "Ui.Flag")
		local Countries = client:require("ReplicatedStorage.Shared.Games.Flags.Countries")
		local perSheet = 24
		for sheet = 1, math.ceil(#Countries.list / perSheet) do
			client:run(function()
				client.player.PlayerGui:ClearAllChildren()
				local screen = Kit.new("ScreenGui", { Parent = client.player.PlayerGui })
				Kit.new("Frame", {
					Position = UDim2.fromOffset(0, -100),
					Size = UDim2.new(1, 0, 1, 200),
					Theme = { BackgroundColor3 = "well" },
					Parent = screen,
				})
				for slot = 1, perSheet do
					local country = Countries.list[(sheet - 1) * perSheet + slot]
					if not country then
						break
					end
					local x, y = (slot - 1) % 6 * 212 + 8, (slot - 1) // 6 * 184 - 4
					local ratio = country.spec.w / country.spec.h
					local w, h = 200, 200 / ratio
					if h > 148 then
						w, h = 148 * ratio, 148
					end
					local cloth = Kit.new("CanvasGroup", {
						Position = UDim2.fromOffset(
							x + math.floor((200 - w) / 2),
							y + math.floor((150 - h) / 2)
						),
						Size = UDim2.fromOffset(math.floor(w), math.floor(h)),
						BackgroundTransparency = 1,
						Parent = screen,
					})
					Flag.draw(cloth, country.spec)
					Kit.text(country.name, 14, {
						Position = UDim2.fromOffset(x, y + 154),
						Size = UDim2.fromOffset(200, 18),
						TextXAlignment = Enum.TextXAlignment.Center,
						Parent = screen,
					})
				end
			end)
			world:advance(0.4)
			client:shot("flagsheet" .. sheet)
		end
	end)

	for _, case in
		{
			{ name = "phone", viewport = PHONE, area = PHONE_AREA },
			{ name = "desktop", viewport = DESKTOP, area = DESKTOP_AREA },
		}
	do
		t.test("math battle practice on " .. case.name, function()
			local m = mount("MathBattle", case.viewport, case.area, 3, { solo = true })
			t.eq(m.find("Rope"), nil)
			m.client:shot(`solo_math_{case.name}_start`)
			for _ = 1, 6 do
				typeAnswer(m, answerOf(m), "tap")
				m.run(0.4)
			end
			t.eq(m.find("Score").Text, "6")
			t.eq(m.find("Streak").Text, "6")
			m.client:shot(`solo_math_{case.name}_run_dark`)
			m.theme("light")
			m.client:shot(`solo_math_{case.name}_run_light`)
			typeAnswer(m, if answerOf(m) == 1 then 2 else 1, "key")
			m.client:key(Enum.KeyCode.KeypadEnter)
			m.run(0.3)
			t.eq(m.find("Score").Text, "5")
			t.eq(m.find("Streak").Text, "0")
			m.client:shot(`solo_math_{case.name}_wrong`)
			t.eq(m.refused, 0)
		end)

		t.test("flags practice on " .. case.name, function()
			local m = mount("Flags", case.viewport, case.area, 7, { solo = true })
			t.eq(m.find("OpponentMarker"), nil)
			m.client:shot(`solo_flags_{case.name}_start`)
			m.client:key(Enum.KeyCode[({ "One", "Two", "Three", "Four" })[m.state.rounds[1].answer]])
			m.run(0.5)
			t.eq(m.state.phase, "reveal")
			t.eq(m.find("OpponentChoice"), nil)
			m.client:shot(`solo_flags_{case.name}_reveal`)
			m.run(1.5)
			local keypad = { "KeypadOne", "KeypadTwo", "KeypadThree", "KeypadFour" }
			m.client:key(Enum.KeyCode[keypad[m.state.rounds[2].answer]])
			m.run(0.5)
			t.ok(m.client:findText("2 in a row"))
			m.theme("light")
			m.client:shot(`solo_flags_{case.name}_streak_light`)
			m.run(1.5)
			for _ = 3, 10 do
				m.tap("Choice" .. m.state.rounds[m.state.round].answer)
				m.run(2.2)
			end
			t.ok(m.state.done, "did not finish")
			t.eq(m.refused, 0)
			m.client:shot(`solo_flags_{case.name}_end`)
		end)
	end
end
