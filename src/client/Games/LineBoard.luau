--!strict
-- The one look Four in a Row and Five in a Row share: the purple board, the discs,
-- the ring round the last move and the bar through a winning line.
local Kit = require(script.Parent.Parent.Ui.Kit)
local Theme = require(script.Parent.Parent.Ui.Theme)

local LineBoard = {}

-- The board keeps the store pictures' purple in both themes.
LineBoard.HOLE = Color3.fromHex("1A1148")
LineBoard.GRID = Color3.fromHex("9C8BE6")
LineBoard.STAR = Color3.fromHex("C9BEF7")
local TOP, BOTTOM = Color3.fromHex("5A48B4"), Color3.fromHex("3A2C80")
local RIM = Color3.fromHex("120A34")
local LAST = Color3.fromHex("FFD84D")
local UNDER = Color3.fromHex("1B1045")

local function circle(parent: Instance, size: UDim2, props: Kit.Props?): Frame
	local all: Kit.Props = {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = size,
		Corner = 1,
		Parent = parent,
	}
	for key, value in props or {} do
		all[key] = value
	end
	return Kit.new("Frame", all)
end
LineBoard.circle = circle

function LineBoard.slab(parent: Instance): Frame
	local slab = Kit.new("Frame", {
		Name = "Board",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Corner = 16,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Parent = parent,
	})
	Kit.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(TOP, BOTTOM), Parent = slab })
	Kit.new("UIStroke", { Thickness = 3, Color = RIM, Parent = slab })
	return slab
end

-- Yours carries a ring, theirs a diamond, so colour is never the only clue.
-- `trimmed` discs are the Shop's set: eight gold studs round the edge (not a ring,
-- which marks the last move). Their own colour and mark stay, so whose they are
-- never changes.
function LineBoard.disc(mine: boolean, size: UDim2, parent: Instance, name: string, trimmed: boolean?): Frame
	local token: Theme.Token = if mine then "you" else "opp"
	local disc = circle(parent, size, { Name = name, Theme = { BackgroundColor3 = token } })
	Kit.new("UIGradient", {
		Rotation = 70,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 185)),
		Parent = disc,
	})
	if trimmed then
		for i = 0, 7 do
			local angle = i * math.pi / 4
			circle(disc, UDim2.fromScale(0.13, 0.13), {
				Name = "Trim",
				Position = UDim2.fromScale(0.5 + 0.39 * math.cos(angle), 0.5 + 0.39 * math.sin(angle)),
				BackgroundColor3 = LAST,
				ZIndex = 2,
			})
		end
	end
	if mine then
		local ring = circle(
			disc,
			UDim2.fromScale(0.52, 0.52),
			{ ZIndex = 2, Theme = { BackgroundColor3 = "onColor" } }
		)
		circle(ring, UDim2.fromScale(0.62, 0.62), { Theme = { BackgroundColor3 = token } })
	else
		Kit.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.36, 0.36),
			Rotation = 45,
			ZIndex = 2,
			Theme = { BackgroundColor3 = "onColor" },
			Parent = disc,
		})
	end
	return disc
end

-- The yellow ring round the last move. Its stroke is returned so it can fade in.
function LineBoard.lastRing(size: UDim2, parent: Instance, zindex: number): (Frame, UIStroke)
	local ring = Kit.group({
		Name = "LastMark",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = size,
		ZIndex = zindex,
		Visible = false,
		Parent = parent,
	}, { Kit.new("UICorner", { CornerRadius = UDim.new(1, 0) }) })
	local stroke = Kit.new("UIStroke", { Thickness = 3, Color = LAST, Parent = ring })
	return ring, stroke
end

-- A bar through a winning line on a board `across` by `down` cells, from the cell
-- (column, row) `a` to `b`, counted from 1 at the top left. `disc` is a disc's
-- width in cells. Returns the bar; `grow(seconds)` draws it from `a` to `b`.
function LineBoard.winLine(
	parent: Instance,
	a: Vector2,
	b: Vector2,
	across: number,
	down: number,
	disc: number
): (Frame, (((Frame, UDim2, UDim2) -> ())?) -> ())
	local delta = b - a
	local length = delta.Magnitude
	local from = UDim2.fromScale((a.X - 0.5) / across, (a.Y - 0.5) / down)
	local middle = UDim2.fromScale(((a.X + b.X) / 2 - 0.5) / across, ((a.Y + b.Y) / 2 - 0.5) / down)
	local parts: { { frame: Frame, size: UDim2 } } = {}
	local top: Frame = nil :: any
	for i, look in { { "Under", UNDER, 0.31 }, { "Stripe", LAST, 0.17 } } do
		local thick = disc * (look[3] :: number)
		local frame = Kit.new("Frame", {
			Name = look[1],
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = from,
			Size = UDim2.fromScale(thick / across, thick / down),
			Rotation = math.deg(math.atan2(delta.Y, delta.X)),
			Corner = 1,
			ZIndex = i,
			BackgroundColor3 = look[2],
			Parent = parent,
		})
		table.insert(
			parts,
			{ frame = frame, size = UDim2.fromScale((length + thick) / across, thick / down) }
		)
		top = frame
	end
	return top,
		function(move: ((Frame, UDim2, UDim2) -> ())?)
			for _, part in parts do
				if move then
					move(part.frame, middle, part.size)
				else
					part.frame.Position, part.frame.Size = middle, part.size
				end
			end
		end
end

return LineBoard
