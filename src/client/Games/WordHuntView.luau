--!strict
-- Word Hunt: swipe (or tap) through touching letters. A word is checked here the
-- moment you let go, so it lands without waiting for the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)
local Dictionary = require(ReplicatedStorage.Shared.Words.Dictionary)
local Board = require(ReplicatedStorage.Shared.Games.WordHunt.Board)
local Rules = require(ReplicatedStorage.Shared.Games.WordHunt.Rules)

local View = {}

local HEAD = 24
local WORD = 40
-- The part of a cell that catches the finger. Well short of the corners, so a
-- diagonal swipe does not clip the tile beside it.
local REACH = 0.4

local function count(n: number): string
	return if n == 1 then "1 word" else n .. " words"
end

-- What a race for words shows when time is up: your list beside theirs, or yours
-- alone in two columns when practising, then the best that were missed. Also used
-- by Anagrams. Returns the panel and a function to fit it to the height there is.
function View.endLists(
	parent: Instance,
	worth: (word: string) -> number,
	found: { string },
	theirs: { string }?,
	missed: { string },
	theirCount: number? -- all of theirs; `theirs` may hold fewer
): (Frame, (height: number) -> ())
	local panel = Kit.group({ Name = "Lists", Parent = parent })
	local both = Kit.group({ Name = "Both", Parent = panel })

	-- One scrolling list; `across` words to a line.
	local function column(
		x: number,
		wide: number,
		title: string,
		tone: Theme.Token,
		words: { string },
		total: number?
	)
		local sorted = table.clone(words)
		table.sort(sorted, function(a: string, b: string)
			return if #a == #b then a < b else #a > #b
		end)
		local hidden = (total or #words) - #words
		Kit.text(`{title} · {count(total or #words)}`, 16, {
			Position = UDim2.new(x, 8, 0, 0),
			Size = UDim2.new(wide, -16, 0, 24),
			FontFace = Theme.Title,
			Theme = { TextColor3 = tone },
			Parent = both,
		})
		local scroll = Kit.new("ScrollingFrame", {
			Name = title,
			Position = UDim2.new(x, 8, 0, 28),
			Size = UDim2.new(wide, -16, 1, -28),
			ScrollBarThickness = 3,
			Parent = both,
		})
		local across = if wide == 1 then 2 else 1
		Kit.new("UIGridLayout", {
			CellSize = UDim2.new(1 / across, if across == 1 then 0 else -8, 0, 22),
			CellPadding = UDim2.fromOffset(16 * (across - 1), 2),
			Parent = scroll,
		})
		for i, word in sorted do
			local line = Kit.group({ LayoutOrder = i, Parent = scroll })
			Kit.text(string.upper(word), 16, { Size = UDim2.fromScale(1, 1), Parent = line })
			Kit.text(tostring(worth(word)), 13, {
				Size = UDim2.new(1, -6, 1, 0),
				TextXAlignment = Enum.TextXAlignment.Right,
				Theme = { TextColor3 = "quiet" },
				Parent = line,
			})
		end
		if hidden > 0 then
			local line = Kit.group({ LayoutOrder = #sorted + 1, Parent = scroll })
			Kit.text(`+ {hidden} more`, 16, {
				Size = UDim2.fromScale(1, 1),
				Theme = { TextColor3 = "quiet" },
				Parent = line,
			})
		end
		if #words == 0 and hidden == 0 then
			Kit.text("No words this time", 16, {
				Position = UDim2.new(x, 8, 0, 28),
				Size = UDim2.new(wide, -16, 0, 22),
				Theme = { TextColor3 = "quiet" },
				Parent = both,
			})
		end
	end

	local rows: number
	if theirs then
		column(0, 0.5, "You", "you", found)
		column(0.5, 0.5, "Them", "opp", theirs, theirCount)
		local listed = #theirs + if (theirCount or 0) > #theirs then 1 else 0
		rows = math.max(#found, listed, 1)
	else
		column(0, 1, "Found", "you", found)
		rows = math.max(math.ceil(#found / 2), 1)
	end

	local bottom = Kit.group({ Name = "Bottom", Size = UDim2.new(1, 0, 0, 70), Parent = panel })
	Kit.text(if theirs then "Best you both missed" else "Best you missed", 13, {
		Position = UDim2.fromOffset(8, 0),
		Theme = { TextColor3 = "quiet" },
		Parent = bottom,
	})
	Kit.text(string.upper(table.concat(missed, "  ")), 16, {
		Name = "Missed",
		Position = UDim2.fromOffset(8, 20),
		Size = UDim2.new(1, -16, 0, 48),
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = bottom,
	})
	Motion.pop(panel, 0.9)

	return panel,
		function(height: number)
			local tall = math.min(height - 80, 30 + rows * 24)
			both.Size = UDim2.new(1, 0, 0, tall)
			bottom.Position = UDim2.fromOffset(0, tall + 8)
		end
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local alive = true
	local mine = false
	local state: any = ctx.state
	local letters: string = state.letters
	local found: { string } = table.clone(state.found)
	local points = 0
	for _, word in found do
		points += Rules.points(word)
	end

	local path: { number } = {}
	local held: InputObject? = nil -- the finger or mouse button that is down
	local heldAt = Vector2.zero
	local swiped = false -- this press has moved on to a second tile
	local repeated = false -- this press is a second tap on the last tile
	local linger = 0 -- bumps whenever a new word starts, to cancel a delayed clear
	local pitch = 80

	local root = maid:add(Kit.group({ Name = "WordHunt", Parent = ctx.parent }))
	local tally = Kit.text("", 16, {
		Name = "Tally",
		FontFace = Theme.Title,
		Parent = root,
	})
	-- The right of the header: how they are doing, or in practice my points.
	local solo: boolean = state.solo == true
	local rival = Kit.text("", if solo then 16 else 13, {
		Name = if solo then "Points" else "Rival",
		TextXAlignment = Enum.TextXAlignment.Right,
		FontFace = if solo then Theme.Bold else Theme.Medium,
		Theme = { TextColor3 = if solo then "you" else "opp" },
		Parent = root,
	})
	local chip = Kit.new("Frame", {
		Name = "Word",
		AnchorPoint = Vector2.new(0.5, 0),
		Corner = 1,
		BackgroundTransparency = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})
	local spelled = Kit.text("", 20, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = chip,
	})
	local board = Kit.group({ Name = "Board", AnchorPoint = Vector2.new(0.5, 0), Parent = root })

	local tiles: { Frame } = {}
	local faces: { TextLabel } = {}
	for cell = 1, 16 do
		local column, row = (cell - 1) % 4, (cell - 1) // 4
		tiles[cell] = Kit.new("Frame", {
			Name = "Tile" .. cell,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((column + 0.5) / 4, (row + 0.5) / 4),
			Size = UDim2.new(1 / 4, -8, 1 / 4, -8),
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "card" },
			Parent = board,
		})
		Kit.key(tiles[cell])
	end

	-- Letters sit in their own layer so the trail passes under them.
	local glyphs = Kit.group({ Name = "Letters", ZIndex = 3, Parent = board })
	for cell = 1, 16 do
		faces[cell] = Kit.text(string.upper(string.sub(letters, cell, cell)), 34, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = tiles[cell].Position,
			Size = UDim2.fromScale(1 / 4, 1 / 4),
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = Theme.Title,
			Parent = glyphs,
		})
	end

	local trail = Kit.group({ Name = "Trail", ZIndex = 2, Parent = board })
	local links: { Frame } = {}
	for i = 1, 16 do
		links[i] = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0.55,
			Corner = 1,
			Visible = false,
			ZIndex = 2,
			Theme = { BackgroundColor3 = "you" },
			Parent = trail,
		})
	end

	local touch = Kit.new("TextButton", {
		Name = "Touch",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = board,
	})

	local function centre(cell: number): Vector2
		local column, row = (cell - 1) % 4, (cell - 1) // 4
		return Vector2.new((column + 0.5) * pitch, (row + 0.5) * pitch)
	end

	local function link(frame: Frame, from: Vector2, to: Vector2)
		local delta = to - from
		local middle = (from + to) / 2
		local thick = math.floor(pitch * 0.14)
		frame.Position = UDim2.fromOffset(middle.X, middle.Y)
		frame.Size = UDim2.fromOffset(delta.Magnitude + thick, thick)
		frame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		frame.Visible = true
	end

	-- What the letters so far are worth: nothing yet, new, repeated or not a word.
	local function verdict(word: string): string
		if #word < 3 then
			return "short"
		elseif table.find(found, word) then
			return "already"
		end
		return if Dictionary.has(word) then "found" else "unknown"
	end

	local TONES: { [string]: Theme.Token } = { found = "good", already = "near", unknown = "bad" }

	local function show(finger: Vector2?)
		local word = Board.spell(letters, path)
		local kind = verdict(word)
		local tone = TONES[kind]
		spelled.Text = if kind == "found"
			then `{string.upper(word)}  +{Rules.points(word)}`
			else string.upper(word)
		chip.BackgroundTransparency = if #path == 0 then 1 else 0
		Theme.bind(chip, { BackgroundColor3 = tone or "well" })
		Theme.bind(spelled, { TextColor3 = if tone then "onColor" else "text" })
		for cell = 1, 16 do
			local on = table.find(path, cell) ~= nil
			Theme.bind(tiles[cell], { BackgroundColor3 = if not on then "card" else tone or "youSoft" })
			Theme.bind(faces[cell], { TextColor3 = if on and tone then "onColor" else "text" })
		end
		for i, frame in links do
			local from, to = path[i], path[i + 1]
			if from and to then
				link(frame, centre(from), centre(to))
			elseif from and finger and held then
				link(frame, centre(from), finger)
			else
				frame.Visible = false
			end
		end
	end

	local function paintTally()
		if solo then
			tally.Text = count(#found)
			rival.Text = points .. " points"
		else
			tally.Text = `{count(#found)} · {points}`
		end
	end

	local function paintRival()
		if not solo then
			rival.Text = "Them: " .. count(state.theirCount)
		end
	end

	local function fly(word: string, gained: number)
		points += gained
		if Motion.reduced() then
			paintTally()
			return
		end
		local ghost = Kit.text(`+{gained} {string.upper(word)}`, 20, {
			Name = "Flying",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = chip.Position + UDim2.fromOffset(0, 8),
			Size = UDim2.fromOffset(220, 26),
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 6,
			Theme = { TextColor3 = "good" },
			Parent = root,
		})
		local goal = { Position = UDim2.fromOffset(50, 0), TextTransparency = 0.6, TextSize = 13 }
		Motion.to(ghost, 0.45, goal, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.45, function()
			ghost:Destroy()
			if alive then
				paintTally()
				Motion.pulse(tally, 1, 1.08)
			end
		end)
	end

	local function clear()
		table.clear(path)
		show()
	end

	local function submit()
		local word = Board.spell(letters, path)
		local kind = verdict(word)
		if kind == "short" then
			clear()
			return
		end
		if kind == "found" then
			table.insert(found, word)
			fly(word, Rules.points(word))
			Sound.play("good")
			ctx.act({ path = table.clone(path) })
		else
			Sound.play("bad")
			Motion.shake(chip)
			if kind == "already" then
				spelled.Text = "Already found"
			end
		end
		-- Leave the colours up for a moment, unless another word is started.
		local last = table.clone(path)
		table.clear(path)
		linger += 1
		local mineNow = linger
		for _, frame in links do
			frame.Visible = false
		end
		for _, cell in last do
			Motion.pop(tiles[cell], 0.92, 0.2)
		end
		task.delay(0.35, function()
			if alive and linger == mineNow then
				show()
			end
		end)
	end

	-- Adds the tile, or steps back when the finger returns to the one before.
	local function enter(cell: number)
		if #path > 1 and path[#path - 1] == cell then
			table.remove(path)
		elseif
			#path < 8
			and not table.find(path, cell)
			and (#path == 0 or Board.touching(path[#path], cell))
		then
			table.insert(path, cell)
			Motion.pop(tiles[cell], 0.93, 0.15)
			Sound.play("tap")
		else
			return
		end
		swiped = true
	end

	local function cellAt(point: Vector2): number?
		local column, row = math.floor(point.X / pitch), math.floor(point.Y / pitch)
		if column < 0 or column > 3 or row < 0 or row > 3 then
			return nil
		end
		local cell = row * 4 + column + 1
		return if (point - centre(cell)).Magnitude <= pitch * REACH then cell else nil
	end

	local function pointOf(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - board.AbsolutePosition
	end

	-- A fast swipe can jump a whole tile between events, so walk the line.
	local function moveTo(point: Vector2)
		local delta = point - heldAt
		local steps = math.max(1, math.ceil(delta.Magnitude / (pitch * 0.15)))
		for i = 1, steps do
			local cell = cellAt(heldAt + delta * (i / steps))
			if cell and cell ~= path[#path] then
				enter(cell)
			end
		end
		heldAt = point
		show(point)
	end

	local function begin(input: InputObject)
		local kind = input.UserInputType
		if
			not mine
			or state.done
			or held
			or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch)
		then
			return
		end
		local point = pointOf(input)
		local column, row = math.floor(point.X / pitch), math.floor(point.Y / pitch)
		if column < 0 or column > 3 or row < 0 or row > 3 then
			return
		end
		-- A press counts anywhere on its tile; only a passing swipe needs the centre.
		local cell = row * 4 + column + 1
		held, heldAt = input, point
		swiped, repeated = false, false
		linger += 1
		local last = path[#path]
		if cell == last then
			repeated = true
		elseif table.find(path, cell) then
			while path[#path] ~= cell do
				table.remove(path)
			end
		else
			if last and not Board.touching(last, cell) then
				table.clear(path)
			end
			if #path < 8 then
				table.insert(path, cell)
				Motion.pop(tiles[cell], 0.93, 0.15)
				Sound.play("tap")
			end
		end
		show(point)
	end

	local function follows(input: InputObject): boolean
		local current = held
		if not current then
			return false
		elseif current.UserInputType == Enum.UserInputType.Touch then
			return input == current
		end
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end

	maid:add(touch.InputBegan:Connect(begin))
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			moveTo(pointOf(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not follows(input) then
			return
		end
		moveTo(pointOf(input))
		held = nil
		-- A swipe sends on release. Taps build up until the last tile is tapped again.
		if swiped or repeated then
			submit()
		else
			show()
		end
	end))

	-- End of the match ------------------------------------------------------
	local lists: Frame? = nil
	local fit: ((number) -> ())? = nil

	local layout: () -> ()

	local function finish()
		if lists or not state.done or not state.missed then
			return
		end
		held = nil
		clear()
		board.Visible, chip.Visible, rival.Visible = false, false, false
		lists, fit = View.endLists(root, Rules.points, found, state.theirs, state.missed, state.theirCount)
		layout()
	end

	-- Layout ----------------------------------------------------------------
	function layout()
		local width, height = ctx.parent.AbsoluteSize.X, ctx.parent.AbsoluteSize.Y
		if width < 1 or height < 1 then
			return
		end
		-- The count goes above the grid and the word below it, so the grid is in the middle.
		local size = math.floor(math.min(width, height - 2 * (WORD + 4), 500))
		pitch = size / 4
		local top = math.max(0, (height - size) // 2 - HEAD - 4)
		tally.Position = UDim2.fromOffset((width - size) // 2 + 4, if lists then 0 else top)
		tally.Size = UDim2.fromOffset(size, HEAD)
		rival.Position = tally.Position
		rival.Size = UDim2.fromOffset(size - 8, HEAD)
		chip.Position = UDim2.fromOffset(width // 2, top + HEAD + 4 + size + 4)
		chip.Size = UDim2.fromOffset(math.min(260, width), WORD - 4)
		board.Position = UDim2.fromOffset(width // 2, top + HEAD + 4)
		board.Size = UDim2.fromOffset(size, size)
		for _, face in faces do
			face.TextSize = math.floor(pitch * 0.46)
		end
		if fit then
			tally.Visible = false
			fit(height)
		end
		show()
	end
	maid:add(ctx.parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	paintTally()
	paintRival()
	finish()

	local function adopt()
		found = table.clone(state.found)
		points = 0
		for _, word in found do
			points += Rules.points(word)
		end
		paintTally()
	end

	local function update(newState: any, events: { Types.Event })
		state = newState
		for _, event in events do
			if event.kind == "resync" then
				held = nil
				clear()
				adopt()
			end
		end
		-- Words show the moment they are swiped, so ours may be ahead of the
		-- server's for a while. At the end only the server's list counts.
		if state.done or #state.found > #found then
			adopt()
		end
		paintRival()
		if state.done then
			finish()
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value and held then
				held = nil
				clear()
			end
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
