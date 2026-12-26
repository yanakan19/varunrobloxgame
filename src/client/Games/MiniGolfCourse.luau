--!strict
-- Draws one hole. Everything is placed by scale on a 100 x 140 frame, so a resize
-- needs no redraw.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Pictures = require(script.Parent.Pictures)
local Holes = require(ReplicatedStorage.Shared.Games.MiniGolf.Holes)

-- The only colours here that are not theme tokens: a golf course has to be green,
-- sandy and wet in both themes. Each pair is calm on its own theme's page.
local PALETTE: { [string]: { [string]: Color3 } } = {
	light = {
		grass = Color3.fromHex("9CC795"),
		stripe = Color3.fromHex("94C08D"),
		hill = Color3.fromHex("82AF7C"),
		chevron = Color3.fromHex("E4F1DF"),
		sand = Color3.fromHex("E9D9A6"),
		grain = Color3.fromHex("BFA76A"),
		water = Color3.fromHex("5FA8D3"),
		wave = Color3.fromHex("CDE8F6"),
		wall = Color3.fromHex("F4EFE2"),
		edge = Color3.fromHex("7A6F5A"),
		mover = Color3.fromHex("E5A84B"),
		flag = Color3.fromHex("F2C230"),
		cup = Color3.fromHex("1C2A1B"),
		ball = Color3.fromHex("FFFFFF"),
	},
	dark = {
		grass = Color3.fromHex("26472F"),
		stripe = Color3.fromHex("2A4D34"),
		hill = Color3.fromHex("356041"),
		chevron = Color3.fromHex("8FBF97"),
		sand = Color3.fromHex("8C7B4E"),
		grain = Color3.fromHex("BBA873"),
		water = Color3.fromHex("22557A"),
		wave = Color3.fromHex("5E99C0"),
		wall = Color3.fromHex("C3BBA6"),
		edge = Color3.fromHex("5F5645"),
		mover = Color3.fromHex("C98A2E"),
		flag = Color3.fromHex("E5B52B"),
		cup = Color3.fromHex("07100A"),
		ball = Color3.fromHex("F4F6F8"),
	},
}

local Course = {}

export type Painter = (instance: any, property: string, key: string) -> ()

export type Drawn = {
	mover: Frame?,
	bumpers: { Frame },
	flag: Frame,
	cup: Frame,
}

-- Paints with the palette and repaints when the theme changes. `parent` owns the watcher.
function Course.painter(parent: Instance): Painter
	local painted: { [Instance]: { [string]: string } } = {}
	local shade = ""
	local function set(instance: any, property: string, key: string)
		instance[property] = PALETTE[if Theme.isDark() then "dark" else "light"][key]
	end
	-- Theme has no change signal, but anything bound to it changes colour.
	local probe = Kit.new("Frame", { Visible = false, Theme = { BackgroundColor3 = "bg" }, Parent = parent })
	shade = Theme.name
	probe:GetPropertyChangedSignal("BackgroundColor3"):Connect(function()
		if shade == Theme.name then
			return
		end
		shade = Theme.name
		for instance, properties in painted do
			for property, key in properties do
				set(instance, property, key)
			end
		end
	end)
	return function(instance: any, property: string, key: string)
		local properties = painted[instance]
		if not properties then
			properties = {}
			painted[instance] = properties
			instance.Destroying:Once(function()
				painted[instance] = nil
			end)
		end
		properties[property] = key
		set(instance, property, key)
	end
end

local function place(x: number, y: number): UDim2
	return UDim2.fromScale(x / Holes.W, y / Holes.H)
end
Course.place = place

-- A circle of radius `r` course units.
function Course.disc(r: number, x: number, y: number, props: { [string]: any }): Frame
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	props.Position = place(x, y)
	props.Size = place(r * 2, r * 2)
	props.Corner = 1
	return Kit.new("Frame", props)
end

-- A plank of any length: as much of the plank picture as has the same shape, so
-- the grain is never squashed.
local function plank(kind: string, w: number, h: number, props: { [string]: any }): ImageLabel
	local upright = h > w
	local name = kind .. (if upright then "V" else "H")
	local label = Pictures.new(name, props)
	if upright then
		Pictures.show(label, name, 1, math.min(1, 40 * h / w / 590))
	else
		Pictures.show(label, name, math.min(1, 40 * w / h / 1024), 1)
	end
	return label
end

-- A piece laid over a rectangle of the course, with its drawn lip just outside.
local function patch(layer: Instance, name: string, r: Holes.Rect)
	Pictures.new(name, {
		Name = name,
		Position = place(r.x - 0.8, r.y - 0.8),
		Size = place(r.w + 1.6, r.h + 1.6),
		ZIndex = 4,
		Parent = layer,
	})
end

local GRAINS = {
	{ 0.24, 0.31 },
	{ 0.41, 0.18 },
	{ 0.67, 0.26 },
	{ 0.55, 0.47 },
	{ 0.19, 0.62 },
	{ 0.36, 0.74 },
	{ 0.78, 0.55 },
	{ 0.62, 0.79 },
	{ 0.46, 0.63 },
}

-- Sand on the pictured course: a soft rounded bed with a darker lip and a few
-- grains. Drawn, because a picture stretched to the patch came out pinched.
local function bunker(layer: Instance, r: Holes.Rect)
	local bed = Kit.new("Frame", {
		Name = "sand",
		Position = place(r.x, r.y),
		Size = place(r.w, r.h),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 4,
		Parent = layer,
	}, { Kit.new("UICorner", { CornerRadius = UDim.new(0.42, 0) }) })
	Kit.new("UIGradient", {
		Rotation = 100,
		Color = ColorSequence.new(Color3.fromHex("D2AC65"), Color3.fromHex("F5E0A9")),
		Parent = bed,
	})
	Kit.new("UIStroke", { Thickness = 2, Color = Color3.fromHex("5C7A2A"), Parent = bed })
	-- scattered the same way every time
	for _, at in GRAINS do
		local x, y = at[1], at[2]
		Kit.new("Frame", {
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(1.4 / r.w, 1.4 / r.h),
			BackgroundColor3 = Color3.fromHex("B08A45"),
			Corner = 1,
			ZIndex = 4,
			Parent = bed,
		})
	end
end

-- The wooden border round the course, `wood` units thick, on rough grass that
-- reaches `margin` units out. Drawn once: every hole shares it.
function Course.frame(field: Instance, wood: number, margin: number)
	Pictures.new("rough", {
		Name = "Rough",
		Position = place(-margin, -margin),
		Size = place(Holes.W + 2 * margin, Holes.H + 2 * margin),
		ZIndex = 0,
		Parent = field,
	})
	local w, h = Holes.W, Holes.H
	for _, r in
		{
			{ -wood, -wood, w + 2 * wood, wood },
			{ -wood, h, w + 2 * wood, wood },
			{ -wood, 0, wood, h },
			{ w, 0, wood, h },
		}
	do
		plank("plank", r[3], r[4], {
			Name = "Border",
			Position = place(r[1], r[2]),
			Size = place(r[3], r[4]),
			ZIndex = 2,
			Parent = field,
		})
	end
	for _, x in { -wood / 2, w + wood / 2 } do
		for _, y in { -wood / 2, h / 2, h + wood / 2 } do
			Pictures.new("screw", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = place(x, y),
				Size = place(2.6, 2.6),
				ZIndex = 3,
				Parent = field,
			})
		end
	end
end

function Course.draw(layer: Instance, hole: Holes.Hole, paint: Painter): Drawn
	local pictures = Pictures.has("play-golf")
	local function box(
		x: number,
		y: number,
		w: number,
		h: number,
		key: string,
		z: number,
		corner: number?
	): Frame
		local frame = Kit.new("Frame", {
			Position = place(x, y),
			Size = place(w, h),
			ZIndex = z,
			Corner = corner,
			Parent = layer,
		})
		paint(frame, "BackgroundColor3", key)
		return frame
	end
	local function disc(x: number, y: number, r: number, key: string, z: number): Frame
		local frame = Course.disc(r, x, y, { ZIndex = z, Parent = layer })
		paint(frame, "BackgroundColor3", key)
		return frame
	end
	local function shade(frame: Frame, amount: number)
		frame.BackgroundTransparency = amount
	end

	if pictures then
		Pictures.new("turf", { Name = "Turf", ZIndex = 1, Parent = layer })
	else
		-- mown bands
		for i = 1, 9, 2 do
			box(0, i * 14 - 0.5, Holes.W, 14, "stripe", 1)
		end
	end

	for _, s in hole.slopes do
		shade(box(s.x, s.y, s.w, s.h, "hill", 2), 0.35)
		-- chevrons pointing the way the ground falls
		local across, down = math.max(2, math.floor(s.w / 22)), math.max(2, math.floor(s.h / 18))
		for i = 1, across do
			for j = 1, down do
				local x, y = s.x + (i - 0.5) * s.w / across, s.y + (j - 0.5) * s.h / down
				local angle = math.deg(math.atan2(s.dy, s.dx))
				if pictures then
					Pictures.new("chevron", {
						Name = "Chevron",
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = place(x, y),
						Size = place(7, 7),
						Rotation = angle,
						ZIndex = 3,
						Parent = layer,
					})
					continue
				end
				for side = -1, 1, 2 do
					-- each arm runs back from the tip
					local bend = math.rad(angle + side * 45)
					local arm = Kit.new("Frame", {
						Name = "Chevron",
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = place(
							x + s.dx * 2 - math.cos(bend) * 2.4,
							y + s.dy * 2 - math.sin(bend) * 2.4
						),
						Size = place(5.2, 1.2),
						Rotation = angle + side * 45,
						BackgroundTransparency = 0.25,
						ZIndex = 3,
						Corner = 1,
						Parent = layer,
					})
					paint(arm, "BackgroundColor3", "chevron")
				end
			end
		end
	end

	for _, r in hole.sand do
		if pictures then
			bunker(layer, r)
			continue
		end
		box(r.x, r.y, r.w, r.h, "sand", 4, 10)
		local row = 0
		for y = r.y + 3, r.y + r.h - 2, 4.5 do
			row += 1
			for x = r.x + 3 + (row % 2) * 2.5, r.x + r.w - 2, 6 do
				disc(x, y + (x * 7 % 3) * 0.5 - 0.5, 0.55, "grain", 5)
			end
		end
	end

	for _, r in hole.water do
		if pictures then
			patch(layer, "water", r)
			continue
		end
		box(r.x, r.y, r.w, r.h, "water", 4, 8)
		local row = 0
		for y = r.y + 5, r.y + r.h - 3, 7 do
			row += 1
			for x = r.x + 4 + (row % 2) * 5, r.x + r.w - 9, 14 do
				box(x, y, 5, 0.9, "wave", 5, 2)
				box(x + 3.5, y + 1.1, 4, 0.9, "wave", 5, 2)
			end
		end
	end

	-- the tee mat
	shade(box(hole.tee.x - 8, hole.tee.y - 5, 16, 10, "chevron", 6, 4), 0.7)

	local drawn = { bumpers = {} } :: any

	-- walls stand on a shadow and a darker foot, so they read as solid
	local function wall(
		x: number,
		y: number,
		w: number,
		h: number,
		key: string,
		parent: Instance,
		whole: boolean
	)
		local group = Kit.group({
			Name = "Wall",
			Position = if whole then place(x, y) else UDim2.new(),
			Size = if whole then place(w, h) else UDim2.fromScale(1, 1),
			ZIndex = 9,
			Parent = parent,
		})
		local shadow = Kit.new("Frame", {
			Position = UDim2.fromOffset(3, 4),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 0.72,
			BackgroundColor3 = Color3.new(),
			ZIndex = 7,
			Corner = 4,
			Parent = group,
		})
		shadow.Name = "Shadow"
		local foot =
			Kit.new("Frame", { Size = UDim2.fromScale(1, 1), ZIndex = 8, Corner = 3, Parent = group })
		paint(foot, "BackgroundColor3", "edge")
		if pictures then
			-- the moving wall is orange, so it is never taken for a still one
			local still = key == "wall"
			local size = if still
				then Vector2.new(w, h)
				else Vector2.new((hole.mover :: any).w, (hole.mover :: any).h)
			plank(if still then "plank" else "mover", size.X, size.Y, {
				Position = UDim2.fromOffset(0, -2),
				ZIndex = 9,
				Corner = 3,
				Parent = group,
			})
			return group
		end
		local top = Kit.new("Frame", {
			Position = UDim2.fromOffset(1, 1),
			Size = UDim2.new(1, -2, 1, -4),
			ZIndex = 9,
			Corner = 3,
			Parent = group,
		})
		paint(top, "BackgroundColor3", key)
		return group
	end
	for _, r in hole.walls do
		wall(r.x, r.y, r.w, r.h, "wall", layer, true)
	end

	local mover = hole.mover
	if mover then
		-- the track it slides along
		for i = 0, 14 do
			local x = mover.x + mover.w / 2 + mover.dx * i / 14
			local y = mover.y + mover.h / 2 + mover.dy * i / 14
			shade(disc(x, y, 0.8, "wall", 6), 0.35)
		end
		local carriage = Kit.group({
			Name = "Mover",
			Position = place(mover.x, mover.y),
			Size = place(mover.w, mover.h),
			ZIndex = 9,
			Parent = layer,
		})
		wall(0, 0, 0, 0, "mover", carriage, false)
		drawn.mover = carriage
	end

	for i, b in hole.bumpers do
		local group = Course.disc(
			b.r,
			b.x,
			b.y,
			{ Name = "Bumper", BackgroundTransparency = 1, ZIndex = 9, Parent = layer }
		)
		local function ring(scale: number, key: string, z: number, dx: number, dy: number): Frame
			local frame = Kit.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, dx, 0.5, dy),
				Size = UDim2.fromScale(scale, scale),
				ZIndex = z,
				Corner = 1,
				Parent = group,
			})
			paint(frame, "BackgroundColor3", key)
			return frame
		end
		local shadow = ring(1, "cup", 7, 3, 4)
		shadow.BackgroundTransparency = 0.7
		if pictures then
			Pictures.new("bumper", { ZIndex = 9, Parent = group })
		else
			ring(1, "edge", 8, 0, 0)
			ring(0.84, "wall", 9, 0, -1)
			ring(0.46, "mover", 9, 0, -1)
		end
		drawn.bumpers[i] = group
	end

	local cup = disc(hole.cup.x, hole.cup.y, Holes.CUP, "cup", 10)
	cup.Name = "Cup"
	if pictures then
		cup.BackgroundTransparency = 1
		Pictures.new("hole", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.45, 1.09),
			ZIndex = 10,
			Parent = cup,
		})
	else
		paint(Kit.new("UIStroke", { Thickness = 1.5, Parent = cup }), "Color", "wall")
	end
	drawn.cup = cup

	local flag = Kit.group({
		Name = "Flag",
		Position = place(hole.cup.x, hole.cup.y),
		Size = UDim2.new(),
		ZIndex = 30,
		Parent = layer,
	})
	if pictures then
		-- the foot of the pole is at (16, 236) of the 150 x 240 piece
		Pictures.new("flag", {
			AnchorPoint = Vector2.new(16 / 150, 236 / 240),
			Size = UDim2.fromOffset(28, 45),
			ZIndex = 30,
			Parent = flag,
		})
		drawn.flag = flag
		return drawn :: Drawn
	end
	local pole = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(2, 34),
		ZIndex = 30,
		Parent = flag,
	})
	paint(pole, "BackgroundColor3", "ball")
	-- a pennant, built from shrinking slices
	for i = 0, 6 do
		local slice = Kit.new("Frame", {
			Position = UDim2.fromOffset(1, -34 + i * 2),
			Size = UDim2.fromOffset(18 - math.abs(i - 3) * 5, 2),
			ZIndex = 30,
			Parent = flag,
		})
		paint(slice, "BackgroundColor3", "flag")
	end
	drawn.flag = flag
	return drawn :: Drawn
end

return Course
