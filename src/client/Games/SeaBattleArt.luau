--!strict
-- How Sea Battle looks: the sea, the boats and the marks. Pieces of the play-sea
-- sheet when it has an id, simple frames when not. Boats are drawn bow to the
-- right and turned. The colours are the sea's and the steel's own, in both themes;
-- only the blue or coral edge comes from the Theme.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Pictures = require(script.Parent.Pictures)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Art = {}

local KINDS = { "Carrier", "Destroyer", "Submarine", "Patrol", "Patrol" }
local FOUND = 0.45 -- how see-through a ship is that was never sunk

local STEEL = Color3.fromRGB(200, 208, 220)
local DECK = Color3.fromRGB(100, 110, 126)
local DARK = Color3.fromRGB(50, 58, 72)
local BURNT = Color3.fromRGB(52, 56, 68)
local WHITE = Color3.fromRGB(236, 246, 255)
local SMOKE = Color3.fromRGB(190, 197, 211)

function Art.pictures(): boolean
	return Pictures.has("play-sea")
end

-- A box placed by its middle, in shares of its parent.
local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	colour: Color3,
	corner: number?,
	see: number?
): Frame
	local frame = Kit.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(x, y),
		Size = UDim2.fromScale(w, h),
		BackgroundColor3 = colour,
		BackgroundTransparency = see or 0,
		Parent = parent,
	}) :: Frame
	if corner then
		-- 1 is a pill, anything less a share of the shorter side
		Kit.new("UICorner", { CornerRadius = UDim.new(corner, 0), Parent = frame })
	end
	return frame
end

-- A circle `d` of the parent across, centred on x, y.
local function dot(parent: Instance, x: number, y: number, d: number, colour: Color3, see: number?): Frame
	return box(parent, x, y, d, d, colour, 1, see)
end

-- The calm sea under the grid lines, for a board with rounded corners.
function Art.sea(board: GuiObject)
	local water = Kit.new("Frame", {
		Name = "Water",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 0,
		Corner = 12,
		Parent = board,
	})
	local gradient = Kit.new("UIGradient", { Rotation = 70, Parent = water }) :: UIGradient
	local function paint()
		local dark = Theme.name == "dark"
		gradient.Color = ColorSequence.new(
			if dark then Color3.fromRGB(27, 98, 144) else Color3.fromRGB(79, 180, 224),
			if dark then Color3.fromRGB(15, 63, 102) else Color3.fromRGB(42, 134, 190)
		)
	end
	paint()
	Theme.watch(water, paint)
	if Art.pictures() then
		Pictures.new("seaWaves", { Name = "Waves", Parent = water })
		return
	end
	for i, at in
		{
			{ 0.2, 0.1 },
			{ 0.68, 0.19 },
			{ 0.4, 0.34 },
			{ 0.85, 0.46 },
			{ 0.14, 0.57 },
			{ 0.57, 0.66 },
			{ 0.3, 0.83 },
			{ 0.76, 0.9 },
		}
	do
		box(water, at[1], at[2], 0.05 + (i % 3) * 0.015, 0.005, WHITE, 1, 0.7)
	end
end

local function drawBoat(art: Frame, i: number, length: number, side: Theme.Token, sunk: boolean)
	-- x and widths are counted in squares along the boat, y and heights across it
	local function at(x: number, y: number, w: number, h: number, colour: Color3, corner: number?): Frame
		return box(art, x / length, y, w / length, h, colour, corner)
	end
	local kind = KINDS[i]
	local round = if kind == "Submarine" then 1 else 0.35
	local hull = at(length / 2, 0.5, length - 0.16, if kind == "Carrier" then 0.72 else 0.62, STEEL, round)
	if sunk then
		hull.BackgroundColor3 = BURNT
	elseif kind == "Submarine" then
		hull.BackgroundColor3 = Color3.fromRGB(128, 141, 162)
	end
	local edge = Kit.new("UIStroke", { Thickness = 2, Theme = { Color = side }, Parent = hull })
	edge.Name = "Edge"
	local function detail(x: number, y: number, w: number, h: number, colour: Color3, corner: number?)
		at(x, y, w, h, if sunk then colour:Lerp(BURNT, 0.7) else colour, corner)
	end
	if kind == "Carrier" then
		detail(2, 0.5, 3.6, 0.54, DECK, 0.2)
		for n = 0, 5 do
			detail(0.65 + n * 0.54, 0.54, 0.26, 0.05, WHITE)
		end
		detail(2.25, 0.25, 0.66, 0.24, STEEL, 0.3)
		detail(1.05, 0.38, 0.28, 0.1, STEEL, 1)
		detail(3.2, 0.66, 0.28, 0.1, STEEL, 1)
	elseif kind == "Destroyer" then
		detail(0.6, 0.5, 0.3, 0.3, DECK, 1)
		detail(2.35, 0.5, 0.3, 0.3, DECK, 1)
		detail(1.7, 0.5, 0.54, 0.34, DECK, 0.3)
		detail(1.1, 0.5, 0.36, 0.24, DARK, 1)
	elseif kind == "Submarine" then
		detail(1.65, 0.5, 0.76, 0.36, DARK, 1)
		detail(1.75, 0.5, 0.34, 0.18, STEEL, 1)
		for _, x in { 0.6, 0.95, 2.4 } do
			detail(x, 0.5, 0.13, 0.13, DARK, 1)
		end
	else
		detail(0.82, 0.5, 0.56, 0.36, DECK, 0.3)
		detail(1.45, 0.5, 0.28, 0.28, DECK, 1)
		detail(0.98, 0.5, 0.08, 0.24, WHITE, 1)
	end
	if sunk then
		-- broken in two
		local gap = at(length / 2, 0.5, 0.13, 0.86, Color3.fromRGB(8, 14, 24))
		gap.Rotation = 16
	end
end

-- Boat `i` of the fleet on `hull`, a frame covering exactly its squares. Draws
-- again only when something about it has changed.
function Art.boat(hull: Frame, i: number, length: number, mine: boolean, style: string, v: boolean)
	local key = `{style}{v}`
	local old = hull:FindFirstChild("Art")
	if old and old:GetAttribute("Key") == key then
		return
	end
	if old then
		old:Destroy()
	end
	local state = if style == "sunk" then "Sunk" else "Whole"
	local props = {
		Name = "Art",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = if v then UDim2.fromScale(length, 1 / length) else UDim2.fromScale(1, 1),
		Rotation = if v then 90 else 0,
		BackgroundTransparency = 1,
		Parent = hull,
	}
	local art: GuiObject
	if Art.pictures() then
		art = Pictures.new(`sea{KINDS[i]}{state}{if mine then "You" else "Opp"}`, props)
		if style == "found" then
			(art :: ImageLabel).ImageTransparency = FOUND
		end
	else
		art = Kit.new("Frame", props)
		drawBoat(art :: Frame, i, length, if mine then "you" else "opp", style == "sunk")
		if style == "found" then
			for _, part in art:GetDescendants() do
				if part:IsA("Frame") then
					part.BackgroundTransparency = FOUND
				elseif part:IsA("UIStroke") then
					part.Transparency = FOUND
				end
			end
		end
	end
	art:SetAttribute("Key", key)
end

local function puff(parent: Instance, x: number, y: number, k: number)
	for _, blob in { { -0.14, 0.06, 0.38 }, { 0.14, 0.08, 0.34 }, { 0.01, -0.08, 0.44 } } do
		dot(parent, x + blob[1] * k, y + blob[2] * k, blob[3] * k, SMOKE, 0.1)
	end
end

-- "Hit" (a small fire burst with its smoke), "Miss" (ripples) or "Smoke", filling `parent`.
function Art.mark(parent: Instance, kind: string): GuiObject
	if Art.pictures() then
		return Pictures.new("sea" .. kind, {
			Name = "Art",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Parent = parent,
		})
	end
	local art = Kit.group({
		Name = "Art",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = parent,
	})
	if kind == "Smoke" then
		puff(art, 0.5, 0.52, 1.1)
	elseif kind == "Miss" then
		for _, ripple in { { 0.66, 1.5, 0.45 }, { 0.42, 2.5, 0.05 } } do
			local ring = dot(art, 0.5, 0.5, ripple[1], WHITE, 1)
			Kit.new(
				"UIStroke",
				{ Thickness = ripple[2], Color = WHITE, Transparency = ripple[3], Parent = ring }
			)
		end
		dot(art, 0.5, 0.5, 0.14, WHITE)
	else
		dot(art, 0.5, 0.52, 0.72, Color3.fromRGB(28, 23, 20), 0.15)
		for _, turn in { 12, 57 } do
			local point = box(art, 0.5, 0.52, 0.54, 0.54, Color3.fromRGB(240, 100, 20), 0.08)
			point.Rotation = turn
		end
		dot(art, 0.5, 0.52, 0.32, Color3.fromRGB(255, 176, 32))
		dot(art, 0.48, 0.52, 0.16, Color3.fromRGB(255, 243, 168))
		puff(art, 0.66, 0.3, 0.55)
	end
	return art
end

return Art
