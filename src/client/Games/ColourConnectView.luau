--!strict
-- Colour Connect. Lines are drawn and checked on the device; only a finished board
-- is sent. The next board's dots come back from the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Board = require(ReplicatedStorage.Shared.Games.ColourConnect.Board)
local Rules = require(ReplicatedStorage.Shared.Games.ColourConnect.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local STRIP, LARGEST = 44, 560
local SOLVED = 0.45 -- seconds a finished board stays up
local LINE, DOT = 0.36, 0.74 -- of a square

-- Each pair's colour: two theme colours and how far from one to the other.
local PAINTS: { { any } } = {
	{ "you", "you", 0 }, -- blue
	{ "opp", "opp", 0 }, -- red
	{ "good", "good", 0 }, -- green
	{ "accent", "accent", 0 }, -- yellow
	{ "brand", "brand", 0 }, -- purple
	{ "opp", "accent", 0.55 }, -- orange
	{ "opp", "onBrand", 0.6 }, -- pink
	{ "ink", "ink", 0 },
}

-- A shape for each pair, so colour is never the only difference: pieces of a dot
-- as { x, y, width, height, turn, round }. A fifth number of -1 is an empty ring.
local SHAPES: { { { number } } } = {
	{ { 0.5, 0.5, 0.4, 0.4, 0, 1 } }, -- disc
	{ { 0.5, 0.5, 0.42, 0.42, 0, 0 } }, -- square
	{ { 0.5, 0.5, 0.38, 0.38, 45, 0 } }, -- diamond
	{ { 0.5, 0.5, 0.58, 0.16, 0, 0 }, { 0.5, 0.5, 0.16, 0.58, 0, 0 } }, -- plus
	{ { 0.5, 0.5, 0.48, 0.48, -1, 1 } }, -- ring
	{ { 0.5, 0.36, 0.5, 0.14, 0, 0 }, { 0.5, 0.64, 0.5, 0.14, 0, 0 } }, -- two bars
	{ { 0.5, 0.5, 0.62, 0.15, 45, 0 }, { 0.5, 0.5, 0.62, 0.15, -45, 0 } }, -- cross
	{ -- four spots
		{ 0.34, 0.34, 0.22, 0.22, 0, 1 },
		{ 0.66, 0.34, 0.22, 0.22, 0, 1 },
		{ 0.34, 0.66, 0.22, 0.22, 0, 1 },
		{ 0.66, 0.66, 0.22, 0.22, 0, 1 },
	},
}

local function paintOf(colour: number): Color3
	local paint = PAINTS[colour]
	return Theme.color(paint[1]):Lerp(Theme.color(paint[2]), paint[3])
end

type Cell = { back: Frame, joint: Frame, right: Frame, down: Frame }
type Dot = { frame: Frame, parts: { Frame }, ring: UIStroke? }

local View = {}

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local solo: boolean = state.solo == true
	local alive, mine = true, false
	local sent = false -- this board is finished and waits for the server
	local lines: { { number } } = {} -- by colour, from one of its dots
	local saved: { { number } } = {} -- as they were when the finger came down
	local held: InputObject? = nil
	local drawing = 0 -- the colour under the finger
	local finger = Vector2.zero
	local pitch = 60
	local loads = 0 -- cancels an earlier board's Skip timer

	local root = maid:add(Kit.group({ Name = "ColourConnect", Parent = ctx.parent }))
	local column = Kit.group({
		Name = "Column",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})
	local title = Kit.text("", Theme.Size.Heading, {
		Name = "Number",
		Size = UDim2.new(1, -108, 0, 26),
		Parent = column,
	})
	local note = Kit.text("", Theme.Size.Label, {
		Name = "Note",
		Position = UDim2.fromOffset(0, 26),
		Size = UDim2.new(1, -108, 0, 18),
		Theme = { TextColor3 = "quiet" },
		Parent = column,
	})
	local board = Kit.new("Frame", {
		Name = "Grid",
		Position = UDim2.fromOffset(0, STRIP + Theme.Gap.s),
		Corner = Theme.Corner.key,
		Theme = { BackgroundColor3 = "line" },
		Parent = column,
	})
	Kit.outline(board)

	-- Made once for the largest board and moved about after.
	local cells: { Cell } = {}
	local function piece(name: string, zindex: number, corner: number?): Frame
		return Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = zindex,
			Corner = corner,
			Visible = false,
			Parent = board,
		})
	end
	for i = 1, 49 do
		cells[i] = {
			back = piece("Cell" .. i, 1, 6),
			joint = piece("Joint", 2, 1),
			right = piece("Right", 2),
			down = piece("Down", 2),
		}
	end
	local tail = piece("Tail", 2, 1)

	local dots: { { Dot } } = {}
	for colour = 1, Board.COLOURS do
		dots[colour] = {}
		for n = 1, 2 do
			local frame = piece(`Dot{colour}_{n}`, 3, 1)
			local parts, ring = {}, nil
			for _, shape in SHAPES[colour] do
				local part = Kit.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(shape[1], shape[2]),
					Size = UDim2.fromScale(shape[3], shape[4]),
					Rotation = if shape[5] == -1 then 0 else shape[5],
					ZIndex = 4,
					Corner = if shape[6] == 1 then 1 else nil,
					Parent = frame,
				})
				if shape[5] == -1 then
					part.BackgroundTransparency = 1
					ring = Kit.new("UIStroke", { Parent = part })
				end
				table.insert(parts, part)
			end
			dots[colour][n] = { frame = frame, parts = parts, ring = ring }
		end
	end

	local zone = Kit.new("TextButton", {
		Name = "DrawZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 5,
		Parent = board,
	})
	local veil = Kit.new("Frame", {
		Name = "Veil",
		Size = UDim2.fromScale(1, 1),
		Corner = Theme.Corner.key,
		BackgroundTransparency = 0.3,
		ZIndex = 6,
		Visible = false,
		Theme = { BackgroundColor3 = "bg" },
		Parent = board,
	})
	Kit.text("Time!", Theme.Size.Title, {
		Name = "Verdict",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 7,
		Parent = veil,
	})

	local skip: TextButton
	skip = Kit.button("Skip", "plain", function()
		if mine and not sent and not state.over then
			sent, held = true, nil
			skip.Visible = false
			ctx.act({ board = state.board, skip = true })
		end
	end, {
		Name = "Skip",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(100, STRIP),
		Visible = false,
		Parent = column,
	})

	-- Drawing -----------------------------------------------------------------

	local function centre(cell: number): Vector2
		local size = state.size
		return Vector2.new((cell - 1) % size + 0.5, (cell - 1) // size + 0.5) * pitch
	end

	local function at(point: Vector2): UDim2
		return UDim2.fromOffset(math.round(point.X), math.round(point.Y))
	end

	local function dotColour(cell: number): number?
		for colour, pair in state.dots do
			if pair[1] == cell or pair[2] == cell then
				return colour
			end
		end
		return nil
	end

	local function joined(colour: number): boolean
		local line = lines[colour]
		return line ~= nil and #line > 1 and dotColour(line[#line]) == colour
	end

	local function draw()
		local size = state.size
		local thick = math.max(4, math.round(pitch * LINE))
		for _, cell in cells do
			cell.joint.Visible, cell.right.Visible, cell.down.Visible = false, false, false
		end
		local owner: { [number]: number } = {}
		for colour, line in lines do
			local fill = paintOf(colour)
			for i, cell in line do
				owner[cell] = colour
				if #line < 2 then
					continue
				end
				local joint = cells[cell].joint
				joint.Visible = true
				joint.BackgroundColor3 = fill
				if i > 1 then
					local low = math.min(cell, line[i - 1])
					local across = math.abs(cell - line[i - 1]) == 1
					local link = if across then cells[low].right else cells[low].down
					link.Visible = true
					link.BackgroundColor3 = fill
				end
			end
		end
		local well = Theme.color("well")
		for i = 1, size * size do
			local colour = owner[i]
			cells[i].back.BackgroundColor3 = if colour then well:Lerp(paintOf(colour), 0.28) else well
		end
		local line = lines[drawing]
		local show = held ~= nil and line ~= nil and not joined(drawing)
		if show then
			local from = centre(line[#line])
			local delta = finger - from
			local length = math.min(delta.Magnitude, pitch * 0.75)
			if length > thick / 2 then
				tail.Position = at(from + delta.Unit * (length / 2))
				tail.Size = UDim2.fromOffset(math.round(length) + thick, thick)
				tail.Rotation = math.deg(math.atan2(delta.Y, delta.X))
				tail.BackgroundColor3 = paintOf(drawing)
			else
				show = false
			end
		end
		tail.Visible = show
	end

	-- Puts everything where the board's size and the room for it say.
	local function place()
		local size = state.size
		local side = board.Size.X.Offset
		if side <= 0 then
			return
		end
		pitch = side / size
		local thick = math.max(4, math.round(pitch * LINE))
		for i, cell in cells do
			local used = i <= size * size
			cell.back.Visible = used
			if used then
				local middle = centre(i)
				cell.back.Position = at(middle)
				cell.back.Size = UDim2.fromOffset(math.floor(pitch) - 2, math.floor(pitch) - 2)
				cell.joint.Position = at(middle)
				cell.joint.Size = UDim2.fromOffset(thick, thick)
				cell.right.Position = at(middle + Vector2.new(pitch / 2, 0))
				cell.right.Size = UDim2.fromOffset(math.ceil(pitch), thick)
				cell.down.Position = at(middle + Vector2.new(0, pitch / 2))
				cell.down.Size = UDim2.fromOffset(thick, math.ceil(pitch))
			end
		end
		local d = math.floor(pitch * DOT)
		for colour, pair in dots do
			local ends = state.dots[colour]
			local fill = paintOf(colour)
			local light = 0.3 * fill.R + 0.6 * fill.G + 0.1 * fill.B > 0.55
			local ink = Theme.color(if light then "onAccent" else "onBrand")
			for n, dot in pair do
				dot.frame.Visible = ends ~= nil
				if ends then
					dot.frame.Position = at(centre(ends[n]))
					dot.frame.Size = UDim2.fromOffset(d, d)
					dot.frame.BackgroundColor3 = fill
					for _, part in dot.parts do
						part.BackgroundColor3 = ink
					end
					if dot.ring then
						dot.ring.Color = ink
						dot.ring.Thickness = math.max(2, d * 0.11)
					end
				end
			end
		end
		draw()
	end

	-- Words -------------------------------------------------------------------

	local function words()
		title.Text = `Board {state.board}`
		local filled, pairsJoined = 0, 0
		for colour, line in lines do
			filled += #line
			pairsJoined += if joined(colour) then 1 else 0
		end
		local all = pairsJoined == #state.dots
		note.Text = if state.over
			then ""
			elseif sent and filled == state.size * state.size then "Solved!"
			elseif all then "Fill every square"
			elseif solo then `Solved {state.score[seat]}`
			else `Their board: {state.theirBoard}`
		Theme.bind(note, {
			TextColor3 = if sent then "good" elseif all then "near" elseif solo then "quiet" else "opp",
		})
		veil.Visible = state.over == true
		if state.over then
			skip.Visible = false
		end
	end

	-- A fresh board from the server.
	local function load()
		lines, saved, held, sent = {}, {}, nil, false
		loads += 1
		local this = loads
		skip.Visible = false
		local function offer()
			if not alive or this ~= loads or sent or state.over then
				return
			end
			local wait = state.since + Rules.SKIP - ctx.now()
			if wait <= 0 then
				skip.Visible = true
			else
				task.delay(math.max(0.25, wait), offer)
			end
		end
		offer()
		place()
		words()
	end

	local function fit()
		local area = root.AbsoluteSize
		local head = STRIP + Theme.Gap.s
		local side = math.floor(math.min(area.X - 4, area.Y - head - 4, LARGEST))
		if side <= 0 then
			return
		end
		column.Size = UDim2.fromOffset(side, side + head)
		board.Size = UDim2.fromOffset(side, side)
		place()
	end

	-- Input -------------------------------------------------------------------

	local function solved(): boolean
		local filled = 0
		for colour = 1, #state.dots do
			if not joined(colour) then
				return false
			end
			filled += #lines[colour]
		end
		return filled == state.size * state.size
	end

	local function finish()
		if not solved() then
			return
		end
		held, sent = nil, true
		skip.Visible = false
		draw()
		words()
		Sound.play("place")
		Motion.pulse(board, 1, 1.05)
		ctx.act({ board = state.board, lines = lines })
	end

	-- The other lines are as they were, less whatever the drawn one now crosses.
	local function cut()
		local taken: { [number]: boolean } = {}
		for _, cell in lines[drawing] do
			taken[cell] = true
		end
		for colour = 1, #state.dots do
			local before = saved[colour]
			if colour ~= drawing and before then
				local kept = {}
				for _, cell in before do
					if taken[cell] then
						break
					end
					table.insert(kept, cell)
				end
				lines[colour] = kept
			end
		end
	end

	local function enter(cell: number)
		local line = lines[drawing]
		local back = table.find(line, cell)
		if back then
			for i = #line, back + 1, -1 do
				line[i] = nil
			end
		else
			local colour = dotColour(cell)
			local near = Board.neighbours(state.size)[line[#line]]
			if joined(drawing) or not table.find(near, cell) or (colour and colour ~= drawing) then
				return
			end
			table.insert(line, cell)
			Sound.play("tap")
		end
		cut()
	end

	local function cellAt(point: Vector2): number?
		local size = state.size
		local x, y = math.floor(point.X / pitch), math.floor(point.Y / pitch)
		if x < 0 or x >= size or y < 0 or y >= size then
			return nil
		end
		return y * size + x + 1
	end

	local function pointOf(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y) - board.AbsolutePosition
	end

	-- A fast finger jumps squares between events, so walk the way there. Only the
	-- middle of a square counts, so a diagonal stroke does not clip its corners.
	local function moveTo(point: Vector2)
		local delta = point - finger
		local steps = math.max(1, math.ceil(delta.Magnitude / (pitch * 0.15)))
		for i = 1, steps do
			local here = finger + delta * (i / steps)
			local cell = cellAt(here)
			local line = lines[drawing]
			if cell and cell ~= line[#line] then
				local off = here - centre(cell)
				if math.abs(off.X) + math.abs(off.Y) <= pitch * 0.62 then
					enter(cell)
				end
			end
		end
		finger = point
		draw()
		words()
		finish()
	end

	local function begin(input: InputObject)
		local kind = input.UserInputType
		if
			not mine
			or sent
			or held
			or state.over
			or (kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch)
		then
			return
		end
		local point = pointOf(input)
		local cell = cellAt(point)
		if not cell then
			return
		end
		local colour = dotColour(cell)
		if colour then
			lines[colour] = { cell } -- a tap on a dot clears its line
		else
			for each, line in lines do
				local found = table.find(line, cell)
				if found then
					colour = each
					for i = #line, found + 1, -1 do
						line[i] = nil
					end
				end
			end
		end
		if colour then
			held, drawing, finger = input, colour, point
			saved = {}
			for each, line in lines do
				saved[each] = table.clone(line)
			end
			Sound.play("tap")
			draw()
			words()
		end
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

	maid:add(zone.InputBegan:Connect(begin))
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			moveTo(pointOf(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if not follows(input) then
			return
		end
		moveTo(pointOf(input)) -- the last stretch may only be told of here
		if held == nil then
			return -- that finished the board
		end
		held = nil
		for colour, line in lines do
			if #line < 2 then
				lines[colour] = nil
			end
		end
		draw()
		words()
	end))

	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
	Theme.watch(root, function()
		place()
		words()
	end)

	load()
	fit()

	return {
		update = function(value: any, events: { Types.Event })
			if not alive then
				return
			end
			local shown = state.board
			state = value
			ctx.state = value
			local resync, done = false, false
			for _, event in events do
				resync = resync or event.kind == "resync"
				done = done or (event.kind == "solved" and event.seat == seat)
			end
			if resync or state.board ~= shown then
				if done and not resync then
					Motion.wait(SOLVED)
					if not alive then
						return
					end
				end
				load()
			else
				if state.over then
					held = nil
					draw()
				end
				words()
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
