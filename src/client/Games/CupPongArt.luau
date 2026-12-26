--!strict
-- How Cup Pong looks: the room, the table, the cups and the ball, built from
-- plain frames until the picture sheet is uploaded.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Pictures = require(script.Parent.Pictures)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Art = {}

-- A rim's height over its width.
Art.TILT = 0.56

-- The look of the room, the table and the cups. It is the same in both themes, so
-- these are fixed colours, matching the ones on the sheet (play.js).
local function hex(value: string): Color3
	return Color3.fromHex(value)
end

local WHITE = hex("FFFFFF")
local BLACK = hex("000000")
local ROOM = {
	wall = hex("A9604C"),
	stripe = hex("C07A60"),
	rail = hex("4A2717"),
	wainscot = hex("7C4A2A"),
	groove = hex("55301A"),
	floor = hex("D9A866"),
	seam = hex("B07F42"),
}
local TABLE = { top = hex("3F9A68"), edge = hex("F4F3EE"), side = hex("24603F") }
local CUPS: { [string]: Color3 } = { you = hex("2849B8"), opp = hex("EC6354") }
local INSIDE = { lit = hex("FFFFFF"), dim = hex("9C9CA6") }

local function px(n: number): number
	return math.floor(n + 0.5)
end

local function box(
	parent: Instance,
	cx: number,
	cy: number,
	w: number,
	h: number,
	colour: Color3?,
	zindex: number,
	rounded: boolean?
): Frame
	return Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = colour,
		ZIndex = zindex,
		Corner = if rounded then 1 else nil,
		Parent = parent,
	})
end

-- Frames cannot be ellipses, but two pills laid over each other follow one to
-- within half a pixel at these sizes.
local function oval(
	parent: Instance,
	cx: number,
	cy: number,
	rx: number,
	ry: number,
	colour: Color3,
	zindex: number
): (Frame, Frame)
	return box(parent, cx, cy, px(rx * 0.983) * 2, px(ry * 0.773) * 2, colour, zindex, true),
		box(parent, cx, cy, px(rx * 0.82) * 2, px(ry * 0.971) * 2, colour, zindex, true)
end

-- A left-to-right shading, from one colour through another to a third.
local function shaded(frame: Frame, left: Color3, middle: Color3, right: Color3)
	frame.BackgroundColor3 = WHITE
	Kit.new("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, left),
			ColorSequenceKeypoint.new(0.55, middle),
			ColorSequenceKeypoint.new(1, right),
		}),
		Parent = frame,
	})
end

-- The slanted side of a trapezium: a bar turned so that its outer edge runs from
-- (x0, y0) down to (x1, y1), reaching `width` inwards (`inward` is 1 or -1 in x).
local function slant(
	parent: Instance,
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	width: number,
	inward: number,
	colour: Color3,
	zindex: number
): Frame
	local dx, dy = x1 - x0, y1 - y0
	local length = math.sqrt(dx * dx + dy * dy)
	local nx, ny = inward * dy / length, -inward * dx / length
	local bar = box(
		parent,
		(x0 + x1) / 2 + nx * width / 2,
		(y0 + y1) / 2 + ny * width / 2,
		px(width),
		px(length),
		colour,
		zindex
	)
	bar.Rotation = math.deg(math.atan2(-dx, dy))
	return bar
end

local function line(
	parent: Instance,
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	thickness: number,
	colour: Color3,
	zindex: number
)
	local dx, dy = x1 - x0, y1 - y0
	local bar = box(
		parent,
		(x0 + x1) / 2,
		(y0 + y1) / 2,
		px(math.sqrt(dx * dx + dy * dy)) + 1,
		thickness,
		colour,
		zindex
	)
	bar.Rotation = math.deg(math.atan2(dy, dx))
end

-- The room behind the table: a pinstriped wall, a slatted wooden dado and a
-- boarded floor. Returns a function that puts the foot of the wall at a height.
function Art.room(parent: Instance): (number) -> ()
	local function band(name: string, colour: Color3, zindex: number): Frame
		return Kit.new("Frame", {
			Name = name,
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = colour,
			ZIndex = zindex,
			Parent = parent,
		})
	end
	local function upright(on: Frame, at: number, width: number, colour: Color3)
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(at, 0),
			Size = UDim2.new(0, width, 1, 0),
			BackgroundColor3 = colour,
			Parent = on,
		})
	end
	local wall = band("Wall", ROOM.wall, 1)
	for i = 0, 6 do
		upright(wall, (i + 0.35) / 7, 3, ROOM.stripe)
		upright(wall, (i + 0.55) / 7, 3, ROOM.stripe)
	end
	local dado = band("Dado", ROOM.wainscot, 2)
	for i = 1, 13 do
		upright(dado, i / 14, 2, ROOM.groove)
	end
	local rail = band("Rail", ROOM.rail, 3)
	local skirting = band("Skirting", ROOM.rail, 3)
	local floor = band("Floor", ROOM.floor, 1)
	-- boards, each seam a little further apart than the one behind it
	local seams: { Frame } = {}
	for i = 1, 9 do
		seams[i] = band("Seam", ROOM.seam, 2)
	end
	return function(foot: number)
		local high = px(foot)
		local split = px(foot * 0.42)
		wall.Size = UDim2.new(1, 0, 0, split)
		dado.Position = UDim2.fromOffset(0, split)
		dado.Size = UDim2.new(1, 0, 0, high - split)
		rail.Position = UDim2.fromOffset(0, split - 3)
		rail.Size = UDim2.new(1, 0, 0, 7)
		skirting.Position = UDim2.fromOffset(0, high - 6)
		skirting.Size = UDim2.new(1, 0, 0, 6)
		floor.Position = UDim2.fromOffset(0, high)
		floor.Size = UDim2.new(1, 0, 1, -high)
		local y = high
		for i, seam in seams do
			y += 14 + i * 7
			seam.Position = UDim2.fromOffset(0, y)
			seam.Size = UDim2.new(1, 0, 0, 2)
		end
	end
end

-- The table seen from its near end: a green trapezium from `top` to `low` around
-- the middle `cx`, with a white edge and a white line down the middle.
function Art.table(parent: Instance, cx: number, top: number, low: number, farHalf: number, nearHalf: number)
	local height = low - top
	local spread = nearHalf - farHalf

	-- its shadow on the floor
	for _, way in { -1, 1 } do
		local shadow = slant(
			parent,
			cx + way * farHalf,
			top + 8,
			cx + way * (nearHalf + 12),
			low + 18,
			14,
			-way,
			BLACK,
			1
		)
		shadow.BackgroundTransparency = 0.8
	end
	box(parent, cx, top + height / 2, px(farHalf) * 2, px(height), TABLE.top, 2)
	for _, way in { -1, 1 } do
		slant(parent, cx + way * farHalf, top, cx + way * nearHalf, low, spread + 8, -way, TABLE.top, 2)
		slant(parent, cx + way * farHalf, top, cx + way * nearHalf, low, 6, -way, TABLE.edge, 3)
	end
	box(parent, cx, top + 3, px(farHalf) * 2, 5, TABLE.edge, 3)
	line(parent, cx, top + 4, cx, low - 4, 4, TABLE.edge, 3)
	box(parent, cx, low - 3, px(nearHalf) * 2, 6, TABLE.edge, 4)
	-- the thickness of the near edge
	local face = box(parent, cx, low + 7, px(nearHalf) * 2, 14, TABLE.side, 4)
	Kit.new("UICorner", { CornerRadius = UDim.new(0, 5), Parent = face })
end

export type Cup = {
	root: Frame,
	tall: number, -- foot to rim
	rx: number,
}

-- A cup whose foot sits at the root's anchor point, so moving the root moves it.
-- `banded` cups carry a stripe: the two racks differ by more than colour.
-- `trimmed` cups are the Shop's set: gold round the foot and the lip. Their own
-- colour stays, so whose they are never changes.
function Art.cup(rx: number, tall: number, token: Theme.Token, banded: boolean, trimmed: boolean?): Cup
	local gold = Color3.fromHex("FFD24A")
	rx = px(rx)
	tall = px(tall)
	if Pictures.has("play-cup") then
		local root = Art.cupPiece(if token == "you" then "cupYou" else "cupOpp", rx)
		Pictures.new("cupShadow", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.34, 0.78),
			Size = UDim2.fromScale(1, 0.48),
			ImageTransparency = 0.45,
			ZIndex = 1,
			Parent = root,
		})
		Pictures.new(if token == "you" then "cupYou" else "cupOpp", { ZIndex = 2, Parent = root })
		if trimmed then
			for _, at in { { 0.63, 0.68 }, { 0.71, 0.64 } } do
				Kit.new("Frame", {
					Name = "Trim",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, at[1]),
					Size = UDim2.fromScale(at[2], 0.04),
					BackgroundColor3 = gold,
					Corner = 1,
					ZIndex = 3,
					Parent = root,
				})
			end
		end
		return { root = root, tall = tall, rx = rx }
	end
	local ry = rx * Art.TILT
	local foot = px(rx * 0.7)
	local footRy = foot * Art.TILT
	local colour = CUPS[token]
	local lit, dim = colour:Lerp(WHITE, 0.14), colour:Lerp(BLACK, 0.34)
	local pad = math.ceil(rx * 0.3)
	local w = (rx + pad) * 2
	local cx = w / 2
	local rimY = px(pad + ry)
	local base = rimY + tall
	local h = math.ceil(base + footRy + pad)
	local root = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, base / h),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 1,
	})

	-- soft, and falling to the left
	local shadow =
		box(root, cx - rx * 0.5, base - footRy * 0.1, px(foot * 2.3), px(footRy * 2.2), BLACK, 1, true)
	shadow.BackgroundTransparency = 0.78

	shaded(box(root, cx, base, foot * 2, px(footRy) * 2, nil, 2, true), dim, colour, lit)
	local waist = rx - 1
	for _, way in { -1, 1 } do
		local shade = if way < 0 then dim else lit
		slant(root, cx + way * waist, rimY, cx + way * foot, base, waist - foot + 4, -way, shade, 3)
	end
	shaded(box(root, cx, rimY + tall / 2, foot * 2, tall, nil, 4), dim, colour, lit)
	if banded then
		local y = tall * 0.66
		local half = waist + (foot - waist) * 0.66
		box(root, cx, rimY + y, px(half) * 2, math.max(2, px(rx * 0.12)), colour:Lerp(WHITE, 0.55), 5)
	end

	if trimmed then
		for _, down in { 0.8, 0.94 } do
			local half = waist + (foot - waist) * down
			box(root, cx, rimY + tall * down, px(half) * 2, math.max(2, px(rx * 0.11)), gold, 5)
		end
	end

	-- a thin white rim round a deep white inside, shaded down one side
	oval(root, cx, rimY, rx, ry, if trimmed then gold else WHITE, 6)
	for _, piece in { oval(root, cx, rimY, rx * 0.87, ry * 0.85, WHITE, 7) } do
		shaded(piece, INSIDE.lit, INSIDE.lit:Lerp(INSIDE.dim, 0.45), INSIDE.dim)
	end
	box(
		root,
		cx + rx * 0.14,
		rimY + ry * 0.18,
		px(rx * 0.6) * 2,
		px(ry * 0.56) * 2,
		INSIDE.lit:Lerp(INSIDE.dim, 0.75),
		8,
		true
	)

	return { root = root, tall = tall, rx = rx }
end

-- The frame a cup picture is shown in: its foot's centre is at the anchor point.
-- On the sheet a cup is 220 x 244, its rim 100 wide either side of the middle.
function Art.cupPiece(name: string, rx: number): Frame
	return Kit.new("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 198 / 244),
		Size = UDim2.fromOffset(rx * 2.2, rx * 2.44),
		BackgroundTransparency = 1,
	})
end

-- A soft contact shadow; the caller sizes it and sets how see-through it is.
function Art.shadow(parent: Instance): GuiObject
	if Pictures.has("play-cup") then
		return Pictures.new("cupShadow", {
			Name = "Shadow",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			ZIndex = 3,
			Parent = parent,
		})
	end
	local shadow = box(parent, 0, 0, 0, 0, BLACK, 3, true)
	shadow.Name = "Shadow"
	shadow.Visible = false
	return shadow
end

-- A plain white ball. Returns it and a function that changes the thrower.
function Art.ball(parent: Instance): (GuiObject, (Theme.Token) -> ())
	if Pictures.has("play-cup") then
		local picture = Pictures.new("pong", {
			Name = "Ball",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			Parent = parent,
		})
		return picture, function() end
	end
	local ball = Kit.new("Frame", {
		Name = "Ball",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = WHITE,
		Visible = false,
		Corner = 1,
		Parent = parent,
	})
	-- lit from the upper left
	Kit.new("UIGradient", {
		Rotation = 60,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, WHITE),
			ColorSequenceKeypoint.new(0.5, WHITE),
			ColorSequenceKeypoint.new(1, hex("BDBDC6")),
		}),
		Parent = ball,
	})
	return ball, function() end
end

return Art
