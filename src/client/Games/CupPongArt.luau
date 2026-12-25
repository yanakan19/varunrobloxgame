--!strict
-- How Cup Pong looks: the table, the cups and the ball, built from plain frames.
-- Every shade is mixed from Theme tokens, so it is repainted when the theme changes.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Pictures = require(script.Parent.Pictures)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Art = {}

-- A rim's height over its width.
Art.TILT = 0.56

local paints: { [Instance]: () -> () } = {}

local function painted(instance: Instance, paint: () -> ())
	paints[instance] = paint
	instance.Destroying:Once(function()
		paints[instance] = nil
	end)
	paint()
end

function Art.repaint()
	for _, paint in paints do
		paint()
	end
end

local function dark(): Color3
	return Theme.color(if Theme.name == "dark" then "bg" else "text")
end

local function light(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

type Shade = () -> Color3

local function darker(token: Theme.Token, amount: number): Shade
	return function()
		return Theme.color(token):Lerp(dark(), amount)
	end
end

local function lighter(token: Theme.Token, amount: number): Shade
	return function()
		return Theme.color(token):Lerp(light(), amount)
	end
end

local function px(n: number): number
	return math.floor(n + 0.5)
end

local function box(
	parent: Instance,
	cx: number,
	cy: number,
	w: number,
	h: number,
	shade: Shade?,
	zindex: number,
	rounded: boolean?
): Frame
	local frame = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(cx, cy),
		Size = UDim2.fromOffset(w, h),
		ZIndex = zindex,
		Corner = if rounded then 1 else nil,
		Parent = parent,
	})
	if shade then
		painted(frame, function()
			frame.BackgroundColor3 = shade()
		end)
	end
	return frame
end

local function stroke(parent: Instance, thickness: number, shade: Shade): UIStroke
	local line = Kit.new("UIStroke", { Thickness = thickness, Parent = parent })
	painted(line, function()
		line.Color = shade()
	end)
	return line
end

-- Frames cannot be ellipses, but two pills laid over each other follow one to
-- within half a pixel at these sizes.
local function oval(
	parent: Instance,
	cx: number,
	cy: number,
	rx: number,
	ry: number,
	shade: Shade,
	zindex: number
)
	box(parent, cx, cy, px(rx * 0.983) * 2, px(ry * 0.773) * 2, shade, zindex, true)
	box(parent, cx, cy, px(rx * 0.82) * 2, px(ry * 0.971) * 2, shade, zindex, true)
end

-- Left to right across a cup: lit side, its own colour, shaded side.
local function roundness(frame: Frame, token: Theme.Token)
	local gradient = Kit.new("UIGradient", { Parent = frame })
	painted(gradient, function()
		frame.BackgroundColor3 = Color3.new(1, 1, 1)
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, lighter(token, 0.3)()),
			ColorSequenceKeypoint.new(0.45, Theme.color(token)),
			ColorSequenceKeypoint.new(1, darker(token, 0.3)()),
		})
	end)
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
	shade: Shade,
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
		shade,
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
	shade: Shade,
	zindex: number
)
	local dx, dy = x1 - x0, y1 - y0
	local bar = box(
		parent,
		(x0 + x1) / 2,
		(y0 + y1) / 2,
		px(math.sqrt(dx * dx + dy * dy)) + 1,
		thickness,
		shade,
		zindex
	)
	bar.Rotation = math.deg(math.atan2(dy, dx))
end

-- The table seen from its near end: a trapezium from `top` to `low` around the
-- middle `cx`, with a visible edge all round.
function Art.table(
	parent: Instance,
	cx: number,
	top: number,
	low: number,
	farHalf: number,
	nearHalf: number,
	middle: number,
	middleHalf: number
)
	local surface: Shade = function()
		return Theme.color("well")
	end
	local side = darker("line", if Theme.name == "dark" then 0.1 else 0.25)
	local edge: Shade = function()
		return Theme.color("line"):Lerp(Theme.color("quiet"), 0.45)
	end
	local marking: Shade = function()
		return Theme.color(if Theme.name == "dark" then "line" else "card")
	end
	local height = low - top
	local spread = nearHalf - farHalf

	-- side faces peep out from under the slanted edges
	for _, way in { -1, 1 } do
		slant(parent, cx + way * (farHalf + 4), top, cx + way * (nearHalf + 6), low, 12, -way, side, 1)
	end
	box(parent, cx, top + height / 2, px(farHalf) * 2, px(height), surface, 2)
	for _, way in { -1, 1 } do
		slant(parent, cx + way * farHalf, top, cx + way * nearHalf, low, spread + 8, -way, surface, 2)
		line(parent, cx + way * farHalf, top, cx + way * nearHalf, low, 2, edge, 3)
		line(parent, cx + way * (farHalf - 7), top + 6, cx + way * (nearHalf - 9), low - 7, 3, marking, 3)
	end
	line(parent, cx - farHalf, top, cx + farHalf, top, 2, edge, 3)
	line(parent, cx - farHalf + 7, top + 6, cx + farHalf - 7, top + 6, 3, marking, 3)
	line(parent, cx - nearHalf + 9, low - 7, cx + nearHalf - 9, low - 7, 3, marking, 3)
	line(parent, cx - middleHalf + 8, middle, cx + middleHalf - 8, middle, 3, marking, 3)

	-- the thickness of the near edge, with a lit top corner
	local face = box(parent, cx, low + 7, px(nearHalf + 6) * 2, 14, side, 4)
	Kit.new("UICorner", { CornerRadius = UDim.new(0, 5), Parent = face })
	box(parent, cx, low, px(nearHalf + 1) * 2, 3, edge, 5, true)
end

export type Cup = {
	root: Frame,
	tall: number, -- foot to rim
	rx: number,
}

-- A cup whose foot sits at the root's anchor point, so moving the root moves it.
-- `banded` cups carry a stripe: the two racks differ by more than colour.
function Art.cup(rx: number, tall: number, token: Theme.Token, banded: boolean): Cup
	rx = px(rx)
	tall = px(tall)
	if Pictures.has("play-cup") then
		local root = Art.cupPiece(if token == "you" then "cupYou" else "cupOpp", rx)
		Pictures.new("cupShadow", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.62, 0.8),
			Size = UDim2.fromScale(0.98, 0.46),
			ImageTransparency = 0.45,
			ZIndex = 1,
			Parent = root,
		})
		Pictures.new(if token == "you" then "cupYou" else "cupOpp", { ZIndex = 2, Parent = root })
		return { root = root, tall = tall, rx = rx }
	end
	local ry = rx * Art.TILT
	local foot = px(rx * 0.72)
	local footRy = foot * Art.TILT
	local edge = math.max(2, px(rx * 0.085))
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

	local shadow =
		box(root, cx + rx * 0.2, base + footRy * 0.4, px(foot * 2.4), px(footRy * 2), dark, 1, true)
	shadow.BackgroundTransparency = if Theme.name == "dark" then 0.45 else 0.82

	local outline = darker(token, 0.62)
	local waist = rx - edge
	-- the foot first: its outline must not show across the sides
	local bottom = box(root, cx, base, foot * 2, px(footRy) * 2, nil, 2, true)
	roundness(bottom, token)
	stroke(bottom, edge, outline)
	for _, way in { -1, 1 } do
		local shade = if way < 0 then lighter(token, 0.3) else darker(token, 0.3)
		slant(root, cx + way * waist, rimY, cx + way * foot, base, waist - foot + 4, -way, shade, 3)
		-- only the outer edge: a stroke would also show across the foot
		local x0, x1 = cx + way * (waist + edge / 2), cx + way * (foot + edge / 2)
		line(root, x0, rimY, x1, base, edge, outline, 3)
	end
	roundness(box(root, cx, rimY + tall / 2, foot * 2, tall, nil, 4), token)
	if banded then
		local y = tall * 0.66
		local half = waist + (foot - waist) * 0.66
		box(root, cx, rimY + y, px(half) * 2, math.max(3, px(rx * 0.17)), lighter(token, 0.62), 5)
	end

	-- the rim: a dark edge, a thick light lip, the far inner wall, then depth
	oval(root, cx, rimY, rx + edge * 0.7, ry + edge * 0.7, outline, 6)
	oval(root, cx, rimY, rx, ry, lighter(token, 0.62), 7)
	oval(root, cx, rimY + ry * 0.03, rx * 0.8, ry * 0.72, darker(token, 0.3), 8)
	box(root, cx, rimY + ry * 0.2, px(rx * 0.66) * 2, px(ry * 0.5) * 2, darker(token, 0.7), 9, true)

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
	local shadow = box(parent, 0, 0, 0, 0, dark, 3, true)
	shadow.Name = "Shadow"
	shadow.Visible = false
	return shadow
end

-- A white ball ringed in a darker shade of its thrower's colour. Returns the
-- ball and a function that changes the thrower.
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
	local token: Theme.Token = "you"
	local ball = Kit.new("Frame", {
		Name = "Ball",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Visible = false,
		Corner = 1,
		Parent = parent,
	})
	local gradient = Kit.new("UIGradient", { Rotation = 70, Parent = ball })
	local ring = Kit.new("UIStroke", { Thickness = 2.5, Parent = ball })
	local shine = Kit.new("Frame", {
		Name = "Shine",
		Position = UDim2.fromScale(0.18, 0.14),
		Size = UDim2.fromScale(0.32, 0.26),
		Corner = 1,
		Parent = ball,
	})
	local function paint()
		ball.BackgroundColor3 = light()
		shine.BackgroundColor3 = light():Lerp(Color3.new(1, 1, 1), 0.8)
		-- the gradient multiplies the white, so it only has to get dimmer
		local dim = Color3.new(1, 1, 1):Lerp(Theme.color("quiet"), if Theme.name == "dark" then 0.45 else 0.3)
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, dim),
		})
		ring.Color = darker(token, 0.3)()
	end
	painted(ball, paint)
	return ball, function(next: Theme.Token)
		token = next
		paint()
	end
end

return Art
