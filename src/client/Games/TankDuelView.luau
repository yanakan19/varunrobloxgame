--!strict
-- Tank Duel. Drag on the field to set the angle (the barrel shows it), set the
-- power on the slider, then Fire. Your tank is always drawn on the left, so the
-- second seat sees the field mirrored. The flight is worked out with the server's
-- own physics. It is always night; the clouds drift the way the wind blows.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Images = require(script.Parent.Parent.Ui.Images)
local Kit = require(script.Parent.Parent.Ui.Kit)
local Maid = require(script.Parent.Parent.Ui.Maid)
local Motion = require(script.Parent.Parent.Ui.Motion)
local Pictures = require(script.Parent.Pictures)
local RoundRestart = require(script.Parent.RoundRestart)
local Sound = require(script.Parent.Parent.Ui.Sound)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Physics = require(ReplicatedStorage.Shared.Games.TankDuel.Physics)
local Rules = require(ReplicatedStorage.Shared.Games.TankDuel.Rules)
local Types = require(ReplicatedStorage.Shared.Types)

local TALL = 0.8 -- the field's usual height, as a share of its width
local LIVES = 24 -- the row with each side's lives
local BAR = 48 -- the power slider and Fire
local BELOW = LIVES + BAR + 12
local TRAIL = 30 -- dots along the other side's last shot
local AIM = 5 -- dots showing where the barrel points
local CHEVRON = 12 -- the wind bar holds five each way
local TRACER = 6 -- fading dots behind a shell in the air
local SHOWN = 0.8 -- seconds the burst is looked at before the next turn
local TALLEST = 34 -- field units of obstacle on the picture sheet
local SOIL = 9 -- field units a soil tile covers
-- where the clouds start, across and up, and how big
local CLOUDS = { { 0.12, 0.2, 0.3 }, { 0.46, 0.34, 0.22 }, { 0.74, 0.16, 0.26 }, { 0.92, 0.42, 0.18 } }

type Shade = () -> Color3
type Slider = { button: TextButton, show: (share: number, text: string) -> () }

local View = {}

local function mix(token: Theme.Token, other: Theme.Token, light: number, dark: number): Shade
	return function()
		return Theme.color(token):Lerp(Theme.color(other), if Theme.name == "dark" then dark else light)
	end
end

local function plain(token: Theme.Token): Shade
	return mix(token, token, 0, 0)
end

local function white(): Color3
	return Theme.color(if Theme.name == "dark" then "text" else "card")
end

-- A colour of the night: `token` sunk towards the theme's darkest.
local function night(token: Theme.Token, amount: number): Shade
	return function()
		local dark = Theme.color(if Theme.name == "dark" then "bg" else "text")
		return Theme.color(token):Lerp(dark, amount)
	end
end

function View.mount(ctx: Types.ViewContext): Types.GameView
	local maid = Maid.new()
	local seat = ctx.seat
	local state: any = ctx.state
	local alive = true
	local pictures = Pictures.has("play-tanks")
	local mine = false
	local sent = 0 -- the shot fired here and already flown
	local flying = false
	local landing = false -- the burst is still being looked at
	local angle: number, power: number = state.aims[seat][1], state.aims[seat][2]
	local run = 0
	local width, height, unit = 0, 0, 1

	local root = maid:add(Kit.group({ Name = "TankDuel", Parent = ctx.parent }))
	local block = Kit.group({
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = root,
	})
	local scene = Kit.new("Frame", {
		Name = "Field",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		ClipsDescendants = true,
		Corner = 12,
		Parent = block,
	})

	local paints: { () -> () } = {}
	local function paint(instance: Instance, property: string, shade: Shade)
		local function apply()
			(instance :: any)[property] = shade()
		end
		table.insert(paints, apply)
		apply()
	end

	local function box(parent: Instance, name: string, z: number, shade: Shade?, corner: number?): Frame
		local frame = Kit.new("Frame", {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			ZIndex = z,
			Corner = corner,
			Parent = parent,
		})
		if shade then
			paint(frame, "BackgroundColor3", shade)
		else
			frame.BackgroundTransparency = 1
		end
		return frame
	end

	local function at(object: GuiObject, x: number, y: number, w: number?, h: number?)
		object.Position = UDim2.fromOffset(x, y)
		if w then
			object.Size = UDim2.fromOffset(w, h or w)
		end
	end

	-- Field units to pixels, seen from this seat.
	local function mirrored(x: number): number
		return if seat == 1 then x else Physics.WIDTH - x
	end
	local function pixel(x: number, y: number): (number, number)
		return mirrored(x) * unit, height - y * unit
	end

	-- The sky ---------------------------------------------------------------

	paint(scene, "BackgroundColor3", night("you", 0.82))
	local sky: ImageLabel? = nil
	local moon: GuiObject
	if pictures then
		sky = Pictures.new("tankSky", { Name = "Sky", Parent = scene })
		moon = Pictures.new("tankMoon", { Name = "Moon", ZIndex = 1, Parent = scene })
		moon.AnchorPoint = Vector2.new(0.5, 0.5)
	else
		moon = box(scene, "Moon", 1, night("card", 0.15), 1)
		local bite = box(moon, "Bite", 1, night("you", 0.82), 1)
		bite.Position, bite.Size = UDim2.fromScale(0.68, 0.4), UDim2.fromScale(0.9, 0.9)
	end

	local clouds: { GuiObject } = {}
	local drift: { number } = {}
	for i, c in CLOUDS do
		local cloud: GuiObject
		if pictures then
			cloud = Pictures.new("tankCloud", { Name = "Cloud" .. i, ZIndex = 1, Parent = scene })
			local label = cloud :: ImageLabel
			label.ImageTransparency = 0.35
		else
			cloud = box(scene, "Cloud" .. i, 1)
			for _, puffed in { { 0.5, 0.7, 1, 0.55 }, { 0.36, 0.48, 0.4, 0.8 }, { 0.64, 0.56, 0.34, 0.66 } } do
				local part = box(cloud, "Puff", 1, night("you", 0.64), 1)
				part.Position = UDim2.fromScale(puffed[1], puffed[2])
				part.Size = UDim2.fromScale(puffed[3], puffed[4])
			end
		end
		cloud.AnchorPoint = Vector2.new(0.5, 0.5)
		clouds[i], drift[i] = cloud, c[1]
	end
	local function placeClouds()
		for i, cloud in clouds do
			cloud.Position = UDim2.fromScale(drift[i], CLOUDS[i][2])
		end
	end
	placeClouds()

	local hills: { Frame } = {}
	if not pictures then
		for i = 1, 4 do
			hills[i] = box(scene, "Hill", 1, night("you", 0.88), 1)
		end
	end

	-- The land ----------------------------------------------------------------

	-- Flat stretches are one frame each; the step between the sides is one a unit.
	-- The strip on top is a dark frame with a lighter one inside its edges, drawn
	-- in two layers so that no joins show.
	local ground: { Frame } = {}
	local soils: { ImageLabel } = {}
	local edges: { Frame } = {}
	local strips: { Frame } = {}
	local blocks: { Frame } = {}
	local tiled = Pictures.has("play-soil")
	if not tiled then
		for i = 1, 60 do
			local shade = night("accent", if i % 3 == 0 then 0.55 else 0.8)
			blocks[i] = box(scene, "Block", 4, shade, 3)
			blocks[i].AnchorPoint = Vector2.zero
		end
	end

	local function piece(n: number)
		if ground[n] then
			return
		end
		local frame = box(scene, "Ground", 3, night("accent", 0.7))
		frame.AnchorPoint = Vector2.zero
		ground[n] = frame
		if tiled then
			frame.ClipsDescendants = true
			soils[n] = Kit.new("ImageLabel", {
				Name = "Soil",
				BackgroundTransparency = 1,
				Image = Images.sheets["play-soil"],
				ScaleType = Enum.ScaleType.Tile,
				ZIndex = 3,
				Parent = frame,
			}) :: ImageLabel
		end
		edges[n] = box(scene, "Edge", 5, night("good", 0.75))
		strips[n] = box(scene, "Strip", 6, night("good", 0.1))
	end

	local function drawLand()
		local heights: { number } = state.heights
		local function tall(i: number): number -- at field x = i, as this seat sees it
			return heights[if seat == 1 then i + 1 else Physics.WIDTH + 1 - i]
		end
		local n, from = 0, 0
		local thick = math.max(7, unit * 2)
		while from < Physics.WIDTH do
			local to = from + 1
			if tall(from) == tall(to) then
				while to < Physics.WIDTH and tall(to + 1) == tall(from) do
					to += 1
				end
			end
			n += 1
			piece(n)
			local a, b = tall(from), tall(to)
			local x0, x1 = math.floor(from * unit), math.floor(to * unit)
			local top = math.floor(height - math.min(a, b) * unit)
			at(ground[n], x0, top, x1 - x0 + 1, math.max(0, height - top))
			if tiled then
				-- every frame shows its own part of one tiling of the whole field
				local tile = math.max(24, math.floor(unit * SOIL))
				soils[n].TileSize = UDim2.fromOffset(tile, tile)
				at(soils[n], -x0, -top, width, height)
			end
			local dx, dy = (to - from) * unit, (a - b) * unit
			local long = math.sqrt(dx * dx + dy * dy)
			local turn = math.deg(math.atan2(dy, dx))
			-- just under the surface, along the slope
			local mx = (from + to) / 2 * unit - dy / long * thick / 2
			local my = height - (a + b) / 2 * unit + dx / long * thick / 2
			local overlap = if a == b then 1 else thick * 0.5
			at(edges[n], mx, my, long + overlap, thick)
			at(strips[n], mx, my - 0.5, long + overlap, thick - 4)
			edges[n].Rotation, strips[n].Rotation = turn, turn
			from = to
		end
		for i = n + 1, #ground do
			ground[i].Size, edges[i].Size, strips[i].Size = UDim2.new(), UDim2.new(), UDim2.new()
		end
		-- a fixed scatter of blocks under the surface
		local size = unit * 3
		for i, block in blocks do
			local x = ((i * 37) % 60) / 60 * Physics.WIDTH
			local surface = height - tall(math.floor(x)) * unit + thick
			local down = surface + ((i * 23) % 17) / 17 * math.max(0, height - surface)
			block.Visible = down + size * 0.8 < height
			at(block, x * unit, down, size * (1 + (i % 3) * 0.4), size * 0.8)
		end
	end

	-- The obstacle ------------------------------------------------------------

	local kind: string = state.block.kind
	local obstacle = box(scene, "Obstacle", 2)
	obstacle.AnchorPoint = Vector2.new(0.5, 1)
	obstacle:SetAttribute("Kind", kind)
	local art: ImageLabel? = nil
	if pictures then
		art = Pictures.new(
			if kind == "tower" then "tankTower" elseif kind == "windmill" then "tankMill" else "tankRocks",
			{ Name = "Art", ZIndex = 2, Parent = obstacle }
		)
	else
		local stone, pale = night("quiet", 0.45), night("quiet", 0.2)
		local canvas = night("card", 0.25) -- the sails
		local function part(x: number, y: number, w: number, h: number, shade: Shade, corner: number?): Frame
			local frame = box(obstacle, "Part", 2, shade, corner)
			frame.Position, frame.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
			return frame
		end
		if kind == "tower" then
			part(0.5, 0.54, 0.9, 0.92, stone)
			part(0.5, 0.1, 1, 0.05, pale)
			for _, x in { 0.1, 0.5, 0.9 } do
				part(x, 0.04, 0.2, 0.08, pale)
			end
			for _, w in { { 0.34, 0.24 }, { 0.66, 0.4 }, { 0.4, 0.62 } } do
				part(w[1], w[2], 0.16, 0.08, night("edge", 0.7), 4)
			end
		elseif kind == "windmill" then
			part(0.5, 0.66, 1, 0.68, stone)
			part(0.5, 0.24, 0.82, 0.3, stone)
			part(0.5, 0.06, 0.86, 0.12, night("opp", 0.45), 8)
			part(0.5, 0.92, 0.3, 0.14, night("edge", 0.7), 4)
			for _, turn in { 45, -45 } do
				local sail = box(obstacle, "Sail", 2, canvas, 3)
				sail.Position = UDim2.new(0.5, 0, 0, 0)
				sail.Name = "Sail" .. turn
				sail.Rotation = turn
			end
		else
			for i = 0, 5 do
				local shift = if i % 2 == 0 then 0.03 else -0.03
				part(0.5 + shift, (i + 0.5) / 6, 0.94, 0.19, if i % 2 == 0 then stone else pale, 10)
			end
		end
	end

	local function placeObstacle()
		local block: Physics.Block = state.block
		local x, y = pixel(block.x, block.base)
		local w, h = block.half * 2 * unit, (block.top - block.base) * unit
		at(obstacle, x, y, w, h)
		if art then
			Pictures.show(
				art,
				if kind == "tower" then "tankTower" elseif kind == "windmill" then "tankMill" else "tankRocks",
				1,
				math.min(1, (block.top - block.base) / TALLEST)
			)
		else
			for _, child in obstacle:GetChildren() do
				if child:IsA("Frame") and string.sub(child.Name, 1, 4) == "Sail" then
					child.Position = UDim2.fromOffset(w / 2, w * 0.55)
					child.Size = UDim2.fromOffset(w * 1.3, math.max(3, unit * 1.2))
				end
			end
		end
	end

	-- Dots, tanks and the shell -------------------------------------------------

	local trail: { Frame } = {}
	for i = 1, TRAIL do
		trail[i] = box(scene, "Trail", 5, plain("opp"), 1)
		trail[i].BackgroundTransparency = 0.45
		trail[i].Visible = false
	end
	local guide: { Frame } = {}
	for i = 1, AIM do
		guide[i] = box(scene, "Guide", 9, plain("you"), 1)
		Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "card" }, Parent = guide[i] })
		guide[i].Visible = false
	end

	-- `side` 1 is yours (left, blue, round turret), 2 theirs (right, coral, square).
	local tanks: { { body: Frame, barrel: GuiObject } } = {}
	for side = 1, 2 do
		local token: Theme.Token = if side == 1 then "you" else "opp"
		local barrel: GuiObject
		if pictures then
			barrel = Pictures.new("tankBarrel", { Name = "Barrel" .. side, ZIndex = 6, Parent = scene })
			barrel.AnchorPoint = Vector2.new(0.5, 0.5)
		else
			barrel = box(scene, "Barrel" .. side, 6, mix("quiet", "edge", 0.5, 0.2), 1)
		end
		local body = box(scene, "Tank" .. side, 7)
		body.AnchorPoint = Vector2.new(0.5, 86 / 160)
		if pictures then
			Pictures.new(
				if side == 1 then "tankYou" else "tankOpp",
				{ Name = "Art", ZIndex = 7, Parent = body }
			)
		else
			local function part(x: number, y: number, w: number, h: number, shade: Shade, corner: number?)
				local p = box(body, "Part", 7, shade, corner)
				p.Position, p.Size = UDim2.fromScale(x, y), UDim2.fromScale(w, h)
				Kit.new("UIStroke", { Thickness = 1, Theme = { Color = "quiet" }, Parent = p })
				return p
			end
			part(0.5, 0.52, 0.34, 0.45, plain(token), if side == 1 then 1 else 2)
			part(0.5, 0.67, 0.78, 0.22, plain(token), 4)
			part(0.5, 0.82, 0.92, 0.25, mix("edge", "quiet", 0, 0.3), 1)
			for n = -1, 1 do
				part(0.5 + n * 0.27, 0.82, 0.1, 0.14, white, 1)
			end
		end
		tanks[side] = { body = body, barrel = barrel }
	end

	-- A dark ball is lost against the night, so it rides in a pale ring, over the
	-- words too: it is held at the top edge while above the picture.
	local shell = box(scene, "Shell", 30, white, 1)
	Kit.new("UIStroke", { Thickness = 2, Theme = { Color = "accent" }, Parent = shell })
	if pictures then
		local ball = Pictures.new("tankShell", { Name = "Art", ZIndex = 30, Parent = shell })
		ball.AnchorPoint = Vector2.new(0.5, 0.5)
		ball.Position, ball.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.8, 0.8)
	else
		local ball = box(shell, "Art", 30, mix("edge", "text", 0, 1), 1)
		ball.Position, ball.Size = UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.65, 0.65)
	end
	shell.Visible = false
	local tracer: { Frame } = {}
	for i = 1, TRACER do
		tracer[i] = box(scene, "Tracer", 28, white, 1)
		tracer[i].BackgroundTransparency = 0.2 + 0.11 * i
		tracer[i].Visible = false
	end
	local muzzle = box(scene, "Muzzle", 29, plain("accent"), 1)
	muzzle.Visible = false
	-- where it burst: a ring that stays put, and dust that spreads and fades
	local burst = box(scene, "Burst", 31, nil, 1)
	Kit.new("UIStroke", { Thickness = 3, Theme = { Color = "accent" }, Parent = burst })
	burst.Visible = false
	local puff: GuiObject
	if pictures then
		puff = Pictures.new("tankPuff", { Name = "Puff", ZIndex = 32, Parent = scene })
		puff.AnchorPoint = Vector2.new(0.5, 0.5)
	else
		puff = box(scene, "Puff", 32, mix("near", "card", 0.6, 0.45), 1)
	end
	puff.Visible = false

	-- Words -----------------------------------------------------------------

	local function pill(name: string, size: number, z: number): TextLabel
		local text = Kit.text("", size, {
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Center,
			-- sized to their words, so nothing to cut short
			TextTruncate = Enum.TextTruncate.None,
			BackgroundTransparency = 0,
			ZIndex = z,
			Theme = { BackgroundColor3 = "card", TextColor3 = "text" },
			Parent = scene,
		})
		Kit.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = text })
		return text
	end
	local wind = pill("Wind", Theme.Size.Label, 20)
	wind.FontFace = Theme.Bold
	local windBar = box(scene, "WindBar", 20, night("you", 0.55), 8)
	windBar.Size = UDim2.fromOffset(CHEVRON * 10 + 8, 16)
	Kit.new("UIStroke", { Thickness = 1.5, Theme = { Color = "line" }, Parent = windBar })
	local chevrons: { TextLabel } = {}
	for i = 1, 5 do
		chevrons[i] = Kit.text("", Theme.Size.Label, {
			Name = "Arrow" .. i,
			Size = UDim2.fromOffset(CHEVRON, 16),
			FontFace = Theme.Title,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.None,
			ZIndex = 21,
			Parent = windBar,
		})
		paint(chevrons[i], "TextColor3", white)
	end
	local shots = pill("Shots", Theme.Size.Tag, 20)
	local degrees = pill("Degrees", Theme.Size.Label, 18)
	degrees.FontFace = Theme.Bold
	local hint = pill("Hint", Theme.Size.Label, 20)
	hint.Text = "Drag to aim, then Fire"
	hint.FontFace = Theme.Bold
	local banner = pill("Banner", Theme.Size.Heading, 25)
	banner.Visible = false

	local function fit(text: TextLabel, tall: number)
		text.Size = UDim2.fromOffset(math.min(width - 8, text.TextBounds.X + 24), tall)
	end

	local zone = Kit.new("TextButton", {
		Name = "AimZone",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 50,
		Parent = scene,
	})

	-- Controls ----------------------------------------------------------------

	-- Lives: a block for each, by the name it belongs to. A lost one is an empty
	-- outline with a line through it, so colour is not needed to read them.
	local lives = Kit.group({
		Name = "Lives",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(BAR + 6)),
		Size = UDim2.new(1, 0, 0, LIVES),
		Parent = block,
	})
	local pips: { { { frame: Frame, gone: Frame, had: boolean } } } = {}
	for side = 1, 2 do
		local token: Theme.Token = if side == 1 then "you" else "opp"
		local them: string = (ctx :: any).opponent or "Them"
		local from = if side == 1 then 0 else 1
		local way = if side == 1 then 1 else -1
		Kit.text(if side == 1 then "You" else them, Theme.Size.Label, {
			Name = "Name" .. side,
			AnchorPoint = Vector2.new(from, 0),
			Position = UDim2.fromScale(from, 0),
			Size = UDim2.new(0.5, -82, 1, 0),
			FontFace = Theme.Bold,
			TextXAlignment = if side == 1 then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			Theme = { TextColor3 = token },
			Parent = lives,
		})
		pips[side] = {}
		for i = 1, Rules.LIVES do
			-- counted from the outside of the row, beside the name
			local x = 74 - (i - 1) * 23
			local frame = Kit.new("Frame", {
				Name = `Life{side}_{i}`,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(19, 15),
				Corner = 4,
				Theme = { BackgroundColor3 = token },
				Parent = lives,
			})
			Kit.new("UIStroke", { Thickness = 2, Theme = { Color = token }, Parent = frame })
			local gone = Kit.new("Frame", {
				Name = "Gone",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(20, 2),
				Rotation = -36,
				Theme = { BackgroundColor3 = token },
				Visible = false,
				Parent = frame,
			})
			pips[side][i] = { frame = frame, gone = gone, had = true }
			frame.Position = UDim2.new(0.5, -way * x, 0.5, 0)
		end
	end

	local function paintLives()
		for side = 1, 2 do
			local left: number = state.score[if side == 1 then seat else 3 - seat]
			for i, pip in pips[side] do
				local have = i <= left
				pip.frame.BackgroundTransparency = if have then 0 else 1
				pip.gone.Visible = not have
				if pip.had and not have then
					Motion.pulse(pip.frame, 1, 1.5)
				end
				pip.had = have
			end
		end
	end

	local function powerSlider(): Slider
		local button = Kit.new("TextButton", {
			Name = "PowerSlider",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.new(1, -112, 0, BAR),
			BackgroundTransparency = 0,
			Corner = 12,
			Theme = { BackgroundColor3 = "well" },
			Parent = block,
		})
		local reading = Kit.text("", Theme.Size.Label, {
			Name = "Reading",
			Position = UDim2.fromOffset(0, 5),
			Size = UDim2.new(1, 0, 0, 20),
			FontFace = Theme.Bold,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 4,
			Parent = button,
		})
		Kit.new("Frame", {
			Name = "Track",
			Position = UDim2.new(0, 10, 1, -14),
			Size = UDim2.new(1, -20, 0, 6),
			Corner = 1,
			Theme = { BackgroundColor3 = "line" },
			Parent = button,
		})
		local fill = Kit.new("Frame", {
			Name = "Fill",
			Position = UDim2.new(0, 10, 1, -14),
			Corner = 1,
			ZIndex = 2,
			Theme = { BackgroundColor3 = "you" },
			Parent = button,
		})
		local knob = Kit.new("Frame", {
			Name = "Knob",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(18, 18),
			Corner = 1,
			ZIndex = 3,
			Theme = { BackgroundColor3 = "you" },
			Parent = button,
		})
		return {
			button = button,
			show = function(share: number, text: string)
				reading.Text = text
				fill.Size = UDim2.new(share, -20 * share, 0, 6)
				knob.Position = UDim2.new(share, 10 - 20 * share, 1, -11)
			end,
		}
	end
	local powers = powerSlider()

	local fire: () -> ()
	local button = Kit.button("Fire", "main", function()
		fire()
	end, {
		Name = "Fire",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromOffset(104, BAR),
		Parent = block,
	})

	-- Painting ----------------------------------------------------------------

	local function canFire(): boolean
		return mine
			and not flying
			and not landing
			and not state.done
			and state.turn == seat
			and sent <= state.count
	end

	local function tankPoint(owner: number): (number, number)
		local x = state.tanks[owner]
		return pixel(x, Physics.height(state.heights, x) + Physics.BODY)
	end

	local function placeBarrel(side: number, degrees: number)
		local px, py = tankPoint(if side == 1 then seat else 3 - seat)
		local turn = if side == 1 then -degrees else degrees - 180
		local barrel = tanks[side].barrel
		barrel.Rotation = turn
		if pictures then
			at(barrel, px, py, unit * Physics.BARREL * 224 / 108, unit * 2)
		else
			local long = unit * Physics.BARREL
			local r = math.rad(turn)
			at(barrel, px + math.cos(r) * long / 2, py + math.sin(r) * long / 2, long, unit * 1.3)
		end
	end

	local function paintAim()
		local ready = canFire()
		placeBarrel(1, angle)
		local px, py = tankPoint(seat)
		local r = math.rad(angle)
		for i, dot in guide do
			dot.Visible = ready
			local d = unit * (Physics.BARREL + 1 + 11 * i / AIM)
			at(dot, px + math.cos(r) * d, py - math.sin(r) * d, math.max(4, unit * (1.4 - i * 0.12)))
		end
		degrees.Visible = ready
		degrees.Text = `{angle}°`
		fit(degrees, 22)
		local far = unit * (Physics.BARREL + 17)
		at(
			degrees,
			math.clamp(px + math.cos(r) * far, 24, math.max(24, width - 24)),
			math.clamp(py - math.sin(r) * far, 56, math.max(56, height - 12))
		)
		powers.show((power - 10) / 90, `Power {power}`)
		button.Active = ready
		button.AutoButtonColor = ready
		button.BackgroundTransparency = if ready then 0 else 0.55
		button.TextTransparency = if ready then 0 else 0.4
		-- only until the first shot: after that the land under it matters
		hint.Visible = ready and state.left[seat] == Rules.CAP
		fit(hint, 24)
	end

	local function paintTrail()
		local path: { number } = state.paths[3 - seat]
		local points = #path // 2
		for i, dot in trail do
			local shown = points > 1 and not flying and i <= math.min(TRAIL, points)
			dot.Visible = shown
			if shown then
				local n = 1 + math.floor((i - 1) / math.max(1, math.min(TRAIL, points) - 1) * (points - 1))
				local x, y = pixel(path[n * 2 - 1], path[n * 2])
				at(dot, x, y, math.max(3, unit * 0.8))
			end
		end
	end

	local function paintWind()
		local w: number = if seat == 1 then state.wind else -state.wind
		wind.Text = if w == 0 then "No wind" else `Wind {math.abs(w)}`
		fit(wind, 20)
		local count = math.ceil(math.abs(w) / 2)
		for i, arrow in chevrons do
			-- out from the middle, the way it blows
			local slot = if w > 0 then 4 + i else 5 - i
			arrow.Position = UDim2.fromOffset(4 + slot * CHEVRON, 0)
			arrow.Text = if i <= count then (if w > 0 then ">" else "<") else ""
		end
	end

	local function draw()
		drawLand()
		placeObstacle()
		for side = 1, 2 do
			local owner = if side == 1 then seat else 3 - seat
			local px, py = tankPoint(owner)
			at(tanks[side].body, px, py, unit * 10, unit * 20 / 3)
		end
		placeBarrel(2, state.aims[3 - seat][1])
		paintWind()
		paintLives()
		local left: number = state.left[seat]
		-- turns go first, second, second, first: every other pair is one player's
		local double = mine and (2 * Rules.CAP - state.left[1] - state.left[2]) % 2 == 1
		shots.Text = (if left == 1 then "Last shot" else `{left} shots left`)
			.. (if double then ", 2 in a row" else "")
		shots.Visible = not state.done
		fit(shots, 18)
		paintTrail()
		paintAim()
	end

	Theme.watch(root, function()
		for _, apply in paints do
			apply()
		end
		draw()
	end)

	maid:add(RunService.Heartbeat:Connect(function(dt: number)
		local blow: number = if seat == 1 then state.wind else -state.wind
		if blow == 0 or Motion.reduced() then
			return
		end
		for i, x in drift do
			-- a field's width in about a minute in the strongest wind; wraps round
			local moved = x + blow * dt * 0.0017 * (1 + 0.1 * i)
			drift[i] = (moved + 0.2) % 1.4 - 0.2
		end
		placeClouds()
	end))

	-- Flying and landing --------------------------------------------------------

	local function hideShell()
		shell.Visible = false
		muzzle.Visible = false
		for _, dot in tracer do
			dot.Visible = false
		end
	end

	-- The shell along its path, in real time. Yields.
	local function fly(path: { number }, time: number)
		flying = true
		hint.Visible = false
		for _, dot in guide do
			dot.Visible = false
		end
		burst.Visible, puff.Visible = false, false
		paintTrail()
		Sound.play("place")
		if not Motion.reduced() then
			local points = #path // 2
			local gap = Physics.SAMPLE * Physics.STEP
			local started = os.clock()
			local size = math.max(13, unit * 3.4)
			-- where it is `t` seconds after firing, held at the top edge above the picture
			local function where(t: number): (number, number)
				local i = math.min(points - 1, math.floor(t / gap) + 1)
				local from = (i - 1) * gap
				local to = if i + 1 == points then time else i * gap
				local f = math.clamp((t - from) / math.max(1e-6, to - from), 0, 1)
				local x, y = pixel(
					path[i * 2 - 1] + (path[i * 2 + 1] - path[i * 2 - 1]) * f,
					path[i * 2] + (path[i * 2 + 2] - path[i * 2]) * f
				)
				return x, math.max(size / 2, y)
			end
			local mx, my = where(0)
			at(muzzle, mx, my, size * 1.8)
			muzzle.Visible = true
			shell.Visible = true
			while alive and flying do
				local t = math.min(time, os.clock() - started)
				local x, y = where(t)
				at(shell, x, y, size)
				muzzle.Visible = t < 0.15
				for i, dot in tracer do
					local past = t - i * 0.045
					dot.Visible = past > 0
					if past > 0 then
						local tx, ty = where(past)
						at(dot, tx, ty, size * (0.75 - 0.07 * i))
					end
				end
				if t >= time then
					break
				end
				task.wait()
			end
		end
		hideShell()
		flying = false
	end

	-- Dust where it fell, and what it did.
	local function land(event: any)
		run += 1
		local this = run
		local own = event.seat == seat
		local words = "Missed"
		local them, me = event.damage[3 - seat], event.damage[seat]
		if them > 0 and me > 0 then
			words = "Both hit!"
		elseif them > 0 then
			words = "Hit them!"
		elseif me > 0 then
			words = if own then "You hit yourself" else "You are hit"
		elseif event.hit == "block" then
			words = "Blocked"
		elseif event.hit == "out" then
			words = "Off the field"
		end
		banner.Text = words
		banner.TextColor3 = Theme.color(if own then "you" else "opp")
		banner.Visible = true
		fit(banner, 34)
		at(banner, width / 2, 92)
		Sound.play(if them > 0 then "good" elseif me > 0 then "bad" else "tap")
		if event.hit ~= "out" then
			local x, y = pixel(event.x, event.y)
			local big = unit * Physics.BLAST * 2
			at(burst, x, y, big)
			burst.Visible = true
			if not Motion.reduced() then
				at(puff, x, y, big * 0.5)
				puff.Visible = true
				local fade = if pictures then "ImageTransparency" else "BackgroundTransparency"
				(puff :: any)[fade] = 0
				Motion.to(puff, 0.25, { Size = UDim2.fromOffset(big * 1.15, big * 1.15) })
				task.delay(0.4, function()
					if alive and run == this then
						Motion.to(puff, 0.5, { [fade] = 1 })
					end
				end)
			end
		end
		task.delay(1.2, function()
			if alive and run == this then
				banner.Visible = false
				puff.Visible = false
				burst.Visible = false
			end
		end)
	end

	fire = function()
		if not canFire() then
			return
		end
		local action = { shot = state.count + 1, angle = angle, power = power }
		local flight = Physics.fly(state.heights, state.tanks, seat, angle, power, state.wind, state.block)
		sent = action.shot
		flying = true
		banner.Visible = false
		paintAim()
		task.spawn(fly, flight.path, flight.time)
		ctx.act(action)
	end

	-- Choosing ------------------------------------------------------------------

	local held: InputObject? = nil
	local holding: "aim" | "power" = "aim"

	local function move(point: Vector2)
		if not canFire() then
			return
		end
		if holding == "aim" then
			local px, py = tankPoint(seat)
			local dx = point.X - scene.AbsolutePosition.X - px
			local dy = py - (point.Y - scene.AbsolutePosition.Y)
			local long = math.sqrt(dx * dx + dy * dy)
			if long < 16 then
				return
			end
			angle = math.clamp(math.floor(math.deg(math.atan2(math.max(0, dy), dx)) + 0.5), 5, 89)
		else
			local bar = powers.button
			local share = math.clamp(
				(point.X - bar.AbsolutePosition.X - 10) / math.max(1, bar.AbsoluteSize.X - 20),
				0,
				1
			)
			power = 10 + math.floor(share * 90 + 0.5)
		end
		paintAim()
	end

	local function screenPoint(input: InputObject): Vector2
		return Vector2.new(input.Position.X, input.Position.Y)
	end

	for what, object in { aim = zone, power = powers.button } :: { [string]: TextButton } do
		maid:add(object.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if held or not canFire() then
				return
			end
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				return
			end
			held, holding = input, what :: any
			move(screenPoint(input))
		end))
	end

	local function follows(input: InputObject): boolean
		local current = held
		if not current then
			return false
		end
		if current.UserInputType == Enum.UserInputType.Touch then
			return input == current
		end
		return input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.MouseButton1
	end
	maid:add(UserInputService.InputChanged:Connect(function(input: InputObject)
		if follows(input) then
			move(screenPoint(input))
		end
	end))
	maid:add(UserInputService.InputEnded:Connect(function(input: InputObject)
		if follows(input) then
			held = nil
		end
	end))

	-- Size and updates ----------------------------------------------------------

	local function layout()
		local size = root.AbsoluteSize
		if size.X < 1 or size.Y < 1 then
			return
		end
		local room = size.Y - BELOW
		width = math.floor(math.max(100, math.min(size.X, room / TALL)))
		-- a tall screen gets more sky
		height = math.floor(math.min(room, width * 1.15))
		unit = width / Physics.WIDTH
		block.Size = UDim2.fromOffset(math.max(width, math.min(size.X, 300)), height + BELOW)
		scene.Size = UDim2.fromOffset(width, height)
		if sky then
			Pictures.show(sky, "tankSky")
		end
		at(moon, width * 0.22, height * 0.24, unit * 9)
		for i, cloud in clouds do
			cloud.Size = UDim2.fromOffset(width * CLOUDS[i][3], width * CLOUDS[i][3] * 0.43)
		end
		for i, hill in hills do
			local x = ({ 0.08, 0.36, 0.66, 0.94 })[i]
			at(hill, width * x, height - unit * 8, width * 0.46, unit * (30 + (i % 2) * 10))
		end
		at(wind, width / 2, 14)
		at(windBar, width / 2, 34)
		at(shots, width / 2, 56)
		at(hint, width / 2, height - 16)
		draw()
	end
	maid:add(root:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	layout()
	task.defer(function()
		if alive then
			layout()
		end
	end)

	local function update(value: any, events: { Types.Event })
		for _, event in events do
			if event.kind == "resync" then
				state, ctx.state = value, value
				sent, flying, landing, held = 0, false, false, nil
				banner.Visible, burst.Visible, puff.Visible = false, false, false
				hideShell()
				draw()
				return
			end
		end
		for _, event: any in events do
			if event.kind == "shot" then
				held = nil
				if event.n == sent then
					while alive and flying do
						task.wait()
					end
				else
					local side = if event.seat == seat then 1 else 2
					placeBarrel(side, event.angle)
					fly(event.path, event.time)
				end
				if not alive then
					return
				end
				state, ctx.state = value, value
				landing = true
				draw()
				land(event)
				-- the burst is seen before the next turn starts
				task.wait(SHOWN)
				if alive then
					landing = false
					paintAim()
				end
				return
			elseif event.kind == "pass" then
				banner.Text = "Out of time"
				banner.TextColor3 = Theme.color(if event.seat == seat then "you" else "opp")
				banner.Visible = true
				fit(banner, 34)
				at(banner, width / 2, 92)
				run += 1
				local this = run
				task.delay(1.2, function()
					if alive and run == this then
						banner.Visible = false
					end
				end)
			end
		end
		state, ctx.state = value, value
		draw()
	end

	return {
		update = update,
		setTurn = function(value: boolean)
			mine = value
			if not value then
				held = nil
			end
			if not flying then
				draw()
			end
		end,
		destroy = function()
			alive = false
			run += 1
			maid:clean()
		end,
	}
end

return RoundRestart(View)
