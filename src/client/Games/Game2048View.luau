--!strict
-- 2048. A swipe slides at once with the same Rules the server runs; where the new
-- tile lands is only known to the server, so it appears when the swipe is
-- confirmed. Swipes made before then are sent straight away and drawn in turn.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Keys = require(script.Parent.Parent.Ui.Keys)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Rules = require(ReplicatedStorage.Shared.Games.Game2048.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local SLIDE = 0.1 -- seconds, for the slide and the pop
local SWIPE = 24 -- pixels a finger must travel
local AHEAD = 3 -- swipes that may wait for the server
local STRIP, GAP, LARGEST = 44, 8, 560

local DIRS: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.Up] = 1,
	[Enum.KeyCode.W] = 1,
	[Enum.KeyCode.Down] = 2,
	[Enum.KeyCode.S] = 2,
	[Enum.KeyCode.Left] = 3,
	[Enum.KeyCode.A] = 3,
	[Enum.KeyCode.Right] = 4,
	[Enum.KeyCode.D] = 4,
}

-- Fill of each tile, 2 upwards: two theme colours and how far from one to the other.
-- Small tiles start from white text's colour so they look the same in both themes.
local FILLS: { { any } } = {
	{ "onBrand", "brand", 0.14 }, -- 2
	{ "onBrand", "accent", 0.55 }, -- 4
	{ "accent", "opp", 0.3 }, -- 8
	{ "accent", "opp", 0.65 }, -- 16
	{ "opp", "opp", 0 }, -- 32
	{ "opp", "brand", 0.55 }, -- 64
	{ "brand", "brand", 0 }, -- 128
	{ "you", "you", 0 }, -- 256
	{ "you", "good", 0.6 }, -- 512
	{ "good", "good", 0 }, -- 1024
	{ "accent", "accent", 0 }, -- 2048
	{ "onAccent", "brand", 0.25 }, -- 4096 and up
}

local function luminance(colour: Color3): number
	return 0.3 * colour.R + 0.6 * colour.G + 0.1 * colour.B
end

local function paintTile(face: Frame, label: TextLabel, value: number, cell: number)
	local fill = FILLS[math.clamp(math.round(math.log(value, 2)), 1, #FILLS)]
	local colour = Theme.color(fill[1]):Lerp(Theme.color(fill[2]), fill[3])
	face.BackgroundColor3 = colour
	label.Text = tostring(value)
	label.TextColor3 = Theme.color(if luminance(colour) > 0.55 then "onAccent" else "onBrand")
	local digits = #label.Text
	local share = if digits < 3 then 0.48 elseif digits == 3 then 0.38 else 0.31
	label.TextSize = math.max(8, math.floor(cell * share))
end

local function newFace(parent: Instance): (Frame, TextLabel)
	local face = Kit.new("Frame", {
		Name = "Face",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Corner = Theme.Corner.key,
		Parent = parent,
	})
	Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "edge" }, Parent = face })
	local label = Kit.new("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		FontFace = Theme.Title,
		Parent = face,
	})
	return face, label
end

type Tile = { frame: Frame, face: Frame, label: TextLabel, value: number }

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local alive, mine = true, false
	local shown: { number } = {} -- my board as drawn
	local pending: { number } = {} -- swipes sent and not yet confirmed; the first is drawn
	local sent = 0
	local cell = 80 -- pixels, for the number sizes

	local root = maid:add(Kit.group({ Name = "Game2048", Parent = ctx.parent }))
	local column = Kit.group({
		Name = "Column",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})

	local note = Kit.text("", Theme.Size.Label, {
		Name = "Note",
		Size = UDim2.new(1, -124, 0, STRIP), -- fits beside the chip on the smallest phone
		Theme = { TextColor3 = "quiet" },
		Parent = column,
	})
	-- Their biggest tile (mine when practising): all that may be told of their board.
	local chip = Kit.group({
		Name = "Chip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(124, STRIP),
		Parent = column,
	})
	local chipWord = Kit.text("", Theme.Size.Label, {
		Name = "Who",
		Size = UDim2.new(1, -STRIP - 8, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Theme = { TextColor3 = if solo then "quiet" else "opp" },
		Parent = chip,
	})
	local chipHolder = Kit.group({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(STRIP, STRIP),
		Parent = chip,
	})
	local chipFace, chipLabel = newFace(chipHolder)
	chipFace.Size = UDim2.new(1, -4, 1, -4)

	local board = Kit.new("Frame", {
		Name = "Grid",
		Position = UDim2.fromOffset(0, STRIP + GAP),
		Corner = Theme.Corner.card,
		Theme = { BackgroundColor3 = "well" },
		Parent = column,
	})
	Kit.outline(board)
	local inner = Kit.group({
		Name = "Cells",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		Parent = board,
	})

	local function spot(index: number): UDim2
		return UDim2.fromScale((index - 1) % 4 / 4, (index - 1) // 4 / 4)
	end

	for i = 1, 16 do
		local holder = Kit.group({ Position = spot(i), Size = UDim2.fromScale(0.25, 0.25), Parent = inner })
		Kit.new("Frame", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 1, -8),
			Corner = Theme.Corner.key,
			BackgroundTransparency = 0.45,
			Theme = { BackgroundColor3 = "line" },
			Parent = holder,
		})
	end

	local veil = Kit.new("Frame", {
		Name = "Veil",
		Size = UDim2.fromScale(1, 1),
		Corner = Theme.Corner.card,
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

	-- Tiles -------------------------------------------------------------------

	local tiles: { [number]: Tile } = {} -- by cell
	local spare: { Tile } = {}

	local function paint(tile: Tile)
		paintTile(tile.face, tile.label, tile.value, cell)
	end

	local function take(index: number, value: number): Tile
		local tile = table.remove(spare)
		if not tile then
			local frame = Kit.group({ Name = "Tile", Size = UDim2.fromScale(0.25, 0.25), Parent = inner })
			local face, label = newFace(frame)
			face.Size = UDim2.new(1, -8, 1, -8)
			tile = { frame = frame, face = face, label = label, value = value }
		end
		local made = tile :: Tile
		made.value = value
		made.frame.Position = spot(index)
		made.frame.ZIndex = 3
		made.frame.Visible = true
		local scale = made.face:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = 1
		end
		paint(made)
		tiles[index] = made
		return made
	end

	local function release(tile: Tile)
		tile.frame.Visible = false
		table.insert(spare, tile)
	end

	local function move(tile: Tile, to: number)
		if Motion.reduced() then
			tile.frame.Position = spot(to)
		else
			Motion.to(tile.frame, SLIDE, { Position = spot(to) }, Enum.EasingStyle.Quad)
		end
	end

	local function after(fn: () -> ())
		if Motion.reduced() then
			fn()
		else
			task.delay(SLIDE, function()
				if alive then
					fn()
				end
			end)
		end
	end

	-- Draw one swipe of `shown`, without the new tile. False if nothing moves.
	local function slide(dir: number): boolean
		local cells, _, changed, steps = Rules.slide(shown, dir)
		if not changed then
			return false
		end
		local moved: { [number]: Tile } = {}
		local merged = false
		for _, step in steps do
			local tile = tiles[step.from]
			move(tile, step.to)
			if step.merge then
				merged = true
				tile.frame.ZIndex = 2
				local kept = moved[step.to]
				kept.value *= 2
				after(function()
					release(tile)
					paint(kept)
					Motion.pop(kept.face, 1.16, SLIDE)
				end)
			else
				tile.frame.ZIndex = 3
				moved[step.to] = tile
			end
		end
		tiles = moved
		shown = cells
		Sound.play(if merged then "place" else "tap")
		return true
	end

	-- Words -------------------------------------------------------------------

	local function words()
		local top = 0
		if solo then
			for _, value in shown do
				top = math.max(top, value)
			end
		else
			top = state.theirTop
		end
		chipWord.Text = if solo then "Best tile" elseif state.theirStuck then "Stuck at" else "Their best"
		paintTile(chipFace, chipLabel, math.max(2, top), STRIP - 4)

		veil.Visible = state.over or state.stuck
		verdict.Text = if state.over then "Time!" else "No moves left"
		note.Text = if state.over
			then ""
			elseif state.stuck then (if solo or state.theirStuck then "" else "Waiting")
			elseif UserInputService.KeyboardEnabled then "Arrows or WASD"
			else "Swipe to slide"
	end

	local function adopt()
		for _, tile in tiles do
			release(tile)
		end
		tiles = {}
		shown = table.clone(state.cells)
		pending = {}
		sent = state.moves
		for index, value in shown do
			if value > 0 then
				take(index, value)
			end
		end
		words()
	end

	local function fit()
		local area = root.AbsoluteSize
		local side = math.floor(math.min(area.X - 6, area.Y - STRIP - GAP - 6, LARGEST))
		if side <= 0 then
			return
		end
		column.Size = UDim2.fromOffset(side, side + STRIP + GAP)
		board.Size = UDim2.fromOffset(side, side)
		cell = (side - 8) // 4
		for _, tile in tiles do
			paint(tile)
		end
	end

	-- Input -------------------------------------------------------------------

	local function swipe(dir: number)
		if
			not mine
			or state.over
			or state.stuck
			or #pending >= AHEAD
			or (not ctx.state.untimed and ctx.now() > Rules.duration)
		then
			return
		end
		-- with nothing waiting the board is exact, so a swipe into a wall is not sent
		if #pending == 0 and not slide(dir) then
			return
		end
		table.insert(pending, dir)
		sent += 1
		ctx.act({ dir = dir, n = sent })
		words()
	end

	local zone = Kit.new("TextButton", {
		Name = "SwipeZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 10,
		Parent = root,
	})
	local start: Vector3? = nil
	local finger: InputObject? = nil
	maid:add(zone.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			start, finger = input.Position, input
		end
	end))
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		local from = start
		local held = finger
		if not from or not held then
			return
		end
		local mouse = held.UserInputType == Enum.UserInputType.MouseButton1
			and input.UserInputType == Enum.UserInputType.MouseMovement
		if input ~= held and not mouse then
			return
		end
		local delta = input.Position - from
		if math.max(math.abs(delta.X), math.abs(delta.Y)) < SWIPE then
			return
		end
		start = nil -- one swipe to a touch
		if math.abs(delta.X) > math.abs(delta.Y) then
			swipe(if delta.X < 0 then 3 else 4)
		else
			swipe(if delta.Y < 0 then 1 else 2)
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		local held = finger
		if held and (input == held or input.UserInputType == held.UserInputType) then
			start, finger = nil, nil
		end
	end))
	local keys: { Enum.KeyCode } = {}
	for key in DIRS do
		table.insert(keys, key)
	end
	Keys.bind(maid, keys, function(key)
		swipe(DIRS[key])
	end)

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	Theme.watch(root, function()
		for _, tile in tiles do
			paint(tile)
		end
		words()
	end)

	fit()
	adopt()

	local function update(value: any, events: { Types.Event })
		state = value
		ctx.state = value
		for _, event in events do
			if event.kind == "resync" then
				adopt()
				return
			elseif event.kind == "move" and event.seat == seat and pending[1] then
				table.remove(pending, 1)
				local new = event.spawn
				if new and shown[new.at] == 0 then
					shown[new.at] = new.value
					Motion.pop(take(new.at, new.value).face, 0, SLIDE)
				end
				if pending[1] then
					slide(pending[1])
				end
			end
		end
		if #pending == 0 then
			for i, number in state.cells do
				if shown[i] ~= number then
					adopt()
					break
				end
			end
		end
		words()
	end

	return {
		update = function(value: any, events: { Types.Event })
			if alive then
				update(value, events)
			end
		end,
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
