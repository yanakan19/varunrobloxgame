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

local RAIL = 11 -- width of the surround, in table units
local BOARD_W = Physics.WIDTH + 2 * RAIL
local BOARD_H = Physics.LENGTH + 2 * RAIL

local Art = { RAIL = RAIL, BOARD_W = BOARD_W, BOARD_H = BOARD_H }

-- The holes as drawn: all six one size and wholly inside the surround. Each sits
-- over its pocket in Physics, so a ball drops where it looks as if it should.
local HOLE = 7.6
local CORNER_AT, SIDE_AT = 0.6, 2 -- how far outside the cloth their middles are
Art.HOLE = HOLE
Art.HOLES = {}
for i, pocket in Physics.POCKETS do
	local out = if pocket.y == Physics.LENGTH / 2 then SIDE_AT else CORNER_AT
	Art.HOLES[i] = {
		x = if pocket.x < 0 then -out else Physics.WIDTH + out,
		y = if pocket.y < 0 then -out elseif pocket.y > Physics.LENGTH then Physics.LENGTH + out else pocket.y,
	}
end

-- The table looks the same in both themes, so these are fixed colours, matching
-- the ones on the sheet (play.js).
local TABLE = {
	wood = Color3.fromHex("6B2E2C"),
	grain = Color3.fromHex("58211F"),
	plate = Color3.fromHex("EADFC4"),
	cloth = Color3.fromHex("3A8580"),
	cushion = Color3.fromHex("215B58"),
	nose = Color3.fromHex("54A59D"),
	line = Color3.fromHex("9CCBC5"),
	sight = Color3.fromHex("E7E4DC"),
	hole = Color3.fromHex("050505"),
}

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

Art.PLUM = Color3.fromHex("4E2266")
Art.GOLD = Color3.fromHex("FFD24A")

-- A soft shadow round the table, whichever way it lies and however it is drawn.
function Art.shadow(board: Frame)
	for i = 1, 3 do
		local out = i * 2
		Kit.new("Frame", {
			Name = "Shadow" .. i,
			Position = UDim2.fromOffset(-out, 3 - out),
			Size = UDim2.new(1, out * 2, 1, out * 2),
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.92,
			ZIndex = 0,
			Corner = 16,
			Parent = board,
		})
	end
end

-- Builds the table into `board`. Returns a function that lays it on its side or
-- back again. `purple`: the Shop's table, plum cloth and cushions. Only the cloth's
-- colours differ; the holes and everything play depends on are the same.
function Art.table(board: Frame, purple: boolean?): (boolean) -> ()
	local baize, cushion, nose, marks = TABLE.cloth, TABLE.cushion, TABLE.nose, TABLE.line
	if purple then
		baize = Art.PLUM
		cushion = Art.PLUM:Lerp(Color3.new(0, 0, 0), 0.3)
		nose = Art.PLUM:Lerp(Color3.new(1, 1, 1), 0.22)
		marks = Art.PLUM:Lerp(Color3.new(1, 1, 1), 0.5)
	end
	local parts: { { object: GuiObject, x: number, y: number, w: number, h: number } } = {}
	-- Round and square things are placed by their middle.
	local rounds: { { object: GuiObject, x: number, y: number, w: number } } = {}

	local function block(
		name: string,
		x: number,
		y: number,
		w: number,
		h: number,
		z: number,
		colour: Color3
	): Frame
		local made = Kit.new("Frame", {
			Name = name,
			Position = Art.at(x, y),
			Size = Art.span(w, h),
			BackgroundColor3 = colour,
			ZIndex = z,
			Parent = board,
		})
		table.insert(parts, { object = made, x = x, y = y, w = w, h = h })
		return made
	end
	local function spot(name: string, x: number, y: number, w: number, z: number, colour: Color3): Frame
		local made = Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = Art.at(x, y),
			Size = Art.span(w, w),
			BackgroundColor3 = colour,
			ZIndex = z,
			Parent = board,
		})
		table.insert(rounds, { object = made, x = x, y = y, w = w })
		return made
	end
	local function round(corner: number, object: Frame)
		Kit.new("UICorner", { CornerRadius = UDim.new(0, corner), Parent = object })
	end

	local W, L = Physics.WIDTH, Physics.LENGTH
	round(14, block("Rail", -RAIL, -RAIL, BOARD_W, BOARD_H, 1, TABLE.wood))
	local cloth = block("Cloth", -4, -4, W + 8, L + 8, 2, Color3.new(1, 1, 1))
	-- shaded towards the ends, as under a lamp over the middle
	local edge = baize:Lerp(Color3.new(0, 0, 0), 0.16)
	local lamp: UIGradient = Kit.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, edge),
			ColorSequenceKeypoint.new(0.5, baize),
			ColorSequenceKeypoint.new(1, edge),
		}),
		Parent = cloth,
	})
	block("HeadString", 0, 149.6, W, 0.8, 3, marks).BackgroundTransparency = 0.5
	local mark = spot("FootSpot", 50, 55, 2, 3, marks)
	Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = mark })

	-- Cushions: the nose is where Physics bounces, and each end is cut back at an
	-- angle towards its pocket. A square on its corner makes the slope; the wood,
	-- laid over it, hides the half that sticks out behind.
	local corner, side = Physics.CORNER, Physics.SIDE
	local long = L / 2 - side - corner
	local slope = 4 * math.sqrt(2)
	for _, c in
		{
			{ x = corner, y = -4, w = W - 2 * corner, h = 4, nx = 0, ny = -0.8 },
			{ x = corner, y = L, w = W - 2 * corner, h = 4, nx = 0, ny = L },
			{ x = -4, y = corner, w = 4, h = long, nx = -0.8, ny = 0 },
			{ x = -4, y = L / 2 + side, w = 4, h = long, nx = -0.8, ny = 0 },
			{ x = W, y = corner, w = 4, h = long, nx = W, ny = 0 },
			{ x = W, y = L / 2 + side, w = 4, h = long, nx = W, ny = 0 },
		}
	do
		block("Cushion", c.x, c.y, c.w, c.h, 3, cushion)
		local across = c.h == 4
		for _, way in { 0, 1 } do
			local x = if across then c.x + way * c.w else c.x + (if c.x < 0 then 0 else 4)
			local y = if across then c.y + (if c.y < 0 then 0 else 4) else c.y + way * c.h
			spot("CushionEnd", x, y, slope, 3, cushion).Rotation = 45
		end
		if across then
			block("Nose", c.x, c.ny, c.w, 0.8, 4, nose)
		else
			block("Nose", c.nx, c.y, 0.8, c.h, 4, nose)
		end
	end

	-- the wooden rails, and a line of grain along each
	for _, w in
		{
			{ -RAIL + 3, -RAIL, BOARD_W - 6, RAIL - 4 },
			{ -RAIL + 3, L + 4, BOARD_W - 6, RAIL - 4 },
			{ -RAIL, -RAIL + 3, RAIL - 4, BOARD_H - 6 },
			{ W + 4, -RAIL + 3, RAIL - 4, BOARD_H - 6 },
		}
	do
		block("Wood", w[1], w[2], w[3], w[4], 5, TABLE.wood)
		if w[3] > w[4] then
			block("Grain", w[1], w[2] + 2, w[3], 0.7, 5, TABLE.grain)
		else
			block("Grain", w[1] + 2, w[2], 0.7, w[4], 5, TABLE.grain)
		end
	end
	for _, at in { 25, 50, 75 } do
		spot("Sight", at, -7.5, 1.8, 6, TABLE.sight).Rotation = 45
		spot("Sight", at, L + 7.5, 1.8, 6, TABLE.sight).Rotation = 45
	end
	for _, at in { 25, 50, 75, 125, 150, 175 } do
		spot("Sight", -7.5, at, 1.8, 6, TABLE.sight).Rotation = 45
		spot("Sight", W + 7.5, at, 1.8, 6, TABLE.sight).Rotation = 45
	end

	-- the cream pieces that hold the pockets
	local plate = RAIL + 6
	for _, x in { -RAIL, W - 6 } do
		for _, y in { -RAIL, L - 6 } do
			round(6, block("Plate", x, y, plate, plate, 6, TABLE.plate))
		end
	end
	for _, x in { -RAIL, W + 4 } do
		round(3, block("Plate", x, L / 2 - 10, RAIL - 4, 20, 6, TABLE.plate))
	end
	for i, hole in Art.HOLES do
		local made = spot("Pocket" .. i, hole.x, hole.y, HOLE * 2, 7, TABLE.hole)
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = made })
	end

	return function(turned: boolean)
		for _, part in parts do
			-- on its side, the far corner along x is the top one
			part.object.Position = Art.at(if turned then part.x + part.w else part.x, part.y, turned)
			part.object.Size = Art.span(part.w, part.h, turned)
		end
		for _, one in rounds do
			one.object.Position = Art.at(one.x, one.y, turned)
			one.object.Size = Art.span(one.w, one.w, turned)
		end
		lamp.Rotation = if turned then 0 else 90
	end
end

return Art
