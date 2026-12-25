--!strict
-- Filler: the board, turned so your corner is always bottom left, and six colour
-- buttons. Each area is one solid blob with an outline in its owner's colour.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.Filler.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

-- The one place with raw colours: the game needs six that Theme does not have, the
-- same in both themes. The "Colour-blind symbols" setting adds a shape to each,
-- so colour is never the only clue. `ink` marks a shape drawn dark rather than white.
type Paint = { colour: Color3, ink: boolean, shape: string }
local PALETTE: { Paint } = {
	{ colour = Color3.fromHex("FF2D46"), ink = false, shape = "disc" },
	{ colour = Color3.fromHex("FF8A00"), ink = true, shape = "diamond" },
	{ colour = Color3.fromHex("FFE000"), ink = true, shape = "square" },
	{ colour = Color3.fromHex("1FCB3C"), ink = true, shape = "ring" },
	{ colour = Color3.fromHex("1FC4FF"), ink = true, shape = "plus" },
	{ colour = Color3.fromHex("A23BFF"), ink = false, shape = "bars" },
}
local DARK_INK, PALE_INK = Color3.fromHex("14171C"), Color3.fromHex("FFFFFF")
local TRAY = Color3.fromHex("160E36")
local MINE, THEIRS = Color3.fromHex("1F6FFF"), Color3.fromHex("FF6A5C")

local KEYS = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
}

local W, H, CELLS = Rules.WIDTH, Rules.HEIGHT, Rules.CELLS
local BUTTON, GAP, EDGE = 52, 8, 6
-- The buttons may use this much under the area before the board gives way. A wide
-- screen leaves less.
local ROOM_BELOW, ROOM_WIDE = 44, 16

local View = {}

type Tile = { frame: Frame, shape: Frame, marks: { GuiObject }, strokes: { UIStroke }, paint: number }

-- A small mark made of frames, filling `holder`.
local function shape(holder: Frame): ({ GuiObject }, { UIStroke })
	local marks: { GuiObject } = {}
	local strokes: { UIStroke } = {}
	local function part(x: number, y: number, w: number, h: number, round: number?, turn: number?): Frame
		local frame = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(w, h),
			Rotation = turn or 0,
			Corner = round,
			ZIndex = 2,
			Parent = holder,
		})
		table.insert(marks, frame)
		return frame
	end
	local kind = holder:GetAttribute("Shape")
	if kind == "disc" then
		part(0.5, 0.5, 0.86, 0.86, 1)
	elseif kind == "diamond" then
		part(0.5, 0.5, 0.68, 0.68, nil, 45)
	elseif kind == "square" then
		part(0.5, 0.5, 0.74, 0.74)
	elseif kind == "ring" then
		local ring = part(0.5, 0.5, 0.64, 0.64, 1)
		ring.BackgroundTransparency = 1
		marks[1] = nil
		table.insert(strokes, Kit.new("UIStroke", { Thickness = 2.5, Parent = ring }))
	elseif kind == "plus" then
		part(0.5, 0.5, 0.96, 0.3)
		part(0.5, 0.5, 0.3, 0.96)
	else
		part(0.5, 0.28, 0.9, 0.24)
		part(0.5, 0.72, 0.9, 0.24)
	end
	return marks, strokes
end

local function tint(marks: { GuiObject }, strokes: { UIStroke }, index: number, fade: number)
	local colour = if PALETTE[index].ink then DARK_INK else PALE_INK
	for _, mark in marks do
		local frame = mark :: Frame
		frame.BackgroundColor3 = colour
		frame.BackgroundTransparency = fade
	end
	for _, stroke in strokes do
		stroke.Color = colour
		stroke.Transparency = fade
	end
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local me: number = ctx.seat
	local state: any = ctx.state
	local mine = false
	local predicted: number? = nil -- a colour already drawn, waiting to be confirmed
	local cells: { number } = table.clone(state.cells)
	local owner: { number } = table.clone(state.owner)
	local colour: { number } = table.clone(state.colour)
	local cellSize = 40
	local symbols = ctx.colourBlind == true

	-- Seat 2 sees the board turned half way round.
	local function spot(cell: number): (number, number)
		local shown = if me == 2 then CELLS + 1 - cell else cell
		return (shown - 1) % W, (shown - 1) // W
	end

	local root = maid:add(Kit.group({ Name = "Filler", Parent = ctx.parent }))

	local board = Kit.new("Frame", {
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Corner = 20,
		BackgroundColor3 = TRAY,
		Parent = root,
	})
	-- The tiles, a little in from the board's edge.
	local field = Kit.group({
		Name = "Field",
		Position = UDim2.fromOffset(EDGE, EDGE),
		Size = UDim2.new(1, -2 * EDGE, 1, -2 * EDGE),
		Parent = board,
	})
	local outlines = Kit.group({ Name = "Outlines", ZIndex = 4, Parent = field })
	local tiles: { Tile } = {}
	for cell = 1, CELLS do
		local x, y = spot(cell)
		local frame = Kit.new("Frame", {
			Name = "Tile" .. cell,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale((x + 0.5) / W, (y + 0.5) / H),
			Parent = field,
		}, { Kit.new("UICorner", { CornerRadius = UDim.new(0, 0) }) })
		local holder = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.34, 0.34),
			ZIndex = 2,
			Parent = frame,
		})
		tiles[cell] = { frame = frame, shape = holder, marks = {}, strokes = {}, paint = 0 }
	end

	-- A tile takes its colour and shape. Held tiles meet edge to edge, free ones sit apart.
	local function dress(cell: number)
		local tile = tiles[cell]
		local held = owner[cell] ~= 0
		local index = cells[cell]
		if symbols and tile.paint ~= index then
			tile.paint = index
			tile.shape:ClearAllChildren()
			tile.shape:SetAttribute("Shape", PALETTE[index].shape)
			tile.marks, tile.strokes = shape(tile.shape)
		end
		tile.frame.Size = if held then UDim2.fromScale(1 / W, 1 / H) else UDim2.new(1 / W, -4, 1 / H, -4)
		local corner = tile.frame:FindFirstChildOfClass("UICorner") :: UICorner
		corner.CornerRadius = UDim.new(0, if held then 0 else math.floor(cellSize * 0.18))
		tint(tile.marks, tile.strokes, index, if held then 0.55 else 0.15)
	end

	-- A side of a held tile gets a line when the tile beyond it is not the same player's.
	local function outline()
		outlines:ClearAllChildren()
		local thick = math.max(6, math.floor(cellSize * 0.2))
		for cell = 1, CELLS do
			local seat = owner[cell]
			if seat == 0 then
				continue
			end
			local x, y = spot(cell)
			for _, side in { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } do
				local dx, dy = side[1], side[2]
				local nx, ny = x + dx, y + dy
				if nx >= 0 and nx < W and ny >= 0 and ny < H then
					local shown = ny * W + nx + 1
					if owner[if me == 2 then CELLS + 1 - shown else shown] == seat then
						continue
					end
				end
				local flat = dy ~= 0
				local at = UDim2.fromScale((x + 0.5 + dx / 2) / W, (y + 0.5 + dy / 2) / H)
				local function line(width: number, colour: Color3, length: number, zindex: number)
					Kit.new("Frame", {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = at,
						Size = if flat
							then UDim2.new(length / W, width, 0, width)
							else UDim2.new(0, width, length / H, width),
						Corner = 1,
						ZIndex = zindex,
						BackgroundColor3 = colour,
						Parent = outlines,
					})
				end
				line(thick, PALE_INK, 1, 4)
				-- With symbols on, theirs is dashed as well as a different colour.
				local colour = if seat == me then MINE else THEIRS
				line(thick // 2, colour, if symbols and seat ~= me then 0.5 else 1, 5)
			end
		end
	end

	-- Buttons.
	local row = Kit.group({ Name = "Colours", AnchorPoint = Vector2.new(0.5, 0), Parent = root })
	type Choice = { button: TextButton, marks: { GuiObject }, strokes: { UIStroke } }
	local choices: { Choice } = {}
	local choose: (number) -> ()
	local slots: { Frame } = {}
	for i = 1, Rules.COLOURS do
		local slot = Kit.group({ Parent = row })
		slots[i] = slot
		local button = Kit.new("TextButton", {
			Name = "Colour" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -4, 1, -4),
			Corner = 16,
			BackgroundColor3 = PALETTE[i].colour,
			Parent = slot,
		})
		Motion.press(button)
		Kit.outline(button)
		local holder = Kit.group({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.4, 0.4),
			Parent = button,
		}, { Kit.square() })
		holder:SetAttribute("Shape", PALETTE[i].shape)
		local marks: { GuiObject }, strokes: { UIStroke } = {}, {}
		if symbols then
			marks, strokes = shape(holder)
		end
		choices[i] = { button = button, marks = marks, strokes = strokes }
		button.Activated:Connect(function()
			choose(i)
		end)
	end

	-- The two colours in use are faded out.
	local function buttons()
		for i, choice in choices do
			local used = colour[me] == i or colour[3 - me] == i
			local faded = if used then 0.75 elseif mine then 0 else 0.35
			choice.button.Active = not used
			choice.button.BackgroundTransparency = faded
			tint(choice.marks, choice.strokes, i, faded)
		end
	end

	local function redraw()
		for cell = 1, CELLS do
			tiles[cell].paint = 0
			tiles[cell].frame.BackgroundColor3 = PALETTE[cells[cell]].colour
			tiles[cell].frame.BackgroundTransparency = 0
			dress(cell)
		end
		outline()
		buttons()
	end

	local function sync()
		cells, owner, colour = table.clone(state.cells), table.clone(state.owner), table.clone(state.colour)
		redraw()
	end

	local function floating(gained: { number }, seat: number)
		if #gained == 0 then
			return
		end
		local x, y = 0, 0
		for _, cell in gained do
			local cx, cy = spot(cell)
			x += cx + 0.5
			y += cy + 0.5
		end
		local at =
			UDim2.fromScale(math.clamp(x / #gained / W, 0.1, 0.9), math.clamp(y / #gained / H, 0.15, 0.9))
		local label = Kit.text("+" .. #gained, 28, {
			Name = "Gain",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = at,
			Size = UDim2.fromOffset(56, 34),
			BackgroundTransparency = 0,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 8,
			Theme = { TextColor3 = "onColor", BackgroundColor3 = if seat == me then "you" else "opp" },
			Parent = field,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = label })
		Motion.pop(label, 0.4)
		Motion.to(label, 0.9, { Position = at - UDim2.fromOffset(0, 26) }, Enum.EasingStyle.Sine)
		task.delay(0.9, label.Destroy, label)
	end

	-- The new colour spreads outward from the player's corner through their area.
	local function ripple(seat: number, index: number)
		local gained = Rules.gains(cells, owner, seat, index)
		for _, cell in gained do
			owner[cell] = seat
		end
		colour[seat] = index
		local distance: { [number]: number } = { [Rules.HOME[seat]] = 0 }
		local queue = { Rules.HOME[seat] }
		local head, far = 1, 1
		while head <= #queue do
			local cell = queue[head]
			for _, other in Rules.NEIGHBOURS[cell] do
				if owner[other] == seat and not distance[other] then
					distance[other] = distance[cell] + 1
					far = math.max(far, distance[other])
					table.insert(queue, other)
				end
			end
			head += 1
		end
		outlines:ClearAllChildren()
		buttons()
		local step = math.min(0.055, 0.5 / far)
		for _, cell in queue do
			cells[cell] = index
			local tile = tiles[cell]
			local after = distance[cell] * step
			task.delay(if Motion.reduced() then 0 else after, function()
				if tile.frame.Parent then
					dress(cell)
					Motion.to(tile.frame, 0.18, { BackgroundColor3 = PALETTE[cells[cell]].colour })
					Motion.pop(tile.frame, 0.82, 0.22)
				end
			end)
		end
		Sound.play(if #gained > 0 then "place" else "tap")
		Motion.wait(far * step + 0.2)
		outline()
		floating(gained, seat)
	end

	-- Once every tile is taken, the smaller side steps back.
	local function finish()
		local a, b = Rules.count(owner, 1), Rules.count(owner, 2)
		if a == b then
			return
		end
		local loser = if a > b then 2 else 1
		for cell, tile in tiles do
			if owner[cell] == loser then
				Motion.to(tile.frame, 0.5, { BackgroundTransparency = 0.55 })
			end
		end
	end

	function choose(index: number)
		if not mine or index == colour[1] or index == colour[2] or state.done then
			return
		end
		mine = false
		predicted = index
		ctx.act({ colour = index })
		-- A refused move has already asked for a redraw.
		if predicted == index then
			task.spawn(ripple, me, index)
		end
	end

	-- The board stays in the middle of the area. The colours go under it, or in two
	-- columns at its right when that leaves the board larger.
	local function layout()
		local size = root.AbsoluteSize
		if size.X <= 0 then
			return
		end
		local columns = 2 * BUTTON + GAP + 16
		local room = if size.X > size.Y then ROOM_WIDE else ROOM_BELOW
		local below =
			math.floor(math.min((size.X - 2 * EDGE) / W, (size.Y - 2 * (BUTTON + GAP - room) - 2 * EDGE) / H))
		local beside = math.floor(math.min((size.X - 2 * columns - 2 * EDGE) / W, (size.Y - 2 * EDGE) / H))
		local right = beside > below
		cellSize = if right then beside else below
		local width, height = cellSize * W + 2 * EDGE, cellSize * H + 2 * EDGE
		board.Position = UDim2.fromScale(0.5, 0.5)
		board.Size = UDim2.fromOffset(width, height)
		if right then
			row.AnchorPoint = Vector2.new(0, 0.5)
			row.Position = UDim2.new(0.5, width // 2 + 16, 0.5, 0)
			row.Size = UDim2.fromOffset(2 * BUTTON + GAP, 3 * BUTTON + 2 * GAP)
		else
			row.AnchorPoint = Vector2.new(0.5, 0)
			row.Position = UDim2.new(0.5, 0, 0, (size.Y + height) // 2 + GAP)
			row.Size = UDim2.fromOffset(math.max(width, math.min(size.X, 360)), BUTTON)
		end
		for i, slot in slots do
			if right then
				slot.Position = UDim2.fromOffset((i - 1) % 2 * (BUTTON + GAP), (i - 1) // 2 * (BUTTON + GAP))
				slot.Size = UDim2.fromOffset(BUTTON, BUTTON)
			else
				slot.Position = UDim2.fromScale((i - 1) / Rules.COLOURS, 0)
				slot.Size = UDim2.fromScale(1 / Rules.COLOURS, 1)
			end
		end
		for cell = 1, CELLS do
			if tiles[cell].paint ~= 0 or cells[cell] ~= 0 then
				local corner = tiles[cell].frame:FindFirstChildOfClass("UICorner") :: UICorner
				corner.CornerRadius = UDim.new(0, if owner[cell] ~= 0 then 0 else math.floor(cellSize * 0.18))
			end
		end
		outline()
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	redraw()
	if state.done then
		finish()
	end

	Keys.bind(maid, KEYS, function(code)
		choose(table.find(KEYS, code) :: number)
	end)

	return {
		update = function(newState: any, events: { Types.Event })
			state = newState
			for _, event in events do
				if event.kind == "resync" then
					predicted = nil
					sync()
				elseif event.kind == "pick" then
					if event.seat == me and predicted == event.colour then
						-- Already rippling from the tap.
						Motion.wait(0.5)
					else
						ripple(event.seat :: number, event.colour)
					end
					predicted = nil
				end
			end
			if state.done then
				Motion.wait(0.3)
				sync()
				finish()
				Motion.wait(0.6)
			end
		end,
		setTurn = function(value: boolean)
			mine = value
			buttons()
		end,
		destroy = function()
			maid:clean()
		end,
	}
end

return require(script.Parent.RoundRestart)(View)
