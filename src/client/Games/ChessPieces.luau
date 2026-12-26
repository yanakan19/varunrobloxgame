--!strict
-- Chess pieces drawn from a few rounded frames each, so no images are needed.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)

local Pieces = {}

-- { x, y, width, height, roundness 0..1, rotation }, centres in a 100 x 100 square.
local SHAPES: { { { number } } } = {
	{ -- pawn
		{ 50, 82, 52, 13, 0.6 },
		{ 50, 66, 28, 28, 0.5 },
		{ 50, 52, 40, 9, 1 },
		{ 50, 36, 30, 30, 1 },
	},
	{ -- knight, facing left
		{ 50, 82, 60, 13, 0.6 },
		{ 58, 62, 32, 36, 0.5, 8 },
		{ 46, 39, 40, 30, 0.8, -32 },
		{ 30, 51, 24, 19, 0.7, -32 },
		{ 58, 22, 12, 22, 0.8, 18 },
		{ 63, 45, 24, 40, 1, -18 },
	},
	{ -- bishop
		{ 50, 82, 58, 13, 0.6 },
		{ 50, 69, 26, 18, 0.2 },
		{ 50, 62, 44, 9, 1 },
		{ 50, 42, 34, 40, 1 },
		{ 50, 18, 12, 12, 1 },
	},
	{ -- rook
		{ 50, 82, 64, 13, 0.5 },
		{ 50, 61, 40, 34, 0.1 },
		{ 50, 42, 58, 13, 0.2 },
		{ 27.5, 31, 13, 16, 0.2 },
		{ 50, 31, 13, 16, 0.2 },
		{ 72.5, 31, 13, 16, 0.2 },
	},
	{ -- queen
		{ 50, 82, 64, 13, 0.6 },
		{ 50, 64, 44, 26, 0.3 },
		{ 30, 43, 12, 36, 1, -25 },
		{ 50, 39, 12, 38, 1 },
		{ 70, 43, 12, 36, 1, 25 },
		{ 21, 27, 14, 14, 1 },
		{ 50, 19, 15, 15, 1 },
		{ 79, 27, 14, 14, 1 },
	},
	{ -- king: two shoulders under a tall cross
		{ 50, 82, 64, 13, 0.6 },
		{ 50, 66, 40, 24, 0.2 },
		{ 36, 52, 30, 28, 1 },
		{ 64, 52, 30, 28, 1 },
		{ 50, 31, 12, 38, 0.3 },
		{ 50, 24, 32, 11, 0.3 },
	},
}

-- Marks in the other shade that make a silhouette readable.
local DETAILS: { [number]: { { number } } } = {
	[1] = {},
	[2] = { { 43, 34, 8, 8, 1 } },
	[3] = { { 54, 39, 5, 22, 1, 38 } },
	[4] = {},
	[5] = {},
	[6] = {},
}

type Tokens = { fill: Theme.Token, edge: Theme.Token, mark: Theme.Token }

-- White must look white and black look black in both themes.
local function tokens(white: boolean): Tokens
	if Theme.isDark() then
		return if white
			then { fill = "text", edge = "onInk", mark = "onInk" }
			else { fill = "onInk", edge = "quiet", mark = "quiet" }
	end
	return if white
		then { fill = "card", edge = "ink", mark = "ink" }
		else { fill = "ink", edge = "ink", mark = "onInk" }
end

export type Piece = {
	frame: Frame,
	scale: UIScale,
	paint: () -> (), -- again after a theme change
	resize: (square: number) -> (), -- outline weight for a square this many pixels wide
}

-- kind 1..6. `owner` colours the band on the base: whose piece it is.
-- `set`: the Shop's wooden set, ivory against walnut in every theme.
function Pieces.new(kind: number, white: boolean, owner: Theme.Token?, parent: Instance, set: boolean?): Piece
	local frame = Kit.group({ Name = "Piece", Parent = parent })
	local scale = Kit.new("UIScale", { Parent = frame })
	local edges: { Frame } = {}
	local fills: { Frame } = {}
	local marks: { Frame } = {}
	local strokes: { UIStroke } = {}

	local function part(shape: { number }, z: number): Frame
		return Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(shape[1] / 100, shape[2] / 100),
			Size = UDim2.fromScale(shape[3] / 100, shape[4] / 100),
			Rotation = shape[6] or 0,
			ZIndex = z,
			Parent = frame,
		}, { Kit.new("UICorner", { CornerRadius = UDim.new(shape[5] / 2, 0) }) })
	end

	-- Outlines go underneath and fills on top, so overlapping parts merge into one shape.
	for _, shape in SHAPES[kind] do
		local edge = part(shape, 1)
		table.insert(edges, edge)
		table.insert(strokes, Kit.new("UIStroke", { Thickness = 2, Parent = edge }))
		table.insert(fills, part(shape, 2))
	end
	for _, shape in DETAILS[kind] do
		table.insert(marks, part(shape, 3))
	end
	if owner then
		Kit.new("Frame", {
			Name = "Owner",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.82),
			Size = UDim2.fromScale(0.34, 0.05),
			Corner = 1,
			ZIndex = 3,
			Theme = { BackgroundColor3 = owner },
			Parent = frame,
		})
	end

	local function paint()
		if set then
			local ivory, walnut = Color3.fromHex("F7E3AE"), Color3.fromHex("6A3717")
			local fill, line = ivory, walnut
			if not white then
				fill, line = walnut, ivory
			end
			local around = if white then walnut else Color3.fromHex("241005")
			for i, edge in edges do
				edge.BackgroundColor3 = around
				strokes[i].Color = around
				fills[i].BackgroundColor3 = fill
			end
			for _, mark in marks do
				mark.BackgroundColor3 = line
			end
			return
		end
		local use = tokens(white)
		for i, edge in edges do
			Theme.bind(edge, { BackgroundColor3 = use.edge })
			Theme.bind(strokes[i], { Color = use.edge })
			Theme.bind(fills[i], { BackgroundColor3 = use.fill })
		end
		for _, mark in marks do
			Theme.bind(mark, { BackgroundColor3 = use.mark })
		end
	end
	local function resize(square: number)
		for _, stroke in strokes do
			stroke.Thickness = math.max(1, square * 0.032)
		end
	end
	paint()
	return { frame = frame, scale = scale, paint = paint, resize = resize }
end

return Pieces
