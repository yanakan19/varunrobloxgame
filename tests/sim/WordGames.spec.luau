-- Mounts the two word views on their own and drives them with real Rules,
-- taps, keys and drags.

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

	---- Word Guess ------------------------------------------------------------

	local function tapWord(s, word)
		for letter in string.gmatch(word, ".") do
			s.client:tap(s.find("Key" .. string.upper(letter)))
		end
	end

	local function rowText(s, r)
		local text = ""
		for c = 1, 5 do
			text ..= s.find("Row" .. r):FindFirstChild("Tile" .. c):FindFirstChild("Letter", true).Text
		end
		return text
	end

	local function note(s)
		return s.find("Note").Text
	end

	t.test("WordGuess phone: typing, unknown words, reveals, opponent, resync, end", function()
		local s = stage("WordGuess", 4, PHONE, 1)
		s.state.answer = "apple"
		for letter in string.gmatch("QWERTYUIOPASDFGHJKLZXCVBNM", ".") do
			sized(s.find("Key" .. letter), 30)
			inside(s, s.find("Key" .. letter))
		end
		sized(s.find("KeyEnter"), 44)
		sized(s.find("KeyDelete"), 44)
		for r = 1, 6 do
			inside(s, s.find("Row" .. r))
		end
		inside(s, s.find("Them"))
		t.ok(
			s.find("Them").AbsolutePosition.X
				>= s.find("Row1").AbsolutePosition.X + s.find("Row1").AbsoluteSize.X,
			"opponent grid overlaps the board"
		)

		tapWord(s, "xqz")
		s.client:tap(s.find("KeyEnter"))
		t.eq(note(s), "Five letters needed")
		tapWord(s, "vkk")
		t.eq(rowText(s, 1), "XQZVK", "a sixth letter is ignored")
		s.client:tap(s.find("KeyEnter"))
		t.eq(note(s), "Not in the list")
		t.eq(#s.sent, 0)
		s.client:shot("wordguess_phone_unknown")
		for _ = 1, 5 do
			s.client:tap(s.find("KeyDelete"))
		end
		t.eq(rowText(s, 1), "")

		tapWord(s, "plane")
		s.client:tap(s.find("KeyEnter"))
		s.client:tap(s.find("KeyA")) -- locked while the guess is away
		s.wait(2)
		t.eq(s.sent, { { word = "plane" } })
		t.eq(rowText(s, 1), "PLANE")
		t.eq(rowText(s, 2), "")
		s.act(2, { word = "crane" })
		s.act(2, { word = "ample" })
		s.wait(1)

		-- physical keyboard
		for _, code in { Enum.KeyCode.P, Enum.KeyCode.U, Enum.KeyCode.P, Enum.KeyCode.P, Enum.KeyCode.Y } do
			s.client:key(code)
		end
		s.client:key(Enum.KeyCode.Backspace)
		s.client:key(Enum.KeyCode.Y)
		for _ = 1, 5 do
			s.client:key(Enum.KeyCode.Backspace)
		end
		for _, letter in { "A", "E", "I", "O", "U" } do
			s.client:key(Enum.KeyCode[letter])
		end
		t.eq(rowText(s, 2), "AEIOU", "every vowel can be typed")
		for _ = 1, 5 do
			s.client:key(Enum.KeyCode.Backspace)
		end
		for _, letter in { "P", "U", "P", "P", "Y" } do
			s.client:key(Enum.KeyCode[letter])
		end
		s.client:key(Enum.KeyCode.Return)
		s.wait(2)
		t.eq(rowText(s, 2), "PUPPY")
		tapWord(s, "le")
		s.wait(0.3)
		s.client:shot("wordguess_phone_dark")
		s.theme("light")
		s.client:shot("wordguess_phone_light")

		s.push({ { kind = "resync", only = 1 } })
		s.wait(0.5)
		t.eq(rowText(s, 2), "PUPPY")
		t.eq(rowText(s, 3), "", "resync drops half-typed letters")

		tapWord(s, "apple")
		s.client:tap(s.find("KeyEnter"))
		s.wait(3)
		t.ok(s.state.done, "match should be over")
		t.eq(note(s), "The word was APPLE")
		s.client:shot("wordguess_phone_solved")
	end)

	t.test("WordGuess: the keyboard is ignored while a text box has focus", function()
		local s = stage("WordGuess", 4, PHONE, 2)
		local box
		s.client:run(function()
			box = s.client.ctx.globals.Instance.new("TextBox")
			box.Size = UDim2.fromOffset(100, 44)
			box.Parent = s.area.Parent
			box:CaptureFocus()
		end)
		s.client:key(Enum.KeyCode.A)
		t.eq(rowText(s, 1), "")
		s.client:run(function()
			box:ReleaseFocus()
		end)
		s.client:key(Enum.KeyCode.A)
		t.eq(rowText(s, 1), "A")
	end)

	t.test("WordGuess: small phone and PC, resizing, both themes", function()
		local s = stage("WordGuess", 9, SMALL, 1)
		s.state.answer = "train"
		s.act(1, { word = "crane" })
		s.act(1, { word = "brain" })
		s.act(2, { word = "story" })
		s.wait(4)
		for r = 1, 6 do
			inside(s, s.find("Row" .. r))
		end
		inside(s, s.find("KeyM"))
		sized(s.find("KeyM"), 27)
		s.client:shot("wordguess_small_dark")

		s.client:resize(PC.viewport)
		s.client:run(function()
			s.area.Size = UDim2.fromOffset(PC.area.X, PC.area.Y)
		end)
		s.wait(0.3)
		for r = 1, 6 do
			inside(s, s.find("Row" .. r))
		end
		sized(s.find("KeyM"), 44)
		s.client:shot("wordguess_pc_dark")
		s.theme("light")
		s.client:shot("wordguess_pc_light")
		s.client:run(function()
			s.view.destroy()
		end)
		t.eq(s.find("WordGuess"), nil)
		s.client:key(Enum.KeyCode.A)
	end)

	---- Word Hunt -------------------------------------------------------------

	local function middle(s, cell)
		local tile = s.find("Tile" .. cell)
		return tile.AbsolutePosition + tile.AbsoluteSize / 2
	end

	local function points(s, path)
		local list = {}
		for i, cell in path do
			list[i] = middle(s, cell)
		end
		return list
	end

	-- The first word on the board of this length, optionally with a diagonal step.
	local function pick(s, length, taken, diagonal)
		for i, word in s.state.words do
			local path = s.state.paths[i]
			local slanted = false
			for k = 2, #path do
				local step = math.abs(path[k] - path[k - 1])
				slanted = slanted or step == 3 or step == 5
			end
			if #word == length and not taken[word] and (slanted or not diagonal) then
				taken[word] = true
				return word, path
			end
		end
		error("no word of length " .. length)
	end

	t.test("WordHunt: a flick that jumps over tiles still collects them", function()
		local s = stage("WordHunt", 2, PHONE, 1, function(state)
			state.letters = "catsxxxxxxxxxxxx"
		end)
		-- one input event, from the first tile straight to the fourth
		s.client:drag({ middle(s, 1), middle(s, 4) }, 0.01)
		s.wait(0.5)
		t.eq(s.state.found[1], { "cats" })
		s.client:drag({ middle(s, 1), middle(s, 2) }, 0.1)
		s.wait(0.5)
		t.eq(#s.sent, 1, "two letters are not a word")
	end)

	for _, case in { { name = "phone", screen = PHONE }, { name = "pc", screen = PC } } do
		t.test("WordHunt " .. case.name .. ": swipes, taps, repeats and the end lists", function()
			local s = stage("WordHunt", 2, case.screen, 1)
			local taken = {}
			for cell = 1, 16 do
				sized(s.find("Tile" .. cell), 44)
				inside(s, s.find("Tile" .. cell))
			end

			local word, path = pick(s, 5, taken, true)
			s.client:drag(points(s, path), 0.5)
			s.wait(1)
			t.eq(s.sent, { { path = path } }, "swipe " .. word)
			t.eq(s.state.found[1], { word })

			-- tap letter by letter, then the last again
			local tapped, tapPath = pick(s, 4, taken)
			local function tapAt(cell)
				s.client:drag({ middle(s, cell) }, 0.05)
			end
			for _, cell in tapPath do
				tapAt(cell)
			end
			t.eq(#s.sent, 1, "nothing is sent while tapping")
			tapAt(tapPath[#tapPath])
			s.wait(0.6)
			t.eq(s.state.found[1][2], tapped, "tapped word")

			s.client:drag(points(s, path), 0.4) -- again
			s.wait(0.1)
			t.eq(#s.sent, 2, "a repeat is not sent")

			-- swiping back one tile undoes it
			local _, long = pick(s, 5, taken)
			local back = points(s, long)
			table.insert(back, back[4])
			s.client:drag(back, 0.6)
			s.wait(0.6)

			for _ = 1, 3 do
				local _, other = pick(s, 3, taken)
				s.act(2, { path = other })
			end
			s.act(2, { path = path })
			s.wait(0.6)
			t.eq(s.find("Rival").Text, "Them: 4 words")

			-- mid swipe, for the picture
			local _, shown = pick(s, 6, taken)
			s.client:run(function()
				s.client.ctx.globals.task.delay(0.55, function()
					s.client:shot(`wordhunt_{case.name}_swipe_dark`)
				end)
			end)
			s.client:drag(points(s, shown), 0.6)
			s.wait(1)
			s.client:shot(`wordhunt_{case.name}_dark`)
			s.theme("light")
			s.client:shot(`wordhunt_{case.name}_light`)

			s.push({ { kind = "resync", only = 1 } })
			s.wait(0.4)
			t.ok(string.find(s.find("Tally").Text, #s.state.found[1] .. " words", 1, true))

			s.Rules.finish(s.state, 80)
			s.push({})
			s.wait(1)
			t.ok(s.client:findText("Best you both missed"))
			inside(s, s.find("Lists"))
			s.client:shot(`wordhunt_{case.name}_end_light`)
			s.theme("dark")
			s.client:shot(`wordhunt_{case.name}_end_dark`)
			s.client:run(function()
				s.view.destroy()
			end)
		end)
	end

	---- Practice ----------------------------------------------------------------

	local SOLO = { solo = true }

	t.test("WordGuess: every letter types, on screen and on the keyboard", function()
		local s = stage("WordGuess", 4, PHONE, 1, nil, SOLO)
		for _, how in { "tap", "key" } do
			local rest = "abcdefghijklmnopqrstuvwxyz"
			while rest ~= "" do
				local five = string.upper(string.sub(rest, 1, 5))
				rest = string.sub(rest, 6)
				for letter in string.gmatch(five, ".") do
					if how == "tap" then
						s.client:tap(s.find("Key" .. letter))
					else
						s.client:key(Enum.KeyCode[letter])
					end
				end
				t.eq(rowText(s, 1), five, how)
				for _ = 1, #five do
					s.client:key(Enum.KeyCode.Backspace)
				end
			end
		end
	end)

	for _, case in { { name = "phone", screen = PHONE }, { name = "pc", screen = PC } } do
		t.test("WordGuess practice " .. case.name .. ": no opponent, and the word is told", function()
			local s = stage("WordGuess", 4, case.screen, 1, nil, SOLO)
			s.state.answer = "apple"
			t.eq(s.find("Them"), nil)
			local row = s.find("Row1")
			local middle = row.AbsolutePosition.X + row.AbsoluteSize.X / 2
			t.near(middle, s.area.AbsolutePosition.X + s.area.AbsoluteSize.X / 2, 1)
			s.client:shot(`solo_wordguess_{case.name}_start`)
			for i, word in { "crane", "brick", "jumpy", "ghost", "flown" } do
				s.act(1, { word = word })
				s.wait(1.5)
				t.eq(rowText(s, i), string.upper(word))
			end
			t.eq(s.find("Answer"), nil)
			s.client:shot(`solo_wordguess_{case.name}_mid`)
			s.act(1, { word = "dizzy" })
			s.wait(3)
			t.eq(note(s), "Out of guesses")
			t.eq(s.find("Keyboard"), nil)
			inside(s, s.find("Answer"))
			s.client:shot(`solo_wordguess_{case.name}_failed_dark`)
			s.theme("light")
			s.client:shot(`solo_wordguess_{case.name}_failed_light`)
		end)
	end

	t.test("WordGuess practice: solving says how quickly", function()
		local s = stage("WordGuess", 4, SMALL, 1, nil, SOLO)
		s.state.answer = "apple"
		s.act(1, { word = "crane" })
		s.act(1, { word = "apple" })
		s.wait(4)
		t.eq(note(s), "Solved in 2 guesses")
		t.ok(s.find("Keyboard"))
		s.client:shot("solo_wordguess_small_solved")
	end)

	for _, case in { { name = "phone", screen = PHONE }, { name = "pc", screen = PC } } do
		t.test("WordHunt practice " .. case.name .. ": my own count and list", function()
			local s = stage("WordHunt", 2, case.screen, 1, nil, SOLO)
			local taken = {}
			t.eq(s.find("Rival"), nil)
			s.client:shot(`solo_wordhunt_{case.name}_start`)
			for _, length in { 3, 4, 5, 3, 6, 4, 3 } do
				local _, path = pick(s, length, taken)
				s.act(1, { path = path })
				s.wait(0.3)
			end
			s.wait(0.6)
			t.eq(s.find("Tally").Text, "7 words")
			t.eq(s.find("Points").Text, s.state.score[1] .. " points")
			s.client:shot(`solo_wordhunt_{case.name}_mid`)
			s.Rules.finish(s.state, 80)
			s.push({})
			s.wait(1)
			t.ok(s.client:findText("Best you missed"))
			t.eq(s.client:find({ Text = "Them" }), nil)
			inside(s, s.find("Lists"))
			s.client:shot(`solo_wordhunt_{case.name}_end_dark`)
			s.theme("light")
			s.client:shot(`solo_wordhunt_{case.name}_end_light`)
		end)
	end
end
