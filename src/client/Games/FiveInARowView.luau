--!strict
-- Stones sit on the points of a 13 by 13 grid. A tap or click places at once. A
-- finger that holds or drags lifts a ghost stone above itself to aim with, and
-- letting go places it where the ghost is; sliding off the board cancels.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LineBoard = require(script.Parent.LineBoard)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Rules = require(ReplicatedStorage.Shared.Games.FiveInARow.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

local SIZE = Rules.SIZE
local STEP = 1 / SIZE -- the margin round the grid is half a step
local HOLD = 0.25 -- seconds before a still finger starts aiming
local SLOP = 16 -- px a finger may wander and still be a tap
local LIFT, LEAST_LIFT = 2, 52 -- the ghost rides this many points (or px) above
-- How far, in points, the pointer goes from the ghost before the ghost follows:
-- more than half, so a finger rolling as it lifts does not move the stone.
local STICK = 0.65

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

local function sized(cells: number): UDim2
	return UDim2.fromScale(cells * STEP, cells * STEP)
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
	local lifted = false -- the ghost is above the finger
	local touch = UserInputService.TouchEnabled

	local root = maid:add(Kit.group({ Name = "FiveInARow", Parent = ctx.parent }))
	local square = LineBoard.slab(root)

	for i = 1, SIZE do
		for _, across in { true, false } do
			local along = (i - 0.5) * STEP
			Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = if across then UDim2.fromScale(0.5, along) else UDim2.fromScale(along, 0.5),
				Size = if across then UDim2.new(1 - STEP, 1, 0, 1) else UDim2.new(0, 1, 1 - STEP, 1),
				BackgroundColor3 = LineBoard.GRID,
				Parent = square,
			})
		end
	end
	for _, point in { { 4, 4 }, { 10, 4 }, { 7, 7 }, { 4, 10 }, { 10, 10 } } do
		LineBoard.circle(square, sized(0.24), {
			Position = at(point[1], point[2]),
			BackgroundColor3 = LineBoard.STAR,
		})
	end

	local function hair(name: string): Frame
		return Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 0.45,
			ZIndex = 2,
			Visible = false,
			BackgroundColor3 = LineBoard.STAR,
			Parent = square,
		})
	end
	local hairX, hairY = hair("HairX"), hair("HairY")

	local layer = Kit.group({ Name = "Stones", ZIndex = 3, Parent = square })
	local overlay = Kit.group({ Name = "Overlay", ZIndex = 5, Parent = square })

	local function newStone(seat: number, cell: number, parent: Instance, name: string): Frame
		local stone = LineBoard.disc(seat == ctx.seat, sized(0.88), parent, name)
		stone.Position = home(cell)
		return stone
	end

	local lastMark = LineBoard.lastRing(sized(1.02), square, 4)

	local ghost = newStone(ctx.seat, 1, square, "Ghost")
	ghost.ZIndex = 4
	fade(ghost, 0.35)
	ghost.Visible = false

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
			local first, last = line[1], line[#line]
			local _, grow = LineBoard.winLine(
				overlay,
				Vector2.new(columnOf(first), rowOf(first)),
				Vector2.new(columnOf(last), rowOf(last)),
				SIZE,
				SIZE,
				0.88
			)
			grow(function(frame, position, size)
				Motion.to(frame, if animate then 0.4 else 0, { Position = position, Size = size })
			end)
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

	-- A square in the middle of the area.
	local function layout()
		local side = math.min(root.AbsoluteSize.X, root.AbsoluteSize.Y)
		square.Size = UDim2.fromOffset(side, side)
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))

	-- A screen position in grid units: point (column, row) is the middle of its unit.
	local function units(position: Vector3): (number, number)
		local x = (position.X - square.AbsolutePosition.X) / math.max(1, square.AbsoluteSize.X)
		local y = (position.Y - square.AbsolutePosition.Y) / math.max(1, square.AbsoluteSize.Y)
		return x * SIZE, y * SIZE
	end

	local function cellOf(x: number, y: number): number?
		local column, row = math.floor(x) + 1, math.floor(y) + 1
		if column < 1 or column > SIZE or row < 1 or row > SIZE then
			return nil
		end
		return (row - 1) * SIZE + column
	end

	local function cellAt(position: Vector3): number?
		return cellOf(units(position))
	end

	local function aimAt(cell: number?)
		if not cell or Rules.open(board, cell) then
			aim = cell
			refresh()
		end
	end

	-- Moves the ghost to follow the press, above a finger that is aiming.
	local function follow(position: Vector3)
		local x, y = units(position)
		if lifted then
			y -= math.max(LIFT, LEAST_LIFT * SIZE / math.max(1, square.AbsoluteSize.Y))
		end
		local now = aim
		if now and math.abs(x - columnOf(now) + 0.5) < STICK and math.abs(y - rowOf(now) + 0.5) < STICK then
			return
		end
		aimAt(cellOf(x, y))
	end

	local function lift(position: Vector3)
		lifted = true
		aim = nil
		follow(position)
		refresh()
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
		if kind == Enum.UserInputType.MouseMovement and not press then
			aimAt(cellAt(input.Position))
		end
		if kind ~= Enum.UserInputType.Touch and kind ~= Enum.UserInputType.MouseButton1 then
			return
		end
		if press or not canPlay() then
			return
		end
		press, pressAt, lifted = input, input.Position, false
		aim = nil
		aimAt(cellAt(input.Position))
		refresh()
		if kind == Enum.UserInputType.Touch then
			task.delay(HOLD, function()
				if press == input and not lifted then
					lift(pressAt)
				end
			end)
		end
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
		if (press :: InputObject).UserInputType ~= Enum.UserInputType.Touch then
			if cellAt(input.Position) then
				follow(input.Position)
			else
				aimAt(nil)
			end
		elseif lifted then
			follow(input.Position)
		elseif (input.Position - pressAt).Magnitude > SLOP then
			lift(input.Position)
		end
	end))
	-- The stone goes where the ghost was, not where the release happened to be.
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not held(input) then
			return
		end
		press, lifted = nil, false
		if input.UserInputState ~= Enum.UserInputState.Cancel then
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

return require(script.Parent.RoundRestart)(View)
