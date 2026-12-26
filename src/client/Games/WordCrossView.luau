--!strict
-- Word Cross: the crossword on top, the wheel of letters under it. Swipe across
-- letters and let go. Only the server knows the words, so a word fills in when it
-- answers; a word that is no word at all is turned down here at once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Types = require(ReplicatedStorage.Shared.Types)
local Dictionary = require(ReplicatedStorage.Shared.Words.Dictionary)
local Grid = require(ReplicatedStorage.Shared.Games.WordCross.Grid)
local Rules = require(ReplicatedStorage.Shared.Games.WordCross.Rules)

local View = {}

local HEAD = 22
local CHIP = 32
local GAP = 8
local MIX = 52
local HINT = "Swipe letters to make words"
-- Below this the grid needs the height: the header moves beside the wheel.
local SHORT = 400

type Cell = { frame: Frame, label: TextLabel, stroke: UIStroke, corner: UICorner }

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local alive = true
	local mine = false
	local state: any = ctx.state
	local solo: boolean = state.solo == true

	local shown: any = nil -- the grid on screen
	local filled: { [number]: boolean } = {} -- slots already written in
	local sent: { [string]: boolean } = {} -- words away or answered on this grid
	local clearing = false -- the finished grid is still being admired
	local path: { number } = {} -- wheel letters, by their place in `letters`
	local spot: { number } = {} -- where on the wheel each letter sits
	local held: InputObject? = nil
	local heldAt = Vector2.zero
	local linger = 0 -- bumps whenever the chip is rewritten

	local diameter, tile, cellSize = 200, 52, 32

	local root = maid:add(Kit.group({ Name = "WordCross", Parent = ctx.parent }))
	local title = Kit.text("", 16, { Name = "Grid", FontFace = Theme.Title, Parent = root })
	local side = Kit.text("", if solo then 16 else 13, {
		Name = if solo then "Points" else "Rival",
		TextXAlignment = Enum.TextXAlignment.Right,
		FontFace = if solo then Theme.Bold else Theme.Medium,
		Theme = { TextColor3 = if solo then "you" else "opp" },
		Parent = root,
	})
	local board = Kit.group({ Name = "Board", AnchorPoint = Vector2.new(0.5, 0.5), Parent = root })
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
	local wheel = Kit.new("Frame", {
		Name = "Wheel",
		AnchorPoint = Vector2.new(0.5, 0),
		Corner = 1,
		Theme = { BackgroundColor3 = "well" },
		Parent = root,
	})

	-- The chip -----------------------------------------------------------------
	local function say(text: string, tone: Theme.Token?, quiet: boolean?)
		linger += 1
		spelled.Text = text
		spelled.TextSize = if quiet then 14 else 20
		chip.BackgroundTransparency = if tone then 0 else 1
		Theme.bind(chip, { BackgroundColor3 = tone or "well" })
		Theme.bind(spelled, {
			TextColor3 = if quiet
				then "quiet"
				elseif tone == nil or tone == "youSoft" then "text"
				else "onColor",
		})
	end

	-- A verdict stays up briefly, unless something else is written first.
	local function flash(text: string, tone: Theme.Token)
		say(text, tone)
		local mineNow = linger
		task.delay(1.1, function()
			if alive and linger == mineNow then
				say("")
			end
		end)
	end

	-- The crossword ------------------------------------------------------------
	local cells: { [number]: Cell } = {} -- by y * 64 + x
	local pool: { Cell } = {}
	local used = 0

	local function square(): Cell
		used += 1
		local cell = pool[used]
		if not cell then
			local frame = Kit.new("Frame", { Parent = board })
			local corner = Kit.new("UICorner", { Parent = frame })
			local stroke =
				Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "quiet" }, Parent = frame })
			local label = Kit.text("", 20, {
				Size = UDim2.fromScale(1, 1),
				TextXAlignment = Enum.TextXAlignment.Center,
				TextTruncate = Enum.TextTruncate.None,
				FontFace = Theme.Title,
				Parent = frame,
			})
			cell = { frame = frame, label = label, stroke = stroke, corner = corner }
			pool[used] = cell
		end
		cell.frame.Visible = true
		return cell
	end

	local function keyOf(slot: any, i: number): number
		local x = slot.x + (if slot.down then 0 else i - 1)
		local y = slot.y + (if slot.down then i - 1 else 0)
		return y * 64 + x
	end

	local function paintCell(cell: Cell, letter: string?)
		cell.label.Text = string.upper(letter or "")
		cell.stroke.Enabled = letter == nil
		Theme.bind(cell.frame, { BackgroundColor3 = if letter then "you" else "card" })
		Theme.bind(cell.label, { TextColor3 = if letter then "onColor" else "text" })
	end

	local function placeBoard()
		if not shown then
			return
		end
		board.Size = UDim2.fromOffset(shown.cols * cellSize, shown.rows * cellSize)
		for key, cell in cells do
			local x, y = key % 64, key // 64
			-- A thinner gap on a short screen leaves more square.
			local gap = if ctx.parent.AbsoluteSize.Y < SHORT then 1 else 3
			cell.frame.Position = UDim2.fromOffset((x - 1) * cellSize, (y - 1) * cellSize)
			cell.frame.Size = UDim2.fromOffset(cellSize - gap, cellSize - gap)
			-- Small squares stay square, with letters that fill them.
			cell.corner.CornerRadius = UDim.new(0, math.min(6, cellSize // 5))
			cell.label.TextSize = math.floor(cellSize * (if cellSize < 22 then 0.68 else 0.56))
		end
	end

	local function write(number: number, word: string, pop: boolean)
		filled[number] = true
		sent[word] = true
		local slot = shown.slots[number]
		for i = 1, slot.len do
			local cell = cells[keyOf(slot, i)]
			paintCell(cell, string.sub(word, i, i))
			if pop then
				Motion.pop(cell.frame, 0.7, 0.25)
			end
		end
	end

	-- The wheel ----------------------------------------------------------------
	local faces: { Frame } = {}
	local glyphs: { TextLabel } = {}
	local links: { Frame } = {}
	for i = 1, 7 do
		links[i] = Kit.new("Frame", {
			Name = "Link" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0.4,
			Corner = 1,
			Visible = false,
			Theme = { BackgroundColor3 = "you" },
			Parent = wheel,
		})
	end
	for i = 1, 7 do
		faces[i] = Kit.new("Frame", {
			Name = "Letter" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Corner = 1,
			ZIndex = 2,
			Theme = { BackgroundColor3 = "card" },
			Parent = wheel,
		})
		Kit.key(faces[i])
		glyphs[i] = Kit.text("", 28, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			FontFace = Theme.Title,
			ZIndex = 3,
			Parent = faces[i],
		})
	end
	local touch = Kit.new("TextButton", {
		Name = "Touch",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
		Parent = wheel,
	})

	local function centre(at: number): Vector2
		local angle = (spot[at] - 1) / #shown.letters * math.pi * 2 - math.pi / 2
		local radius = diameter / 2 - tile / 2 - 3
		return Vector2.new(diameter / 2 + math.cos(angle) * radius, diameter / 2 + math.sin(angle) * radius)
	end

	local function placeWheel(animate: boolean)
		if not shown then
			return
		end
		for i = 1, #shown.letters do
			local at = centre(i)
			local position = UDim2.fromOffset(at.X, at.Y)
			faces[i].Size = UDim2.fromOffset(tile, tile)
			glyphs[i].TextSize = math.floor(tile * 0.54)
			if animate then
				Motion.to(faces[i], 0.2, { Position = position })
			else
				faces[i].Position = position
			end
		end
	end

	local function link(frame: Frame, from: Vector2, to: Vector2)
		local delta = to - from
		local middle = (from + to) / 2
		frame.Position = UDim2.fromOffset(middle.X, middle.Y)
		frame.Size = UDim2.fromOffset(delta.Magnitude + 8, 8)
		frame.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		frame.Visible = true
	end

	local function paintPath(finger: Vector2?)
		for i = 1, 7 do
			local on = table.find(path, i) ~= nil
			Theme.bind(faces[i], { BackgroundColor3 = if on then "you" else "card" })
			Theme.bind(glyphs[i], { TextColor3 = if on then "onColor" else "text" })
			local from, to = path[i], path[i + 1]
			if from and to then
				link(links[i], centre(from), centre(to))
			elseif from and finger then
				link(links[i], centre(from), finger)
			else
				links[i].Visible = false
			end
		end
	end

	local function drop()
		held = nil
		table.clear(path)
		paintPath()
	end

	-- Header -------------------------------------------------------------------
	local function paintHead()
		local short = ctx.parent.AbsoluteSize.Y < SHORT
		title.Text = "Grid " .. shown.grid
		if solo then
			side.Text = state.score[ctx.seat] .. (if short then "\npoints" else " points")
		else
			local them = state.them
			side.Text = if short
				then `Them\ngrid {them.grid}\n{them.filled} of {them.of}`
				else `Them: grid {them.grid}, {them.filled} of {them.of}`
		end
	end

	-- Draws the grid in `state` from nothing.
	local layout: () -> ()
	local function build()
		drop()
		for _, cell in pool do
			cell.frame.Visible = false
		end
		table.clear(cells)
		table.clear(filled)
		table.clear(sent)
		used = 0
		shown = state
		for _, slot in shown.slots do
			for i = 1, slot.len do
				local key = keyOf(slot, i)
				if not cells[key] then
					cells[key] = square()
					paintCell(cells[key])
				end
			end
		end
		for number, slot in shown.slots do
			if slot.word then
				write(number, slot.word, false)
			end
		end
		for _, word in shown.bonus do
			sent[word] = true
		end
		for i = 1, 7 do
			faces[i].Visible = i <= #shown.letters
			glyphs[i].Text = string.upper(string.sub(shown.letters, i, i))
			spot[i] = i
		end
		paintHead()
		layout()
	end

	local mix = Kit.button("Mix", "plain", function()
		if not mine or held or clearing or state.done then
			return
		end
		local random = Random.new()
		for i = #shown.letters, 2, -1 do
			local j = random:NextInteger(1, i)
			spot[i], spot[j] = spot[j], spot[i]
		end
		Sound.play("tap")
		placeWheel(true)
	end, { Name = "Mix", Size = UDim2.fromOffset(MIX, 44), TextSize = 16, Parent = root })

	-- Input --------------------------------------------------------------------
	local function letterAt(point: Vector2, reach: number): number?
		for i = 1, #shown.letters do
			if (point - centre(i)).Magnitude <= tile * reach then
				return i
			end
		end
		return nil
	end

	local function word(): string
		return Rules.spell(shown.letters, path)
	end

	local function showWord()
		say(string.upper(word()), "youSoft")
	end

	-- Adds the letter, or steps back when the finger returns to the one before.
	local function enter(at: number)
		if #path > 1 and path[#path - 1] == at then
			table.remove(path)
		elseif not table.find(path, at) then
			table.insert(path, at)
			Motion.pop(faces[at], 0.9, 0.15)
			Sound.play("tap")
		else
			return
		end
		showWord()
	end

	local function submit()
		local text = word()
		if #path < 3 then
			say("Three letters or more", nil, true)
		elseif sent[text] then
			flash("Already found", "near")
			Sound.play("bad")
			Motion.shake(chip)
		elseif not Dictionary.has(text) then
			flash("Not a word", "bad")
			Sound.play("bad")
			Motion.shake(chip)
		else
			sent[text] = true
			say(string.upper(text), "youSoft")
			ctx.act({ grid = shown.grid, path = table.clone(path) })
		end
		drop()
	end

	local function pointOf(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - wheel.AbsolutePosition
	end

	-- A fast swipe can jump a letter between events, so walk the line.
	local function moveTo(point: Vector2)
		local delta = point - heldAt
		local steps = math.max(1, math.ceil(delta.Magnitude / (tile * 0.2)))
		for i = 1, steps do
			local at = letterAt(heldAt + delta * (i / steps), 0.5)
			if at and at ~= path[#path] then
				enter(at)
			end
		end
		heldAt = point
		paintPath(point)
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

	maid:add(touch.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if
			not mine
			or state.done
			or clearing
			or held
			or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch)
		then
			return
		end
		local point = pointOf(input)
		local at = letterAt(point, 0.65)
		if at then
			held, heldAt = input, point
			enter(at)
			paintPath(point)
		end
	end))
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			moveTo(pointOf(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			moveTo(pointOf(input))
			submit()
		end
	end))

	-- Layout -------------------------------------------------------------------
	function layout()
		local width, height = ctx.parent.AbsoluteSize.X, ctx.parent.AbsoluteSize.Y
		if width < 1 or height < 1 or not shown then
			return
		end
		local short = height < SHORT
		-- No smaller than keeps the letters 44 px and apart.
		local least = if #shown.letters > 6 then 152 else 140
		diameter = math.floor(math.clamp(math.min(height * 0.48, width - 2 * (MIX + 6)), least, 270))
		tile = math.floor(math.clamp(diameter * 0.27, 44, 64))
		local wide = math.min(width, 520)
		local left = (width - wide) // 2
		-- On a short screen there is the word's line, the grid and the wheel, and
		-- the header stands in the two spaces beside the wheel.
		local line = if short then 22 else HEAD + CHIP + 3 * GAP
		local room = height - line - diameter
		-- Sized for the biggest grid there can be across, so squares rarely change.
		cellSize = math.floor(math.min(wide / math.max(shown.cols, 7), room / Grid.ROWS, 48))
		-- Any spare height is shared above and below, so it all stays together.
		local tall = math.min(room, cellSize * Grid.ROWS)
		local top = math.max(0, (room - tall) // 2)
		local boardTop = top + (if short then 22 else HEAD + GAP)
		local wheelTop = boardTop + tall + (if short then 0 else CHIP + 2 * GAP)
		local beside = (width - diameter) // 2
		board.Position = UDim2.fromOffset(width // 2, boardTop + tall // 2)
		chip.Position = UDim2.fromOffset(width // 2, if short then top else boardTop + tall + GAP)
		chip.Size = UDim2.fromOffset(math.min(250, width), if short then 22 else CHIP)
		wheel.Position = UDim2.fromOffset(width // 2, wheelTop)
		wheel.Size = UDim2.fromOffset(diameter, diameter)
		if short then
			title.Position = UDim2.fromOffset(0, wheelTop + 4)
			title.Size = UDim2.fromOffset(beside, HEAD)
			side.Position = UDim2.fromOffset(width - beside, wheelTop + 4)
			side.Size = UDim2.fromOffset(beside, 60)
		else
			title.Position = UDim2.fromOffset(left + 4, top)
			title.Size = UDim2.fromOffset(wide * 0.35, HEAD)
			side.Position = UDim2.fromOffset(left + wide * 0.35, top)
			side.Size = UDim2.fromOffset(wide * 0.65 - 4, HEAD)
		end
		side.TextWrapped = short
		mix.Position =
			UDim2.fromOffset(math.max(0, width // 2 - diameter // 2 - MIX - 6), wheelTop + diameter - 46)
		paintHead()
		placeBoard()
		placeWheel(false)
		paintPath()
	end

	maid:add(ctx.parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	build()
	say(HINT, nil, true)

	local function update(newState: any, events: { Types.Event })
		state = newState
		for _, event in events do
			if event.kind == "resync" then
				build()
				say("")
			elseif event.kind == "grid" then
				Sound.play("good")
				if not filled[event.slot :: number] then
					write(event.slot :: number, event.word :: string, true)
				end
				if event.cleared then
					say(`Grid done! +{(event.points :: number) + (event.cleared :: number)}`, "good")
					clearing = true
					drop()
					task.wait(1)
					clearing = false
					if not alive then
						return
					end
					build()
					say("")
				else
					flash(`{string.upper(event.word :: string)} +{event.points :: number}`, "good")
				end
			elseif event.kind == "bonus" then
				Sound.play("good")
				flash(`Bonus word +{event.points :: number}`, "near")
			elseif event.kind == "already" then
				flash("Already found", "near")
			elseif event.kind == "unknown" then
				flash("Not a word", "bad")
			end
		end
		if state.grid ~= shown.grid then
			build()
		else
			for number, slot in state.slots do
				if slot.word and not filled[number] then
					write(number, slot.word, false)
				end
			end
		end
		paintHead()
		if state.done then
			drop()
			mix.Visible = false
		end
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value and held then
				drop()
			end
		end,
		destroy = function()
			alive = false
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
