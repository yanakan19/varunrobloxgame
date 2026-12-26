--!strict
-- The board is 7 squares by 6 and sits in the middle of its area. A disc waits
-- just above its column before it falls.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local LineBoard = require(script.Parent.LineBoard)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Rules = require(ReplicatedStorage.Shared.Games.FourInARow.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

local DISC = 0.8 -- of a cell
local FADED = 0.6

local function columnOf(cell: number): number
	return (cell - 1) % 7 + 1
end

local function rowOf(cell: number): number
	return (cell - 1) // 7 + 1
end

-- Row 1 is the bottom one. Row 7 is just above the board, where a disc waits.
local function centre(column: number, row: number): UDim2
	return UDim2.fromScale((column - 0.5) / 7, (6.5 - row) / 6)
end

local function sized(width: number): UDim2
	return UDim2.fromScale(width / 7, width / 6)
end

-- How solid a disc and its inner mark are.
local function fade(disc: Frame, transparency: number, seconds: number)
	local parts: { Instance } = disc:GetDescendants()
	table.insert(parts, disc)
	for _, part in parts do
		if part:IsA("Frame") then
			Motion.to(part, seconds, { BackgroundTransparency = transparency })
		end
	end
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local current = ctx.state
	local mine = false
	local predicted: number? = nil -- column of a disc already falling, not yet confirmed
	local cells: { number } = table.clone(ctx.state.cells)
	local discs: { [number]: Frame } = {}
	local stripes: { Frame } = {}
	local landsAt = 0

	local hover: number? = nil -- column under the mouse
	local press: InputObject? = nil -- finger or button being held to aim
	local aim: number? = nil

	local root = maid:add(Kit.group({
		Name = "FourInARow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = ctx.parent,
	}, { Kit.new("UIAspectRatioConstraint", { AspectRatio = 7 / 6 }) }))

	LineBoard.slab(root)
	for cell = 1, 42 do
		local column, row = columnOf(cell), rowOf(cell)
		LineBoard.circle(
			root,
			sized(0.82),
			{ Position = centre(column, row), BackgroundColor3 = LineBoard.HOLE }
		)
	end
	local layer = Kit.group({ Name = "Discs", ZIndex = 2, Parent = root })
	-- Winning bars go over the discs, joining them.
	local bars = Kit.group({ Name = "Stripes", ZIndex = 4, Parent = root })
	local lastMark, lastStroke = LineBoard.lastRing(sized(0.92), root, 3)

	local function newDisc(seat: number, position: UDim2, parent: Instance, name: string): Frame
		local style = if ctx.styles then ctx.styles[seat] else nil
		local trimmed = style ~= nil and style.discs == true
		local disc = LineBoard.disc(seat == ctx.seat, sized(DISC), parent, name, trimmed)
		disc.Position = position
		return disc
	end

	local ghost: Frame? = nil
	local ghostColumn: number? = nil

	local function canPlay(): boolean
		return mine and not predicted and not current.done and current.turn == ctx.seat
	end

	local function refreshGhost()
		local column: number? = if press then aim else hover
		if not canPlay() or (column and not Rules.landing(cells, column)) then
			column = nil
		end
		if column == ghostColumn then
			return
		end
		ghostColumn = column
		if not column then
			if ghost then
				ghost.Visible = false
			end
			return
		end
		local shown = ghost
		if not shown then
			shown = newDisc(ctx.seat, centre(column, 7), root, "Ghost")
			fade(shown, 0.3, 0)
			ghost = shown
		end
		local piece = shown :: Frame
		if piece.Visible then
			Motion.to(piece, 0.12, { Position = centre(column, 7) })
		else
			piece.Position = centre(column, 7)
			piece.Visible = true
		end
	end

	local function mark(cell: number, delay: number)
		lastMark.Visible = cell ~= 0
		if cell == 0 then
			return
		end
		lastMark.Position = centre(columnOf(cell), rowOf(cell))
		lastStroke.Transparency = 1
		Motion.to(lastStroke, 0.2, { Transparency = 0 }, nil, nil, delay)
	end

	-- Falls from above the board, faster as it goes, then hops once.
	local function drop(cell: number, seat: number)
		cells[cell] = seat
		local column, row = columnOf(cell), rowOf(cell)
		local home = centre(column, row)
		local disc = newDisc(seat, centre(column, 7), layer, "Disc" .. cell)
		discs[cell] = disc

		local fall = 0.14 * math.sqrt(7 - row) + 0.05
		local hop = if Motion.reduced() then 0 else 0.09
		local tween =
			Motion.to(disc, fall, { Position = home }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween.Completed:Once(function(status)
			if status ~= Enum.PlaybackState.Completed or not disc.Parent then
				return
			end
			Sound.play("place")
			if hop > 0 then
				local up = home - UDim2.fromScale(0, 0.16 / 6)
				local rise = Motion.to(disc, hop, { Position = up }, Enum.EasingStyle.Quad)
				rise.Completed:Once(function()
					if disc.Parent then
						Motion.to(
							disc,
							hop,
							{ Position = home },
							Enum.EasingStyle.Quad,
							Enum.EasingDirection.In
						)
					end
				end)
			end
		end)
		landsAt = os.clock() + (if Motion.reduced() then 0.08 else fall + hop * 2)
		mark(cell, fall)
	end

	-- A bar through a winning line, drawn from its first disc to its last.
	local function stripe(line: { number }, seconds: number)
		local first, last = line[1], line[#line]
		local bar, grow = LineBoard.winLine(
			bars,
			Vector2.new(columnOf(first), 7 - rowOf(first)),
			Vector2.new(columnOf(last), 7 - rowOf(last)),
			7,
			6,
			DISC
		)
		table.insert(stripes, bar)
		table.insert(stripes, bars:FindFirstChild("Under") :: Frame)
		grow(function(frame, position, size)
			Motion.to(frame, seconds, { Position = position, Size = size })
		end)
	end

	local function showWin(lines: { { number } }, animate: boolean)
		local winning: { [number]: boolean } = {}
		for _, line in lines do
			for _, cell in line do
				winning[cell] = true
			end
		end
		for cell, disc in discs do
			if not winning[cell] then
				fade(disc, FADED, if animate then 0.35 else 0)
			end
		end
		lastMark.Visible = false
		for _, line in lines do
			if animate then
				stripe(line, 0.09 * #line)
				for _, cell in line do
					Motion.pulse(discs[cell], 2, 1.16)
					Motion.wait(0.09)
				end
			else
				stripe(line, 0)
			end
		end
	end

	local function redraw(state: any)
		for _, disc in discs do
			disc:Destroy()
		end
		bars:ClearAllChildren()
		discs, stripes = {}, {}
		cells = table.clone(state.cells)
		landsAt = 0
		for cell, seat in cells do
			if seat ~= 0 then
				discs[cell] = newDisc(seat, centre(columnOf(cell), rowOf(cell)), layer, "Disc" .. cell)
			end
		end
		mark(state.last, 0)
		if #state.lines > 0 then
			showWin(state.lines, false)
		end
	end

	local function play(column: number)
		local row = Rules.landing(cells, column)
		if not canPlay() or not row then
			return
		end
		predicted = column
		refreshGhost()
		drop((row - 1) * 7 + column, ctx.seat) -- shown at once; the server confirms
		ctx.act({ column = column })
	end

	local function columnAt(x: number): number
		local across = (x - root.AbsolutePosition.X) / math.max(1, root.AbsoluteSize.X)
		return math.clamp(math.floor(across * 7) + 1, 1, 7)
	end

	-- Letting go well away from the board cancels.
	local function inside(position: Vector3): boolean
		local at, size = root.AbsolutePosition, root.AbsoluteSize
		local slack = size.X / 14
		return position.X >= at.X - slack
			and position.X <= at.X + size.X + slack
			and position.Y >= at.Y - slack
			and position.Y <= at.Y + size.Y + slack
	end

	local function pressed(input: InputObject): boolean
		local held = press
		if not held then
			return false
		end
		if held.UserInputType == Enum.UserInputType.Touch then
			return input == held
		end
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.MouseMovement
	end

	for column = 1, 7 do
		local button: TextButton = Kit.new("TextButton", {
			Name = "Column" .. column,
			Position = UDim2.fromScale((column - 1) / 7, 0),
			Size = UDim2.fromScale(1 / 7, 1),
			BackgroundTransparency = 1,
			ZIndex = 5,
			Parent = root,
		})
		local function moved(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				hover = column
				refreshGhost()
			end
		end
		button.InputBegan:Connect(function(input: InputObject)
			moved(input)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				press, aim = input, column
				refreshGhost()
			end
		end)
		button.InputChanged:Connect(moved)
		button.MouseLeave:Connect(function()
			if hover == column then
				hover = nil
				refreshGhost()
			end
		end)
	end

	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if pressed(input) then
			aim = if inside(input.Position) then columnAt(input.Position.X) else nil
			refreshGhost()
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not pressed(input) then
			return
		end
		local column = if inside(input.Position) then columnAt(input.Position.X) else nil
		press, aim = nil, nil
		if column then
			play(column)
		end
		refreshGhost()
	end))

	redraw(ctx.state)

	local function update(state: any, events: { Types.Event })
		current = state
		for _, event in events do
			if event.kind == "resync" then
				predicted = nil
				redraw(state)
			elseif event.kind == "drop" then
				if predicted ~= event.column or event.seat ~= ctx.seat then
					drop(event.cell, event.seat :: number)
				end
				-- The opponent's update must not forget a disc of mine still in flight.
				if event.seat == ctx.seat then
					predicted = nil
				end
				Motion.wait(math.max(0, landsAt - os.clock()))
			elseif event.kind == "win" then
				showWin(event.lines, true)
				Sound.play(if event.seat == ctx.seat then "good" else "bad")
				Motion.wait(0.6)
			elseif event.kind == "draw" then
				for _, disc in discs do
					fade(disc, 0.45, 0.4)
				end
				lastMark.Visible = false
				Motion.wait(0.5)
			end
		end
		refreshGhost()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			refreshGhost()
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
