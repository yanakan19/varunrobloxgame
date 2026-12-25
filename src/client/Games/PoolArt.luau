--!strict
-- The things on a pool table: balls, the table itself, and straight strokes (cue
-- and guide lines). Everything is placed as a share of the table, so resizing the
-- table resizes it all.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Pictures = require(script.Parent.Pictures)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.Pool.Physics)

-- The one exception to "Theme colours only": pool balls are told apart by colour,
-- and these are the colours people know them by. Stripes reuse 1-7.
local BALLS = {
	white = Color3.fromHex("FBF8EE"),
	ink = Color3.fromHex("17171B"), -- numbers, outlines and the 8
	rim = Color3.fromHex("8A8F99"),
	Color3.fromHex("F2C12E"),
	Color3.fromHex("2456C9"),
	Color3.fromHex("D7382F"),
	Color3.fromHex("6D3FA8"),
	Color3.fromHex("F27B1F"),
	Color3.fromHex("1E8A50"),
	Color3.fromHex("8C2F3D"),
}

local RAIL = 9 -- width of the surround, in table units
local BOARD_W = Physics.WIDTH + 2 * RAIL
local BOARD_H = Physics.LENGTH + 2 * RAIL

local Art = { RAIL = RAIL, BOARD_W = BOARD_W, BOARD_H = BOARD_H }

-- Table units to a place on the board. A `turned` table lies with its long side
-- across the screen: a quarter turn, the head end to the right.
function Art.at(x: number, y: number, turned: boolean?): UDim2
	if turned then
		return UDim2.fromScale((y + RAIL) / BOARD_H, (Physics.WIDTH - x + RAIL) / BOARD_W)
	end
	return UDim2.fromScale((x + RAIL) / BOARD_W, (y + RAIL) / BOARD_H)
end

function Art.span(width: number, height: number, turned: boolean?): UDim2
	if turned then
		return UDim2.fromScale(height / BOARD_H, width / BOARD_W)
	end
	return UDim2.fromScale(width / BOARD_W, height / BOARD_H)
end

-- number 0 is the cue ball. The caller sets Size and Position. Numbers are only
-- legible on the larger balls of the side strip, so table balls go without.
function Art.ball(number: number, parent: Instance, numbered: boolean?): Frame
	if Pictures.has("play-pool") then
		-- a holder, so the shadow moves with the ball
		local holder =
			Kit.group({ Name = "Ball" .. number, AnchorPoint = Vector2.new(0.5, 0.5), Parent = parent })
		Pictures.new("poolShadow", {
			Name = "Shadow",
			Position = UDim2.fromScale(0.02, 0.08),
			Size = UDim2.fromScale(1.3, 1.3),
			ImageTransparency = 0.5,
			ZIndex = 1,
			Parent = holder,
		})
		Pictures.new("ball" .. number, { Name = "Face", ZIndex = 2, Parent = holder })
		return holder
	end
	local stripe = number > 8
	local colour = if number == 0
		then BALLS.white
		elseif number == 8 then BALLS.ink
		else BALLS[if stripe then number - 8 else number]
	local root = Kit.new("Frame", {
		Name = "Ball" .. number,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = if stripe then Color3.new(1, 1, 1) else colour,
		Corner = 1,
		Parent = parent,
	})
	if stripe then
		-- a white ball with a coloured band, in one instance
		local w, c = BALLS.white, colour
		Kit.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, w),
				ColorSequenceKeypoint.new(0.24, w),
				ColorSequenceKeypoint.new(0.25, c),
				ColorSequenceKeypoint.new(0.75, c),
				ColorSequenceKeypoint.new(0.76, w),
				ColorSequenceKeypoint.new(1, w),
			}),
			Parent = root,
		})
	end
	-- the 8 needs a light rim or it vanishes into a dark page
	Kit.new("UIStroke", {
		Thickness = 1,
		Color = if number == 8 then BALLS.rim else BALLS.ink,
		Transparency = if number == 8 then 0 else 0.45,
		Parent = root,
	})
	if numbered then
		local dot = Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.58, 0.58),
			BackgroundColor3 = BALLS.white,
			Corner = 1,
			Parent = root,
		})
		Kit.new("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.2, 1.1),
			FontFace = Theme.Bold,
			Text = tostring(number),
			TextScaled = true,
			TextColor3 = BALLS.ink,
			Parent = dot,
		})
	end
	Kit.new("Frame", {
		Position = UDim2.fromScale(0.18, 0.12),
		Size = UDim2.fromScale(0.22, 0.18),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.35,
		Corner = 1,
		Parent = root,
	})
	return root
end

-- A bar from one table point to another. `thick` is in pixels.
function Art.stroke(
	bar: GuiObject,
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	thick: number,
	turned: boolean?
)
	local dx, dy = x1 - x0, y1 - y0
	bar.Position = Art.at((x0 + x1) / 2, (y0 + y1) / 2, turned)
	bar.Size = UDim2.new(math.sqrt(dx * dx + dy * dy) / (if turned then BOARD_H else BOARD_W), 0, 0, thick)
	bar.Rotation = math.deg(if turned then math.atan2(-dx, dy) else math.atan2(dy, dx))
	bar.Visible = true
end

-- Builds the table into `board`. Returns a function that colours it for the
-- current theme (every colour is a mix of Theme tokens), and one that lays it
-- on its side or back again.
function Art.table(board: Frame): (() -> (), (boolean) -> ())
	local painted: { { object: any, property: string, colour: () -> Color3 } } = {}
	local function paint(object: any, property: string, colour: () -> Color3)
		table.insert(painted, { object = object, property = property, colour = colour })
	end
	local function mix(a: Theme.Token, b: Theme.Token, t: number): () -> Color3
		return function()
			return Theme.color(a):Lerp(Theme.color(b), t)
		end
	end
	local parts: { { object: GuiObject, x: number, y: number, w: number, h: number } } = {}
	local function dark(): Color3
		return Theme.color(if Theme.name == "dark" then "bg" else "ink")
	end
	local function felt(): Color3
		local depth = if Theme.name == "dark" then 0.42 else 0.66
		return Theme.color("well"):Lerp(Theme.color("good"), depth)
	end

	local function block(
		x: number,
		y: number,
		w: number,
		h: number,
		z: number,
		props: { [string]: any }?
	): Frame
		local all: { [string]: any } =
			{ Position = Art.at(x, y), Size = Art.span(w, h), ZIndex = z, Parent = board }
		for key, value in props or {} do
			all[key] = value
		end
		local made = Kit.new("Frame", all)
		table.insert(parts, { object = made, x = x, y = y, w = w, h = h })
		return made
	end

	local rail = block(-RAIL, -RAIL, BOARD_W, BOARD_H, 1, { Name = "Rail", Corner = 14 })
	paint(rail, "BackgroundColor3", mix("line", "quiet", 0.55))
	local cloth = block(-4, -4, Physics.WIDTH + 8, Physics.LENGTH + 8, 2, { Name = "Cloth" })
	paint(cloth, "BackgroundColor3", felt)
	-- shaded towards the ends, as under a lamp over the middle
	local shade = Color3.new(0.87, 0.87, 0.87)
	local lamp: UIGradient = Kit.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, shade),
			ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, shade),
		}),
		Parent = cloth,
	})

	local corner, side = Physics.CORNER, Physics.SIDE
	local long = Physics.LENGTH / 2 - side - corner
	for _, cushion in
		{
			{ corner, -4, Physics.WIDTH - 2 * corner, 4 },
			{ corner, Physics.LENGTH, Physics.WIDTH - 2 * corner, 4 },
			{ -4, corner, 4, long },
			{ -4, Physics.LENGTH / 2 + side, 4, long },
			{ Physics.WIDTH, corner, 4, long },
			{ Physics.WIDTH, Physics.LENGTH / 2 + side, 4, long },
		}
	do
		local strip =
			block(cushion[1], cushion[2], cushion[3], cushion[4], 3, { Name = "Cushion", Corner = 2 })
		paint(strip, "BackgroundColor3", function()
			return felt():Lerp(Color3.new(0, 0, 0), 0.28)
		end)
	end

	for i, pocket in Physics.POCKETS do
		-- drawn no wider than the rail can hold
		local radius = pocket.r - (if pocket.y == Physics.LENGTH / 2 then 0.7 else 0.8)
		local hole = Kit.new("Frame", {
			Name = "Pocket" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = Art.at(pocket.x, pocket.y),
			Size = Art.span(radius * 2, radius * 2),
			ZIndex = 4,
			Corner = 1,
			Parent = board,
		})
		paint(hole, "BackgroundColor3", dark)
	end

	local head =
		block(0, 149.6, Physics.WIDTH, 0.8, 3, { Name = "HeadString", BackgroundTransparency = 0.55 })
	paint(head, "BackgroundColor3", mix("text", "good", 0.3))
	-- Round things are placed by their middle.
	local rounds: { { object: GuiObject, x: number, y: number, r: number } } = {}
	for i, pocket in Physics.POCKETS do
		local hole = board:FindFirstChild("Pocket" .. i) :: GuiObject
		local radius = pocket.r - (if pocket.y == Physics.LENGTH / 2 then 0.7 else 0.8)
		table.insert(rounds, { object = hole, x = pocket.x, y = pocket.y, r = radius })
	end
	local spot = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = Art.at(50, 55),
		Size = Art.span(2, 2),
		BackgroundTransparency = 0.5,
		ZIndex = 3,
		Corner = 1,
		Parent = board,
	})
	paint(spot, "BackgroundColor3", mix("text", "good", 0.3))
	table.insert(rounds, { object = spot, x = 50, y = 55, r = 1 })

	local function repaint()
		for _, entry in painted do
			entry.object[entry.property] = entry.colour()
		end
	end
	repaint()

	local function turn(turned: boolean)
		for _, part in parts do
			-- on its side, the far corner along x is the top one
			part.object.Position = Art.at(if turned then part.x + part.w else part.x, part.y, turned)
			part.object.Size = Art.span(part.w, part.h, turned)
		end
		for _, round in rounds do
			round.object.Position = Art.at(round.x, round.y, turned)
			round.object.Size = Art.span(round.r * 2, round.r * 2, turned)
		end
		lamp.Rotation = if turned then 0 else 90
	end
	return repaint, turn
end

return Art
