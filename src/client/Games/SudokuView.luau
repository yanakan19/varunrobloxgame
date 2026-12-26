--!strict
-- Sudoku. Tap a square, then a number. What you write is drawn at once; only a
-- full grid is judged, by whoever runs the rules. The other player is a count.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Board = require(ReplicatedStorage.Shared.Games.Sudoku.Board)
local Rules = require(ReplicatedStorage.Shared.Games.Sudoku.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local SHOWN = 1.6 -- seconds wrong squares stay marked
local LARGEST = 560
local GLOW = 0.7 -- seconds a right group shines before it fades

local DIGITS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
	[Enum.KeyCode.Nine] = 9,
	[Enum.KeyCode.Zero] = 0,
	[Enum.KeyCode.Backspace] = 0,
	[Enum.KeyCode.Delete] = 0,
}
local ARROWS: { [Enum.KeyCode]: { number } } = {
	[Enum.KeyCode.Up] = { 0, -1 },
	[Enum.KeyCode.Down] = { 0, 1 },
	[Enum.KeyCode.Left] = { -1, 0 },
	[Enum.KeyCode.Right] = { 1, 0 },
}

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local size: number = state.size
	local shape = Board.shape(size)
	local alive, mine = true, false
	local grid: { number } = table.clone(state.grid)
	local pending = 0 -- squares written and not yet heard back about
	local checking = false
	local selected: number? = nil
	local wrong: { [number]: boolean } = {}
	local marks = 0 -- cancels an earlier check's marks

	local root = maid:add(Kit.group({ Name = "Sudoku", Parent = ctx.parent }))

	-- Lives are round for you and square for them, as well as blue and coral.
	local function hearts(name: string, token: Theme.Token, round: boolean): (Frame, { Frame })
		local row = Kit.group({ Name = name, Size = UDim2.fromOffset(46, 14), Parent = root })
		local pips = {}
		for i = 1, Rules.LIVES do
			local pip = Kit.new("Frame", {
				Name = "Life" .. i,
				Position = UDim2.fromOffset((i - 1) * 16 + 1, 1),
				Size = UDim2.fromOffset(12, 12),
				Corner = if round then 1 else 2,
				Theme = { BackgroundColor3 = token },
				Parent = row,
			})
			Kit.new("UIStroke", { Thickness = 2, Theme = { Color = token }, Parent = pip })
			pips[i] = pip
		end
		return row, pips
	end
	local myRow, myPips = hearts("MyLives", "you", true)
	local theirRow, theirPips = hearts("TheirLives", "opp", false)
	theirRow.Visible = not solo
	local note = Kit.text("", Theme.Size.Label, {
		Name = "Note",
		TextXAlignment = Enum.TextXAlignment.Center,
		Theme = { TextColor3 = "quiet" },
		Parent = root,
	})

	local board = Kit.new("Frame", {
		Name = "Grid",
		Theme = { BackgroundColor3 = "line" },
		Parent = root,
	})
	local cells: { TextButton } = {}
	local select: (number) -> ()
	for i = 1, size * size do
		local x, y = (i - 1) % size, (i - 1) // size
		local cell = Kit.new("TextButton", {
			Name = "Cell" .. i,
			Position = UDim2.new(x / size, 1, y / size, 1),
			Size = UDim2.new(1 / size, -1, 1 / size, -1),
			FontFace = Theme.Title,
			AutoButtonColor = false,
			Parent = board,
		})
		maid:add(cell.Activated:Connect(function()
			select(i)
		end))
		cells[i] = cell
	end
	-- Heavy lines round the boxes, the outer edge included.
	local function rule(name: string, position: UDim2, along: boolean)
		Kit.new("Frame", {
			Name = name,
			AnchorPoint = if along then Vector2.new(0, 0.5) else Vector2.new(0.5, 0),
			Position = position,
			Size = if along then UDim2.new(1, 2, 0, 3) else UDim2.new(0, 3, 1, 2),
			ZIndex = 3,
			Theme = { BackgroundColor3 = "ink" },
			Parent = board,
		})
	end
	for r = 0, size, shape.tall do
		rule("Across", UDim2.new(0, -1, r / size, 0), true)
	end
	for c = 0, size, shape.wide do
		rule("Down", UDim2.new(c / size, 0, 0, -1), false)
	end
	local veil = Kit.new("Frame", {
		Name = "Veil",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0.3,
		ZIndex = 6,
		Visible = false,
		Theme = { BackgroundColor3 = "bg" },
		Parent = board,
	})
	local verdict = Kit.text("", Theme.Size.Title, {
		Name = "Verdict",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 7,
		Parent = veil,
	})

	-- State -------------------------------------------------------------------

	local function playing(): boolean
		return mine and not state.done and state.lives > 0 and ctx.now() <= state.timeLimit
	end

	local function full(): boolean
		return not table.find(grid, 0)
	end

	local keys: { TextButton } = {}
	local erase: TextButton, check: TextButton
	local hint: TextButton? = nil

	local function paintCell(i: number)
		local cell = cells[i]
		local given = state.puzzle[i] ~= 0
		local value = grid[i]
		cell.Text = if value == 0 then "" else tostring(value)
		cell.FontFace = if given then Theme.Title else Theme.Medium
		local back: Theme.Token, ink: Theme.Token = "card", "you"
		if given then
			back, ink = "well", "text"
		end
		if wrong[i] then
			back, ink = "bad", "onColor"
		elseif selected == i then
			back, ink = "accent", "onAccent"
		end
		Theme.bind(cell, { BackgroundColor3 = back, TextColor3 = ink })
	end

	local function paint()
		for i = 1, size * size do
			paintCell(i)
		end
		local written = 0
		for i, value in grid do
			written += if value ~= 0 and state.puzzle[i] == 0 then 1 else 0
		end
		for i = 1, Rules.LIVES do
			myPips[i].BackgroundTransparency = if i <= state.lives then 0 else 1
			theirPips[i].BackgroundTransparency = if not solo and i <= state.theirLives then 0 else 1
		end
		-- Beside the grid there is only a narrow column: break the line ourselves.
		local between = if note.TextWrapped then "\n" else " "
		note.Text = if state.done
			then ""
			elseif state.lives <= 0 then "Out of lives"
			elseif checking then "Checking"
			elseif solo then `{written} of {state.blanks}{between}filled`
			else `Them:{between}{state.theirFilled} of {state.blanks}`
		Theme.bind(note, { TextColor3 = if solo or state.lives <= 0 then "quiet" else "opp" })
		veil.Visible = state.done or state.lives <= 0
		verdict.Text = if state.done then "Finished" else "Out of lives"
		local ready = playing() and full() and not checking
		check.Active = ready
		Theme.bind(check, {
			BackgroundColor3 = if ready then "accent" else "well",
			TextColor3 = if ready then "onAccent" else "quiet",
		})
	end

	-- A soft green light over one row, column or box.
	local function glow(group: { number })
		-- A group's squares are in order, so its ends are opposite corners.
		local first, last = group[1] - 1, group[#group] - 1
		local left, top = first % size, first // size
		local right, bottom = last % size + 1, last // size + 1
		local light = Kit.new("Frame", {
			Name = "Glow",
			Position = UDim2.new(left / size, 1, top / size, 1),
			Size = UDim2.new((right - left) / size, -1, (bottom - top) / size, -1),
			BackgroundTransparency = 0.65,
			Corner = 4,
			ZIndex = 4,
			Theme = { BackgroundColor3 = "good" },
			Parent = board,
		})
		local edge = Kit.new("UIStroke", { Thickness = 4, Theme = { Color = "good" }, Parent = light })
		task.delay(GLOW, function()
			if alive and light.Parent then
				Motion.to(light, 0.35, { BackgroundTransparency = 1 })
				Motion.to(edge, 0.35, { Transparency = 1 })
				task.delay(if Motion.reduced() then 0 else 0.35, function()
					light:Destroy()
				end)
			end
		end)
	end

	-- Input -------------------------------------------------------------------

	function select(i: number)
		if not playing() then
			return
		end
		selected = i
		Sound.play("tap")
		paint()
	end

	local function write(value: number)
		local i = selected
		if not i or not playing() or checking or value > size or state.puzzle[i] ~= 0 or grid[i] == value then
			return
		end
		grid[i] = value
		wrong[i] = nil
		pending += 1
		Sound.play("tap")
		ctx.act({ cell = i, value = value })
		paint()
	end

	local function submit()
		if not playing() or checking or not full() then
			return
		end
		checking = true
		ctx.act({ check = true })
		paint()
	end

	local function key(name: string, text: string, onClick: () -> ()): TextButton
		local button = Kit.new("TextButton", {
			Name = name,
			Text = text,
			FontFace = Theme.Title,
			Corner = Theme.Corner.key,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = root,
		})
		Kit.key(button)
		Motion.press(button)
		maid:add(button.Activated:Connect(onClick))
		return button
	end
	for value = 1, size do
		keys[value] = key("Key" .. value, tostring(value), function()
			write(value)
		end)
	end
	erase = key("Erase", "Erase", function()
		write(0)
	end)
	check = key("Check", "Check", submit)
	if solo then
		hint = key("Hint", "Hint", function()
			if playing() and not checking then
				ctx.act({ hint = true, cell = selected })
			end
		end)
	end

	local bound: { Enum.KeyCode } = { Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter }
	for code in DIGITS do
		table.insert(bound, code)
	end
	for code in ARROWS do
		table.insert(bound, code)
	end
	Keys.bind(maid, bound, function(code)
		if DIGITS[code] then
			write(DIGITS[code])
		elseif ARROWS[code] then
			local at = selected or 1
			local step = ARROWS[code]
			local x = math.clamp((at - 1) % size + step[1], 0, size - 1)
			local y = math.clamp((at - 1) // size + step[2], 0, size - 1)
			select(y * size + x + 1)
		else
			submit()
		end
	end)

	-- Layout ------------------------------------------------------------------

	local function put(object: GuiObject, x: number, y: number, width: number, height: number)
		object.Position = UDim2.fromOffset(math.floor(x), math.floor(y))
		object.Size = UDim2.fromOffset(math.floor(width), math.floor(height))
	end

	-- Where there is height, the buttons go under the grid. Where there is not
	-- (the smallest phones), they go beside it and the grid stays big.
	local function layout()
		local area = root.AbsoluteSize
		local width, height = area.X, area.Y
		if width < 1 or height < 1 then
			return
		end
		local gap = Theme.Gap.s
		local actions: { TextButton } = { erase, check }
		if hint then
			table.insert(actions, hint)
		end
		local beside = height < 420
		local side, left, top, digits, across
		if beside then
			digits = math.clamp(height - width + 62, 40, 46)
			side = math.min(height - digits - gap, width - 62, LARGEST)
			across = side + 6 + 56
			left, top = (width - across) / 2, (height - side - gap - digits) / 2
			local x = left + side + 6
			myRow.Position = UDim2.fromOffset(x + 5, top)
			theirRow.Position = UDim2.fromOffset(x + 5, top + 20)
			put(note, x, top + 38, 56, 34)
			local tall = math.min(46, (side - 76) / #actions - 4)
			for i, button in actions do
				put(button, x, top + side - (#actions - i + 1) * (tall + 4) + 4, 56, tall)
				button.TextSize = 14
			end
		else
			digits = 48
			side = math.min(width - 6, height - 24 - digits - 44 - gap * 3, LARGEST)
			across = side
			left = (width - side) / 2
			local y = (height - (24 + side + digits + 44 + gap * 3)) / 2
			myRow.Position = UDim2.fromOffset(left, y + 5)
			theirRow.Position = UDim2.fromOffset(left + side - 46, y + 5)
			put(note, left + 50, y, side - 100, 24)
			top = y + 24 + gap
			local each = (side - 6 * (#actions - 1)) / #actions
			for i, button in actions do
				put(button, left + (i - 1) * (each + 6), top + side + digits + gap * 2, each, 44)
				button.TextSize = 18
			end
		end
		note.TextWrapped = beside
		note.TextSize = if beside then 12 else Theme.Size.Label
		put(board, left, top, side, side)
		local text = math.floor(side / size * 0.62)
		for _, cell in cells do
			cell.TextSize = text
		end
		local each = math.min(72, (across - 4 * (size - 1)) / size)
		local start = left + (across - each * size - 4 * (size - 1)) / 2
		for value, button in keys do
			put(button, start + (value - 1) * (each + 4), top + side + gap, each, digits)
			button.TextSize = 22
		end
	end

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	Theme.watch(root, paint)
	layout()
	paint()

	local function update(value: any, events: { Types.Event })
		state = value
		ctx.state = value
		local resync = false
		for _, event in events do
			if event.kind == "resync" then
				resync = true
			elseif event.kind == "set" and event.seat == seat then
				pending = math.max(0, pending - 1)
			elseif event.kind == "right" and event.seat == seat then
				for _, group in event.groups do
					glow(group)
				end
				Sound.play("good")
			elseif event.kind == "hint" then
				grid[event.cell] = event.value
				wrong[event.cell] = nil
				selected = event.cell
				Sound.play("good")
				Motion.pop(cells[event.cell], 0.7, 0.2)
			elseif event.kind == "wrong" and event.seat == seat then
				checking = false
				selected = nil
				marks += 1
				local this = marks
				wrong = {}
				for _, i in event.cells do
					wrong[i] = true
				end
				Sound.play("bad")
				Motion.shake(board)
				task.delay(SHOWN, function()
					if alive and marks == this then
						wrong = {}
						paint()
					end
				end)
			elseif event.kind == "solved" and event.seat == seat then
				checking = false
				Sound.play("good")
				Motion.pulse(board, 1, 1.04)
			end
		end
		if resync then
			pending, checking = 0, false
		end
		if pending == 0 then
			grid = table.clone(state.grid)
		end
		if state.done then
			selected, checking = nil, false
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

return View
