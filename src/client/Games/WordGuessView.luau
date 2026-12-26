--!strict
-- Word Guess: your six rows, the opponent's colours beside them, and a keyboard.
-- In practice the rows have the screen to themselves, and a word you missed is
-- spelled out where the keyboard was.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(script.Parent.Parent.Core.Net)
local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)
local Dictionary = require(ReplicatedStorage.Shared.Words.Dictionary)

local View = {}

local KEY_ROWS = { "qwertyuiop", "asdfghjkl", "+zxcvbnm-" } -- + is Enter, - is Delete
local TOKENS: { [string]: Theme.Token } = { ["0"] = "bad", ["1"] = "near", ["2"] = "good" }
local NOTE_HEIGHT = 22

type Tile = {
	holder: Frame,
	face: Frame,
	letter: TextLabel,
	stroke: UIStroke,
	bar: Frame,
	dot: Frame,
}
type Key = { button: TextButton, bar: Frame, dot: Frame, rank: string }

-- A second clue besides colour: a bar under a right letter, a dot by a near one.
local function marks(parent: Instance): (Frame, Frame)
	local bar = Kit.new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -7), -- above a key's bottom edge
		Size = UDim2.new(0.5, 0, 0, 3),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "onColor" },
		Parent = parent,
	})
	local dot = Kit.new("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(6, 6),
		Corner = 1,
		Visible = false,
		Theme = { BackgroundColor3 = "onColor" },
		Parent = parent,
	})
	return bar, dot
end

local function makeTile(parent: Instance, name: string): Tile
	local holder = Kit.group({ Name = name, Parent = parent })
	local face = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Corner = Theme.Corner.key,
		ClipsDescendants = true,
		Theme = { BackgroundColor3 = "card" },
		Parent = holder,
	})
	local stroke = Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "line" }, Parent = face })
	local letter = Kit.text("", 24, {
		Name = "Letter",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.Title,
		Parent = face,
	})
	local bar, dot = marks(face)
	return { holder = holder, face = face, letter = letter, stroke = stroke, bar = bar, dot = dot }
end

local function paint(tile: Tile, letter: string, result: string?)
	tile.letter.Text = string.upper(letter)
	if result then
		Theme.bind(tile.face, { BackgroundColor3 = TOKENS[result] })
		Theme.bind(tile.letter, { TextColor3 = "onColor" })
		-- the outline stays, in the fill colour, so every tile is the same size
		Theme.bind(tile.stroke, { Color = TOKENS[result] })
	else
		Theme.bind(tile.face, { BackgroundColor3 = "card" })
		Theme.bind(tile.letter, { TextColor3 = "text" })
		Theme.bind(tile.stroke, { Color = if letter == "" then "line" else "quiet" })
	end
	tile.bar.Visible = result == "2"
	tile.dot.Visible = result == "1"
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local alive = true
	local mine = false
	local pending = false -- a guess is with the server
	local typed = ""
	local words: { string } = table.clone(ctx.state.words)
	local rows: { string } = table.clone(ctx.state.rows)
	local theirs: { string } = table.clone(ctx.state.theirs)
	local state: any = ctx.state
	local solo: boolean = state.solo == true

	local root = maid:add(Kit.group({ Name = "WordGuess", Parent = ctx.parent }))
	local board = Kit.group({ Name = "Board", Parent = root })
	local rowFrames: { Frame } = {}
	local grid: { { Tile } } = {}
	for r = 1, 6 do
		rowFrames[r] = Kit.group({ Name = "Row" .. r, Parent = board })
		grid[r] = {}
		for c = 1, 5 do
			grid[r][c] = makeTile(rowFrames[r], "Tile" .. c)
		end
	end

	local them = Kit.group({ Name = "Them", Visible = not solo, Parent = root })
	local themLabel = Kit.text("Them", 13, {
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "opp" },
		Parent = them,
	})
	local minis: { { Frame } } = {}
	local miniDots: { { Frame } } = {}
	local miniBars: { { Frame } } = {}
	for r = 1, 6 do
		minis[r], miniDots[r], miniBars[r] = {}, {}, {}
		for c = 1, 5 do
			local cell =
				Kit.new("Frame", { Corner = 2, Theme = { BackgroundColor3 = "well" }, Parent = them })
			minis[r][c] = cell
			miniDots[r][c] = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.36, 0.36),
				Corner = 1,
				Visible = false,
				Theme = { BackgroundColor3 = "onColor" },
				Parent = cell,
			})
			miniBars[r][c] = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -1),
				Size = UDim2.new(0.6, 0, 0, 2),
				Visible = false,
				Theme = { BackgroundColor3 = "onColor" },
				Parent = cell,
			})
		end
	end

	local note = Kit.text("", 13, {
		Name = "Note",
		AnchorPoint = Vector2.new(0, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = root,
	})
	local keyboard = Kit.group({ Name = "Keyboard", Parent = root })
	local keys: { [string]: Key } = {}

	local reveal = Kit.group({ Name = "Answer", Visible = false, Parent = root })
	Kit.text("The word was", 16, {
		Size = UDim2.new(1, 0, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = reveal,
	})
	local answerTiles: { Tile } = {}
	for c = 1, 5 do
		answerTiles[c] = makeTile(reveal, "Letter" .. c)
		answerTiles[c].holder.AnchorPoint = Vector2.new(0.5, 0)
		answerTiles[c].holder.Position = UDim2.new(0.5, (c - 3) * 53, 0, 32)
		answerTiles[c].holder.Size = UDim2.fromOffset(48, 48)
	end

	-- Against a person, once it is over: their letters, in two short columns.
	local revealed = Kit.group({ Name = "TheirWords", Visible = false, Parent = root })
	Kit.text("Their guesses", 13, {
		Size = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "opp" },
		Parent = revealed,
	})
	local theirTiles: { { Tile } } = {}
	local function sizeTheirs()
		local width, height = revealed.Size.X.Offset, revealed.Size.Y.Offset
		local tile = math.floor(math.min((height - 22 - 4) / 3, (width - 16 - 16) / 10, 34))
		local column = tile * 5 + 8
		local columns = if #theirTiles > 3 then 2 else 1
		local left = (width - columns * column - (columns - 1) * 16) // 2
		for r, row in theirTiles do
			for c, each in row do
				each.holder.Position = UDim2.fromOffset(
					left + (r - 1) // 3 * (column + 16) + (c - 1) * (tile + 2),
					20 + (r - 1) % 3 * (tile + 2)
				)
				each.holder.Size = UDim2.fromOffset(tile, tile)
				each.letter.TextSize = math.floor(tile * 0.55)
				local corner = each.face:FindFirstChildOfClass("UICorner") :: UICorner
				corner.CornerRadius = UDim.new(0, math.min(Theme.Corner.key, tile // 5))
			end
		end
	end
	local function showTheirs(): boolean
		local list: { string }? = if state.done then state.theirWords else nil
		if not list or #list == 0 then
			revealed.Visible = false
			return false
		end
		for r, word in list do
			local row = theirTiles[r]
			if not row then
				row = {}
				theirTiles[r] = row
				for c = 1, 5 do
					row[c] = makeTile(revealed, `Their{r}_{c}`)
				end
			end
			for c, each in row do
				paint(each, string.sub(word, c, c), string.sub(state.theirs[r], c, c))
			end
		end
		revealed.Visible = true
		sizeTheirs()
		return true
	end

	-- Practice only: a word that got away takes the keyboard's place.
	local function showAnswer(animate: boolean): boolean
		local missed = solo and state.done == true and not state.solved and state.answer ~= nil
		keyboard.Visible = not missed and not showTheirs()
		local appearing = missed and not reveal.Visible
		reveal.Visible = missed
		if missed then
			for c, tile in answerTiles do
				paint(tile, string.sub(state.answer, c, c), "2")
				if animate and appearing then
					Motion.pop(tile.face, 0.2, 0.3 + c * 0.05)
				end
			end
		end
		return appearing
	end

	local flash = 0
	-- The standing line under the board, unless something just happened.
	local function status()
		if solo and state.solved then
			note.Text = if #rows == 1 then "Solved first try" else `Solved in {#rows} guesses`
		elseif solo and state.done then
			note.Text = if #rows >= 6 then "Out of guesses" else "Time's up"
		elseif state.done and state.answer then
			note.Text = "The word was " .. string.upper(state.answer)
		elseif state.solved then
			note.Text = "Solved! Waiting for them"
		elseif #rows >= 6 then
			note.Text = "Out of guesses. Waiting for them"
		elseif state.theySolved then
			note.Text = "They solved it"
		else
			note.Text = ""
		end
	end
	local function say(text: string)
		flash += 1
		local mineNow = flash
		note.Text = text
		task.delay(1.4, function()
			if alive and flash == mineNow then
				status()
			end
		end)
	end

	local function paintKeys()
		local best: { [string]: string } = {}
		for i, word in words do
			for at = 1, 5 do
				local letter, result = string.sub(word, at, at), string.sub(rows[i], at, at)
				if not best[letter] or result > best[letter] then
					best[letter] = result
				end
			end
		end
		for letter, key in keys do
			local result = best[letter]
			if #letter ~= 1 or key.rank == (result or "") then
				continue
			end
			key.rank = result or ""
			local background: Theme.Token = if result then TOKENS[result] else "card"
			local ink: Theme.Token = if result then "onColor" else "text"
			Theme.glide(key.button, { BackgroundColor3 = background, TextColor3 = ink })
			key.bar.Visible = result == "2"
			key.dot.Visible = result == "1"
		end
	end

	local function paintMini(r: number, animate: boolean)
		local result = theirs[r]
		for c = 1, 5 do
			local digit = if result then string.sub(result, c, c) else nil
			Theme.bind(minis[r][c], { BackgroundColor3 = if digit then TOKENS[digit] else "well" })
			miniBars[r][c].Visible = digit == "2"
			miniDots[r][c].Visible = digit == "1"
			if animate then
				Motion.pop(minis[r][c], 0.3)
			end
		end
	end

	local function paintRow(r: number)
		local word = words[r]
		if not word and r == #rows + 1 then
			word = typed
		end
		for c = 1, 5 do
			local letter = if word then string.sub(word, c, c) else ""
			paint(grid[r][c], letter, if rows[r] then string.sub(rows[r], c, c) else nil)
		end
	end

	local function redraw()
		for r = 1, 6 do
			paintRow(r)
			paintMini(r, false)
		end
		paintKeys()
		status()
		showAnswer(false)
	end

	-- Input ---------------------------------------------------------------
	local function canType(): boolean
		return mine and not pending and not state.done and not state.solved and #rows < 6
	end

	local function refuse(reason: string)
		say(reason)
		Sound.play("bad")
		Motion.shake(rowFrames[math.min(#rows + 1, 6)])
	end

	-- Letters going in: they hear that much, at most once a second.
	local told = -math.huge
	local function typingNow()
		local tell: (() -> ())? = (ctx :: any).typing
		if tell and not solo and os.clock() - told >= 1 then
			told = os.clock()
			tell()
		end
	end

	local heard = 0
	local function theyType(on: boolean)
		heard += 1
		local this = heard
		themLabel.Text = if on then "Typing..." else "Them"
		if on then
			task.delay(2, function()
				if alive and heard == this then
					themLabel.Text = "Them"
				end
			end)
		end
	end
	maid:add(Net.on("typing", function()
		if not solo and not state.done then
			theyType(true)
		end
	end))

	local function press(key: string)
		if not canType() then
			return
		end
		local r = #rows + 1
		if key == "-" then
			if typed ~= "" then
				typingNow()
			end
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
			return
		elseif #typed < 5 then
			typed ..= key
			Motion.pop(grid[r][#typed].face, 0.85, 0.14)
			Sound.play("tap")
			typingNow()
		end
		paintRow(r)
	end

	for _, row in KEY_ROWS do
		for key in string.gmatch(row, ".") do
			local text = if key == "+" then "Enter" elseif key == "-" then "Del" else string.upper(key)
			local button = Kit.new("TextButton", {
				Name = "Key" .. (if key == "+" then "Enter" elseif key == "-" then "Delete" else text),
				Text = text,
				TextSize = if #text > 1 then 13 else 18,
				FontFace = Theme.Title,
				Corner = Theme.Corner.key,
				Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
				Parent = keyboard,
			})
			Kit.key(button)
			Motion.press(button)
			local bar, dot = marks(button)
			keys[key] = { button = button, bar = bar, dot = dot, rank = "" }
			maid:add(button.Activated:Connect(function()
				press(key)
			end))
		end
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
	local function layout()
		local width, height = ctx.parent.AbsoluteSize.X, ctx.parent.AbsoluteSize.Y
		if width < 1 or height < 1 then
			return
		end
		-- the smallest phones give the rows a little of the keys' height
		local tight = height < 330
		local keyHeight = if tight then 40 else math.clamp(math.floor(height * 0.095), 44, 64)
		local rowGap = if tight then 3 else 6
		local noteHeight = if tight then 14 else NOTE_HEIGHT
		local keyboardHeight = keyHeight * 3 + 2 * rowGap
		local boardHeight = height - keyboardHeight - noteHeight - 8
		local cell = math.clamp(math.floor(width * 0.028), 9, 16)
		local miniWidth = cell * 5 + 8
		-- Alone, the rows stay centred with nothing to keep clear of.
		local beside = if solo then 0 else miniWidth + 8

		local gap = if tight then 3 else 5
		local tile = math.floor(math.min((boardHeight - gap * 5) / 6, (width - beside * 2 - gap * 4) / 5, 96))
		local boardWidth = tile * 5 + gap * 4
		local used = tile * 6 + gap * 5
		-- The keys stay close under the rows, and the two together sit in the middle.
		local top = math.max(0, math.floor((height - used - 8 - noteHeight - keyboardHeight) / 2))
		local keysTop = top + used + 8 + noteHeight
		board.Position = UDim2.fromOffset((width - boardWidth) // 2, top)
		board.Size = UDim2.fromOffset(boardWidth, used)
		for r = 1, 6 do
			rowFrames[r].Position = UDim2.fromOffset(0, (r - 1) * (tile + gap))
			rowFrames[r].Size = UDim2.fromOffset(boardWidth, tile)
			for c = 1, 5 do
				local t = grid[r][c]
				t.holder.Position = UDim2.fromOffset((c - 1) * (tile + gap), 0)
				t.holder.Size = UDim2.fromOffset(tile, tile)
				t.letter.TextSize = math.floor(tile * 0.55)
				-- small tiles get small corners, or they turn into circles
				local corner = t.face:FindFirstChildOfClass("UICorner") :: UICorner
				corner.CornerRadius = UDim.new(0, math.min(Theme.Corner.key, tile // 5))
			end
		end

		them.Position = UDim2.fromOffset(width - miniWidth, top)
		them.Size = UDim2.fromOffset(miniWidth, 20 + cell * 6 + 10)
		themLabel.Size = UDim2.new(1, 0, 0, 17)
		for r = 1, 6 do
			for c = 1, 5 do
				minis[r][c].Position = UDim2.fromOffset((c - 1) * (cell + 2), 20 + (r - 1) * (cell + 2))
				minis[r][c].Size = UDim2.fromOffset(cell, cell)
			end
		end

		revealed.Position = UDim2.fromOffset(0, keysTop)
		revealed.Size = UDim2.fromOffset(width, keyboardHeight)
		sizeTheirs()
		reveal.Position = UDim2.fromOffset(0, keysTop + 8)
		reveal.Size = UDim2.new(1, 0, 0, keyboardHeight - 8)
		note.Position = UDim2.fromOffset(0, keysTop - 4) -- anchored by its foot
		note.Size = UDim2.new(1, 0, 0, noteHeight)

		local keysWidth = math.min(width, if height > 500 and width >= 640 then 640 else 540)
		local unit = (keysWidth - 4 * 9) / 10
		keyboard.Position = UDim2.fromOffset((width - keysWidth) // 2, keysTop)
		keyboard.Size = UDim2.fromOffset(keysWidth, keyboardHeight)
		for i, row in KEY_ROWS do
			-- Enter and Delete share what the seven letters between them leave over.
			local side = (keysWidth - unit * 7 - 4 * 8) / 2
			local rowWidth = if i == 3 then keysWidth else unit * #row + 4 * (#row - 1)
			local x = (keysWidth - rowWidth) / 2
			for key in string.gmatch(row, ".") do
				local keyWidth = if key == "+" or key == "-" then side else unit
				local button = keys[key].button
				button.Position = UDim2.fromOffset(math.round(x), (i - 1) * (keyHeight + rowGap))
				button.Size = UDim2.fromOffset(math.floor(keyWidth), keyHeight)
				x += keyWidth + 4
			end
		end
	end
	maid:add(ctx.parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	redraw()

	-- Updates -------------------------------------------------------------
	local function flip(r: number, word: string, result: string)
		local instant = Motion.reduced()
		for c = 1, 5 do
			local t = grid[r][c]
			local letter, digit = string.sub(word, c, c), string.sub(result, c, c)
			if instant then
				paint(t, letter, digit)
			else
				Motion.to(t.face, 0.11, { Size = UDim2.fromScale(1, 0) }, Enum.EasingStyle.Sine)
				task.delay(0.11, function()
					if alive then
						paint(t, letter, digit)
						Motion.to(t.face, 0.13, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Sine)
					end
				end)
				Motion.wait(0.18)
			end
		end
		Motion.wait(0.14)
	end

	local function bounce(r: number)
		if Motion.reduced() then
			return
		end
		for c = 1, 5 do
			local face = grid[r][c].face
			local up = { Position = UDim2.new(0.5, 0, 0.5, -9) }
			Motion.to(face, 0.14, up, Enum.EasingStyle.Sine, nil, (c - 1) * 0.07)
			task.delay(0.14 + (c - 1) * 0.07, function()
				if alive then
					local down = { Position = UDim2.fromScale(0.5, 0.5) }
					Motion.to(face, 0.3, down, Enum.EasingStyle.Bounce)
				end
			end)
		end
		Motion.wait(0.7)
	end

	local function update(newState: any, events: { Types.Event })
		state = newState
		for _, event in events do
			if event.kind == "resync" then
				pending, typed = false, ""
				words, rows = table.clone(state.words), table.clone(state.rows)
				theirs = table.clone(state.theirs)
				redraw()
			elseif event.kind == "unknown" then
				pending = false
				refuse("Not in the list")
			elseif event.kind == "guess" and event.seat == ctx.seat then
				local r: number = event.n
				words[r], rows[r] = event.word, event.row
				typed = ""
				flip(r, event.word, event.row)
				if not alive then
					return
				end
				pending = false
				paintKeys()
				status()
				if event.row == "22222" then
					Sound.play("good")
					bounce(r)
				else
					Sound.play("place")
				end
			elseif event.kind == "guess" then
				theirs[event.n] = event.row
				theyType(false)
				paintMini(event.n, true)
				status()
			end
		end
		if state.done then
			pending = false
			status()
			if showAnswer(true) then
				Motion.wait(1.6) -- time to read it before the result covers the board
			end
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
