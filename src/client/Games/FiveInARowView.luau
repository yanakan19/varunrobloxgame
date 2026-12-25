--!strict
-- Stones sit on the points of a 13 by 13 grid. Points are too close together to
-- tap reliably, so touch aims a ghost stone and confirms it; a mouse just clicks.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.FiveInARow.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

local SIZE = Rules.SIZE
local STEP = 1 / SIZE -- the margin round the grid is half a step
local STONE = 0.88 * STEP
local BUTTON_SPACE = 60

local function columnOf(cell: number): number
	return (cell - 1) % SIZE + 1
end

local function rowOf(cell: number): number
	return (cell - 1) // SIZE + 1
end

local function at(column: number, row: number): UDim2
	return UDim2.fromScale((column - 0.5) * STEP, (row - 0.5) * STEP)
end

local function home(cell: number): UDim2
	return at(columnOf(cell), rowOf(cell))
end

local function disc(size: number, token: Theme.Token, parent: Instance, name: string?): Frame
	return Kit.new("Frame", {
		Name = name or "Mark",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(size, size),
		Corner = 1,
		Theme = { BackgroundColor3 = token },
		Parent = parent,
	})
end

local function fade(stone: Frame, transparency: number)
	stone.BackgroundTransparency = transparency
	for _, part in stone:GetDescendants() do
		if part:IsA("Frame") then
			part.BackgroundTransparency = transparency
		end
	end
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local current = ctx.state
	local mine = false
	local board: string = ctx.state.board
	local predicted: number? = nil -- a stone shown before the server confirmed it
	local stones: { [number]: Frame } = {}
	local aim: number? = nil -- the point the ghost is on
	local press: InputObject? = nil
	local pressAt = Vector3.zero
	local nudgeFrom: number? = nil -- set while a finger drags an existing ghost
	local moved = false
	local touch = UserInputService.TouchEnabled

	local root = maid:add(Kit.group({ Name = "FiveInARow", Parent = ctx.parent }))
	local square = Kit.new("Frame", {
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Corner = 12,
		Theme = { BackgroundColor3 = "card" },
		Parent = root,
	})
	Kit.new("UIStroke", { Theme = { Color = "line" }, Parent = square })

	local function token(seat: number): Theme.Token
		return if seat == ctx.seat then "you" else "opp"
	end

	for i = 1, SIZE do
		for _, across in { true, false } do
			local along = (i - 0.5) * STEP
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = if across then UDim2.fromScale(0.5, along) else UDim2.fromScale(along, 0.5),
				Size = if across then UDim2.new(1 - STEP, 1, 0, 1) else UDim2.new(0, 1, 1 - STEP, 1),
				Theme = { BackgroundColor3 = "line" },
				Parent = square,
			})
		end
	end
	for _, point in { { 4, 4 }, { 10, 4 }, { 7, 7 }, { 4, 10 }, { 10, 10 } } do
		disc(0.22 * STEP, "quiet", square).Position = at(point[1], point[2])
	end

	local function hair(name: string): Frame
		return Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0.45,
			ZIndex = 2,
			Visible = false,
			Theme = { BackgroundColor3 = "you" },
			Parent = square,
		})
	end
	local hairX, hairY = hair("HairX"), hair("HairY")

	local layer = Kit.group({ Name = "Stones", ZIndex = 3, Parent = square })
	local overlay = Kit.group({ Name = "Overlay", ZIndex = 5, Parent = square })

	-- Seat 1 carries a ring, seat 2 a dot, so colour is never the only clue.
	local function newStone(seat: number, cell: number, parent: Instance, name: string): Frame
		local stone = disc(STONE, token(seat), parent, name)
		stone.Position = home(cell)
		if seat == 1 then
			disc(0.5, token(seat), disc(0.58, "onColor", stone))
		else
			disc(0.3, "onColor", stone)
		end
		return stone
	end

	local lastMark = Kit.group({
		Name = "LastMark",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(1.04 * STEP, 1.04 * STEP),
		ZIndex = 4,
		Visible = false,
		Parent = square,
	}, { Kit.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "text" }, Parent = lastMark })

	local ghost = newStone(ctx.seat, 1, square, "Ghost")
	ghost.ZIndex = 4
	fade(ghost, 0.35)
	ghost.Visible = false

	-- Only touch screens need the button; its space is kept so the board never jumps.
	local place: TextButton? = nil

	local function canPlay(): boolean
		return mine and not predicted and not current.done and current.turn == ctx.seat
	end

	local function refresh()
		local cell = if canPlay() and aim and Rules.open(board, aim) then aim else nil
		ghost.Visible = cell ~= nil
		hairX.Visible, hairY.Visible = cell ~= nil, cell ~= nil
		if cell then
			ghost.Position = home(cell)
			hairX.Position = UDim2.fromScale(0.5, (rowOf(cell) - 0.5) * STEP)
			hairX.Size = UDim2.new(1 - STEP, 0, 0, 2)
			hairY.Position = UDim2.fromScale((columnOf(cell) - 0.5) * STEP, 0.5)
			hairY.Size = UDim2.new(0, 2, 1 - STEP, 0)
		end
		local button = place
		if button then
			button.Text = if cell then "Place" else "Tap a point"
			Theme.bind(button, {
				BackgroundColor3 = if cell then "ink" else "well",
				TextColor3 = if cell then "onInk" else "quiet",
			})
		end
	end

	local function mark(cell: number)
		lastMark.Visible = cell ~= 0
		if cell ~= 0 then
			lastMark.Position = home(cell)
		end
	end

	-- Settles onto its point from slightly above.
	local function drop(cell: number, seat: number)
		board = Rules.place(board, cell, seat)
		local stone = newStone(seat, cell, layer, "Stone" .. cell)
		stones[cell] = stone
		stone.Position = home(cell) - UDim2.fromScale(0, 0.45 * STEP)
		Motion.to(stone, 0.2, { Position = home(cell) }, Enum.EasingStyle.Back)
		Motion.pop(stone, 1.35, 0.2)
		Sound.play("place")
		mark(cell)
	end

	local function showWin(lines: { { number } }, animate: boolean)
		local winning: { [number]: boolean } = {}
		for _, line in lines do
			for _, cell in line do
				winning[cell] = true
			end
		end
		for cell, stone in stones do
			if not winning[cell] then
				fade(stone, 0.55)
			end
		end
		lastMark.Visible = false
		for _, line in lines do
			local a, b = home(line[1]), home(line[#line])
			local dx, dy = b.X.Scale - a.X.Scale, b.Y.Scale - a.Y.Scale
			local bar = Kit.new("Frame", {
				Name = "Stripe",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = a,
				Size = UDim2.fromScale(0, 0.16 * STEP),
				Rotation = math.deg(math.atan2(dy, dx)),
				Corner = 1,
				Theme = { BackgroundColor3 = "text" },
				Parent = overlay,
			})
			Motion.to(bar, if animate then 0.4 else 0, {
				Position = a:Lerp(b, 0.5),
				Size = UDim2.fromScale(math.sqrt(dx * dx + dy * dy), 0.16 * STEP),
			})
			if animate then
				for _, cell in line do
					Motion.pulse(stones[cell], 4, 1.18)
				end
			end
		end
	end

	local function redraw(state: any)
		for _, stone in stones do
			stone:Destroy()
		end
		stones = {}
		overlay:ClearAllChildren()
		board = state.board
		for cell = 1, Rules.CELLS do
			local seat = Rules.at(board, cell)
			if seat ~= 0 then
				stones[cell] = newStone(seat, cell, layer, "Stone" .. cell)
			end
		end
		mark(state.last)
		if #state.lines > 0 then
			showWin(state.lines, false)
		end
	end

	local function play()
		local cell = aim
		if not cell or not canPlay() or not Rules.open(board, cell) then
			return
		end
		predicted = cell
		aim = nil
		drop(cell, ctx.seat)
		refresh()
		ctx.act({ cell = cell })
	end

	if touch then
		place = Kit.new("TextButton", {
			Name = "Place",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(150, 48),
			TextSize = 17,
			FontFace = Theme.Bold,
			Corner = 14,
			Parent = root,
		}) :: TextButton
		local button = place :: TextButton
		Motion.press(button)
		button.Activated:Connect(play)
	end

	-- The button goes below the board or beside it, whichever leaves the board larger.
	local function layout()
		local w, h = root.AbsoluteSize.X, root.AbsoluteSize.Y
		local button = place
		if not button then
			local side = math.min(w, h)
			square.Position = UDim2.fromScale(0.5, 0.5)
			square.Size = UDim2.fromOffset(side, side)
			return
		end
		local below = math.min(w, h - BUTTON_SPACE)
		local beside = math.min(h, w - 112)
		if below >= beside then
			local top = math.max(0, (h - below - BUTTON_SPACE) / 2)
			square.Position = UDim2.fromOffset(w / 2, top + below / 2)
			square.Size = UDim2.fromOffset(below, below)
			button.Size = UDim2.fromOffset(150, 48)
			button.Position = UDim2.fromOffset(w / 2, top + below + 34)
		else
			local left = math.max(0, (w - beside - 112) / 2)
			square.Position = UDim2.fromOffset(left + beside / 2, h / 2)
			square.Size = UDim2.fromOffset(beside, beside)
			button.Size = UDim2.fromOffset(100, 48)
			button.Position = UDim2.fromOffset(left + beside + 60, h / 2)
		end
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))

	local function pointAt(position: Vector3): (number, number)
		local x = (position.X - square.AbsolutePosition.X) / math.max(1, square.AbsoluteSize.X)
		local y = (position.Y - square.AbsolutePosition.Y) / math.max(1, square.AbsoluteSize.Y)
		return math.floor(x * SIZE) + 1, math.floor(y * SIZE) + 1
	end

	local function cellAt(position: Vector3): number?
		local column, row = pointAt(position)
		if column < 1 or column > SIZE or row < 1 or row > SIZE then
			return nil
		end
		return (row - 1) * SIZE + column
	end

	local function aimAt(cell: number?)
		if not cell or Rules.open(board, cell) then
			aim = cell
			refresh()
		end
	end

	local surface: TextButton = Kit.new("TextButton", {
		Name = "Surface",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 8,
		Parent = square,
	})

	surface.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseMovement then
			aimAt(cellAt(input.Position))
		end
		if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if not canPlay() then
			return
		end
		press, pressAt, moved, nudgeFrom = input, input.Position, false, nil
		if kind == Enum.UserInputType.Touch and aim and ghost.Visible then
			local column, row = pointAt(input.Position)
			if math.abs(column - columnOf(aim)) <= 1 and math.abs(row - rowOf(aim)) <= 1 then
				nudgeFrom = aim -- on the ghost: drag to nudge, lift to place
				return
			end
		end
		aimAt(cellAt(input.Position))
	end)
	surface.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseMovement and not press then
			aimAt(cellAt(input.Position))
		end
	end)
	surface.MouseLeave:Connect(function()
		if not press and not touch then
			aimAt(nil)
		end
	end)

	local function held(input: InputObject): boolean
		local first = press
		if not first then
			return false
		end
		if first.UserInputType == Enum.UserInputType.Touch then
			return input == first
		end
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end

	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if not held(input) then
			return
		end
		local delta = input.Position - pressAt
		moved = moved or delta.Magnitude > 8
		local from = nudgeFrom
		if from then
			if moved then
				local step = math.max(1, square.AbsoluteSize.X / SIZE)
				local column = math.clamp(columnOf(from) + math.round(delta.X / step), 1, SIZE)
				local row = math.clamp(rowOf(from) + math.round(delta.Y / step), 1, SIZE)
				aimAt((row - 1) * SIZE + column)
			end
		else
			aimAt(cellAt(input.Position))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not held(input) then
			return
		end
		local first = press :: InputObject
		local confirm: boolean
		if first.UserInputType == Enum.UserInputType.Touch then
			confirm = nudgeFrom ~= nil and not moved
		else
			local cell = cellAt(input.Position)
			confirm = cell ~= nil and cell == aim
		end
		press, nudgeFrom = nil, nil
		if confirm then
			play()
		end
	end))

	layout()
	redraw(ctx.state)
	refresh()

	local function update(state: any, events: { Types.Event })
		current = state
		for _, event in events do
			if event.kind == "resync" then
				predicted = nil
				redraw(state)
			elseif event.kind == "place" then
				if predicted ~= event.cell then
					drop(event.cell, event.seat :: number)
					Motion.wait(0.2)
				end
				if event.seat == ctx.seat then
					predicted = nil
				end
			elseif event.kind == "win" then
				showWin(event.lines, true)
				Sound.play(if event.seat == ctx.seat then "good" else "bad")
				Motion.wait(1.2)
			elseif event.kind == "draw" then
				for _, stone in stones do
					fade(stone, 0.45)
				end
				lastMark.Visible = false
			end
		end
		refresh()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			refresh()
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return View
