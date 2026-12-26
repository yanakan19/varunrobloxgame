--!strict
-- Backwords: the answer, four rows of colours to make, and a keyboard. What you
-- type goes into the outlined row; a word with other colours shows what it got
-- for a moment. Of the other player only their row count and lives.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.Backwords.Rules)
local Types = require(ReplicatedStorage.Shared.Types)
local Dictionary = require(ReplicatedStorage.Shared.Words.Dictionary)

local View = {}

local ROWS, LIVES = Rules.ROWS, Rules.LIVES
local KEY_ROWS = { "qwertyuiop", "asdfghjkl", "+zxcvbnm-" } -- + is Enter, - is Delete
local TOKENS: { [string]: Theme.Token } = { ["0"] = "bad", ["1"] = "near", ["2"] = "good" }
local SHOWN = 1.4 -- seconds a word's own colours stay up after a miss
local SIDE = 52

type Tile = { face: Frame, letter: TextLabel, bar: Frame, dot: Frame }

-- A second clue besides colour, as in Word Guess: a bar for green, a dot for yellow.
local function makeTile(parent: Instance, name: string): Tile
	local face = Kit.new("Frame", {
		Name = name,
		Corner = Theme.Corner.key,
		Theme = { BackgroundColor3 = "card" },
		Parent = parent,
	})
	local letter = Kit.text("", 24, {
		Name = "Letter",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Title,
		Parent = face,
	})
	local bar = Kit.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -3),
		Size = UDim2.new(0.5, 0, 0, 3),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "onColor" },
		Parent = face,
	})
	local dot = Kit.new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -3, 0, 3),
		Size = UDim2.fromOffset(5, 5),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "onColor" },
		Parent = face,
	})
	return { face = face, letter = letter, bar = bar, dot = dot }
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local alive, mine = true, false
	local pending = false -- a word or a hint is with the server
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local words: { string } = table.clone(state.mine)
	local typed: string = state.start or ""
	local missed: { word: string, row: string }? = nil
	local misses = 0 -- cancels an earlier miss's timer

	local root = maid:add(Kit.group({ Name = "Backwords", Parent = ctx.parent }))

	local function label(name: string, text: string, size: number, token: Theme.Token): TextLabel
		return Kit.text(text, size, {
			Name = name,
			TextXAlignment = Enum.TextXAlignment.Center,
			Theme = { TextColor3 = token },
			Parent = root,
		})
	end

	local answerLabel = label("AnswerLabel", "Answer", 13, "quiet")
	local answer: { Tile } = {}
	for c = 1, 5 do
		local tile = makeTile(root, "Answer" .. c)
		tile.letter.Text = string.upper(string.sub(state.target, c, c))
		Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "ink" }, Parent = tile.face })
		answer[c] = tile
	end

	-- Round the row being made.
	local marker = Kit.new("Frame", {
		Name = "Marker",
		BackgroundTransparency = 1,
		Corner = Theme.Corner.key,
		Parent = root,
	})
	Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "text" }, Parent = marker })
	local rowFrames: { Frame } = {}
	local grid: { { Tile } } = {}
	for r = 1, ROWS do
		rowFrames[r] = Kit.group({ Name = "Row" .. r, Parent = root })
		grid[r] = {}
		for c = 1, 5 do
			grid[r][c] = makeTile(rowFrames[r], "Tile" .. c)
		end
	end

	-- Lives are round for you and square for them, as well as blue and coral.
	local function column(who: string, text: string, token: Theme.Token, round: boolean)
		local holder = Kit.group({ Name = who, Parent = root })
		local title = Kit.text(text, 13, {
			Size = UDim2.new(1, 0, 0, 16),
			TextXAlignment = Enum.TextXAlignment.Center,
			Theme = { TextColor3 = token },
			Parent = holder,
		})
		local pips = {}
		for i = 1, LIVES do
			local pip = Kit.new("Frame", {
				Name = "Life" .. i,
				Position = UDim2.new(0.5, ((i - 1) % 3) * 14 - 19, 0, 20 + ((i - 1) // 3) * 14),
				Size = UDim2.fromOffset(10, 10),
				Corner = if round then 1 else 2,
				Theme = { BackgroundColor3 = token },
				Parent = holder,
			})
			Kit.new("UIStroke", { Thickness = 1, Theme = { Color = token }, Parent = pip })
			pips[i] = pip
		end
		local count = Kit.text("", 13, {
			Name = "Count",
			Position = UDim2.fromOffset(0, 50),
			Size = UDim2.new(1, 0, 0, 16),
			TextXAlignment = Enum.TextXAlignment.Center,
			Theme = { TextColor3 = "quiet" },
			Parent = holder,
		})
		return holder, pips, count, title
	end
	local myColumn, myPips, myCount = column("Mine", if solo then "Lives" else "You", "you", true)
	local theirColumn, theirPips, theirCount = column("Theirs", "Them", "opp", false)
	theirColumn.Visible = not solo

	local note = label("Note", "", 13, "quiet")
	local keyboard = Kit.group({ Name = "Keyboard", Parent = root })
	local keys: { [string]: TextButton } = {}
	local hint: TextButton? = nil

	local function playing(): boolean
		return mine and not state.done and state.lives > 0 and #words < ROWS
	end

	local function paintTile(tile: Tile, letter: string, digit: string?)
		tile.letter.Text = string.upper(letter)
		if digit then
			Theme.bind(tile.face, { BackgroundColor3 = TOKENS[digit] })
			Theme.bind(tile.letter, { TextColor3 = "onColor" })
		end
		tile.bar.Visible = digit == "2"
		tile.dot.Visible = digit == "1"
	end

	local function paintRow(r: number)
		-- Practice answers at once, so a word just sent may have filled the last row.
		if r > ROWS then
			return
		end
		local current = r == #words + 1
		local shown = if current and missed then missed.word else words[r] or (if current then typed else "")
		local colours = if current and missed then missed.row else state.patterns[r]
		for c = 1, 5 do
			paintTile(grid[r][c], string.sub(shown, c, c), string.sub(colours, c, c))
		end
	end

	local flash = 0
	local tight = false -- the smallest phones: messages go beside the rows
	-- The standing line under the rows, unless something just happened.
	local function status()
		note.Text = if #words >= ROWS
			then "Every row filled!"
			elseif state.done then ""
			elseif state.lives <= 0 then (if solo
				then "Out of lives"
				else "Out of lives. Waiting for them")
			elseif tight then ""
			else "Type a word with these colours"
		Theme.bind(note, { TextColor3 = "quiet" })
	end
	local function say(text: string)
		flash += 1
		local this = flash
		note.Text = text
		Theme.bind(note, { TextColor3 = "text" })
		task.delay(SHOWN, function()
			if alive and flash == this then
				status()
			end
		end)
	end

	local function paint()
		for r = 1, ROWS do
			paintRow(r)
		end
		marker.Visible = #words < ROWS and not state.done and state.lives > 0
		if marker.Visible then
			local row = rowFrames[#words + 1]
			marker.Position = row.Position - UDim2.fromOffset(3, 3)
			marker.Size = row.Size + UDim2.fromOffset(6, 6)
		end
		for i = 1, LIVES do
			myPips[i].BackgroundTransparency = if i <= state.lives then 0 else 1
			theirPips[i].BackgroundTransparency = if not solo and i <= state.theirLives then 0 else 1
		end
		myCount.Text = `{#words} of {ROWS}`
		theirCount.Text = if solo then "" else `{state.theirRows} of {ROWS}`
		if hint then
			local ready = playing() and not pending and state.start == nil
			hint.Active = ready
			Theme.bind(hint, { TextColor3 = if ready then "text" else "quiet" })
		end
	end

	-- Input ---------------------------------------------------------------
	local function refuse(reason: string)
		say(reason)
		Sound.play("bad")
		Motion.shake(rowFrames[math.min(#words + 1, ROWS)])
	end

	local function press(key: string)
		if not playing() or pending then
			return
		end
		if missed then
			missed = nil
			misses += 1
		end
		if key == "-" then
			typed = string.sub(typed, 1, -2)
		elseif key == "+" then
			if #typed < 5 then
				refuse("Five letters needed")
			elseif not Dictionary.has(typed) then
				refuse("Not in the list")
			else
				pending = true
				ctx.act({ word = typed })
			end
		elseif #typed < 5 then
			typed ..= key
			Sound.play("tap")
		end
		paintRow(#words + 1)
	end

	local function button(parent: Instance, name: string, text: string, onClick: () -> ()): TextButton
		local made = Kit.new("TextButton", {
			Name = name,
			Text = text,
			TextSize = if #text > 1 then 13 else 18,
			FontFace = Theme.Title,
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = parent,
		})
		Kit.key(made)
		Motion.press(made)
		maid:add(made.Activated:Connect(onClick))
		return made
	end
	for _, row in KEY_ROWS do
		for key in string.gmatch(row, ".") do
			local text = if key == "+" then "Enter" elseif key == "-" then "Del" else string.upper(key)
			local name = "Key" .. (if key == "+" then "Enter" elseif key == "-" then "Delete" else text)
			keys[key] = button(keyboard, name, text, function()
				press(key)
			end)
		end
	end
	if solo then
		local made = button(root, "Hint", "Start a\nrow", function()
			if playing() and not pending and state.start == nil then
				pending, missed = true, nil
				ctx.act({ hint = true })
			end
		end)
		made.TextSize = 13
		hint = made
	end

	local typing = Keys.letters()
	table.insert(typing, Enum.KeyCode.Backspace)
	table.insert(typing, Enum.KeyCode.Return)
	table.insert(typing, Enum.KeyCode.KeypadEnter)
	Keys.bind(maid, typing, function(code)
		if code == Enum.KeyCode.Backspace then
			press("-")
		elseif #code.Name > 1 then
			press("+")
		else
			press(string.lower(code.Name))
		end
	end)

	-- Layout --------------------------------------------------------------
	local function put(object: GuiObject, x: number, y: number, width: number, height: number)
		object.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
		object.Size = UDim2.fromOffset(math.floor(width), math.floor(height))
	end

	local function layout()
		local width, height = ctx.parent.AbsoluteSize.X, ctx.parent.AbsoluteSize.Y
		if width < 1 or height < 1 then
			return
		end
		-- the smallest phones give the rows a little of the keys' height
		tight = height < 330
		local keyHeight = if tight then 40 else math.clamp(math.floor(height * 0.095), 44, 64)
		local rowGap = if tight then 3 else 6
		local keyboardHeight = keyHeight * 3 + 2 * rowGap
		local noteHeight = if tight then 0 else 24
		local gap = if tight then 3 else 6
		local split = if tight then 6 else 18 -- between the answer and the rows
		local room = height - keyboardHeight - noteHeight - split - gap * 3 - (if tight then 6 else 10)
		local tile = math.floor(math.min(room / 5, (width - SIDE * 2 - 16 - gap * 4) / 5, 76))
		local boardWidth = tile * 5 + gap * 4
		local used = tile * 5 + gap * 3 + split
		local top = math.max(0, math.floor((height - used - 6 - noteHeight - 4 - keyboardHeight) / 2))
		local left = (width - boardWidth) // 2

		local function square(t: Tile, x: number, y: number)
			put(t.face, x, y, tile, tile)
			t.letter.TextSize = math.floor(tile * 0.58)
			local corner = t.face:FindFirstChildOfClass("UICorner") :: UICorner
			corner.CornerRadius = UDim.new(0, math.min(Theme.Corner.key, tile // 5))
		end
		for c = 1, 5 do
			square(answer[c], left + (c - 1) * (tile + gap), top)
		end
		for r = 1, ROWS do
			put(rowFrames[r], left, top + tile + split + (r - 1) * (tile + gap), boardWidth, tile)
			for c = 1, 5 do
				square(grid[r][c], (c - 1) * (tile + gap), 0)
			end
		end
		local leftX, rightX = left - SIDE - 8, left + boardWidth + 8
		local rowsTop = top + tile + split
		put(answerLabel, leftX, top, SIDE, tile)
		put(myColumn, leftX, rowsTop, SIDE, 66)
		put(theirColumn, rightX, rowsTop, SIDE, 66)
		if hint then
			put(hint, rightX + 2, rowsTop, SIDE - 4, 48)
		end

		local keysTop = top + used + 6 + noteHeight + 4
		note.TextWrapped = tight
		note.TextSize = if tight then 12 else 14
		if tight then
			put(note, leftX, rowsTop + 68, SIDE, used - tile - split - 68)
		else
			put(note, 0, top + used + 6, width, noteHeight)
		end
		local keysWidth = math.min(width, if height > 500 and width >= 640 then 640 else 540)
		local unit = (keysWidth - 4 * 9) / 10
		put(keyboard, (width - keysWidth) // 2, keysTop, keysWidth, keyboardHeight)
		for i, row in KEY_ROWS do
			-- Enter and Delete share what the seven letters between them leave over.
			local side = (keysWidth - unit * 7 - 4 * 8) / 2
			local rowWidth = if i == 3 then keysWidth else unit * #row + 4 * (#row - 1)
			local x = (keysWidth - rowWidth) / 2
			for key in string.gmatch(row, ".") do
				local keyWidth = if key == "+" or key == "-" then side else unit
				put(keys[key], math.round(x), (i - 1) * (keyHeight + rowGap), keyWidth, keyHeight)
				x += keyWidth + 4
			end
		end
		paint()
	end
	maid:add(ctx.parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	status()

	-- Updates -------------------------------------------------------------
	local function update(newState: any, events: { Types.Event })
		state = newState
		ctx.state = newState
		local told = false -- a message from this update stays over the standing line
		for _, event in events do
			if event.kind == "resync" then
				pending, missed, typed = false, nil, state.start or ""
				words = table.clone(state.mine)
			elseif event.kind == "unknown" then
				pending, told = false, true
				refuse("Not in the list")
			elseif event.kind == "hint" then
				pending, typed = false, event.letters
				Sound.play("tap")
			elseif event.kind == "miss" then
				pending, typed, told = false, "", true
				missed = { word = event.word, row = event.row }
				misses += 1
				local this = misses
				refuse("Other colours: a life lost")
				task.delay(SHOWN, function()
					if alive and misses == this then
						missed = nil
						paintRow(math.min(#words + 1, ROWS))
					end
				end)
			elseif event.kind == "fill" then
				pending, typed, missed = false, "", nil
				words[event.n] = event.word
				Sound.play(if event.n == ROWS then "good" else "place")
				flash += 1
				for c = 1, 5 do
					Motion.pop(grid[event.n][c].face, 0.8, 0.18 + c * 0.03)
				end
			end
		end
		if not told then
			status()
		end
		paint()
	end

	return {
		update = function(value: any, events: { Types.Event })
			if alive then
				update(value, events)
			end
		end,
		setTurn = function(value: boolean)
			mine = value
			paint()
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
