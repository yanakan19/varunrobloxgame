--!strict
-- Everything is laid out in fractions of a square: dot (0, 0) sits MARGIN in from
-- the corner and dots are STEP apart.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.DotsAndBoxes.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local View = {}

local MARGIN = 0.06
local STEP = (1 - MARGIN * 2) / Rules.SIZE
local THICK = 0.028
local REACH = STEP * 0.6 -- how far from a line a tap still counts

local function at(dot: number): number
	return MARGIN + dot * STEP
end

-- The dot a line starts from (top or left end), and whether it lies flat.
local function place(line: number): (number, number, boolean)
	if line <= Rules.ACROSS then
		return (line - 1) % Rules.SIZE, (line - 1) // Rules.SIZE, true
	end
	local index = line - Rules.ACROSS - 1
	return index % (Rules.SIZE + 1), index // (Rules.SIZE + 1), false
end

-- A bar along a line, anchored at its start so that it can grow.
local function bar(line: number, thick: number, parent: Instance, props: Kit.Props): Frame
	local column, row, flat = place(line)
	local all: Kit.Props = {
		AnchorPoint = if flat then Vector2.new(0, 0.5) else Vector2.new(0.5, 0),
		Position = UDim2.fromScale(at(column), at(row)),
		Size = if flat then UDim2.fromScale(STEP, thick) else UDim2.fromScale(thick, STEP),
		Corner = 1,
		Parent = parent,
	}
	for key, value in props do
		all[key] = value
	end
	return Kit.new("Frame", all)
end

local function centred(width: number, height: number, token: Theme.Token, parent: Instance): Frame
	return Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(width, height),
		Theme = { BackgroundColor3 = token },
		Parent = parent,
	})
end

local function round(frame: Frame): Frame
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = frame })
	return frame
end

-- The line within reach of a point, ignoring lines already drawn.
local function nearest(lines: { number }, x: number, y: number): number?
	if x < 0 or x > 1 or y < 0 or y > 1 then
		return nil
	end
	local best, found = REACH, nil :: number?
	for line = 1, Rules.LINES do
		if lines[line] == 0 then
			local column, row, flat = place(line)
			local along = if flat then x else y
			local from = at(if flat then column else row)
			local dAlong = along - math.clamp(along, from, from + STEP)
			local dAcross = if flat then y - at(row) else x - at(column)
			local distance = math.sqrt(dAlong * dAlong + dAcross * dAcross)
			if distance < best then
				best, found = distance, line
			end
		end
	end
	return found
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local current = ctx.state
	local mine = false
	local predicted: number? = nil -- a line already drawn, not yet confirmed
	local lines: { number } = table.clone(ctx.state.lines)
	local drawn: { [number]: Frame } = {}
	local filled: { [number]: Frame } = {}

	local hover: Vector3? = nil -- mouse position over the board
	local press: InputObject? = nil -- finger or button being held to choose
	local point: Vector3? = nil

	local root = maid:add(Kit.group({
		Name = "DotsAndBoxes",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = ctx.parent,
	}, { Kit.square() }))
	local fills = Kit.group({ Name = "Boxes", ZIndex = 1, Parent = root })
	local guides = Kit.group({ Name = "Guides", ZIndex = 2, Parent = root })
	local strokes = Kit.group({ Name = "Lines", ZIndex = 3, Parent = root })
	local dots = Kit.group({ Name = "Dots", ZIndex = 5, Parent = root })

	local function token(seat: number): Theme.Token
		return if seat == ctx.seat then "you" else "opp"
	end

	for line = 1, Rules.LINES do
		bar(line, 0.012, guides, { Theme = { BackgroundColor3 = "line" }, BackgroundTransparency = 0.35 })
	end
	for row = 0, Rules.SIZE do
		for column = 0, Rules.SIZE do
			local dot = round(centred(0.036, 0.036, "text", dots))
			dot.Position = UDim2.fromScale(at(column), at(row))
		end
	end

	local lastDot = round(centred(0.014, 0.014, "onColor", root))
	lastDot.Name = "LastMark"
	lastDot.ZIndex = 4

	local candidate = bar(1, THICK, root, {
		Name = "Candidate",
		ZIndex = 4,
		Visible = false,
		BackgroundTransparency = 0.5,
		Theme = { BackgroundColor3 = token(ctx.seat) },
	})

	local function canPlay(): boolean
		return mine and not predicted and not current.done and current.turn == ctx.seat
	end

	local function under(position: Vector3): number?
		local size = math.max(1, root.AbsoluteSize.X)
		return nearest(
			lines,
			(position.X - root.AbsolutePosition.X) / size,
			(position.Y - root.AbsolutePosition.Y) / size
		)
	end

	local function refreshCandidate()
		local position = if press then point else hover
		local line = if position and canPlay() then under(position) else nil
		candidate.Visible = line ~= nil
		if line then
			local column, row, flat = place(line)
			candidate.AnchorPoint = if flat then Vector2.new(0, 0.5) else Vector2.new(0.5, 0)
			candidate.Position = UDim2.fromScale(at(column), at(row))
			candidate.Size = if flat then UDim2.fromScale(STEP, THICK) else UDim2.fromScale(THICK, STEP)
		end
	end

	local function mark(line: number)
		lastDot.Visible = line ~= 0
		if line ~= 0 then
			local column, row, flat = place(line)
			lastDot.Position = UDim2.fromScale(
				at(column) + (if flat then STEP / 2 else 0),
				at(row) + (if flat then 0 else STEP / 2)
			)
		end
	end

	local function drawLine(line: number, seat: number, animate: boolean)
		lines[line] = seat
		local stroke = bar(line, THICK, strokes, {
			Name = "Line" .. line,
			Theme = { BackgroundColor3 = token(seat) },
		})
		drawn[line] = stroke
		mark(line)
		if animate then
			local goal = stroke.Size
			local _, _, flat = place(line)
			stroke.Size = if flat then UDim2.fromScale(0, THICK) else UDim2.fromScale(THICK, 0)
			Motion.to(stroke, 0.18, { Size = goal })
			Sound.play("place")
		end
	end

	-- Seat 1 marks its boxes with a cross, seat 2 with a ring.
	local function emblem(box: Frame, seat: number): Frame
		local holder = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.36, 0.36),
			Parent = box,
		})
		if seat == 1 then
			for _, angle in { 45, -45 } do
				local stick = round(centred(1.15, 0.2, token(seat), holder))
				stick.Rotation = angle
			end
		else
			local outer = round(centred(0.95, 0.95, token(seat), holder))
			round(centred(0.58, 0.58, if seat == ctx.seat then "youSoft" else "oppSoft", outer))
		end
		return holder
	end

	-- `side` is which side of the box closed it (top, bottom, left, right);
	-- the colour spreads out from there.
	local function fill(box: number, seat: number, side: number?)
		local column, row = (box - 1) % Rules.SIZE, (box - 1) // Rules.SIZE
		local whole = UDim2.fromScale(STEP, STEP)
		local frame = Kit.new("Frame", {
			Name = "Box" .. box,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(at(column + 0.5), at(row + 0.5)),
			Size = whole,
			Theme = { BackgroundColor3 = if seat == ctx.seat then "youSoft" else "oppSoft" },
			Parent = fills,
		})
		filled[box] = frame
		if not side then
			emblem(frame, seat)
			return
		end
		local anchors = { Vector2.new(0.5, 0), Vector2.new(0.5, 1), Vector2.new(0, 0.5), Vector2.new(1, 0.5) }
		local anchor = anchors[side]
		frame.AnchorPoint = anchor
		frame.Position = UDim2.fromScale(at(column + anchor.X), at(row + anchor.Y))
		frame.Size = if side <= 2 then UDim2.fromScale(STEP, 0) else UDim2.fromScale(0, STEP)
		Motion.to(frame, 0.22, { Size = whole })
		Motion.pop(emblem(frame, seat), 0, 0.3)
	end

	local function redraw(state: any)
		for _, stroke in drawn do
			stroke:Destroy()
		end
		for _, box in filled do
			box:Destroy()
		end
		drawn, filled = {}, {}
		lines = table.clone(state.lines)
		for box, seat in state.boxes do
			if seat ~= 0 then
				fill(box, seat, nil)
			end
		end
		for line, seat in state.lines do
			if seat ~= 0 then
				drawLine(line, seat, false)
			end
		end
		mark(state.last)
	end

	local function play(line: number)
		if not canPlay() or lines[line] ~= 0 then
			return
		end
		predicted = line
		drawLine(line, ctx.seat, true) -- shown at once; the server confirms
		ctx.act({ line = line })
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

	local surface: TextButton = Kit.new("TextButton", {
		Name = "Surface",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = root,
	})
	local function moved(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			hover = input.Position
			refreshCandidate()
		end
	end
	surface.InputBegan:Connect(function(input: InputObject)
		moved(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			press, point = input, input.Position
			refreshCandidate()
		end
	end)
	surface.InputChanged:Connect(moved)
	surface.MouseLeave:Connect(function()
		hover = nil
		refreshCandidate()
	end)
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if pressed(input) then
			point = input.Position
			refreshCandidate()
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not pressed(input) then
			return
		end
		press, point = nil, nil
		local line = under(input.Position)
		if line then
			play(line)
		end
		refreshCandidate()
	end))

	redraw(ctx.state)

	local function update(state: any, events: { Types.Event })
		current = state
		for _, event in events do
			if event.kind == "resync" then
				predicted = nil
				redraw(state)
			elseif event.kind == "line" then
				if predicted ~= event.line or event.seat ~= ctx.seat then
					drawLine(event.line, event.seat :: number, true)
					Motion.wait(0.18)
				end
				-- The opponent's update must not forget a line of mine still unconfirmed.
				if event.seat == ctx.seat then
					predicted = nil
				end
			elseif event.kind == "box" then
				local seat = event.seat :: number
				for _, box in event.boxes do
					fill(box, seat, table.find(Rules.boxLines[box], event.line))
					Sound.play(if seat == ctx.seat then "good" else "bad")
					Motion.wait(0.14)
				end
				Motion.wait(0.08)
			end
		end
		refreshCandidate()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			refreshCandidate()
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
